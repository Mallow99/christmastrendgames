--!strict
-- Player lifecycle inside a run: spawning onto the train, damage, Downed -> 15 s revive window, elimination,
-- and respawning at Safe Zone Stations. CombatService and EnemyService deal damage through here so the
-- downed rules are enforced in exactly one place.

local Players = game:GetService("Players")

local BuildUtil = require(script.Parent.BuildUtil)
local Cleaner = require(script.Parent.Cleaner)
local ContractFallback = require(script.Parent._ContractFallback)
local ExpressConfig = require(script.Parent.ExpressConfig)
local RunUtil = require(script.Parent.RunUtil)

local CombatConfig = ExpressConfig.Combat

local CrewService = {}

-- Filled in by sibling services at start-up to avoid require cycles.
CrewService.Hooks = {
	GiveLoadout = nil :: ((RunUtil.Run, Player) -> ())?,
	RemoveLoadout = nil :: ((Player) -> ())?,
	EmptySack = nil :: ((RunUtil.Run, Player) -> ())?,
	ReleaseHeld = nil :: ((Player) -> ())?,
}

type ReviveProgress = { count: number, at: number }
local reviveProgress: { [Player]: { [Player]: ReviveProgress } } = {} -- downed -> reviver -> pumps
local pendingRespawn: { [Player]: CFrame } = {}
local playerCleaners: { [Player]: Cleaner.Cleaner } = {}
local lastHitAt: { [Player]: number } = {}

type ArmorPartSpec = {
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
}

local ARMOR_VISUALS: { [string]: { anchor: string, parts: { ArmorPartSpec } } } = {
	KnitHelmet = {
		anchor = "Head",
		parts = {
			{
				size = Vector3.new(1.42, 0.36, 1.42),
				offset = CFrame.new(0, 0.48, 0),
				color = BuildUtil.Palette.Snow,
				material = Enum.Material.Fabric,
			},
			{
				size = Vector3.new(1.3, 0.65, 1.3),
				offset = CFrame.new(0, 0.72, 0),
				color = BuildUtil.Palette.DeepRed,
				material = Enum.Material.Fabric,
			},
			{
				size = Vector3.new(0.45, 0.45, 0.45),
				offset = CFrame.new(0, 1.15, 0),
				color = BuildUtil.Palette.Snow,
				material = Enum.Material.Fabric,
				shape = Enum.PartType.Ball,
			},
		},
	},
	PaddedCoat = {
		anchor = "Torso",
		parts = {
			{
				size = Vector3.new(2.2, 2.05, 1.24),
				offset = CFrame.new(0, -0.05, 0),
				color = BuildUtil.Palette.Pine,
				material = Enum.Material.Fabric,
			},
			{
				size = Vector3.new(2.05, 0.35, 1.3),
				offset = CFrame.new(0, 0.85, 0),
				color = BuildUtil.Palette.Snow,
				material = Enum.Material.Fabric,
			},
		},
	},
	FrostChestplate = {
		anchor = "Torso",
		parts = {
			{
				size = Vector3.new(2.3, 1.5, 1.34),
				offset = CFrame.new(0, 0.15, 0),
				color = BuildUtil.Palette.Ice,
				material = Enum.Material.Metal,
			},
			{
				size = Vector3.new(0.65, 0.55, 1.05),
				offset = CFrame.new(-1.35, 0.72, 0),
				color = BuildUtil.Palette.Steel,
				material = Enum.Material.Metal,
			},
			{
				size = Vector3.new(0.65, 0.55, 1.05),
				offset = CFrame.new(1.35, 0.72, 0),
				color = BuildUtil.Palette.Steel,
				material = Enum.Material.Metal,
			},
		},
	},
}

local function findArmorAnchor(character: Model, targetKind: string): BasePart?
	if targetKind == "Head" then
		local head = character:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			return head
		end
	else
		for _, name in { "UpperTorso", "Torso", "HumanoidRootPart" } do
			local candidate = character:FindFirstChild(name)
			if candidate and candidate:IsA("BasePart") then
				return candidate
			end
		end
	end
	local fallback = character:FindFirstChild("HumanoidRootPart")
	return if fallback and fallback:IsA("BasePart") then fallback else nil
end

function CrewService.AttachArmorVisual(player: Player, slot: string)
	local character = player.Character
	local spec = ARMOR_VISUALS[slot]
	if not character or not spec then
		return
	end
	local modelName = "ExpressArmor_" .. slot
	if character:FindFirstChild(modelName) then
		return
	end
	local anchor = findArmorAnchor(character, spec.anchor)
	if not anchor then
		return
	end
	local model = Instance.new("Model")
	model.Name = modelName
	for index, partSpec in spec.parts do
		BuildUtil.Child(
			anchor,
			model,
			`Piece{index}`,
			partSpec.size,
			partSpec.offset,
			partSpec.color,
			partSpec.material,
			{
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				Shape = partSpec.shape,
			}
		)
	end
	model.Parent = character
end

function CrewService.ClearArmorVisuals(player: Player)
	local character = player.Character
	if not character then
		return
	end
	for _, child in character:GetChildren() do
		if string.sub(child.Name, 1, 13) == "ExpressArmor_" then
			child:Destroy()
		end
	end
end

local function setCharacterState(player: Player, downed: boolean)
	player:SetAttribute("Downed", if downed then true else nil)
	local character = player.Character
	if character then
		character:SetAttribute("Downed", if downed then true else nil)
	end
end

local function trainSpawnCFrame(run: RunUtil.Run, index: number): CFrame
	if not run.departedDepot and run.world and type((run.world :: any).GetDepotSpawns) == "function" then
		local depotSpawns = (run.world :: any):GetDepotSpawns()
		if type(depotSpawns) == "table" and #depotSpawns > 0 then
			return depotSpawns[(index - 1) % #depotSpawns + 1]
		end
	end
	local train = run.train
	if train then
		local spawns = train:GetSpawnCFrames()
		if #spawns > 0 then
			return spawns[(index - 1) % #spawns + 1]
		end
	end
	return CFrame.new(run.laneX + 8, 6, ExpressConfig.Track.StartZ - 10)
end

-- While set on a HumanoidRootPart, the owning client (GroundHoldClient) keeps the character frozen until it can see
-- ground beneath it. The server clears it after Recovery.PlaceHoldCap whatever happens.
CrewService.PlaceHoldAttribute = "ExpressPlaceHold"
local placeHoldToken = 0

local function holdForGround(root: BasePart)
	placeHoldToken += 1
	local token = placeHoldToken
	root:SetAttribute(CrewService.PlaceHoldAttribute, token)
	task.delay(ExpressConfig.Recovery.PlaceHoldCap, function()
		if root:GetAttribute(CrewService.PlaceHoldAttribute) == token then
			root:SetAttribute(CrewService.PlaceHoldAttribute, nil)
		end
	end)
end

-- Moves a character to stand on `target` (a floor-level CFrame). With `hold`, the player's device also keeps it
-- frozen there until the ground has reached it, so a phone on a live server never falls through a depot it has not
-- loaded yet. Hold only onto ground that is not moving: a held player on a rolling train would be left behind.
function CrewService.PlaceCharacter(
	_player: Player,
	character: Model,
	target: CFrame,
	hold: boolean,
	lift: number?
)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root or not root:IsA("BasePart") or not character.Parent then
		return
	end
	local destination = target * CFrame.new(0, lift or 3.2, 0)
	if hold then
		holdForGround(root)
	end
	character:PivotTo(destination)
	root.AssemblyLinearVelocity = Vector3.zero
end

local function removeRevivePrompt(player: Player)
	local root = RunUtil.GetRoot(player)
	local prompt = root and root:FindFirstChild("ExpressRevivePrompt")
	if prompt then
		prompt:Destroy()
	end
	reviveProgress[player] = nil
end

function CrewService.CountActive(run: RunUtil.Run): (number, number)
	local active, downed = 0, 0
	for _, state in run.players do
		if state.state == "Up" or state.state == "Spawning" then
			active += 1
		elseif state.state == "Downed" then
			downed += 1
		end
	end
	return active, downed
end

function CrewService._setupCharacter(run: RunUtil.Run, player: Player, character: Model)
	local state = run.players[player]
	if not state or run.ended then
		return
	end
	if state.characterCleaner then
		state.characterCleaner:Destroy()
	end
	local cleaner = Cleaner.new()
	state.characterCleaner = cleaner
	state.state = "Spawning"
	setCharacterState(player, false)

	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if not humanoid or not humanoid:IsA("Humanoid") or cleaner:IsDestroyed() or run.ended then
			return
		end
		humanoid.MaxHealth = state.perks.MaxHealth
		humanoid.Health = state.perks.MaxHealth
		player:SetAttribute("TrailWalkSpeed", 16 * state.perks.WalkSpeed)
		humanoid.WalkSpeed = 16 * state.perks.WalkSpeed
		humanoid.BreakJointsOnDeath = false
		character:SetAttribute("ExpressRunId", run.id)
		local regenScript = character:FindFirstChild("Health")
		if regenScript then
			regenScript:Destroy()
		end
		cleaner:Connect(character.ChildAdded, function(child: Instance)
			if child.Name == "Health" and child:IsA("Script") then
				child:Destroy()
			elseif child:IsA("Tool") and state.state == "Downed" then
				task.defer(function()
					if state.state == "Downed" then
						humanoid:UnequipTools()
						local backpack = player:FindFirstChildOfClass("Backpack")
						if backpack and child.Parent == character then
							child.Parent = backpack
						end
					end
				end)
			end
		end)

		local target = pendingRespawn[player]
		pendingRespawn[player] = nil
		if not target then
			local index = 1
			for other in run.players do
				if other == player then
					break
				end
				index += 1
			end
			target = trainSpawnCFrame(run, index)
		end
		local train = run.train
		CrewService.PlaceCharacter(player, character, target :: CFrame, train == nil or train:IsStopped(0.5))
		if cleaner:IsDestroyed() or run.ended then
			return
		end
		state.state = "Up"
		for slot in ExpressConfig.Armor do
			if player:GetAttribute(slot) then
				CrewService.AttachArmorVisual(player, slot)
			end
		end
		local hook = CrewService.Hooks.GiveLoadout
		if hook then
			hook(run, player)
		end

		cleaner:Connect(humanoid.Died, function()
			CrewService._onDied(run, player)
		end)
		-- Health must never reach 0 while downed; anything that kills a downed player outright still eliminates.
		cleaner:Connect(humanoid.HealthChanged, function(health: number)
			if state.state == "Downed" and health <= 0 then
				CrewService._onDied(run, player)
			end
		end)
	end)
end

function CrewService.AddPlayer(run: RunUtil.Run, player: Player, className: string?)
	local resolvedClass, perks = ExpressConfig.ResolveClass(className)
	local state: RunUtil.PlayerState = {
		player = player,
		className = resolvedClass,
		perks = perks,
		state = "Spawning",
		downedToken = 0,
		reviveDeadline = 0,
		characterCleaner = nil,
		kills = 0,
		rescues = 0,
		revives = 0,
		deliveries = 0,
		eliminatedAt = 0,
		joinedAt = os.clock(),
	}
	run.players[player] = state
	RunUtil.SetPlayerRun(player, run.id)
	player:SetAttribute("ExpressClass", resolvedClass)

	local playerCleaner = Cleaner.new()
	run.cleaner:Add(playerCleaner)
	playerCleaner:Connect(player.CharacterAdded, function(character: Model)
		if run.players[player] == state then
			CrewService._setupCharacter(run, player, character)
		end
	end)
	-- Stop listening once the player leaves the run.
	playerCleaner:Add(function()
		if state.characterCleaner then
			state.characterCleaner:Destroy()
		end
	end)
	playerCleaners[player] = playerCleaner

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid and humanoid.Health > 0 then
		local removeHook = CrewService.Hooks.RemoveLoadout
		if removeHook then
			removeHook(player)
		end
		CrewService._setupCharacter(run, player, character)
	else
		task.spawn(function()
			if run.players[player] == state and not run.ended and player.Parent == Players then
				local ok, message = pcall(function()
					player:LoadCharacterAsync()
				end)
				if not ok then
					warn(`[CrewService] LoadCharacter failed for {player.Name}: {message}`)
				end
			end
		end)
	end
end

function CrewService.RemovePlayer(run: RunUtil.Run, player: Player)
	local state = run.players[player]
	if not state then
		return
	end
	local release = CrewService.Hooks.ReleaseHeld
	if release then
		release(player)
	end
	if CrewService.Hooks.EmptySack then
		CrewService.Hooks.EmptySack(run, player)
	end
	CrewService.ClearArmorVisuals(player)
	for slot in ExpressConfig.Armor do
		player:SetAttribute(slot, nil)
	end
	removeRevivePrompt(player)
	setCharacterState(player, false)
	pendingRespawn[player] = nil
	lastHitAt[player] = nil
	local playerCleaner = playerCleaners[player]
	playerCleaners[player] = nil
	if playerCleaner then
		playerCleaner:Destroy()
	end
	run.players[player] = nil
	RunUtil.SetPlayerRun(player, nil)
	if player.Parent then
		player:SetAttribute("TrailWalkSpeed", nil)
		player:SetAttribute("ExpressCocoaUntil", nil)
		player:SetAttribute("CatchUpBoost", nil)
		player:SetAttribute("CarrySpeedFactor", nil)
		player:SetAttribute("ExpressClass", nil)
		local character = player.Character
		if character then
			character:SetAttribute("ExpressRunId", nil)
		end
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			humanoid.PlatformStand = false
			humanoid.WalkSpeed = 16
			humanoid.JumpHeight = 7.2
			humanoid.JumpPower = 50
		end
		local removeHook = CrewService.Hooks.RemoveLoadout
		if removeHook then
			removeHook(player)
		end
	end
end

-- Crouching (playtest 1: "no crouching?"). The player attribute tells every client to bend the knees
-- (FirstPersonClient); the hip height drops so the body really is lower; houses notice a crouched player half as fast.
local CROUCH_HIP_FACTOR = 0.62

function CrewService.SetCrouch(run: RunUtil.Run, player: Player, crouching: boolean)
	local humanoid = RunUtil.GetHumanoid(player)
	if not humanoid then
		return
	end
	local want = crouching and RunUtil.IsUp(run, player) and humanoid.SeatPart == nil
	local was = player:GetAttribute("Crouching") == true
	if want == was then
		return
	end
	local standing = humanoid:GetAttribute("StandingHipHeight")
	if want then
		if type(standing) ~= "number" then
			standing = humanoid.HipHeight
			humanoid:SetAttribute("StandingHipHeight", standing)
		end
		if (standing :: number) > 0 then
			humanoid.HipHeight = (standing :: number) * CROUCH_HIP_FACTOR
		end
	elseif type(standing) == "number" then
		humanoid.HipHeight = standing
	end
	player:SetAttribute("Crouching", if want then true else nil)
end

function CrewService.SyncWalkSpeed(run: RunUtil.Run, player: Player)
	if not RunUtil.IsUp(run, player) or player:GetAttribute("MountedReindeer") then
		return
	end
	local humanoid = RunUtil.GetHumanoid(player)
	if not humanoid then
		return
	end
	local base = RunUtil.WalkSpeedFor(run, player)
	local loadFactor = (player:GetAttribute("CarrySpeedFactor") :: number?) or 1
	local frosted = player:GetAttribute("Frosted") == true
	local weatherFactor = if frosted then 0.6 elseif player:GetAttribute("CatchUpBoost") then 1.35 else 1
	player:SetAttribute("TrailWalkSpeed", base)
	humanoid.WalkSpeed = base * loadFactor * weatherFactor
end

function CrewService.Heal(run: RunUtil.Run, player: Player, amount: number): boolean
	if not RunUtil.IsUp(run, player) then
		return false
	end
	local humanoid = RunUtil.GetHumanoid(player)
	if not humanoid or humanoid.Health >= humanoid.MaxHealth then
		return false
	end
	humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	return true
end

-- Returns true if the hit downed the player.
function CrewService.DamagePlayer(
	run: RunUtil.Run,
	player: Player,
	amount: number,
	sourcePosition: Vector3?,
	_sourceName: string?
): boolean
	if run.ended or amount ~= amount or amount <= 0 then
		return false
	end
	local state = run.players[player]
	if not state or state.state ~= "Up" then
		return false
	end
	local humanoid = RunUtil.GetHumanoid(player)
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local character = player.Character
	if character and character:FindFirstChildOfClass("ForceField") then
		return false
	end
	local now = os.clock()
	if amount < humanoid.MaxHealth and lastHitAt[player] and now - lastHitAt[player] < 0.55 then
		return false
	end
	lastHitAt[player] = now
	local absorb = 0
	for slot, fraction in ExpressConfig.Armor do
		if player:GetAttribute(slot) then
			absorb += fraction
		end
	end
	amount *= 1 - absorb
	RunUtil.FxTo(player, { kind = "Damage", from = sourcePosition, amount = amount })
	if amount >= humanoid.Health then
		CrewService.Down(run, player)
		return true
	end
	humanoid.Health -= amount
	return false
end

function CrewService.Down(run: RunUtil.Run, player: Player)
	local state = run.players[player]
	local humanoid = RunUtil.GetHumanoid(player)
	local root = RunUtil.GetRoot(player)
	if not state or state.state ~= "Up" or not humanoid or not root then
		return
	end
	state.state = "Downed"
	state.downedToken += 1
	local token = state.downedToken
	local window = CombatConfig.ReviveWindow
	state.reviveDeadline = os.clock() + window
	humanoid.Health = 1
	humanoid:UnequipTools()
	humanoid.WalkSpeed = 0
	humanoid.PlatformStand = true
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0 -- covers places that use CharacterUseJumpPower
	setCharacterState(player, true)
	local release = CrewService.Hooks.ReleaseHeld
	if release then
		release(player)
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ExpressRevivePrompt"
	prompt.ActionText = "Revive"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = CombatConfig.MedicReviveHold
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	prompt.Parent = root
	prompt.Triggered:Connect(function(reviver: Player)
		CrewService._onReviveTriggered(run, player, reviver, token)
	end)

	local up = RunUtil.UpPlayers(run)
	local canRevive = #up > 0
	ContractFallback.GetRemote("PlayerDowned"):FireClient(player, {
		reviveWindowSec = window,
		canRevive = canRevive,
	})
	RunUtil.Toast(run, `{player.DisplayName} is DOWN! Revive them within {window}s!`, "Danger")

	task.delay(window, function()
		if run.players[player] == state and state.state == "Downed" and state.downedToken == token then
			CrewService.Eliminate(run, player, "bled out in the snow")
		end
	end)
end

function CrewService._onReviveTriggered(run: RunUtil.Run, downed: Player, reviver: Player, token: number)
	local state = run.players[downed]
	if not state or state.state ~= "Downed" or state.downedToken ~= token or reviver == downed then
		return
	end
	if not RunUtil.IsUp(run, reviver) then
		return
	end
	local reviverRoot, downedRoot = RunUtil.GetRoot(reviver), RunUtil.GetRoot(downed)
	if not reviverRoot or not downedRoot or (reviverRoot.Position - downedRoot.Position).Magnitude > 14 then
		return
	end
	local reviverState = run.players[reviver]
	local hold = (reviverState and reviverState.perks.ReviveHold) or CombatConfig.ReviveHold
	if run.hands then
		hold *= run.hands:ReviveMultiplier() -- a Tundra Medic aboard speeds every revive
	end
	local pumpsNeeded = math.max(1, math.ceil(hold / CombatConfig.MedicReviveHold - 0.01))
	local byReviver = reviveProgress[downed] or {}
	reviveProgress[downed] = byReviver
	local now = os.clock()
	local entry = byReviver[reviver]
	if not entry or now - entry.at > 4 then
		entry = { count = 0, at = now }
		byReviver[reviver] = entry
	end
	local progress = entry :: ReviveProgress
	progress.count += 1
	progress.at = now
	local count = progress.count
	if count >= pumpsNeeded then
		CrewService.Revive(run, downed, reviver)
	else
		RunUtil.ToastTo(reviver, `Keep going! Revive {count}/{pumpsNeeded}`, "Info")
	end
end

function CrewService.Revive(run: RunUtil.Run, player: Player, reviver: Player?): boolean
	local state = run.players[player]
	if not state or state.state ~= "Downed" then
		return false
	end
	local humanoid = RunUtil.GetHumanoid(player)
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	state.state = "Up"
	state.downedToken += 1
	removeRevivePrompt(player)
	setCharacterState(player, false)
	lastHitAt[player] = nil
	humanoid.Health = math.max(1, humanoid.MaxHealth * CombatConfig.ReviveHealthFraction)
	humanoid.PlatformStand = false
	humanoid.WalkSpeed = RunUtil.WalkSpeedFor(run, player)
	humanoid.JumpHeight = 7.2
	humanoid.JumpPower = 50
	local reviverState = if reviver then run.players[reviver] else nil
	if reviverState then
		reviverState.revives += 1
	end
	local by = if reviver then ` by {reviver.DisplayName}` else ""
	RunUtil.Toast(run, `{player.DisplayName} was revived{by}!`, "Good")
	return true
end

function CrewService.Eliminate(run: RunUtil.Run, player: Player, reason: string)
	local state = run.players[player]
	if not state or state.state == "Eliminated" then
		return
	end
	state.state = "Eliminated"
	if CrewService.Hooks.EmptySack then
		CrewService.Hooks.EmptySack(run, player)
	end
	CrewService.ClearArmorVisuals(player)
	for slot in ExpressConfig.Armor do
		player:SetAttribute(slot, nil)
	end
	state.eliminatedAt = os.clock()
	state.downedToken += 1
	removeRevivePrompt(player)
	setCharacterState(player, false)
	local release = CrewService.Hooks.ReleaseHeld
	if release then
		release(player)
	end
	local humanoid = RunUtil.GetHumanoid(player)
	if humanoid then
		humanoid.PlatformStand = false
		humanoid.BreakJointsOnDeath = true
		if humanoid.Health > 0 then
			humanoid.Health = 0
		end
	end
	local rejoin = ExpressConfig.Recovery.EliminatedRespawnSeconds
	local when = if rejoin > 0 then `in {rejoin}s or at the next Safe Zone` else "at the next Safe Zone"
	RunUtil.Toast(run, `{player.DisplayName} {reason}. They'll rejoin {when}.`, "Danger")
end

function CrewService._onDied(run: RunUtil.Run, player: Player)
	local state = run.players[player]
	if not state or state.state == "Eliminated" then
		return
	end
	CrewService.Eliminate(run, player, "was lost")
end

-- Respawns every eliminated player at `cframe` (a Safe Zone platform).
-- Respawns one eliminated player at `cframe` (a Safe Zone platform or a train spawn point).
function CrewService.RespawnPlayer(run: RunUtil.Run, player: Player, cframe: CFrame): boolean
	local state = run.players[player]
	if not state or state.state ~= "Eliminated" or player.Parent ~= Players or run.ended then
		return false
	end
	pendingRespawn[player] = cframe
	state.state = "Spawning"
	task.spawn(function()
		if run.ended or player.Parent ~= Players or run.players[player] ~= state then
			return
		end
		local ok, message = pcall(function()
			player:LoadCharacterAsync()
		end)
		if not ok then
			if not run.ended and run.players[player] == state and state.state == "Spawning" then
				pendingRespawn[player] = nil
				state.state = "Eliminated"
				state.eliminatedAt = os.clock()
			end
			warn(`[CrewService] respawn failed for {player.Name}: {message}`)
		end
	end)
	return true
end

-- Respawns every eliminated player at `cframe` (a Safe Zone platform).
function CrewService.RespawnEliminated(run: RunUtil.Run, cframe: CFrame): number
	local count = 0
	for player, state in run.players do
		if
			state.state == "Eliminated"
			and CrewService.RespawnPlayer(run, player, cframe * CFrame.new(count * 3, 0, 0))
		then
			count += 1
		end
	end
	if count > 0 then
		RunUtil.Toast(run, `{count} crew member(s) rejoined the Express!`, "Good")
	end
	return count
end

function CrewService.HealAll(run: RunUtil.Run)
	for player, state in run.players do
		if state.state == "Up" then
			local humanoid = RunUtil.GetHumanoid(player)
			if humanoid then
				humanoid.Health = humanoid.MaxHealth
			end
		end
	end
end

function CrewService.ClassFuelMultiplier(run: RunUtil.Run): number
	return math.min(1, RunUtil.CrewPerk(run, "FuelBurn", "min"))
end

-- Mythic Navigator: the train runs faster while one rides with the crew.
function CrewService.ClassSpeedMultiplier(run: RunUtil.Run): number
	return math.max(1, RunUtil.CrewPerk(run, "TrainSpeed", "max"))
end

-- Slow per-player perks: Cocoa Brewer regen and Sled Mechanic car repair. Called on the Crew cadence.
function CrewService.StepPerks(run: RunUtil.Run, dt: number)
	for player, state in run.players do
		if state.state ~= "Up" then
			continue
		end
		local perks = state.perks
		if perks.RegenPerSecond > 0 then
			local humanoid = RunUtil.GetHumanoid(player)
			if humanoid and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + perks.RegenPerSecond * dt)
			end
		end
		if perks.CarRepairPerSecond > 0 and run.train then
			local root = RunUtil.GetRoot(player)
			local car = root and run.train:GetCarAtPosition(root.Position, 2)
			if car then
				local health = (car:GetAttribute("Health") :: number?) or 0
				local maxHealth = (car:GetAttribute("MaxHealth") :: number?) or 0
				if health > 0 and health < maxHealth then
					run.train:HealCar(car, perks.CarRepairPerSecond * dt)
				end
			end
		end
	end
end

return CrewService
