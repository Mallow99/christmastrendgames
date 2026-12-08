--!strict
-- Safe Stops: the stations at the end of legs 1-5 (8 / 18 / 28 / 40 / 50 km), two extra stops near 4 and 55 km,
-- and the North Pole Sanctuary at 60 km. Leg-end stations are named and dressed after the leg variant the run
-- rolled (ExpressConfig.StationThemes).
--
-- A Safe Stop (World/SafeStopBuilder) is safe because of its palisades and its eight Station Guards, not because of
-- magic: enemies never spawn inside SafeRadius, but they may walk in, and the guards shoot them. It has a platform
-- on each side of the line. Store side (+X):
--   * General Store: real goods on display to buy cars, fuel, ammo, medkits, weapons and shutters.
--   * Sell Counter (inside the store): loot left on its pad is sold for Jingle Bucks.
--   * Infirmary: the crew respawns here; heal to full for a fee.
--   * Kid Delivery Zone (platform): while the train is docked, every rescued passenger aboard is delivered.
--   * Workshop Presents (platform): a free sack of presents, restocked every time the train docks.
-- Workshop side (-X): Repair Yard (full sleigh repair for a fee, Repair Planks), Coal Bunker, Hiring and Quest Boards.
-- Docking (locomotive stopped alongside the platform) also repairs half the damage and heals the crew on the first
-- visit, and respawns anyone eliminated since the last station.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KeeperDialogue = require(ReplicatedStorage.Contracts.KeeperDialogue)
local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local NpcDialogue = require(ReplicatedStorage.Contracts.NpcDialogue)
local NpcSpeech = require(script.Parent.Parent.Gameplay.NpcSpeech)
local CrewService = require(script.Parent.Parent.Gameplay.CrewService)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local ItemFactory = require(script.Parent.Parent.Gameplay.ItemFactory)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)
local SafeStopBuilder = require(script.Parent.SafeStopBuilder)
local TurretService = require(script.Parent.Parent.Gameplay.TurretService)

local Palette = BuildUtil.Palette
local ZoneConfig = ExpressConfig.SafeZones

local SafeZoneService = {}
SafeZoneService.__index = SafeZoneService

-- Set by CombatService so the shop can hand out weapon tools without a require cycle.
SafeZoneService.Hooks = {
	GiveTool = nil :: ((RunUtil.Run, Player, string) -> boolean)?,
}

export type ShopEntry = {
	key: string,
	label: string,
	kind: string, -- "Car" | "Item" | "Tool"
	cost: number,
	itemId: string?, -- the item spawned, when it differs from `key`
	count: number?, -- how many spawn (default 1)
}

SafeZoneService.ShopEntries = {
	{
		key = "PassengerCar",
		label = "Extra Passenger Car (+4 seats)",
		kind = "Car",
		cost = ExpressConfig.Shop.PassengerCar,
	},
	{
		key = "ArmoredFlatbed",
		label = "Armored Turret Flatbed",
		kind = "Car",
		cost = ExpressConfig.Shop.ArmoredFlatbed,
	},
	{ key = "Coal", label = "Coal Sack", kind = "Item", cost = ExpressConfig.Shop.Coal },
	{
		key = "PresentSack",
		label = "Present Sack (x3)",
		kind = "Item",
		cost = ExpressConfig.Shop.PresentSack,
		itemId = "Present",
		count = 3,
	},
	{ key = "AmmoBox", label = "Ammo Box", kind = "Item", cost = ExpressConfig.Shop.AmmoBox },
	{ key = "Medkit", label = "Candy Medkit", kind = "Item", cost = ExpressConfig.Shop.Medkit },
	{
		key = "SnowballTurret",
		label = "Snowball Turret",
		kind = "Tool",
		cost = ExpressConfig.Shop.SnowballTurret,
	},
	{
		key = "CandyCaneRifle",
		label = "Candy-Cane Rifle",
		kind = "Tool",
		cost = ExpressConfig.Shop.CandyCaneRifle,
	},
	{
		key = "PresentCannon",
		label = "Present Cannon (lobs cargo down chimneys)",
		kind = "Tool",
		cost = ExpressConfig.Shop.PresentCannon,
	},
	{
		key = "IcicleShotgun",
		label = "Icicle Shotgun",
		kind = "Tool",
		cost = ExpressConfig.Shop.IcicleShotgun,
	},
	{
		key = "PresentBomb",
		label = "Present Bombs (x3)",
		kind = "Tool",
		cost = ExpressConfig.Shop.PresentBomb,
	},
	{
		key = "SteelShutter",
		label = "Steel Shutter Kit",
		kind = "Item",
		cost = ExpressConfig.Shop.SteelShutter,
	},
	{ key = "RepairPlanks", label = "Repair Planks", kind = "Item", cost = ExpressConfig.Shop.RepairPlanks },
} :: { ShopEntry }

export type Station = {
	index: number,
	name: string,
	theme: string,
	hires: { string }, -- hired hands on this station's Hiring Board (RouteGenerator)
	z: number,
	isSanctuary: boolean,
	model: Model?,
	sellRegion: CFrame?,
	deliveryCFrame: CFrame?,
	spawnCFrame: CFrame,
	docked: boolean,
	visited: boolean,
	-- Workshop Presents: the sack is full when `presentsReady`; it refills on a dock once RestockCooldown has passed
	-- since it was last unloaded (os.clock).
	presentsReady: boolean,
	presentsTakenAt: number,
	pile: BasePart?,
	pileOrigin: CFrame?,
	pilePrompt: ProximityPrompt?,
	outfitterOrigin: CFrame?, -- the Outfitter counter's floor point inside the Armory, once built
	guards: { SafeStopBuilder.Guard },
}

type StationListener = (Station, Model, CFrame) -> () -- station, model, platform-back anchor
type DockListener = (Station, boolean) -> () -- station, first visit

type Fields = {
	run: RunUtil.Run,
	stations: { Station },
	builtListeners: { StationListener },
	dockListeners: { DockListener },
	dockedStation: Station?,
	lastPurchase: { [Player]: number },
	lastTalk: { [Player]: number },
	talkStep: { [Player]: { [string]: number } }, -- next line per keeper (by service)
	guardShots: number, -- shots the Station Guards have fired this run (tests, stats)
	OnVictory: (() -> ())?,
	victoryClaimed: boolean,
	sellPads: { CFrame }, -- sell pads outside the stations (the starting depot's)
}

export type SafeZoneService = typeof(setmetatable({} :: Fields, SafeZoneService))

local Layout = SafeStopBuilder.Layout
local PLATFORM_X = Layout.platformX -- platform centre, lane-relative (+X side); inner edge clears the 14-wide train
local PLATFORM_WIDTH = Layout.platformWidth
local PLATFORM_HEIGHT = Layout.platformHeight -- matches the car floor height

function SafeZoneService.new(run: RunUtil.Run): SafeZoneService
	local self = setmetatable(
		{
			run = run,
			stations = {},
			dockedStation = nil,
			lastPurchase = {},
			lastTalk = {},
			talkStep = {},
			guardShots = 0,
			builtListeners = {},
			dockListeners = {},
			OnVictory = nil,
			victoryClaimed = false,
			sellPads = {},
		} :: Fields,
		SafeZoneService
	)
	local world = run.world
	for index, config in ZoneConfig.Stations do
		local planned = run.route.stations[index]
		local station: Station = {
			index = index,
			name = if planned then planned.name else config.Name,
			theme = if planned then planned.theme else "Junction",
			hires = if planned then planned.hires else {},
			z = config.Z,
			isSanctuary = false,
			model = nil,
			sellRegion = nil,
			deliveryCFrame = nil,
			spawnCFrame = CFrame.new(run.laneX + PLATFORM_X, PLATFORM_HEIGHT, config.Z),
			docked = false,
			visited = false,
			presentsReady = true,
			presentsTakenAt = -math.huge,
			guards = {},
		}
		table.insert(self.stations, station)
		-- The compound spans both sides of the line (store side +X, workshop side -X).
		local fp = Layout.footprint
		world:AddFeature("SafeZone", config.Z, 0, { stationIndex = index }, {
			xMin = fp.xMin,
			xMax = fp.xMax,
			zMin = config.Z + fp.zMin,
			zMax = config.Z + fp.zMax,
		}, true)
	end
	local finish = ExpressConfig.Track.FinishZ
	local sanctuary: Station = {
		index = #self.stations + 1,
		name = ZoneConfig.SanctuaryName,
		theme = "Junction",
		hires = {},
		z = finish,
		isSanctuary = true,
		model = nil,
		sellRegion = nil,
		deliveryCFrame = nil,
		spawnCFrame = CFrame.new(run.laneX + PLATFORM_X, PLATFORM_HEIGHT, finish + 40),
		docked = false,
		visited = false,
		presentsReady = true,
		presentsTakenAt = -math.huge,
		guards = {},
	}
	table.insert(self.stations, sanctuary)
	world:AddFeature("Sanctuary", finish, 0, { stationIndex = sanctuary.index }, {
		xMin = -90,
		xMax = 90,
		zMin = ExpressConfig.Bosses.Krampus.GateZ - 60,
		zMax = finish + 260,
	}, true)

	local function forget(feature: any)
		local station = self.stations[feature.data.stationIndex]
		station.model = nil
		station.sellRegion = nil
		station.guards = {}
		station.pile = nil
		station.pilePrompt = nil
	end
	-- Static calls: the strict `self` type of a half-built service doesn't list the methods defined further down.
	world:RegisterHandler("SafeZone", {
		Spawn = function(feature)
			return SafeZoneService._buildStation(self, self.stations[feature.data.stationIndex])
		end,
		Despawn = forget,
	})
	world:RegisterHandler("Sanctuary", {
		Spawn = function(feature)
			return SafeZoneService._buildSanctuary(self, self.stations[feature.data.stationIndex])
		end,
		Despawn = forget,
	})
	return self
end

-- Called whenever a station model is (re)built: other services hang their boards on it.
function SafeZoneService.OnStationBuilt(self: SafeZoneService, listener: StationListener)
	table.insert(self.builtListeners, listener)
end

-- Called whenever the train docks at a station (with `firstVisit`).
function SafeZoneService.OnDocked(self: SafeZoneService, listener: DockListener)
	table.insert(self.dockListeners, listener)
end

function SafeZoneService.GetStations(self: SafeZoneService): { Station }
	return self.stations
end

function SafeZoneService.GetDockedStation(self: SafeZoneService): Station?
	return self.dockedStation
end

function SafeZoneService.IsSafe(self: SafeZoneService, position: Vector3): boolean
	if math.abs(position.X - self.run.laneX) > ZoneConfig.SafeRadius + 80 then
		return false
	end
	for _, station in self.stations do
		if station.isSanctuary then
			if self.run.bossesDefeated.Krampus and position.Z > ExpressConfig.Bosses.Krampus.GateZ then
				return true
			end
		elseif math.abs(position.Z - station.z) <= ZoneConfig.SafeRadius then
			return true
		end
	end
	return false
end

function SafeZoneService.IsSafeZoneNearby(self: SafeZoneService, z: number, distance: number): boolean
	for _, station in self.stations do
		local delta = station.z - z
		if math.abs(delta) <= ZoneConfig.StationHalfLength or (delta > 0 and delta <= distance) then
			return true
		end
	end
	return false
end

local function station_piece(
	model: Model,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	return BuildUtil.Static(model, name, size, cf, color, material, options)
end

local function christmasTree(model: Model, base: Vector3, scale: number)
	station_piece(
		model,
		"TreeTrunk",
		Vector3.new(1.6, 4, 1.6) * scale,
		CFrame.new(base + Vector3.new(0, 2 * scale, 0)),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	local y = 3 * scale
	for tier = 1, 4 do
		local width = (10 - tier * 2) * scale
		station_piece(
			model,
			"TreeTier",
			Vector3.new(width, 3.4 * scale, width),
			CFrame.new(base + Vector3.new(0, y + 1.7 * scale, 0)) * CFrame.Angles(0, tier * math.pi / 4, 0),
			Palette.Pine,
			Enum.Material.Grass
		)
		for bauble = 1, 4 do
			local angle = bauble * math.pi / 2 + tier
			local radius = width / 2
			local ball = station_piece(
				model,
				"Bauble",
				Vector3.new(0.9, 0.9, 0.9) * scale,
				CFrame.new(
					base + Vector3.new(math.cos(angle) * radius, y + 0.6 * scale, math.sin(angle) * radius)
				),
				if (bauble + tier) % 2 == 0 then Palette.Red else Palette.Gold,
				Enum.Material.Neon,
				{ Shape = Enum.PartType.Ball, CanCollide = false }
			)
			ball.CastShadow = false
		end
		y += 2.6 * scale
	end
	local star = station_piece(
		model,
		"Star",
		Vector3.new(1.6, 1.6, 1.6) * scale,
		CFrame.new(base + Vector3.new(0, y + 1.4 * scale, 0)) * CFrame.Angles(0, 0, math.pi / 4),
		Palette.Gold,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	BuildUtil.PointLight(star, Palette.Gold, 3, 30)
end

function SafeZoneService._buildStation(self: SafeZoneService, station: Station): Instance
	local run = self.run
	local laneX = run.laneX
	local z = station.z
	local theme = ExpressConfig.StationThemes[station.theme] or ExpressConfig.StationThemes.Junction
	local items: { SafeStopBuilder.ShopItem } = {}
	for _, entry in SafeZoneService.ShopEntries do
		table.insert(items, SafeZoneService.ShopItemOf(entry))
	end
	local layout = SafeStopBuilder.Build(CFrame.new(laneX, ExpressConfig.Track.GroundY, z), {
		name = station.name,
		theme = theme,
		items = items,
		healCost = ZoneConfig.HealCost,
		repairCost = ZoneConfig.RepairCost,
		rng = Random.new(run.seed + station.index * 31),
	})
	local model = layout.model
	model.Name = `Station_{station.index}`
	model:SetAttribute("StationTheme", station.theme)
	model.Parent = run.world:GetFeatureFolder()

	local byKey: { [string]: ShopEntry } = {}
	for _, entry in SafeZoneService.ShopEntries do
		byKey[entry.key] = entry
	end
	for _, prompt in layout.shopPrompts do
		local entry = byKey[prompt:GetAttribute("ShopKey") :: string]
		if entry then
			prompt.Triggered:Connect(function(player: Player)
				self:Purchase(player, entry)
			end)
		end
	end
	for service, npc in layout.keepers do
		local talk = npc:FindFirstChild("TalkPrompt", true)
		if talk and talk:IsA("ProximityPrompt") then
			talk.Triggered:Connect(function(player: Player)
				self:Talk(player, service, npc)
			end)
		end
	end
	layout.healPrompt.Triggered:Connect(function(player: Player)
		self:Heal(player)
	end)
	layout.repairPrompt.Triggered:Connect(function(player: Player)
		self:RepairSleigh(player)
	end)
	self:_buildPresentPile(model, station, layout.pileOrigin)

	station.model = model
	station.guards = layout.guards
	station.sellRegion = layout.sellPad.CFrame * CFrame.new(0, 2.5, 0)
	station.deliveryCFrame = layout.deliveryPad.CFrame
	station.spawnCFrame = layout.spawnCFrame
	station.outfitterOrigin = layout.outfitterOrigin
	-- Boards (Hiring, Quests) stand along the back edge of the platform, facing the track.
	for _, listener in self.builtListeners do
		local ok, message = pcall(function()
			listener(station, model, layout.boardAnchor)
		end)
		if not ok then
			warn(`[SafeZoneService] station listener failed: {message}`)
		end
	end
	return model
end

-- Santa's workshop sends a sack of presents down the line: free, carried aboard by hand, and refilled every time
-- the train docks here again (playtest 1: it restocked once per stop and kept a dead prompt). An empty sack says
-- when it comes back instead of offering nothing.
local PILE_FULL = Vector3.new(4, 3, 4)
local PILE_EMPTY = Vector3.new(4, 1.1, 4)

function SafeZoneService._buildPresentPile(
	self: SafeZoneService,
	model: Model,
	station: Station,
	origin: CFrame
)
	local sack = station_piece(
		model,
		"PresentPile",
		PILE_FULL,
		origin * CFrame.new(0, PILE_FULL.Y / 2, 0),
		Palette.Red,
		Enum.Material.Fabric
	)
	BuildUtil.Billboard(sack, "Workshop Presents", 3, Palette.Gold, 120)
	station.pile = sack
	station.pileOrigin = origin
	station.pilePrompt = nil
	self:_refreshPile(station)
end

-- Shows the sack full (with its prompt) or empty (flat, "Restocks when you return").
function SafeZoneService._refreshPile(self: SafeZoneService, station: Station)
	local sack = station.pile
	local origin = station.pileOrigin
	if not sack or not sack.Parent or not origin then
		return
	end
	local ready = station.presentsReady
	local size = if ready then PILE_FULL else PILE_EMPTY
	sack.Size = size
	sack.CFrame = origin * CFrame.new(0, size.Y / 2, 0)
	local label = sack:FindFirstChild("Label")
	local text = label and label:FindFirstChild("Text")
	if text and text:IsA("TextLabel") then
		text.Text = if ready then "Workshop Presents" else "Restocks when you return"
		text.TextColor3 = if ready then Palette.Gold else Palette.White
	end
	if label and label:IsA("BillboardGui") then
		label.StudsOffsetWorldSpace = Vector3.new(0, size.Y / 2 + 1.5, 0)
	end
	local prompt = station.pilePrompt
	if ready and not (prompt and prompt.Parent) then
		local fresh = BuildUtil.Prompt(
			sack,
			`Unload {ExpressConfig.Presents.RestockCount} presents`,
			"Workshop Presents",
			0.5,
			Enum.KeyCode.E,
			10
		)
		fresh.Name = "PresentPrompt"
		fresh.Triggered:Connect(function(player: Player)
			self:UnloadPresents(player, station)
		end)
		station.pilePrompt = fresh
	elseif not ready and prompt then
		prompt:Destroy()
		station.pilePrompt = nil
	end
end

function SafeZoneService.UnloadPresents(self: SafeZoneService, player: Player, station: Station): boolean
	local run = self.run
	local origin = station.pileOrigin
	if
		not station.presentsReady
		or not origin
		or RunUtil.GetRunForPlayer(player) ~= run
		or not RunUtil.IsUp(run, player)
	then
		return false
	end
	station.presentsReady = false
	station.presentsTakenAt = os.clock()
	local count = ExpressConfig.Presents.RestockCount
	for index = 1, count do
		ItemFactory.Spawn(
			run,
			"Present",
			origin * CFrame.new(-3 + (index - 1) * 2.4, 1.2, -4) * CFrame.Angles(0, index, 0)
		)
	end
	RunUtil.Toast(run, `The workshop sent {count} presents! Load them aboard.`, "Good")
	self:_refreshPile(station)
	return true
end

-- Every dock refills an empty sack, unless it was emptied moments ago (stopping and starting again at the same
-- platform is not a new visit).
function SafeZoneService._restockPresents(self: SafeZoneService, station: Station, firstVisit: boolean)
	if
		station.presentsReady
		or os.clock() - station.presentsTakenAt < ExpressConfig.Presents.RestockCooldown
	then
		return
	end
	station.presentsReady = true
	self:_refreshPile(station)
	if not firstVisit then
		RunUtil.Toast(self.run, `{station.name}: the workshop restocked the present sack.`, "Good")
	end
end

local function canBuy(self: SafeZoneService, player: Player): boolean
	local run = self.run
	if RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player) then
		return false
	end
	local now = os.clock()
	if now - (self.lastPurchase[player] or -math.huge) < 0.6 then
		return false
	end
	self.lastPurchase[player] = now
	return true
end

-- What the General Store shows for an entry (SafeStopBuilder builds the display from it).
function SafeZoneService.ShopItemOf(entry: ShopEntry): SafeStopBuilder.ShopItem
	return {
		key = entry.key,
		label = entry.label,
		price = SafeZoneService.PriceOf(entry),
		kind = entry.kind,
		itemId = entry.itemId,
		count = entry.count,
	}
end

-- Prices are read at use time so a host (Core) can override ExpressConfig.Shop / Cars after this module loads.
function SafeZoneService.PriceOf(entry: ShopEntry): number
	if entry.kind == "Car" then
		local car = ExpressConfig.Cars[entry.key]
		return if car then car.Cost else entry.cost
	end
	return ExpressConfig.Shop[entry.key] or entry.cost
end

function SafeZoneService.Purchase(self: SafeZoneService, player: Player, entry: ShopEntry): boolean
	local run = self.run
	-- Hired hands (Quartermaster Bertie) discount shop items; cars are charged by ExtraCarManager at list price.
	local cost = math.floor(SafeZoneService.PriceOf(entry) * RunUtil.Modifier(run, "ShopPrice") + 0.5)
	if not canBuy(self, player) then
		return false
	end
	if entry.kind == "Car" then
		return run.extraCars:Attach(entry.key, { charge = true, player = player })
	end
	if run.jingleBucks < cost then
		RunUtil.ToastTo(player, `Not enough Jingle Bucks ({run.jingleBucks}/{cost}).`, "Warning")
		return false
	end
	if entry.kind == "Tool" then
		local giveTool = SafeZoneService.Hooks.GiveTool
		if not giveTool then
			return false
		end
		if not RunUtil.SpendBucks(run, cost) then
			return false
		end
		if not giveTool(run, player, entry.key) then
			RunUtil.AddBucks(run, cost) -- refund
			return false
		end
	else
		if not RunUtil.SpendBucks(run, cost) then
			return false
		end
		local root = RunUtil.GetRoot(player)
		local spawnAt = if root then root.CFrame * CFrame.new(0, 1, -4) else self.stations[1].spawnCFrame
		for index = 1, entry.count or 1 do
			ItemFactory.Spawn(
				run,
				entry.itemId or entry.key,
				CFrame.new(spawnAt.Position + Vector3.new((index - 1) * 2.4, 0, 0))
			)
		end
	end
	RunUtil.ToastTo(player, `Bought {entry.label} for {cost} Jingle Bucks.`, "Good")
	return true
end

-- A keeper says their next line (Contracts/KeeperDialogue): the Lines in turn, then their Service, then again
-- from the top. The player gets it as a toast; everyone nearby sees it in a bubble over the keeper's head.
function SafeZoneService.Talk(self: SafeZoneService, player: Player, service: string, npc: Model?): string?
	local run = self.run
	local dialogue = KeeperDialogue[service]
	if not dialogue or RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player) then
		return nil
	end
	local now = os.clock()
	if now - (self.lastTalk[player] or -math.huge) < 0.4 then
		return nil
	end
	self.lastTalk[player] = now
	local steps = self.talkStep[player] or {}
	self.talkStep[player] = steps
	local step = steps[service] or 1
	local line = if step <= #dialogue.Lines then dialogue.Lines[step] else dialogue.Service
	-- The first line of a conversation notices what's going on: the dark, a hungry stove, a hurt player.
	if step == 1 then
		local humanoid = RunUtil.GetHumanoid(player)
		local key: string = service
		local hurt = humanoid ~= nil and humanoid.Health < humanoid.MaxHealth * 0.5 and key ~= "Infirmary"
		local lowFuel = run.train:GetFuelPercent() < 25 and (key == "Coal" or key == "Repair")
		local night = run.dayNight ~= nil and run.dayNight:IsNight() and key == "Armory"
		local context = if hurt
			then NpcDialogue.KeeperContext.Hurt
			elseif lowFuel then NpcDialogue.KeeperContext.LowFuel
			elseif night then NpcDialogue.KeeperContext.Night
			else nil
		line = NpcSpeech.Pick(context, run.rng) or line
	end
	steps[service] = if step > #dialogue.Lines then 1 else step + 1
	RunUtil.ToastTo(player, `{dialogue.Name}: "{line}"`, "Info")
	NpcSpeech.Say(npc, line)
	return line
end

-- Infirmary: heal the player to full for ZoneConfig.HealCost.
function SafeZoneService.Heal(self: SafeZoneService, player: Player): boolean
	local run = self.run
	if not canBuy(self, player) then
		return false
	end
	local humanoid = RunUtil.GetHumanoid(player)
	if not humanoid or humanoid.Health >= humanoid.MaxHealth then
		RunUtil.ToastTo(player, "Nurse Ivy: you're already in one piece!", "Info")
		return false
	end
	local cost = ZoneConfig.HealCost
	if not RunUtil.SpendBucks(run, cost) then
		RunUtil.ToastTo(player, `Not enough Jingle Bucks ({run.jingleBucks}/{cost}).`, "Warning")
		return false
	end
	CrewService.Heal(run, player, humanoid.MaxHealth)
	RunUtil.ToastTo(player, `Patched up for {cost} Jingle Bucks.`, "Good")
	return true
end

-- Repair Yard: every car back to full health for ZoneConfig.RepairCost.
function SafeZoneService.RepairSleigh(self: SafeZoneService, player: Player): boolean
	local run = self.run
	if not canBuy(self, player) then
		return false
	end
	local damaged = false
	for _, car in run.train:GetCars() do
		local health = car:GetAttribute("Health")
		local maxHealth = car:GetAttribute("MaxHealth")
		if type(health) == "number" and type(maxHealth) == "number" and health < maxHealth then
			damaged = true
		end
	end
	if not damaged then
		RunUtil.ToastTo(player, "Mechanic Bolt: the sleigh's in fine shape.", "Info")
		return false
	end
	local cost = ZoneConfig.RepairCost
	if not RunUtil.SpendBucks(run, cost) then
		RunUtil.ToastTo(player, `Not enough Jingle Bucks ({run.jingleBucks}/{cost}).`, "Warning")
		return false
	end
	run.train:RepairAll(1)
	RunUtil.Toast(run, `{player.DisplayName} paid {cost} Jingle Bucks: the sleigh is good as new.`, "Good")
	return true
end

-- Station Guards: each one fires at the nearest enemy in range, like a deployed Snowball Turret. They only ever
-- look at enemies, so they never shoot a player, and nothing can hurt them.
function SafeZoneService._stepGuards(self: SafeZoneService, station: Station, dt: number)
	local run = self.run
	local config = ZoneConfig.Guards
	for _, guard in station.guards do
		guard.cooldown -= dt
		if guard.cooldown > 0 then
			continue
		end
		local target, targetPart = TurretService.Acquire(run, guard.eye, config.Range, station.model)
		if target and targetPart then
			guard.cooldown = config.FireInterval
			local aim = targetPart.Position
			local root = guard.root.Position
			guard.model:PivotTo(CFrame.lookAt(root, Vector3.new(aim.X, root.Y, aim.Z)))
			TurretService.Fire(run, guard.eye, target, targetPart, config.Damage, nil, "StationGuard")
			self.guardShots += 1
		else
			guard.cooldown = 0.3
		end
	end
end

function SafeZoneService._buildSanctuary(self: SafeZoneService, station: Station): Instance
	local run = self.run
	local laneX = run.laneX
	local finish = station.z
	local gateZ = ExpressConfig.Bosses.Krampus.GateZ
	local model = BuildUtil.Model("NorthPoleSanctuary", run.world:GetFeatureFolder())
	model:SetAttribute("SafeZone", true)

	-- Fortified walls on both sides from the gate to beyond the buffer stop.
	local wallLength = finish + 260 - gateZ
	for _, side in { -1, 1 } do
		station_piece(
			model,
			"SanctuaryWall",
			Vector3.new(4, 22, wallLength),
			CFrame.new(laneX + side * 70, 11, gateZ + wallLength / 2),
			Palette.Ice,
			Enum.Material.Ice
		)
		station_piece(
			model,
			"GateTower",
			Vector3.new(14, 34, 14),
			CFrame.new(laneX + side * 14, 17, gateZ),
			Palette.Ice,
			Enum.Material.Glacier
		)
		station_piece(
			model,
			"GateWall",
			Vector3.new(50, 22, 4),
			CFrame.new(laneX + side * 45, 11, gateZ),
			Palette.Ice,
			Enum.Material.Ice
		)
		-- Voxel battlements: merlons on each tower's corners and along the gate wall, all snow-capped ice.
		local merlon = { CanQuery = false }
		for _, mx in { -5.5, 5.5 } do
			for _, mz in { -5.5, 5.5 } do
				station_piece(
					model,
					"Merlon",
					Vector3.new(3, 3, 3),
					CFrame.new(laneX + side * 14 + mx, 35.5, gateZ + mz),
					Palette.Snow,
					Enum.Material.Glacier,
					merlon
				)
			end
		end
		for mx = 23, 68, 5 do
			station_piece(
				model,
				"Merlon",
				Vector3.new(2.5, 2.5, 4),
				CFrame.new(laneX + side * mx, 23.25, gateZ),
				Palette.Snow,
				Enum.Material.Glacier,
				merlon
			)
		end
		-- Brass band around each tower at wall height.
		station_piece(
			model,
			"TowerBand",
			Vector3.new(14.6, 1.2, 14.6),
			CFrame.new(laneX + side * 14, 22.6, gateZ),
			Palette.Gold,
			Enum.Material.Metal,
			{ CanCollide = false, CanQuery = false }
		)
	end
	local arch = station_piece(
		model,
		"GateArch",
		Vector3.new(16, 6, 6),
		CFrame.new(laneX, 31, gateZ),
		Palette.DeepRed,
		Enum.Material.Brick
	)
	BuildUtil.Sign(arch, "NORTH POLE SANCTUARY", Enum.NormalId.Front, Palette.Gold)
	local sign = station_piece(
		model,
		"SanctuarySign",
		Vector3.new(30, 6, 1),
		CFrame.new(laneX, 40, gateZ - 2),
		Palette.DeepGreen,
		Enum.Material.Wood,
		{
			CanCollide = false,
		}
	)
	BuildUtil.Sign(
		sign,
		"NORTH POLE SANCTUARY — LAST LIGHT OF CHRISTMAS",
		Enum.NormalId.Front,
		Palette.Gold
	)

	-- Arrival platform and plaza.
	station_piece(
		model,
		"Platform",
		Vector3.new(PLATFORM_WIDTH, PLATFORM_HEIGHT, 240),
		CFrame.new(laneX + PLATFORM_X, PLATFORM_HEIGHT / 2, finish),
		Palette.Stone,
		Enum.Material.Concrete
	)
	station_piece(
		model,
		"Plaza",
		Vector3.new(60, 1, 160),
		CFrame.new(laneX - 38, 0.5, finish + 20),
		Palette.Snow,
		Enum.Material.Snow
	)
	christmasTree(model, Vector3.new(laneX + 45, 0, finish + 60), 3.2)
	local beacon = station_piece(
		model,
		"Beacon",
		Vector3.new(4, 60, 4),
		CFrame.new(laneX - 40, 30, finish + 80),
		Palette.Gold,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	beacon.Transparency = 0.5
	BuildUtil.PointLight(beacon, Palette.Gold, 5, 60)
	station_piece(
		model,
		"BufferStop",
		Vector3.new(9, 4, 3),
		CFrame.new(laneX, 2, ExpressConfig.Track.EndZ + 6),
		Palette.Red,
		Enum.Material.Metal
	)
	local deliveryCF = CFrame.new(laneX + PLATFORM_X, PLATFORM_HEIGHT + 0.15, finish + 20)
	local pad = station_piece(
		model,
		"KidDeliveryZone",
		Vector3.new(16, 0.3, 30),
		deliveryCF,
		Palette.Gold,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	BuildUtil.Marker(pad, 14)
	station.deliveryCFrame = deliveryCF
	station.model = model
	return model
end

function SafeZoneService._stationForTrain(self: SafeZoneService): Station?
	local front = self.run.train:FrontZ()
	for _, station in self.stations do
		if station.isSanctuary then
			if front >= station.z - 10 then
				return station
			end
		elseif math.abs(front - station.z) <= ZoneConfig.StationHalfLength then
			return station
		end
	end
	return nil
end

function SafeZoneService._onDock(self: SafeZoneService, station: Station)
	local run = self.run
	station.docked = true
	self.dockedStation = station
	run.folder:SetAttribute("DockedStation", station.name)
	local firstVisit = not station.visited
	station.visited = true
	if firstVisit then
		RunUtil.Toast(
			run,
			`Docked at {station.name}! Safe Zone — drop off riders, restock presents, sell loot.`,
			"Good"
		)
		run.train:RepairAll(ZoneConfig.RepairFraction)
		CrewService.HealAll(run)
	end
	self:_restockPresents(station, firstVisit)
	CrewService.RespawnEliminated(run, station.spawnCFrame)
	for _, listener in self.dockListeners do
		local ok, message = pcall(function()
			listener(station, firstVisit)
		end)
		if not ok then
			warn(`[SafeZoneService] dock listener failed: {message}`)
		end
	end
end

function SafeZoneService._onUndock(self: SafeZoneService, station: Station)
	station.docked = false
	if self.dockedStation == station then
		self.dockedStation = nil
		self.run.folder:SetAttribute("DockedStation", nil)
	end
end

-- A sell pad outside the stations (the starting depot), centred on `region`; it sells exactly like a station's.
function SafeZoneService.AddSellPad(self: SafeZoneService, region: CFrame)
	table.insert(self.sellPads, region)
end

function SafeZoneService._sellItems(self: SafeZoneService, station: Station)
	local region = station.sellRegion
	if region then
		self:_sellAt(region)
	end
end

function SafeZoneService._sellAt(self: SafeZoneService, region: CFrame)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { self.run.itemsFolder }
	local parts = workspace:GetPartBoundsInBox(region, ZoneConfig.SellPadSize + Vector3.new(0, 5, 0), params)
	local total, count = 0, 0
	local bonus = 1
	for _, state in self.run.players do
		bonus = math.max(bonus, state.perks.SellBonus)
	end
	for _, part in parts do
		if part.Parent == self.run.itemsFolder and part:GetAttribute("HeldBy") == 0 then
			local value = part:GetAttribute("SellValue")
			if type(value) == "number" and value > 0 then
				total += value
				count += 1
				part:Destroy()
			end
		end
	end
	if count > 0 then
		local payout = RunUtil.Payout(self.run, total * bonus * RunUtil.Modifier(self.run, "Sell"))
		RunUtil.AddBucks(self.run, payout)
		RunUtil.Toast(self.run, `Sold {count} item(s) for {payout} Jingle Bucks!`, "Good")
		RunUtil.Fx(self.run, { kind = "Sold", position = region.Position, amount = payout })
	end
end

function SafeZoneService.Step(self: SafeZoneService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	local train = run.train
	local station = self:_stationForTrain()
	local stopped = train:IsStopped(ZoneConfig.DockMaxSpeed)
	local docked = self.dockedStation
	if docked and (docked ~= station or not stopped) then
		self:_onUndock(docked)
	end
	if station and stopped and not station.docked then
		self:_onDock(station)
	end

	for _, region in self.sellPads do
		self:_sellAt(region)
	end
	for _, candidate in self.stations do
		if candidate.model and candidate.model.Parent then
			if candidate.sellRegion then
				self:_sellItems(candidate)
			end
			if #candidate.guards > 0 then
				self:_stepGuards(candidate, dt)
			end
		end
	end

	local current = self.dockedStation
	if current and run.passengers then
		run.passengers:DeliverAll(current.deliveryCFrame or current.spawnCFrame, current.name, current.index)
	end

	if current and current.isSanctuary and not self.victoryClaimed then
		local krampusDown = run.bosses == nil or run.bossesDefeated.Krampus == true
		if krampusDown then
			self.victoryClaimed = true
			local onVictory = self.OnVictory
			if onVictory then
				task.delay(2, onVictory)
			end
		end
	end
end

function SafeZoneService.Destroy(self: SafeZoneService)
	table.clear(self.lastPurchase)
	table.clear(self.lastTalk)
	table.clear(self.talkStep)
	table.clear(self.builtListeners)
	table.clear(self.dockListeners)
	self.OnVictory = nil
end

return SafeZoneService
