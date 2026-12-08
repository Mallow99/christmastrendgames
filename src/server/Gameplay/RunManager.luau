--!strict
-- North Pole Express run orchestrator and the public server API in the shared contract:
--
--   RunManager.StartRun(players, { difficulty, extraCars, classMap }) -> runId
--   RunManager.RevivePlayer(player) -> boolean
--   RunManager.AttachExtraCar(runId, carType) -> boolean
--
-- Every run is isolated: its own lane along X, its own workspace folder, its own subsystems and cleaner.
-- One Heartbeat per run steps the train every frame and the slower systems on their own cadence.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BarricadeService = require(script.Parent.BarricadeService)
local BankVaultService = require(script.Parent.BankVaultService)
local BossMechanics = require(script.Parent.BossMechanics)
local BossService = require(script.Parent.BossService)
local Cleaner = require(script.Parent.Cleaner)
local BetaRunReport = require(script.Parent.BetaRunReport)
local Arsenal = require(ReplicatedStorage.Contracts.ArsenalConfig)
local FinalSiegeService = require(script.Parent.FinalSiegeService)
local LightningStormService = require(script.Parent.LightningStormService)
local SurvivalTools = require(script.Parent.SurvivalTools)
local LoreNoteService = require(script.Parent.LoreNoteService)
local CombatService = require(script.Parent.CombatService)
local ContractFallback = require(script.Parent._ContractFallback)
local CrewService = require(script.Parent.CrewService)
local DebugCommands = require(script.Parent.DebugCommands)
local DerailmentService = require(script.Parent.DerailmentService)
local EnemyService = require(script.Parent.EnemyService)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemDragService = require(script.Parent.ItemDragService)
local HintService = require(script.Parent.HintService)
local PassengerRescueService = require(script.Parent.PassengerRescueService)
local PresentService = require(script.Parent.PresentService)
local HiredHandService = require(script.Parent.HiredHandService)
local SideQuestService = require(script.Parent.SideQuestService)
local RecoveryService = require(script.Parent.RecoveryService)
local ReindeerMountService = require(script.Parent.ReindeerMountService)
local RunUtil = require(script.Parent.RunUtil)
local StarterGuide = require(script.Parent.StarterGuide)
local ShopShelfService = require(script.Parent.ShopShelfService)
local TurretService = require(script.Parent.TurretService)
local TrainController = require(script.Parent.Parent.Train.TrainController)
local ExtraCarManager = require(script.Parent.Parent.Train.ExtraCarManager)
local DayNightService = require(script.Parent.Parent.World.DayNightService)
local HouseService = require(script.Parent.Parent.World.HouseService)
local RareFindService = require(script.Parent.Parent.World.RareFindService)
local PoiFactory = require(script.Parent.Parent.World.PoiFactory)
require(script.Parent.Parent.World.PlaceBuilder) -- registers every templated place with PoiFactory
local RouteGenerator = require(script.Parent.Parent.World.RouteGenerator)
local SafeZoneService = require(script.Parent.Parent.World.SafeZoneService)
local TownService = require(script.Parent.Parent.World.TownService)
local TrackHazardService = require(script.Parent.Parent.World.TrackHazardService)
local WorldStreamer = require(script.Parent.Parent.World.WorldStreamer)

type Run = RunUtil.Run

local RunManager = {}
RunManager.Name = "RunManager"

local started = false
local globalCleaner = Cleaner.new()
local lanesInUse: { [number]: boolean } = {}
local runCounter = 0
local endedCallbacks: { [number]: (string, { [string]: any }) -> () } = {}
local callbackCounter = 0
type ActionBucket = { tokens: number, at: number, lastNotice: number }
local rateBuckets: { [Player]: { [string]: ActionBucket } } = {}

local END_CLEANUP_DELAY = 8
local SETTLE_DELAY = 3 -- let the victory/defeat moment land before the lobby takes players back

-- Token bucket: `perSecond` actions per second with a small burst.
local function allow(player: Player, channel: string, perSecond: number): boolean
	local buckets = rateBuckets[player]
	if not buckets then
		buckets = {}
		rateBuckets[player] = buckets
	end
	local now = os.clock()
	local bucket = buckets[channel]
	if not bucket then
		bucket = { tokens = perSecond, at = now, lastNotice = -math.huge }
		buckets[channel] = bucket
	end
	bucket.tokens = math.min(perSecond * 1.5, bucket.tokens + (now - bucket.at) * perSecond)
	bucket.at = now
	if bucket.tokens < 1 then
		if now - bucket.lastNotice >= 2 then
			bucket.lastNotice = now
			RunUtil.ToastTo(
				player,
				"Requests are coming in too fast. Please slow down and try again.",
				"Warning"
			)
		end
		return false
	end
	bucket.tokens -= 1
	return true
end
RunManager._Allow = allow

local function runsFolder(): Folder
	local existing = workspace:FindFirstChild("ExpressRuns")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "ExpressRuns"
	folder.Parent = workspace
	return folder
end

local function makeFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function allocateLane(): number
	local index = 0
	while lanesInUse[index] do
		index += 1
	end
	lanesInUse[index] = true
	return index
end

local function safeStep(run: Run, name: string, callback: () -> ())
	local ok, message = pcall(function()
		callback()
	end)
	if not ok then
		local errors = (run :: any)._stepErrors
		if not errors then
			errors = {}
			(run :: any)._stepErrors = errors
		end
		local now = os.clock()
		if now - (errors[name] or -math.huge) > 5 then
			errors[name] = now
			warn(`[RunManager] {run.id} {name} step failed: {message}`)
		end
	end
end

local function buildHud(run: Run): { [string]: any }
	BetaRunReport.RecordVisit(run)
	local train = run.train
	local seats, onboard = 0, 0
	if run.passengers then
		seats, onboard = run.passengers:GetCapacity()
	else
		for _, car in train:GetCars() do
			seats += (car:GetAttribute("Seats") :: number?) or 0
		end
	end
	local isNight, timeRemaining = false, 0
	if run.dayNight then
		isNight = run.dayNight:IsNight()
		timeRemaining = run.dayNight:GetTimeRemaining()
	end
	local safeZoneNearby = false
	if run.safeZones then
		safeZoneNearby =
			run.safeZones:IsSafeZoneNearby(train:FrontZ(), ExpressConfig.Hud.SafeZoneNearbyDistance)
	end
	return {
		routeDistanceKm = ExpressConfig.Track.FinishZ / 1000,
		mimicsExposed = run.mimicsExposed,
		vaultsOpened = BetaRunReport.VaultsOpened(run),
		distanceKm = math.floor(math.clamp(train:FrontZ(), 0, ExpressConfig.Track.FinishZ) / 10) / 100,
		fuelPct = math.floor(train:GetFuelPercent() + 0.5),
		speed = math.floor(math.abs(train.speed) + 0.5),
		isNight = isNight,
		timeRemaining = math.max(0, math.floor(timeRemaining)),
		passengersOnboard = onboard,
		maxSeats = seats,
		jingleBucks = run.jingleBucks,
		safeZoneNearby = safeZoneNearby,
		presentsAboard = if run.presents then run.presents:CountAboard() else 0,
		presentsDelivered = run.presentsDelivered,
	}
end

local function updateRouteTracker(run: Run)
	local front = run.train:FrontZ()
	local towns = (run :: any).towns :: TownService.TownService?
	local name: string? = nil
	local metres: number? = nil
	if towns then
		for _, town in towns:GetTowns() do
			local offset = town.site.z - front
			if
				offset >= -math.abs(TownService.Footprint.zMin)
				and offset <= ExpressConfig.Track.FeatureSpawnAhead
			then
				name = town.site.name
				metres = math.max(0, math.round(offset / 25) * 25)
				break
			end
		end
	end
	run.folder:SetAttribute("TownAheadName", name)
	run.folder:SetAttribute("TownAheadMetres", metres)

	local crossing: WorldStreamer.Feature? = nil
	local distance = ExpressConfig.Track.FeatureSpawnAhead
	for _, feature in (run :: any)._routeCrossings :: { WorldStreamer.Feature } do
		local bounds = feature.footprint
		if front <= bounds.zMax then
			local gap = math.max(0, bounds.zMin - front)
			if gap < distance then
				crossing, distance = feature, gap
			end
		end
	end
	run.folder:SetAttribute("CrossingName", if crossing then crossing.data.name else nil)
	run.folder:SetAttribute("CrossingKind", if crossing then crossing.kind else nil)
	run.folder:SetAttribute("CrossingMetres", if crossing then math.ceil(distance / 25) * 25 else nil)
end

local function sendHud(run: Run)
	StarterGuide.Step(run)
	updateRouteTracker(run)
	local payload = buildHud(run)
	local remote = ContractFallback.GetRemote("RunHudUpdate")
	for player in run.players do
		if player.Parent == Players then
			remote:FireClient(player, payload)
		end
	end
end

local function checkDefeat(run: Run)
	if run.ended then
		return
	end
	local active, downed = CrewService.CountActive(run)
	local grace = (run :: any)._defeatSince
	if active == 0 and downed == 0 and next(run.players) ~= nil then
		local now = os.clock()
		if not grace then
			(run :: any)._defeatSince = now
		elseif now - grace >= ExpressConfig.Combat.DefeatGrace then
			RunManager.EndRun(run.id, false, "The whole crew was lost.")
		end
	else
		(run :: any)._defeatSince = nil
	end
end

local function stepRun(run: Run, dt: number)
	if run.ended then
		return
	end
	dt = math.min(dt, 0.1)
	local clocks = (run :: any)._clocks
	safeStep(run, "Train", function()
		local beforeZ = run.train:FrontZ()
		run.train:Step(dt)
		local deltaZ = run.train:FrontZ() - beforeZ
		if deltaZ > 0 and not run.departedDepot then
			run.departedDepot = true
			for player in run.players do
				RunUtil.RecordOnboarding(run, player, "DepartedDepot")
			end
		end
		if ExpressConfig.Train.CarryMode == "ClientDelta" and deltaZ ~= 0 and run.enemies then
			run.enemies:CarryRiders(deltaZ)
		end
		if deltaZ ~= 0 and run.enemies then
			-- Going forward the locomotive leads; in reverse the rear car does.
			local leadFrom = if deltaZ > 0 then beforeZ else beforeZ - run.train:GetLength()
			run.enemies:Plow(leadFrom, leadFrom + deltaZ, run.train.speed)
		end
	end)
	if run.dayNight then
		safeStep(run, "DayNight", function()
			run.dayNight:Step(dt)
		end)
	end
	local function every(name: string, interval: number, callback: (number) -> ())
		clocks[name] = (clocks[name] or 0) + dt
		if clocks[name] >= interval then
			local elapsed = clocks[name]
			clocks[name] = 0
			safeStep(run, name, function()
				callback(elapsed)
			end)
		end
	end
	every("World", 0.5, function()
		if run.world then
			run.world:Step()
		end
	end)
	every("Enemies", 0.1, function(elapsed)
		if run.enemies then
			run.enemies:Step(elapsed)
		end
	end)
	every("Turrets", 0.15, function(elapsed)
		if run.turrets then
			run.turrets:Step(elapsed)
		end
	end)
	every("Passengers", 0.25, function(elapsed)
		if run.passengers then
			run.passengers:Step(elapsed)
		end
	end)
	every("SafeZones", 0.25, function(elapsed)
		if run.safeZones then
			run.safeZones:Step(elapsed)
		end
	end)
	every("Bosses", 0.1, function(elapsed)
		if run.bosses then
			run.bosses:Step(elapsed)
		end
		if run.bossMechanics then
			run.bossMechanics:Step(elapsed)
		end
	end)
	every("RouteExtras", 0.25, function(elapsed)
		if run.hands then
			run.hands:Step(elapsed)
		end
		if run.sideQuests then
			run.sideQuests:Step(elapsed)
		end
		if run.rareFinds then
			run.rareFinds:Step(elapsed)
		end
		if (run :: any).bankVaults then
			(run :: any).bankVaults:Step()
		end
		if (run :: any).derailments then
			(run :: any).derailments:Step()
		end
	end)
	if (run :: any).reindeer then
		safeStep(run, "Reindeer", function()
			(run :: any).reindeer:Step(dt)
		end)
	end
	every("Hazards", 0.25, function(elapsed)
		if run.hazards then
			run.hazards:Step(elapsed)
		end
		if (run :: any).barricades then
			(run :: any).barricades:Step(elapsed)
		end
		if (run :: any).lightning then
			(run :: any).lightning:Step(elapsed)
		end
		if (run :: any).siege then
			(run :: any).siege:Step(elapsed)
		end
	end)
	every("Hints", 1, function(elapsed)
		if run.hints then
			run.hints:Step(elapsed)
		end
	end)
	every("Houses", 0, function(elapsed)
		if run.houses then
			run.houses:Step(elapsed)
		end
	end)
	every("Recovery", 0.5, function(elapsed)
		if run.recovery then
			run.recovery:Step(elapsed)
		end
	end)
	every("Crew", 0.5, function(elapsed)
		run.train.classFuelMultiplier = CrewService.ClassFuelMultiplier(run)
		run.train.classSpeedMultiplier = CrewService.ClassSpeedMultiplier(run)
		CrewService.StepPerks(run, elapsed)
		run.extraCars:Step(elapsed)
		checkDefeat(run)
	end)
	every("Traps", 0.2, function()
		SurvivalTools.StepTraps(run)
	end)
	every("WhiteoutExposure", Arsenal.WhiteoutInterval, function()
		SurvivalTools.StepWhiteout(run)
	end)
	every("StoveWarmth", 0.5, function()
		SurvivalTools.StepStoveWarmth(run)
	end)
	every("Hud", ExpressConfig.Hud.Interval, function()
		sendHud(run)
	end)
end

local function buildSubsystems(run: Run, opts: ContractFallback.NormalizedOptions)
	run.train = TrainController.new(run, if opts.armoredCaboose then "ArmoredCaboose" else nil)
	run.cleaner:Add(run.train)
	run.extraCars = ExtraCarManager.new(run)
	run.cleaner:Add(run.extraCars)
	for _ = 1, opts.extraCars do
		run.extraCars:Attach("PassengerCar", { charge = false, silent = true })
	end

	run.dayNight = DayNightService.new(run)
	run.cleaner:Add(run.dayNight)
	run.world = WorldStreamer.new(run)
	run.cleaner:Add(run.world)
	local crossings: { WorldStreamer.Feature } = {}
	for _, feature in run.world:GetFeatures() :: { WorldStreamer.Feature } do
		if feature.kind == "River" or feature.kind == "Tunnel" then
			table.insert(crossings, feature)
		end
	end
	(run :: any)._routeCrossings = crossings
	-- Feature planners register in priority order: stations first, then POIs avoid them.
	run.safeZones = SafeZoneService.new(run)
	run.cleaner:Add(run.safeZones)
	run.safeZones.OnVictory = function()
		RunManager.EndRun(run.id, true, "Reached the North Pole Sanctuary.")
	end
	-- Snow Towns claim their ground next, so POIs, houses and stops plan around them.
	local towns = TownService.new(run);
	(run :: any).towns = towns
	run.cleaner:Add(towns)
	run.enemies = EnemyService.new(run)
	run.cleaner:Add(run.enemies)
	run.turrets = TurretService.new(run)
	run.cleaner:Add(run.turrets)
	run.bosses = BossService.new(run)
	run.cleaner:Add(run.bosses)
	run.bossMechanics = BossMechanics.new(run)
	run.cleaner:Add(run.bossMechanics)
	-- Cars bought before the turret service existed (the Armored Caboose) get their turret now.
	for _, car in run.train:GetCars() do
		local root = car.PrimaryPart
		local mount = root and root:FindFirstChild("TurretMount")
		if root and mount and mount:IsA("Attachment") and car:GetAttribute("CarType") ~= "ArmoredFlatbed" then
			run.turrets:Deploy(mount.WorldCFrame, root, nil)
		end
	end
	run.pois = PoiFactory.new(run)
	run.cleaner:Add(run.pois)
	run.passengers = PassengerRescueService.new(run)
	run.cleaner:Add(run.passengers)
	run.train.OnCarsChanged = function()
		run.passengers:OnCarsChanged()
		if run.hands then
			run.hands:OnCarsChanged()
		end
	end
	run.hazards = TrackHazardService.new(run)
	run.cleaner:Add(run.hazards)
	-- Route extras: hired hands (station boards, wanderers), side quests (boards, job posts), rare finds (vault).
	-- Planned before houses so the houses take the gaps that are left.
	run.hands = HiredHandService.new(run)
	run.cleaner:Add(run.hands)
	run.sideQuests = SideQuestService.new(run)
	run.cleaner:Add(run.sideQuests)
	run.rareFinds = RareFindService.new(run)
	run.cleaner:Add(run.rareFinds)
	-- Houses plan last so they fill the gaps between blockades, POIs and ride requests.
	run.houses = HouseService.new(run)
	run.cleaner:Add(run.houses)
	run.presents = PresentService.new(run)
	run.cleaner:Add(run.presents)
	run.recovery = RecoveryService.new(run)
	run.cleaner:Add(run.recovery)
	run.hints = HintService.new(run)
	run.cleaner:Add(run.hints)
	local barricades = BarricadeService.new(run);
	(run :: any).barricades = barricades
	run.cleaner:Add(barricades)
	local lightning = LightningStormService.new(run);
	(run :: any).lightning = lightning
	run.cleaner:Add(lightning)
	local reindeer = ReindeerMountService.new(run);
	(run :: any).reindeer = reindeer
	run.cleaner:Add(reindeer)
	local shopShelves = ShopShelfService.new(run)
	local bankVaults = BankVaultService.new(run)
	local derailments = DerailmentService.new(run)
	local anyRun: any = run
	anyRun.shopShelves = shopShelves
	anyRun.bankVaults = bankVaults
	anyRun.derailments = derailments
	run.cleaner:Add(shopShelves)
	run.cleaner:Add(bankVaults)
	run.cleaner:Add(derailments)
	local siege = FinalSiegeService.new(run, ExpressConfig.Track.FinishZ - 350, {
		onOpened = function()
			RunUtil.AddBucks(run, 300)
			RunUtil.AddOrnaments(run, 25)
		end,
	});
	(run :: any).siege = siege
	run.cleaner:Add(siege)
	-- The Outfitter counter stands inside each Safe Stop's Armory (playtest 1: a second counter outside the walls,
	-- across the track, duplicated the store). Built with the station, so it is there before the train docks.
	run.safeZones:OnStationBuilt(function(station)
		local at = station.outfitterOrigin
		if at then
			shopShelves:EnsureStationShelf(station.index, at.Position)
		end
	end)
	run.cleaner:Add(run.safeZones:OnDocked(function(station)
		for player, state in run.players do
			if state.state ~= "Eliminated" then
				RunUtil.RecordOnboarding(run, player, "FirstSafeStop")
			end
		end
		RunUtil.Fx(run, {
			kind = "StationArrival",
			name = station.name,
			position = Vector3.new(run.laneX, ExpressConfig.Track.GroundY + 5, station.z),
		})
	end))
	run.train.OnStoke = function(player: Player)
		ItemDragService.Fuel(player, nil)
	end

	LoreNoteService.Attach(run, opts.discoverNote)
	run.world:Prewarm()
	-- The depot is a trading post: the Outfitter counter, the Coal Bin (fuel is bought, never free) and a sell pad.
	shopShelves:EnsureDepotShelf(
		WorldStreamer.GetDepotShopOrigin(run),
		WorldStreamer.GetDepotCoalBinOrigin(run),
		ExpressConfig.Depot.CoalPrice
	)
	run.safeZones:AddSellPad(WorldStreamer.GetDepotSellCFrame(run))
end

local function newRun(difficultyName: string, laneIndex: number, requestedId: string?): Run
	runCounter += 1
	local seed = Random.new():NextInteger(1, 2 ^ 30)
	local id = requestedId or string.format("NPX-%d-%04X", runCounter, seed % 0xFFFF)
	local difficulty, profile = ExpressConfig.ResolveDifficulty(difficultyName)
	local folder = makeFolder(id, runsFolder())
	local laneX = ExpressConfig.Track.FirstLaneX + laneIndex * ExpressConfig.Track.LaneSpacing
	folder:SetAttribute("RunId", id)
	folder:SetAttribute("LaneX", laneX)
	folder:SetAttribute("Difficulty", difficulty)
	folder:SetAttribute("StartedAt", workspace:GetServerTimeNow())
	folder:SetAttribute("Title", ContractFallback.Title)

	local run: Run = {
		id = id,
		laneIndex = laneIndex,
		laneX = laneX,
		seed = seed,
		rng = Random.new(seed),
		route = RouteGenerator.Generate(seed),
		legIndex = 0,
		folder = folder,
		itemsFolder = makeFolder("Items", folder),
		enemiesFolder = makeFolder("Enemies", folder),
		npcFolder = makeFolder("Passengers", folder),
		worldFolder = makeFolder("World", folder),
		difficulty = difficulty,
		diff = profile,
		players = {},
		cleaner = Cleaner.new(),
		ended = false,
		victory = false,
		startedAt = os.clock(),
		departedDepot = false,
		jingleBucks = profile.StartBucks,
		ornaments = 0,
		kidsRescued = 0,
		kidsLost = 0,
		mimicsExposed = 0,
		enemiesKilled = 0,
		presentsDelivered = 0,
		housesCompleted = 0,
		housesSpoiled = 0,
		bossesDefeated = {},
		fuelBurnMultiplier = 1,
		speedMultiplier = 1,
		modifiers = {},
		visibility = 1,
		train = nil,
		extraCars = nil,
		world = nil,
		pois = nil,
		safeZones = nil,
		dayNight = nil,
		passengers = nil,
		enemies = nil,
		turrets = nil,
		bosses = nil,
		bossMechanics = nil,
		recovery = nil,
		hints = nil,
		houses = nil,
		presents = nil,
		hooks = {},
		hazards = nil,
		hands = nil,
		sideQuests = nil,
		rareFinds = nil,
	}
	(run :: any)._clocks = {}
	folder:SetAttribute("JingleBucks", run.jingleBucks)
	folder:SetAttribute("Ornaments", 0)
	return run
end

--[=[
	Starts a run for `players`. Players already in another run are skipped. Returns the run id, or "" if no
	eligible player was given.
]=]
function RunManager.StartRun(players: { Player }, options: any): string
	RunManager.Start()
	local opts = ContractFallback.NormalizeOptions(options)
	local eligible: { Player } = {}
	if type(players) == "table" then
		for _, player in players do
			if
				typeof(player) == "Instance"
				and player:IsA("Player")
				and player.Parent == Players
				and RunUtil.GetRunForPlayer(player) == nil
				and not table.find(eligible, player)
			then
				table.insert(eligible, player)
			end
		end
	end
	if #eligible == 0 then
		warn("[RunManager] StartRun called with no eligible players")
		return ""
	end

	-- Core tags the crew with its own run GUID before departure and settles against it, so adopt it.
	local sharedId: string? = nil
	for index, player in eligible do
		local tagged = player:GetAttribute("ExpressRunId")
		if type(tagged) ~= "string" or tagged == "" or (index > 1 and tagged ~= sharedId) then
			sharedId = nil
			break
		end
		sharedId = tagged
	end
	if sharedId and RunUtil.GetRun(sharedId) then
		sharedId = nil
	end

	local laneIndex = allocateLane()
	local run = newRun(opts.difficulty, laneIndex, sharedId)
	run.hooks = {
		finish = opts.finish,
		recordNight = opts.recordNight,
		recordOnboarding = opts.recordOnboarding,
	}
	run.cleaner:Add(run.folder)
	run.cleaner:Add(function()
		lanesInUse[laneIndex] = nil
	end)
	RunUtil.Register(run)

	local ok, message = pcall(function()
		buildSubsystems(run, opts)
	end)
	if not ok then
		warn(`[RunManager] failed to build run {run.id}: {message}`)
		run.ended = true
		RunUtil.Unregister(run)
		run.cleaner:Destroy()
		return ""
	end

	for _, player in eligible do
		CrewService.AddPlayer(run, player, ContractFallback.ClassFor(opts, player))
		local state = run.players[player]
		if state and state.perks.StartBucks > 0 then
			RunUtil.AddBucks(run, state.perks.StartBucks)
		end
		if state and state.perks.StartFuel > 0 then
			run.train:AddFuel(state.perks.StartFuel)
		end
	end
	run.presents:StageDepotCargo(#eligible, WorldStreamer.GetDepotGiftDockOrigin(run))
	-- No free coal: the crew buys its first fuel at the depot's Coal Bin (ExpressConfig.Fuel.Start explains why).
	StarterGuide.Start(run)
	-- Quest hook: every dawn counts a survived night for each crew member still in the fight.
	local nights = 0
	run.cleaner:Add(run.dayNight:OnPhaseChanged(function(isNight: boolean)
		if isNight or run.ended then
			return
		end
		nights += 1
		local recordNight = run.hooks.recordNight
		if not recordNight then
			return
		end
		for player, state in run.players do
			if player.Parent == Players and state.state ~= "Eliminated" then
				local recorded, recordError = pcall(recordNight, player, nights)
				if not recorded then
					warn(`[RunManager] recordNight failed: {recordError}`)
				end
			end
		end
	end))
	run.cleaner:Connect(RunService.Heartbeat, function(dt: number)
		stepRun(run, dt)
	end)
	RunUtil.Toast(
		run,
		`Welcome to North Pole Depot! (${run.difficulty}) You have ${run.jingleBucks} JB — gear up, load presents onto {ExpressConfig.Vehicle.Nouns.Lead}, fuel the {ExpressConfig.Vehicle.Nouns.Fuel}, and depart!`,
		"Good"
	)
	sendHud(run)
	return run.id
end

-- Adds a late joiner (or a reconnecting player) to a live run.
function RunManager.AddPlayerToRun(runId: string, player: Player, className: string?): boolean
	local run = RunUtil.GetRun(runId)
	if not run or run.ended or RunUtil.GetRunForPlayer(player) ~= nil or player.Parent ~= Players then
		return false
	end
	CrewService.AddPlayer(run, player, className)
	if run.departedDepot then
		RunUtil.RecordOnboarding(run, player, "DepartedDepot")
	end
	RunUtil.Toast(run, `{player.DisplayName} hopped aboard!`, "Info")
	return true
end

function RunManager.RemovePlayer(player: Player)
	local runId = player:GetAttribute("ExpressRunId")
	local run = RunUtil.GetRun(if type(runId) == "string" then runId else nil)
	if not run then
		for _, candidate in RunUtil.AllRuns() do
			if candidate.players[player] then
				run = candidate
				break
			end
		end
	end
	if not run then
		return
	end
	CrewService.RemovePlayer(run, player)
	if not run.ended and next(run.players) == nil then
		RunManager.EndRun(run.id, false, "Everyone left the train.")
	end
end

function RunManager.RevivePlayer(player: Player): boolean
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false
	end
	local run = RunUtil.GetRunForPlayer(player)
	if not run then
		return false
	end
	return CrewService.Revive(run, player, nil)
end

-- Free car grant (Robux credit, promo). Accepts the contract form (runId, carType) and Core's form (player),
-- which attaches a Passenger Car to that player's train. Returns true only once the car is coupled.
function RunManager.AttachExtraCar(runIdOrPlayer: any, carType: string?): boolean
	local run: Run? = nil
	if type(runIdOrPlayer) == "string" then
		run = RunUtil.GetRun(runIdOrPlayer)
	elseif typeof(runIdOrPlayer) == "Instance" and runIdOrPlayer:IsA("Player") then
		run = RunUtil.GetRunForPlayer(runIdOrPlayer)
	end
	if not run or run.ended or not run.extraCars then
		return false
	end
	local player = if typeof(runIdOrPlayer) == "Instance" then runIdOrPlayer :: Player else nil
	return run.extraCars:Attach(carType or "PassengerCar", { charge = false, player = player })
end

function RunManager.GetRun(runId: string): Run?
	return RunUtil.GetRun(runId)
end

function RunManager.GetRunForPlayer(player: Player): Run?
	return RunUtil.GetRunForPlayer(player)
end

function RunManager.GetActiveRunIds(): { string }
	local ids = {}
	for _, run in RunUtil.AllRuns() do
		if not run.ended then
			table.insert(ids, run.id)
		end
	end
	return ids
end

-- Subscribe to run endings (for saving Ornaments, returning players to a lobby, analytics).
-- The callback receives (runId, { victory, distanceKm, kidsRescued, ornamentsEarned, players, reason }).
function RunManager.OnRunEnded(callback: (string, { [string]: any }) -> ()): () -> ()
	callbackCounter += 1
	local key = callbackCounter
	endedCallbacks[key] = callback
	return function()
		endedCallbacks[key] = nil
	end
end

local function cleanupRun(run: Run)
	if (run :: any)._cleaned then
		return
	end
	(run :: any)._cleaned = true
	for player in run.players do
		CrewService.RemovePlayer(run, player)
	end
	RunUtil.Unregister(run)
	run.cleaner:Destroy()
end

function RunManager.EndRun(runId: string, victory: boolean, reason: string?): boolean
	local run = RunUtil.GetRun(runId)
	if not run or run.ended then
		return false
	end
	if victory then
		RunUtil.AddOrnaments(run, RunUtil.Payout(run, ExpressConfig.SafeZones.VictoryOrnaments))
	end
	run.ended = true
	run.victory = victory
	local distanceKm = math.floor(math.clamp(run.train:FrontZ(), 0, ExpressConfig.Track.FinishZ) / 10) / 100
	local summary = BetaRunReport.Build(run)
	summary.victory = victory
	summary.distanceKm = distanceKm
	summary.kidsRescued = run.kidsRescued
	summary.ornamentsEarned = run.ornaments
	summary.presentsDelivered = run.presentsDelivered
	summary.housesCompleted = run.housesCompleted
	summary.enemiesKilled = run.enemiesKilled
	summary.candyBonds =
		math.max((run :: any).candyBonds or 0, (run.folder:GetAttribute("CandyBonds") :: number?) or 0)
	summary.bountiesCollected = (run :: any).bountiesCollected or 0
	local remote = ContractFallback.GetRemote("RunEnded")
	local finish = run.hooks.finish
	local playerList = {}
	for player in run.players do
		table.insert(playerList, player)
		-- With Core's settlement hook, Core sends RunEnded (with modifiers applied) and returns the crew to the lodge.
		if player.Parent == Players and not finish then
			local personal = table.clone(summary)
			personal.classId = run.players[player].className
			remote:FireClient(player, personal)
		end
	end
	local detail = table.clone(summary) :: { [string]: any }
	detail.players = playerList
	detail.reason = reason or (if victory then "Reached the North Pole Sanctuary." else "The run failed.")
	detail.jingleBucks = run.jingleBucks
	detail.enemiesKilled = run.enemiesKilled
	detail.difficulty = run.difficulty
	-- Per-player highlights for results screens and quests, keyed by user ID.
	local stats: { [number]: { [string]: any } } = {}
	for player, state in run.players do
		stats[player.UserId] = {
			className = state.className,
			kills = state.kills,
			rescues = state.rescues,
			revives = state.revives,
			deliveries = state.deliveries,
		}
	end
	detail.stats = stats
	for _, callback in endedCallbacks do
		task.spawn(function()
			local ok, message = pcall(function()
				callback(run.id, detail)
			end)
			if not ok then
				warn(`[RunManager] OnRunEnded callback failed: {message}`)
			end
		end)
	end
	local headline = if victory then "VICTORY! The Express reached the North Pole Sanctuary!" else "RUN OVER"
	RunUtil.Toast(run, `{headline} {detail.reason}`, if victory then "Good" else "Danger")
	run.folder:SetAttribute("Ended", true)
	run.folder:SetAttribute("Victory", victory)

	if next(run.players) == nil then
		cleanupRun(run)
	elseif finish then
		task.delay(SETTLE_DELAY, function()
			for _, player in playerList do
				if player.Parent == Players and run.players[player] then
					local ok, accepted = pcall(finish, player, table.clone(summary))
					if not ok or accepted ~= true then
						warn(
							`[RunManager] settlement rejected for {player.Name}: {if ok
								then accepted
								else "error"}`
						)
						remote:FireClient(player, summary) -- the client still learns how the run ended
					end
				end
			end
			cleanupRun(run)
		end)
	else
		task.delay(END_CLEANUP_DELAY, cleanupRun, run)
	end
	return true
end

local function onTrainControl(player: Player, payload: any)
	if type(payload) ~= "table" or type(payload.action) ~= "string" then
		return
	end
	local run = RunUtil.GetRunForPlayer(player)
	if not run or not allow(player, "TrainControl", 6) then
		return
	end
	local action = payload.action
	local value = payload.value
	if action == "BuyExtraCar" then
		-- Buying works from anywhere (the HUD button); the crew pays from the shared Jingle Bucks wallet.
		run.extraCars:Attach(
			if type(value) == "string" then value else "PassengerCar",
			{ charge = true, player = player }
		)
		return
	end
	if not RunUtil.IsUp(run, player) then
		return
	end
	local root = RunUtil.GetRoot(player)
	if action == "Drive" then
		-- Only whoever sits in the driver's seat drives (playtest: no more aiming at levers on a moving sleigh).
		local humanoid = RunUtil.GetHumanoid(player)
		local seat = humanoid and humanoid.SeatPart
		if
			not seat
			or seat.Name ~= "DriverSeat"
			or not seat:IsDescendantOf(run.train:GetLocomotive())
			or type(value) ~= "number"
			or not (value >= -1 and value <= 1)
		then
			return
		end
		run.train:Drive(value, payload.brake == true)
		return
	end
	if action == "Crouch" then
		CrewService.SetCrouch(run, player, value == true)
		return
	end
	if action == "TurretFire" then
		if typeof(value) == "Vector3" and run.turrets then
			run.turrets:ManualFire(player, value)
		end
		return
	end
	if action == "Throttle" or action == "Headlight" then
		if not root or not run.train:GetCarAtPosition(root.Position, 30) then
			RunUtil.ToastTo(player, "Get aboard the train to drive it!", "Warning")
			return
		end
		if action == "Throttle" then
			if type(value) == "number" and not (value >= -1 and value <= 1) then
				return
			end
			run.train:SetThrottle(value, player)
		else
			run.train:SetHeadlight(if type(value) == "boolean" then value else not run.train.headlightOn)
		end
	elseif action == "Horn" then
		run.train:Horn(player)
	end
end

local function onRescueAction(player: Player, payload: any)
	if type(payload) ~= "table" or type(payload.action) ~= "string" then
		return
	end
	if not ContractFallback.RescueActions[payload.action] then
		return
	end
	local run = RunUtil.GetRunForPlayer(player)
	if not run or not run.passengers or not allow(player, "RescueAction", 4) then
		return
	end
	local npc = payload.npc
	if typeof(npc) ~= "Instance" or not npc:IsA("Model") then
		return
	end
	if payload.action == "BoardPassenger" then
		run.passengers:Board(player, npc)
	else
		run.passengers:Kick(player, npc)
	end
end

function RunManager.Init(_self: any, _systems: any) end

-- Connects the shared remotes once. Safe to call repeatedly (StartRun calls it too).
function RunManager.Start(_self: any?)
	if started then
		return
	end
	started = true
	local remotes = ContractFallback.GetRemotes()
	ContractFallback.GetFxRemote()
	ExtraCarManager.RegisterCars()
	CombatService.Start()
	ItemDragService.Start()
	DebugCommands.EndRun = RunManager.EndRun
	local debugOk, debugError = pcall(function()
		DebugCommands.Start()
	end)
	if not debugOk then
		warn(`[RunManager] debug commands unavailable: {debugError}`)
	end
	globalCleaner:Connect(remotes.TrainControl.OnServerEvent, onTrainControl)
	globalCleaner:Connect(remotes.RescueAction.OnServerEvent, onRescueAction)
	globalCleaner:Connect(Players.PlayerRemoving, function(player: Player)
		RunManager.RemovePlayer(player)
		rateBuckets[player] = nil
	end)
end

function RunManager.Destroy(_self: any?)
	for _, run in RunUtil.AllRuns() do
		if not run.ended then
			RunManager.EndRun(run.id, false, "Server shutting down.")
		end
		cleanupRun(run)
	end
	globalCleaner:Destroy()
	globalCleaner = Cleaner.new()
	table.clear(rateBuckets)
	ItemDragService.Stop()
	CombatService.Stop()
	started = false
end

return RunManager
