--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Arsenal = require(ReplicatedStorage.Contracts.ArsenalConfig)
local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local CrewService = require(script.Parent.CrewService)
local RunUtil = require(script.Parent.RunUtil)
local WeaponFactory = require(script.Parent.WeaponFactory)

type Trap = { part: BasePart, owner: Player, expires: number }

local traps = setmetatable({} :: { [RunUtil.Run]: { Trap } }, { __mode = "k" })
local SurvivalTools = {}

local function consume(tool: Tool)
	local uses = (tool:GetAttribute("Uses") :: number) - 1
	if uses <= 0 then
		tool:Destroy()
	else
		tool:SetAttribute("Uses", uses)
	end
end

local function cast(run: RunUtil.Run, player: Player, origin: Vector3, direction: Vector3): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Model, run.npcFolder, run.enemiesFolder }
	return workspace:Raycast(origin, direction, params)
end

local function tow(run: RunUtil.Run, player: Player, origin: Vector3, direction: Vector3, range: number)
	local result = cast(run, player, origin, direction * range)
	local root = RunUtil.GetRoot(player)
	if not result or not root then
		return
	end
	local target = result.Instance
	local destination = root.Position + root.CFrame.LookVector * 4
	local displacement = destination - result.Position
	if displacement.Magnitude <= 4 then
		return
	end
	if
		target:IsA("BasePart")
		and target.Parent == run.itemsFolder
		and target:GetAttribute("Draggable")
		and target:GetAttribute("HeldBy") == 0
		and not target:GetAttribute("Welded")
		and not target.Anchored
	then
		pcall(function()
			target:SetNetworkOwner(nil)
		end)
		target.AssemblyLinearVelocity = displacement.Unit * math.min(80, displacement.Magnitude * 2.5)
			+ Vector3.new(0, 12, 0)
		return
	end
	for teammate, state in run.players do
		local character = teammate.Character
		local teammateRoot = RunUtil.GetRoot(teammate)
		if state.state == "Downed" and character and teammateRoot and target:IsDescendantOf(character) then
			-- Stop short of the rescuer and let downed movement/physics handle the remainder.
			teammateRoot.AssemblyLinearVelocity = displacement.Unit
					* math.min(70, displacement.Magnitude * 2.5)
				+ Vector3.new(0, 10, 0)
			return
		end
	end
end

function SurvivalTools.Use(
	run: RunUtil.Run,
	player: Player,
	tool: Tool,
	origin: Vector3,
	direction: Vector3,
	id: string
)
	local gear = Arsenal.ById[id]
	if gear.Uses and ((tool:GetAttribute("Uses") :: number?) or 0) <= 0 then
		return
	end
	if id == "WarmthLantern" then
		if run.passengers then
			run.passengers:RevealMimics(origin, gear.Range)
		end
		RunUtil.Fx(run, { kind = "Poof", position = origin })
	elseif id == "TowRope" then
		tow(run, player, origin, direction, gear.Range)
	elseif id == "FrostMine" then
		local result = cast(run, player, origin, direction * gear.Range)
		if not result or result.Normal.Y < 0.6 then
			RunUtil.ToastTo(player, "Aim at the floor or a train deck to place the mine.", "Warning")
			return
		end
		local car = RunUtil.FindAncestorWithAttribute(result.Instance, "ExpressCar")
		local chassis = if car
				and car:IsA("Model")
				and car:IsDescendantOf(run.train.model)
			then car.PrimaryPart
			else nil
		local mine = BuildUtil.Part({
			Name = "FrostMine",
			Size = Vector3.new(1.5, 0.24, 1.5),
			CFrame = CFrame.new(result.Position + Vector3.new(0, 0.16, 0)),
			Color = BuildUtil.Palette.Ice,
			Material = Enum.Material.Neon,
			Anchored = not chassis,
			CanCollide = false,
			Massless = true,
			Parent = run.itemsFolder,
		})
		mine.CanQuery = false
		mine.Transparency = 0.2
		if chassis then
			BuildUtil.Weld(chassis, mine)
		end
		WeaponFactory.DecorateMine(mine)
		local list = traps[run]
		if not list then
			list = {}
			traps[run] = list
		end
		table.insert(list, { part = mine, owner = player, expires = os.clock() + (gear.Duration or 120) })
		consume(tool)
	elseif id == "HotCocoaThermos" then
		local state = run.players[player]
		local untilTime = os.clock() + (gear.Duration or 15)
		player:SetAttribute("ExpressCocoaUntil", untilTime)
		player:SetAttribute("Frosted", nil)
		player:SetAttribute("FrostToken", ((player:GetAttribute("FrostToken") :: number?) or 0) + 1)
		local _, perks = ExpressConfig.ResolveClass(state.className)
		local warmPerks = table.clone(perks)
		warmPerks.FrostImmune = true
		warmPerks.WalkSpeed = perks.WalkSpeed * 1.25
		state.perks = warmPerks
		CrewService.SyncWalkSpeed(run, player)
		CrewService.Heal(run, player, gear.Heal or 0)
		consume(tool)
		task.spawn(function()
			for _ = 1, 6 do
				task.wait(1)
				if
					run.ended
					or not RunUtil.IsUp(run, player)
					or player:GetAttribute("ExpressCocoaUntil") ~= untilTime
				then
					break
				end
				CrewService.Heal(run, player, 4)
			end
		end)
		-- Restore the class perk even if the crew changes characters before the buff expires.
		task.delay(gear.Duration or 15, function()
			if player:GetAttribute("ExpressCocoaUntil") == untilTime then
				state.perks = select(2, ExpressConfig.ResolveClass(state.className))
				player:SetAttribute("ExpressCocoaUntil", nil)
				CrewService.SyncWalkSpeed(run, player)
			end
		end)
		RunUtil.ToastTo(
			player,
			"Hot cocoa! +25% speed surge, warm regen, and Frost protection for 15s.",
			"Good"
		)
	end
end

function SurvivalTools.StepTraps(run: RunUtil.Run)
	local list = traps[run]
	if not list or not run.enemies then
		return
	end
	local now = os.clock()
	local gear = Arsenal.ById.FrostMine
	for index = #list, 1, -1 do
		local trap = list[index]
		local position = trap.part.Position
		local model = if now < trap.expires then run.enemies:GetInRadius(position, 2.6)[1] else nil
		if model then
			local enemy = run.enemies:GetEnemy(model)
			if enemy and not enemy.isBoss then
				enemy.stunnedUntil = math.max(enemy.stunnedUntil, now + (gear.Stagger or 0))
			end
			run.enemies:Damage(
				model,
				gear.Damage,
				if run.players[trap.owner] then trap.owner else nil,
				"FrostMine"
			)
			RunUtil.Fx(run, { kind = "Poof", position = position })
		end
		if model or now >= trap.expires or trap.part.Parent == nil then
			trap.part:Destroy()
			table.remove(list, index)
		end
	end
end

-- Riders count as sheltered anywhere on the train, roofs included (playtest: crew on a car roof or at the cab
-- front took whiteout frostbite while plainly aboard).
local ABOARD_PADDING = 6

function SurvivalTools.StepWhiteout(run: RunUtil.Run)
	if not run.hazards or not run.hazards:IsWhiteout() then
		return
	end
	for player, state in run.players do
		local root = RunUtil.GetRoot(player)
		if
			root
			and not state.perks.FrostImmune
			and not run.train:GetCarAtPosition(root.Position, ABOARD_PADDING)
			and not run.safeZones:IsSafe(root.Position)
		then
			CrewService.DamagePlayer(run, player, Arsenal.WhiteoutDamage, nil, "Whiteout")
		end
	end
end

-- The Magic Stove thaws the Frosted slow (until now only Hot Cocoa could), so a frosted player always has a way out.
function SurvivalTools.StepStoveWarmth(run: RunUtil.Run)
	local mouth = run.train:GetFurnaceMouth()
	if not mouth then
		return
	end
	local radius = ExpressConfig.Fuel.StoveWarmRadius
	for player in run.players do
		local root = RunUtil.GetRoot(player)
		if
			root
			and player:GetAttribute("Frosted") == true
			and (root.Position - mouth.Position).Magnitude <= radius
			and RunUtil.IsUp(run, player)
		then
			player:SetAttribute("Frosted", nil)
			player:SetAttribute("FrostToken", ((player:GetAttribute("FrostToken") :: number?) or 0) + 1)
			CrewService.SyncWalkSpeed(run, player)
			RunUtil.ToastTo(player, "The Magic Stove thaws you out.", "Good")
		end
	end
end

return table.freeze(SurvivalTools)
