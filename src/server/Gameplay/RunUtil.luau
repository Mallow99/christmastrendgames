--!strict
-- Shared run types, the run registry, and small helpers every gameplay module uses.
-- Lives apart from RunManager so per-run controllers can look runs up without a require cycle.

local Players = game:GetService("Players")

local ContractFallback = require(script.Parent._ContractFallback)
local ExpressConfig = require(script.Parent.ExpressConfig)
local RouteGenerator = require(script.Parent.Parent.World.RouteGenerator)

export type PlayerState = {
	player: Player,
	className: string,
	perks: ExpressConfig.ClassPerks,
	state: string, -- "Up" | "Downed" | "Eliminated"
	downedToken: number,
	reviveDeadline: number,
	characterCleaner: any,
	kills: number,
	rescues: number,
	revives: number,
	deliveries: number,
	eliminatedAt: number,
	joinedAt: number,
}

export type Run = {
	id: string,
	laneIndex: number,
	laneX: number,
	seed: number,
	rng: Random,
	route: RouteGenerator.Plan, -- the rolled route: legs, biomes and every slot (World/RouteGenerator)
	legIndex: number, -- the leg the locomotive is in (WorldStreamer announces each new one)
	folder: Folder,
	itemsFolder: Folder,
	enemiesFolder: Folder,
	npcFolder: Folder,
	worldFolder: Folder,
	difficulty: string,
	diff: ExpressConfig.DifficultyProfile,
	players: { [Player]: PlayerState },
	cleaner: any,
	ended: boolean,
	victory: boolean,
	startedAt: number,
	departedDepot: boolean,
	jingleBucks: number,
	ornaments: number,
	kidsRescued: number,
	kidsLost: number,
	mimicsExposed: number,
	enemiesKilled: number,
	presentsDelivered: number,
	housesCompleted: number,
	housesSpoiled: number,
	bossesDefeated: { [string]: boolean },
	fuelBurnMultiplier: number, -- weather and events stack here (1 = normal)
	speedMultiplier: number, -- passengers and events stack here (1 = normal)
	modifiers: { [string]: { [string]: number } }, -- source -> { FuelBurn, Speed, Sell, ShopPrice } multipliers
	visibility: number, -- 1 = clear, lower = whiteout (presentation only)
	train: any,
	extraCars: any,
	world: any,
	pois: any,
	safeZones: any,
	dayNight: any,
	passengers: any,
	enemies: any,
	turrets: any,
	bosses: any,
	bossMechanics: any,
	recovery: any,
	hints: any,
	houses: any,
	presents: any,
	hooks: {
		finish: ((Player, { [string]: any }) -> boolean)?,
		recordNight: ((Player, number) -> boolean)?,
		recordOnboarding: ((Player, ContractFallback.OnboardingStep) -> ())?,
	},
	hazards: any,
	hands: any, -- HiredHandService
	sideQuests: any, -- SideQuestService
	rareFinds: any, -- RareFindService
	reindeer: any,
	lightning: any,
	siege: any,
}

local RunUtil = {}

local runs: { [string]: Run } = {}
local playerRuns: { [Player]: string } = {}

function RunUtil.RecordOnboarding(run: Run, player: Player, step: ContractFallback.OnboardingStep)
	local record = run.hooks.recordOnboarding
	if record and player.Parent == Players and run.players[player] then
		local ok, message = pcall(function()
			record(player, step)
			return nil
		end)
		if not ok then
			warn(`[RunManager] onboarding milestone failed: {message}`)
		end
	end
end

function RunUtil.Register(run: Run)
	runs[run.id] = run
end

function RunUtil.Unregister(run: Run)
	if runs[run.id] == run then
		runs[run.id] = nil
	end
	for player, runId in playerRuns do
		if runId == run.id then
			RunUtil.SetPlayerRun(player, nil)
		end
	end
end

function RunUtil.GetRun(runId: string?): Run?
	if type(runId) ~= "string" then
		return nil
	end
	return runs[runId]
end

function RunUtil.AllRuns(): { Run }
	local list = {}
	for _, run in runs do
		table.insert(list, run)
	end
	return list
end

function RunUtil.SetPlayerRun(player: Player, runId: string?)
	local previous = playerRuns[player]
	if runId then
		playerRuns[player] = runId
		if player.Parent then
			player:SetAttribute("ExpressRunId", runId)
		end
		return
	end
	playerRuns[player] = nil
	-- Only clear the attribute if it still names this run; Core may already have tagged a new departure.
	if player.Parent and previous and player:GetAttribute("ExpressRunId") == previous then
		player:SetAttribute("ExpressRunId", nil)
	end
end

function RunUtil.GetRunForPlayer(player: Player): Run?
	local runId = playerRuns[player]
	if not runId then
		return nil
	end
	local run = runs[runId]
	if run and not run.ended and run.players[player] then
		return run
	end
	return nil
end

function RunUtil.PlayerList(run: Run): { Player }
	local list = {}
	for player in run.players do
		if player.Parent == Players then
			table.insert(list, player)
		end
	end
	return list
end

function RunUtil.GetRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function RunUtil.GetHumanoid(player: Player): Humanoid?
	local character = player.Character
	if not character then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

-- Players who can act: in the run, alive, not downed, with a character.
function RunUtil.IsUp(run: Run, player: Player): boolean
	local state = run.players[player]
	if not state or state.state ~= "Up" then
		return false
	end
	local humanoid = RunUtil.GetHumanoid(player)
	return humanoid ~= nil and humanoid.Health > 0 and RunUtil.GetRoot(player) ~= nil
end

function RunUtil.UpPlayers(run: Run): { Player }
	local list = {}
	for player in run.players do
		if player.Parent == Players and RunUtil.IsUp(run, player) then
			table.insert(list, player)
		end
	end
	return list
end

-- A player's normal walk speed with their class perk applied.
function RunUtil.WalkSpeedFor(run: Run, player: Player): number
	local state = run.players[player]
	return 16 * (if state then state.perks.WalkSpeed else 1)
end

-- Crew-wide perks: the best value anyone in the run brings ("max" or "min"), or the total ("sum").
function RunUtil.CrewPerk(run: Run, key: string, mode: string): number
	local result: number? = nil
	for _, state in run.players do
		local value = (state.perks :: any)[key] :: number
		if result == nil then
			result = value
		elseif mode == "max" then
			result = math.max(result, value)
		elseif mode == "min" then
			result = math.min(result, value)
		else
			result += value
		end
	end
	if result == nil then
		return if mode == "sum" then 0 else 1
	end
	return result
end

-- Living characters (up or downed) - enemies may still target downed players' bodies, but deal no damage.
function RunUtil.TargetablePlayers(run: Run): { Player }
	return RunUtil.UpPlayers(run)
end

function RunUtil.Fx(run: Run, payload: { [string]: any })
	local remote = ContractFallback.GetFxRemote()
	for player in run.players do
		if player.Parent == Players then
			remote:FireClient(player, payload)
		end
	end
end

function RunUtil.FxTo(player: Player, payload: { [string]: any })
	if player.Parent == Players then
		ContractFallback.GetFxRemote():FireClient(player, payload)
	end
end

function RunUtil.Toast(run: Run, text: string, tone: string?)
	RunUtil.Fx(run, { kind = "Toast", text = text, tone = tone or "Info" })
end

function RunUtil.ToastTo(player: Player, text: string, tone: string?)
	RunUtil.FxTo(player, { kind = "Toast", text = text, tone = tone or "Info" })
end

function RunUtil.AddBucks(run: Run, amount: number)
	if run.ended or amount ~= amount then
		return
	end
	run.jingleBucks = math.max(0, math.floor(run.jingleBucks + amount))
	run.folder:SetAttribute("JingleBucks", run.jingleBucks)
	if amount > 0 then
		-- Running total for the run card's "Jingle Bucks earned" (spending never lowers it).
		local earned = run.folder:GetAttribute("BucksEarned")
		run.folder:SetAttribute(
			"BucksEarned",
			(if type(earned) == "number" then earned else 0) + math.floor(amount)
		)
	end
end

function RunUtil.SpendBucks(run: Run, amount: number): boolean
	if run.ended or amount ~= amount or amount < 0 or run.jingleBucks < amount then
		return false
	end
	run.jingleBucks -= math.floor(amount)
	run.folder:SetAttribute("JingleBucks", run.jingleBucks)
	return true
end

function RunUtil.AddOrnaments(run: Run, amount: number)
	if run.ended or amount ~= amount then
		return
	end
	run.ornaments = math.max(0, math.floor(run.ornaments + amount))
	run.folder:SetAttribute("Ornaments", run.ornaments)
end

-- Scales a spawn count by the difficulty's SpawnRate (Hard/Nightmare bring more friends).
function RunUtil.ScaleCount(run: Run, base: number): number
	return math.max(1, math.floor(base * run.diff.SpawnRate + 0.5))
end

-- Payouts scale with the difficulty bonus.
function RunUtil.Payout(run: Run, base: number): number
	return math.floor(base * run.diff.Payout + 0.5)
end

-- Distance (in studs) along the track: train-relative Z.
-- Route modifiers multiply across sources (the current leg, each hired hand). Keys: FuelBurn, Speed, Sell,
-- ShopPrice. A source is replaced wholesale; pass nil to remove it.
function RunUtil.SetModifiers(run: Run, source: string, values: { [string]: number }?)
	if values then
		run.modifiers[source] = values
	else
		run.modifiers[source] = nil :: any
	end
end

function RunUtil.Modifier(run: Run, key: string): number
	local product = 1
	for _, values in run.modifiers do
		product *= values[key] or 1
	end
	return product
end

function RunUtil.LocalPosition(run: Run, worldPosition: Vector3): Vector3
	return Vector3.new(worldPosition.X - run.laneX, worldPosition.Y, worldPosition.Z)
end

function RunUtil.WorldPosition(run: Run, x: number, y: number, z: number): Vector3
	return Vector3.new(run.laneX + x, y, z)
end

-- Closest distance from a point to an oriented box.
function RunUtil.DistanceToBox(point: Vector3, boxCFrame: CFrame, boxSize: Vector3): number
	local localPoint = boxCFrame:PointToObjectSpace(point)
	local half = boxSize / 2
	local clamped = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	return (localPoint - clamped).Magnitude
end

-- Weighted pick from a { [key]: weight } table using the run's RNG.
function RunUtil.WeightedPick(rng: Random, weights: { [string]: number }): string?
	local total = 0
	local keys = {}
	for key, weight in weights do
		if weight > 0 then
			total += weight
			table.insert(keys, key)
		end
	end
	if total <= 0 then
		return nil
	end
	table.sort(keys) -- deterministic order for a given seed
	local roll = rng:NextNumber() * total
	for _, key in keys do
		roll -= weights[key]
		if roll <= 0 then
			return key
		end
	end
	return keys[#keys]
end

function RunUtil.FindAncestorWithAttribute(instance: Instance?, attribute: string): Instance?
	local current = instance
	while current and current ~= workspace do
		if current:GetAttribute(attribute) ~= nil then
			return current
		end
		current = current.Parent
	end
	return nil
end

return RunUtil
