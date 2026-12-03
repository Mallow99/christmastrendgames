--!strict
-- Server authority for every weapon. Clients send `WeaponFire {origin, direction, weaponId}`; the server checks
-- the run, the downed state, the equipped tool, cooldown, ammo and the origin before resolving the hit itself.
--
-- Weapon kinds: Melee (Snow Shovel), Hitscan (Candy-Cane Rifle), Deployable (Snowball Turret).
-- Also owns loadouts (CrewService hook) and the shop's tool grants (SafeZoneService hook).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Arsenal = require(ReplicatedStorage.Contracts.ArsenalConfig)
local SurvivalTools = require(script.Parent.SurvivalTools)

local CrewService = require(script.Parent.CrewService)
local ContractFallback = require(script.Parent._ContractFallback)
local ExpressConfig = require(script.Parent.ExpressConfig)
local RunUtil = require(script.Parent.RunUtil)
local WeaponFactory = require(script.Parent.WeaponFactory)
local SafeZoneService = require(script.Parent.Parent.World.SafeZoneService)

local CombatConfig = ExpressConfig.Combat

local CombatService = {}

type Handler = (RunUtil.Run, Player, Tool, ExpressConfig.WeaponDef, Vector3, Vector3, string) -> ()

local handlers: { [string]: Handler } = {}
local lastFire: { [Player]: { [string]: number } } = {}
local started = false
local connections: { RBXScriptConnection } = {}

local function isFiniteVector(value: any): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	local v = value :: Vector3
	for _, component in { v.X, v.Y, v.Z } do
		if component ~= component or component == math.huge or component == -math.huge then
			return false
		end
	end
	return true
end

local function equippedTool(player: Player, weaponId: string): Tool?
	local character = player.Character
	if not character then
		return nil
	end
	for _, child in character:GetChildren() do
		if
			child:IsA("Tool")
			and child:GetAttribute("ExpressWeapon")
			and child:GetAttribute("WeaponId") == weaponId
		then
			return child
		end
	end
	return nil
end

local function playerTools(player: Player): { Tool }
	local list = {}
	local containers: { Instance? } = { player:FindFirstChildOfClass("Backpack"), player.Character }
	for _, container in containers do
		if container then
			for _, child in container:GetChildren() do
				if child:IsA("Tool") and child:GetAttribute("ExpressWeapon") then
					table.insert(list, child)
				end
			end
		end
	end
	return list
end

-- Raycast params that see enemies and the world, but not players, passengers, loot or the train.
function CombatService.HitParams(run: RunUtil.Run, extraExclude: { Instance }?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { run.npcFolder, run.itemsFolder }
	if run.train then
		table.insert(exclude, run.train.model)
	end
	if run.turrets then
		table.insert(exclude, run.turrets.folder)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local extras: { Instance } = extraExclude or {}
	for _, instance in extras do
		table.insert(exclude, instance)
	end
	params.FilterDescendantsInstances = exclude
	return params
end

local function damageMultiplier(run: RunUtil.Run, player: Player, kind: string): number
	local state = run.players[player]
	if not state then
		return 1
	end
	return if kind == "Melee" then state.perks.MeleeDamage else state.perks.RangedDamage
end

function CombatService.DamageEnemy(
	run: RunUtil.Run,
	player: Player,
	model: Model,
	amount: number,
	weaponId: string,
	hitPosition: Vector3?,
	hitPart: Instance?
)
	if not run.enemies then
		return
	end
	local enemy = run.enemies:GetEnemy(model)
	local state = run.players[player]
	if enemy and enemy.isBoss and state then
		amount *= state.perks.BossDamage -- Krampus Hunters hit bosses harder
	end
	local isCrit = hitPart ~= nil
		and (
			hitPart.Name == "Head"
			or hitPart:GetAttribute("BossWeakPoint") == true
			or hitPart.Name == "WeakPoint"
			or hitPart.Name == "WindUpKey"
		)
	local killed, dealt = run.enemies:Damage(model, amount, player, weaponId, hitPart)
	if not dealt or dealt <= 0 then
		return
	end
	RunUtil.FxTo(player, {
		kind = "Hitmarker",
		killed = killed,
		position = hitPosition,
		amount = math.max(1, math.round(dealt)),
		crit = isCrit,
	})
end

-- Fires one hitscan ray; returns the hit position.
function CombatService.CastShot(
	run: RunUtil.Run,
	player: Player,
	origin: Vector3,
	direction: Vector3,
	range: number,
	damage: number,
	weaponId: string
): Vector3
	local result = workspace:Raycast(origin, direction.Unit * range, CombatService.HitParams(run))
	local hitPoint = if result then result.Position else origin + direction.Unit * range
	if result and run.enemies then
		local model = run.enemies:FromPart(result.Instance)
		if model then
			local multiplier = if result.Instance.Name == "Head" then 1.5 else 1
			local gear = Arsenal.ById[weaponId]
			if
				gear
				and gear.WeakPoint
				and (
					result.Instance:GetAttribute("BossWeakPoint")
					or result.Instance.Name == "WeakPoint"
					or result.Instance.Name == "WindUpKey"
				)
			then
				multiplier *= gear.WeakPoint
			end
			CombatService.DamageEnemy(
				run,
				player,
				model,
				damage * multiplier,
				weaponId,
				hitPoint,
				result.Instance
			)
		end
	end
	return hitPoint
end

local function spreadDirection(direction: Vector3, degrees: number, rng: Random): Vector3
	if degrees <= 0 then
		return direction.Unit
	end
	local angle = math.rad(degrees)
	local cf = CFrame.lookAt(Vector3.zero, direction)
	local yaw = rng:NextNumber(-angle, angle)
	local pitch = rng:NextNumber(-angle, angle)
	return (cf * CFrame.Angles(pitch, yaw, 0)).LookVector
end
CombatService.SpreadDirection = spreadDirection

local function startReload(run: RunUtil.Run, tool: Tool, def: ExpressConfig.WeaponDef, player: Player)
	if tool:GetAttribute("Reloading") then
		return
	end
	local reserve = (tool:GetAttribute("Reserve") :: number?) or 0
	if reserve <= 0 then
		RunUtil.FxTo(player, { kind = "Toast", text = "Out of ammo! Grab an Ammo Box.", tone = "Warning" })
		return
	end
	local duration = def.ReloadTime or 1.5
	tool:SetAttribute("ReloadEndsAt", workspace:GetServerTimeNow() + duration)
	tool:SetAttribute("Reloading", true)
	task.delay(duration, function()
		if not tool.Parent or run.ended then
			return
		end
		local magazine = (tool:GetAttribute("Magazine") :: number?) or 0
		local ammo = (tool:GetAttribute("Ammo") :: number?) or 0
		local currentReserve = (tool:GetAttribute("Reserve") :: number?) or 0
		local take = math.min(magazine - ammo, currentReserve)
		tool:SetAttribute("Ammo", ammo + take)
		tool:SetAttribute("Reserve", currentReserve - take)
		tool:SetAttribute("Reloading", false)
	end)
end
CombatService.StartReload = startReload

-- Consumes one round; returns false (and reloads) when the magazine is empty.
function CombatService.ConsumeAmmo(
	run: RunUtil.Run,
	player: Player,
	tool: Tool,
	def: ExpressConfig.WeaponDef
): boolean
	if not def.Magazine then
		return true
	end
	if tool:GetAttribute("Reloading") then
		return false
	end
	local ammo = (tool:GetAttribute("Ammo") :: number?) or 0
	if ammo <= 0 then
		startReload(run, tool, def, player)
		return false
	end
	ammo -= 1
	tool:SetAttribute("Ammo", ammo)
	if ammo <= 0 then
		startReload(run, tool, def, player)
	end
	return true
end

local function fxOthers(run: RunUtil.Run, shooter: Player, payload: { [string]: any })
	local remote = ContractFallback.GetFxRemote()
	for player in run.players do
		if player ~= shooter and player.Parent == Players then
			remote:FireClient(player, payload)
		end
	end
end
CombatService.FxOthers = fxOthers

handlers.Melee = function(run, player, _tool, def, _origin, direction, weaponId)
	local root = RunUtil.GetRoot(player)
	if not root or not run.enemies then
		return
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local forward = if flat.Magnitude > 0.01 then flat.Unit else root.CFrame.LookVector
	local halfArc = math.rad((def.Arc or 70) / 2)
	local damage = def.Damage * damageMultiplier(run, player, "Melee")
	local gear = Arsenal.ById[weaponId]
	local reach = if gear then def.Range else def.Range + 2
	local bestModel: Model? = nil
	local bestPos: Vector3? = nil
	local bestDist = math.huge
	for _, model in run.enemies:GetInRadius(root.Position, reach) do
		local enemyRoot = model.PrimaryPart
		if enemyRoot then
			local offset = enemyRoot.Position - root.Position
			local flatOffset = Vector3.new(offset.X, 0, offset.Z)
			local angle = if flatOffset.Magnitude > 0.1
				then math.acos(math.clamp(flatOffset.Unit:Dot(forward), -1, 1))
				else 0
			local dist = offset.Magnitude
			if angle <= halfArc and dist < bestDist then
				bestDist = dist
				bestModel = model
				bestPos = enemyRoot.Position
			end
		end
	end
	if bestModel and bestPos then
		if gear and gear.Stagger then
			local enemy = run.enemies:GetEnemy(bestModel)
			if enemy and not enemy.isBoss then
				enemy.stunnedUntil = math.max(enemy.stunnedUntil, os.clock() + gear.Stagger)
			end
		end
		CombatService.DamageEnemy(run, player, bestModel, damage, weaponId, bestPos)
	end
	fxOthers(run, player, { kind = "Swing", player = player, weaponId = weaponId })
	-- Shovels also clear blockades (track hazards listen for this).
	if run.hazards and run.hazards.OnShovel then
		local center = root.Position + forward * 4
		if gear and gear.BlockadeMultiplier then
			run.hazards:DamageBlockades(
				center,
				ExpressConfig.Hazards.ShovelReach,
				ExpressConfig.Weapons.SnowShovel.Damage
					* damageMultiplier(run, player, "Melee")
					* gear.BlockadeMultiplier,
				player,
				true
			)
		else
			run.hazards:OnShovel(player, center)
		end
	end
end

handlers.Hitscan = function(run, player, tool, def, origin, direction, weaponId)
	if not CombatService.ConsumeAmmo(run, player, tool, def) then
		return
	end
	local damage = def.Damage * damageMultiplier(run, player, "Ranged")
	local pellets = def.Pellets or 1
	local hitPoints = {}
	for _ = 1, pellets do
		local dir = spreadDirection(direction, def.Spread or 0, run.rng)
		table.insert(hitPoints, CombatService.CastShot(run, player, origin, dir, def.Range, damage, weaponId))
	end
	fxOthers(run, player, { kind = "Shots", from = origin, points = hitPoints, weaponId = weaponId })
end

handlers.Flame = function(run, player, _tool, def, origin, direction, weaponId)
	local gear = Arsenal.ById[weaponId]
	local cost = gear.FuelCost or 0
	if not run.train or run.train.fuel < cost then
		RunUtil.ToastTo(player, "The furnace needs fuel to fire the flamer.", "Warning")
		return
	end
	run.train.fuel -= cost
	run.folder:SetAttribute("Fuel", run.train.fuel)
	local cosine = math.cos(math.rad((def.Arc or 60) / 2))
	local damage = def.Damage * damageMultiplier(run, player, "Ranged")
	local params = CombatService.HitParams(run)
	local points = {}
	if run.enemies then
		for _, model in run.enemies:GetInRadius(origin, def.Range) do
			local target = model.PrimaryPart
			if target then
				local offset = target.Position - origin
				if offset.Magnitude > 0.01 and offset.Unit:Dot(direction) >= cosine then
					local hit = workspace:Raycast(origin, offset, params)
					if hit and hit.Instance:IsDescendantOf(model) then
						local enemy = run.enemies:GetEnemy(model)
						local icy = enemy
							and (
								string.find(enemy.kind, "Frost")
								or string.find(enemy.kind, "Ice")
								or enemy.kind == "AbominableSnowman"
								or enemy.kind == "BlizzardWraith"
							)
						CombatService.DamageEnemy(
							run,
							player,
							model,
							damage * (if icy then gear.IceMultiplier or 1 else 1),
							weaponId,
							hit.Position,
							hit.Instance
						)
					end
				end
			end
		end
	end
	for index = -1, 1 do
		local aim = CFrame.lookAt(Vector3.zero, direction) * CFrame.Angles(0, index * math.rad(20), 0)
		local hit = workspace:Raycast(origin, aim.LookVector * def.Range, params)
		table.insert(points, if hit then hit.Position else origin + aim.LookVector * def.Range)
		if run.hazards and hit and hit.Instance:GetAttribute("BlockadeHealth") then
			run.hazards:DamageBlockades(
				hit.Position,
				2,
				damage * (gear.BlockadeMultiplier or 1),
				player,
				true
			)
			break
		end
	end
	RunUtil.Fx(run, { kind = "Shots", from = origin, points = points, weaponId = weaponId })
end

handlers.Utility = function(run, player, tool, _def, origin, direction, weaponId)
	SurvivalTools.Use(run, player, tool, origin, direction, weaponId)
end

handlers.Deployable = function(run, player, tool, def, origin, direction, _weaponId)
	if not run.turrets then
		return
	end
	local params = CombatService.HitParams(run)
	-- Let the placement ray land on the train so turrets can ride it.
	local filtered = {}
	for _, instance in params.FilterDescendantsInstances do
		if not (run.train and instance == run.train.model) then
			table.insert(filtered, instance)
		end
	end
	params.FilterDescendantsInstances = filtered
	local result = workspace:Raycast(origin, direction.Unit * def.Range, params)
	if not result or result.Normal.Y < 0.6 then
		RunUtil.ToastTo(player, "Aim at the floor or a train deck to place the turret.", "Warning")
		return
	end
	local weldTo: BasePart? = nil
	local car = RunUtil.FindAncestorWithAttribute(result.Instance, "ExpressCar")
	if car and car:IsA("Model") and car.PrimaryPart then
		weldTo = car.PrimaryPart
	end
	local root = RunUtil.GetRoot(player)
	local yaw = if root then select(2, root.CFrame:ToOrientation()) else 0
	local placed = run.turrets:Deploy(CFrame.new(result.Position) * CFrame.Angles(0, yaw, 0), weldTo, player)
	if not placed then
		return
	end
	local uses = ((tool:GetAttribute("Uses") :: number?) or 1) - 1
	tool:SetAttribute("Uses", uses)
	if uses <= 0 then
		tool:Destroy()
	end
	RunUtil.Toast(run, `{player.DisplayName} deployed a Snowball Turret!`, "Good")
end

-- Splash damage around a point with linear falloff to `MinFalloff` at the edge.
function CombatService.Explode(
	run: RunUtil.Run,
	player: Player?,
	position: Vector3,
	radius: number,
	damage: number,
	weaponId: string
)
	RunUtil.Fx(run, { kind = "Explosion", position = position, radius = radius })
	if run.hazards then
		run.hazards:OnExplosion(position, radius)
	end
	if not run.enemies then
		return
	end
	local minFalloff = ExpressConfig.Throwables.MinFalloff
	for _, model in run.enemies:GetInRadius(position, radius) do
		local enemyRoot = model.PrimaryPart
		if enemyRoot then
			local t = math.clamp((enemyRoot.Position - position).Magnitude / radius, 0, 1)
			local amount = damage * (1 - t * (1 - minFalloff))
			if player then
				CombatService.DamageEnemy(run, player, model, amount, weaponId, enemyRoot.Position)
			else
				run.enemies:Damage(model, amount, nil, weaponId)
			end
		end
	end
end

-- Snow Globe: a snowstorm that freezes ordinary enemies solid (bosses are slowed) and chips them for `damage`.
function CombatService.Freeze(
	run: RunUtil.Run,
	player: Player?,
	position: Vector3,
	radius: number,
	seconds: number,
	multiplier: number,
	damage: number,
	weaponId: string
)
	RunUtil.Fx(run, { kind = "Freeze", position = position, radius = radius, duration = seconds })
	if not run.enemies then
		return
	end
	for _, model in run.enemies:GetInRadius(position, radius) do
		run.enemies:Freeze(model, seconds, multiplier)
		local enemyRoot = model.PrimaryPart
		if damage > 0 and enemyRoot then
			if player then
				CombatService.DamageEnemy(run, player, model, damage, weaponId, enemyRoot.Position)
			else
				run.enemies:Damage(model, damage, nil, weaponId)
			end
		end
	end
end

handlers.Throwable = function(run, player, tool, def, origin, direction, weaponId)
	local throwables = ExpressConfig.Throwables
	local uses = (tool:GetAttribute("Uses") :: number?) or 1
	if uses <= 0 then
		return
	end
	uses -= 1
	tool:SetAttribute("Uses", uses)
	if uses <= 0 then
		tool:Destroy()
	end
	local freezeMultiplier = def.Freeze
	local freezes = freezeMultiplier ~= nil
	local bomb = if freezes
		then WeaponFactory.BuildGlobe(CFrame.new(origin + direction * 2))
		else WeaponFactory.BuildBomb(CFrame.new(origin + direction * 2))
	bomb.Parent = run.itemsFolder.Parent
	bomb.AssemblyLinearVelocity = direction * throwables.ThrowSpeed + Vector3.new(0, throwables.ThrowLift, 0)
	pcall(function()
		bomb:SetNetworkOwner(nil)
	end)
	run.cleaner:Add(bomb)
	local state = run.players[player]
	local damage = def.Damage
		* damageMultiplier(run, player, "Ranged")
		* (if state then state.perks.ThrowableDamage else 1)
	task.delay(throwables.Fuse, function()
		if run.ended or not bomb.Parent then
			return
		end
		local position = bomb.Position
		bomb:Destroy()
		if freezes then
			CombatService.Freeze(
				run,
				player,
				position,
				def.Range,
				def.Duration or 3,
				freezeMultiplier :: number,
				damage,
				weaponId
			)
		else
			CombatService.Explode(run, player, position, def.Range, damage, weaponId)
		end
	end)
end

function CombatService.RegisterKind(kind: string, handler: Handler)
	handlers[kind] = handler
end

local function onWeaponFire(player: Player, payload: any)
	if type(payload) ~= "table" then
		return
	end
	local origin, direction, weaponId = payload.origin, payload.direction, payload.weaponId
	if not isFiniteVector(origin) or not isFiniteVector(direction) or type(weaponId) ~= "string" then
		return
	end
	local dir = direction :: Vector3
	if dir.Magnitude < 0.01 or dir.Magnitude == math.huge then
		return
	end
	local run = RunUtil.GetRunForPlayer(player)
	if not run or not RunUtil.IsUp(run, player) then
		return
	end
	local def = WeaponFactory.GetDefinition(weaponId)
	if not def then
		return
	end
	local tool = equippedTool(player, weaponId)
	if not tool then
		return
	end
	local now = os.clock()
	local fired = lastFire[player]
	if not fired then
		fired = {}
		lastFire[player] = fired
	end
	local gear = Arsenal.ById[weaponId]
	if now - (fired[weaponId] or -math.huge) < def.Cooldown * (if gear then 1 else 0.8) then
		return
	end
	fired[weaponId] = now
	-- Clamp the reported origin to the character so it cannot shoot from across the map.
	local character = player.Character :: Model
	local head = character:FindFirstChild("Head")
	local root = RunUtil.GetRoot(player)
	if not root then
		return
	end
	local anchor = if head and head:IsA("BasePart") then head.Position else root.Position
	local claimed = origin :: Vector3
	local safeOrigin = if not gear and (claimed - anchor).Magnitude <= CombatConfig.MaxOriginOffset
		then claimed
		else anchor
	local handler = handlers[def.Kind]
	if handler then
		handler(run, player, tool, def, safeOrigin, dir.Unit, weaponId)
	end
end

function CombatService.GiveTool(run: RunUtil.Run, player: Player, weaponId: string): boolean
	if RunUtil.GetRunForPlayer(player) ~= run or not WeaponFactory.Has(weaponId) then
		return false
	end
	local def = WeaponFactory.GetDefinition(weaponId)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack or not def then
		return false
	end
	for _, tool in playerTools(player) do
		if tool:GetAttribute("WeaponId") == weaponId then
			local uses = tool:GetAttribute("Uses")
			if type(uses) == "number" then
				tool:SetAttribute("Uses", uses + (def.Uses or 1))
				return true
			end
			local reserve = tool:GetAttribute("Reserve")
			if type(reserve) == "number" then
				tool:SetAttribute("Reserve", reserve + (def.Magazine or 0) * 2)
				return true
			end
			return false -- already owned
		end
	end
	local tool = WeaponFactory.Create(weaponId)
	if def.Magazine then
		local stored = player:GetAttribute("StoredAmmo")
		if type(stored) == "number" and stored > 0 then
			local reserve = (tool:GetAttribute("Reserve") :: number?) or 0
			tool:SetAttribute("Reserve", reserve + stored)
			player:SetAttribute("StoredAmmo", nil)
		end
		-- No reload button in the shared contract: swapping back to a weapon tops up its magazine.
		tool.Equipped:Connect(function()
			local current = RunUtil.GetRunForPlayer(player)
			local ammo = (tool:GetAttribute("Ammo") :: number?) or 0
			if current and ammo < (def.Magazine :: number) then
				startReload(current, tool, def, player)
			end
		end)
	end
	tool.Parent = backpack
	return true
end

function CombatService.GiveLoadout(run: RunUtil.Run, player: Player)
	local state = run.players[player]
	if not state then
		return
	end
	local ids = table.clone(ExpressConfig.BaseLoadout) :: { string }
	for _, extra in state.perks.ExtraLoadout do
		table.insert(ids, extra)
	end
	for _, weaponId in ids do
		CombatService.GiveTool(run, player, weaponId)
	end
end

function CombatService.RemoveLoadout(player: Player)
	for _, tool in playerTools(player) do
		tool:Destroy()
	end
	player:SetAttribute("StoredAmmo", nil)
	lastFire[player] = nil
end

-- Refills reserve ammo on every magazine weapon the player carries, or banks it until they find/buy one.
function CombatService.AddAmmo(player: Player, amount: number): boolean
	if amount <= 0 then
		return false
	end
	local gave = false
	for _, tool in playerTools(player) do
		local reserve = tool:GetAttribute("Reserve")
		if type(reserve) == "number" then
			tool:SetAttribute("Reserve", reserve + amount)
			gave = true
		end
	end
	if not gave then
		local existing = player:GetAttribute("StoredAmmo")
		player:SetAttribute("StoredAmmo", (if type(existing) == "number" then existing else 0) + amount)
		return true
	end
	return gave
end

function CombatService.Start()
	if started then
		return
	end
	started = true
	CrewService.Hooks.GiveLoadout = CombatService.GiveLoadout
	CrewService.Hooks.RemoveLoadout = CombatService.RemoveLoadout
	SafeZoneService.Hooks.GiveTool = function(run, player, id)
		local gear = Arsenal.ById[id]
		if gear and run.train:FrontZ() < ExpressConfig.Track.FinishZ * gear.UnlockFraction - 250 then
			RunUtil.ToastTo(player, "This gear is stocked farther along the route.", "Warning")
			return false
		end
		return CombatService.GiveTool(run, player, id)
	end
	for id, price in ExpressConfig.Outfitter do
		table.insert(
			SafeZoneService.ShopEntries,
			{ key = id, label = ExpressConfig.Items[id].DisplayName, kind = "Item", cost = price }
		)
	end
	for _, id in Arsenal.Order do
		local def = Arsenal.ById[id]
		table.insert(
			SafeZoneService.ShopEntries,
			{ key = id, label = def.DisplayName, kind = "Tool", cost = def.Cost }
		)
	end
	table.insert(connections, ContractFallback.GetRemote("WeaponFire").OnServerEvent:Connect(onWeaponFire))
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player: Player)
			lastFire[player] = nil
		end)
	)
end

function CombatService.Stop()
	for index = #SafeZoneService.ShopEntries, 1, -1 do
		local key = SafeZoneService.ShopEntries[index].key
		if Arsenal.ById[key] or ExpressConfig.Outfitter[key] then
			table.remove(SafeZoneService.ShopEntries, index)
		end
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	started = false
end

return CombatService
