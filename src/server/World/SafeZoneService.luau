--!strict
-- Safe Zone Stations at the end of legs 1-5 (8 / 18 / 28 / 40 / 50 km) and the North Pole Sanctuary at 60 km.
-- Each station is named and dressed after the leg variant the run rolled (ExpressConfig.StationThemes).
--
-- Each station has a platform beside the track with:
--   * Sell Pad: loot left on it is sold for Jingle Bucks.
--   * Kid Delivery Zone: while the train is docked, every rescued passenger aboard is delivered for payouts.
--   * Shop kiosk: buy Extra Passenger Cars, Armored Turret Flatbeds, fuel, ammo, medkits, turrets.
-- Docking (locomotive stopped alongside the platform) repairs the train, heals the crew and respawns anyone
-- who was eliminated since the last station. Enemies never spawn or linger inside a Safe Zone.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local CrewService = require(script.Parent.Parent.Gameplay.CrewService)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local ItemFactory = require(script.Parent.Parent.Gameplay.ItemFactory)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)
local StationDecor = require(script.Parent.StationDecor)

local NpcBuilder = require(script.Parent.Parent.Gameplay.NpcBuilder)
local AssetRegistry = require(game:GetService("ReplicatedStorage").AssetRegistry)
local VoxelRoof = require(script.Parent.VoxelRoof)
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
	restocked: boolean,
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
	OnVictory: (() -> ())?,
	victoryClaimed: boolean,
}

export type SafeZoneService = typeof(setmetatable({} :: Fields, SafeZoneService))

local PLATFORM_X = 19.5 -- platform centre, lane-relative (+X side); inner edge clears the 14-wide train
local PLATFORM_WIDTH = 22
local PLATFORM_HEIGHT = 3.9 -- matches the car floor height

function SafeZoneService.new(run: RunUtil.Run): SafeZoneService
	local self = setmetatable(
		{
			run = run,
			stations = {},
			dockedStation = nil,
			lastPurchase = {},
			builtListeners = {},
			dockListeners = {},
			OnVictory = nil,
			victoryClaimed = false,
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
			restocked = false,
		}
		table.insert(self.stations, station)
		world:AddFeature("SafeZone", config.Z, 1, { stationIndex = index }, {
			xMin = 5,
			xMax = 208, -- room for the theme's decor behind the station house
			zMin = config.Z - 168,
			zMax = config.Z + 168,
		}, true)
	end
	local finish = ExpressConfig.Track.FinishZ
	local sanctuary: Station = {
		index = #self.stations + 1,
		name = ZoneConfig.SanctuaryName,
		theme = "Junction",
		hires = table.clone(run.route.stations[#run.route.stations].hires),
		z = finish,
		isSanctuary = true,
		model = nil,
		sellRegion = nil,
		deliveryCFrame = nil,
		spawnCFrame = CFrame.new(run.laneX + PLATFORM_X, PLATFORM_HEIGHT, finish + 40),
		docked = false,
		visited = false,
		restocked = false,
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
	end
	world:RegisterHandler("SafeZone", {
		Spawn = function(feature)
			return self:_buildStation(self.stations[feature.data.stationIndex])
		end,
		Despawn = forget,
	})
	world:RegisterHandler("Sanctuary", {
		Spawn = function(feature)
			return self:_buildSanctuary(self.stations[feature.data.stationIndex])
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

local deco = table.freeze({ CanCollide = false, CanQuery = false })

local function platformSign(
	model: Model,
	origin: CFrame,
	name: string,
	label: string,
	width: number,
	color: Color3
)
	-- Local +Z faces the platform (-X in the station frame).
	local board = station_piece(
		model,
		name,
		Vector3.new(width, 2.4, 0.4),
		origin * CFrame.Angles(0, -math.pi / 2, 0),
		color,
		Enum.Material.Wood,
		deco
	)
	BuildUtil.Sign(board, label, Enum.NormalId.Back, Palette.Gold)
end

local function hall(model: Model, floor: CFrame, length: number, theme: ExpressConfig.StationTheme)
	station_piece(
		model,
		"HallFoundation",
		Vector3.new(25, PLATFORM_HEIGHT, length),
		floor * CFrame.new(12.5, -PLATFORM_HEIGHT / 2, 0),
		theme.Platform,
		theme.PlatformMaterial
	)
	station_piece(
		model,
		"HallBack",
		Vector3.new(1, 11, length),
		floor * CFrame.new(24.5, 5.5, 0),
		theme.House,
		theme.HouseMaterial
	)
	for _, side in { -1, 1 } do
		station_piece(
			model,
			"HallSide",
			Vector3.new(24, 11, 1),
			floor * CFrame.new(12, 5.5, side * (length / 2 - 0.5)),
			theme.House,
			theme.HouseMaterial
		)
		local lamp = station_piece(
			model,
			"Lamp",
			Vector3.new(1.2, 1.5, 1.2),
			floor * CFrame.new(1, 8.5, side * (length / 2 - 1.6)),
			theme.Lamp,
			Enum.Material.Neon,
			deco
		)
		BuildUtil.PointLight(lamp, theme.Lamp, 1.5, 24)
	end
	VoxelRoof.Build(
		model,
		floor * CFrame.new(12.5, 0, 0),
		{ width = 25, depth = length, base = 11, rise = 5, shingle = theme.Roof, gable = theme.House }
	)
end

function SafeZoneService._buildStation(self: SafeZoneService, station: Station): Model
	local run = self.run
	local base = CFrame.new(run.laneX, 0, station.z)
	local model = BuildUtil.Model(
		if station.isSanctuary then "NorthPoleSanctuary" else `Station_{station.index}`,
		run.world:GetFeatureFolder()
	)
	model:SetAttribute("SafeZone", true)
	model:SetAttribute("StationName", station.name)
	model:SetAttribute("StationTheme", station.theme)
	local theme = ExpressConfig.StationThemes[station.theme] or ExpressConfig.StationThemes.Junction
	local platform = base * CFrame.new(PLATFORM_X, PLATFORM_HEIGHT, 0)
	local back = platform * CFrame.new(PLATFORM_WIDTH / 2, 0, 0)
	local length = ZoneConfig.StationHalfLength * 2 - 40
	station_piece(
		model,
		"Platform",
		Vector3.new(PLATFORM_WIDTH, PLATFORM_HEIGHT, length),
		platform * CFrame.new(0, -PLATFORM_HEIGHT / 2, 0),
		theme.Platform,
		theme.PlatformMaterial
	)
	for _, side in { -1, 1 } do
		for i = 1, 4 do
			local height = PLATFORM_HEIGHT * (5 - i) / 5
			station_piece(
				model,
				"PlatformStep",
				Vector3.new(PLATFORM_WIDTH, height, 2),
				base * CFrame.new(PLATFORM_X, height / 2, side * (length / 2 + 2 * i - 1)),
				theme.Platform,
				theme.PlatformMaterial
			)
		end
	end
	local shop = back * CFrame.new(0, 0, 45)
	hall(model, shop, 56, theme)
	self:_buildShop(model, shop * CFrame.new(6, 0, 0))
	platformSign(
		model,
		shop * CFrame.new(-1.4, 12.3, 0),
		"NameBoard",
		station.name .. " · SUPPLY SHOP",
		36,
		theme.Canopy
	)
	local clinic = back * CFrame.new(0, 0, -28)
	hall(model, clinic, 24, theme)
	platformSign(
		model,
		clinic * CFrame.new(-1.4, 12.3, 0),
		"InfirmarySign",
		"INFIRMARY · CREW RECOVERY",
		22,
		theme.Canopy
	)
	for _, side in { -1, 1 } do
		station_piece(
			model,
			"RecoveryBed",
			Vector3.new(6, 2, 3),
			clinic * CFrame.new(17, 1, side * 8),
			Palette.White,
			Enum.Material.Fabric
		)
	end
	station.spawnCFrame = clinic * CFrame.new(6, 0, 0)
	local sell = platform * CFrame.new(0, 0.15, -54)
	local pad = station_piece(
		model,
		"SellPad",
		Vector3.new(ZoneConfig.SellPadSize.X, 0.3, ZoneConfig.SellPadSize.Z),
		sell,
		Palette.DeepGreen,
		Enum.Material.Neon,
		deco
	)
	pad.Transparency = 0.35
	station.sellRegion = sell * CFrame.new(0, 2.5, 0)
	local function gate(z: number, label: string, name: string, width: number)
		local cf = back * CFrame.new(-1, 0, z)
		for _, side in { -1, 1 } do
			station_piece(
				model,
				"GatePost",
				Vector3.new(0.7, 8, 0.7),
				cf * CFrame.new(0, 4, side * (width / 2 - 0.5)),
				Palette.DarkWood,
				Enum.Material.Wood
			)
		end
		platformSign(model, cf * CFrame.new(0, 9.2, 0), name, label, width, theme.Canopy)
	end
	gate(-54, "SELL · LOADING DOCK", "SellSign", 16)
	local delivery = platform * CFrame.new(0, 0.15, 0)
	station_piece(
		model,
		"KidDeliveryZone",
		Vector3.new(16, 0.3, 20),
		delivery,
		Palette.Gold,
		Enum.Material.Neon,
		deco
	).Transparency =
		0.4
	gate(0, "PASSENGER ARRIVALS", "DeliverySign", 18)
	station.deliveryCFrame = delivery
	self:_buildPresentPile(model, station, back * CFrame.new(-4, 0, 14))
	local yard = back * CFrame.new(0, -PLATFORM_HEIGHT, -104)
	station_piece(
		model,
		"CoalBunker",
		Vector3.new(12, 5, 14),
		yard * CFrame.new(6, 2.5, 0),
		Palette.Stone,
		Enum.Material.Brick
	)
	station_piece(
		model,
		"BunkerCoal",
		Vector3.new(10, 1.2, 12),
		yard * CFrame.new(6, 5.6, 0),
		Palette.Black,
		Enum.Material.Slate
	)
	platformSign(model, yard * CFrame.new(-0.2, 5.25, 0), "CoalSign", "LOCOMOTIVE COAL", 12, theme.Canopy)
	station_piece(
		model,
		"RepairCrane",
		Vector3.new(3, 17, 3),
		yard * CFrame.new(5, 8.5, 16),
		theme.Canopy,
		Enum.Material.Metal
	)
	station_piece(
		model,
		"CraneJib",
		Vector3.new(18, 2, 2),
		yard * CFrame.new(-2, 18, 16),
		theme.Canopy,
		Enum.Material.Metal
	)
	station_piece(
		model,
		"CraneCable",
		Vector3.new(0.4, 6, 0.4),
		yard * CFrame.new(-10, 14, 16),
		Palette.Black,
		Enum.Material.Metal
	)
	if not station.isSanctuary then
		StationDecor.Build(model, base, theme, Random.new(run.seed + station.index * 31))
	end
	local count = ExpressConfig.Stops.Defenders.Station.Count
	for i = 1, count do
		local z = if i % 2 == 1
			then -138 + math.floor((i - 1) / 2) * 16
			else 138 - math.floor((i - 1) / 2) * 16
		local post = back * CFrame.new(5, 0, z)
		station_piece(
			model,
			"Watchtower",
			Vector3.new(8, 12, 10),
			post * CFrame.new(0, 6 - PLATFORM_HEIGHT, 0),
			theme.House,
			theme.HouseMaterial
		)
		if run.turrets then
			run.turrets:Watch(
				model,
				post
					* CFrame.new(0, 12 - PLATFORM_HEIGHT, 0)
					* CFrame.Angles(0, if z < 0 then 0 else math.pi, 0),
				"Station",
				`Station{station.index}_{i}`
			)
		end
	end
	station.model = model
	for _, listener in self.builtListeners do
		listener(station, model, back * CFrame.new(-2, 0, 0))
	end
	return model
end

-- Santa's workshop sends a sack of presents down the line: once per station, free, carried aboard by hand.
function SafeZoneService._buildPresentPile(
	self: SafeZoneService,
	model: Model,
	station: Station,
	origin: CFrame
)
	local sack = station_piece(
		model,
		"PresentPile",
		Vector3.new(4, 3, 4),
		origin * CFrame.new(0, 1.5, 0),
		Palette.Red,
		Enum.Material.Fabric
	)
	BuildUtil.Billboard(sack, "Workshop Presents", 3, Palette.Gold, 120)
	if station.restocked then
		return
	end
	local prompt = BuildUtil.Prompt(
		sack,
		`Unload {ExpressConfig.Presents.RestockCount} presents`,
		"Workshop Restock",
		0.5,
		Enum.KeyCode.E,
		10
	)
	prompt.Triggered:Connect(function(player: Player)
		local run = self.run
		if station.restocked or RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player) then
			return
		end
		station.restocked = true
		prompt:Destroy()
		for index = 1, ExpressConfig.Presents.RestockCount do
			ItemFactory.Spawn(
				run,
				"Present",
				origin * CFrame.new(-3 + (index - 1) * 2.4, 1.2, -4) * CFrame.Angles(0, index, 0)
			)
		end
		RunUtil.Toast(
			run,
			`The workshop sent {ExpressConfig.Presents.RestockCount} presents! Load them aboard.`,
			"Good"
		)
	end)
end

function SafeZoneService._buildShop(self: SafeZoneService, model: Model, origin: CFrame)
	station_piece(
		model,
		"ShopCounter",
		Vector3.new(4, 3.5, 48),
		origin * CFrame.new(3, 1.75, 0),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	local feet = origin * CFrame.new(10, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
	local template = AssetRegistry.Find("Characters", "StationShopkeeper")
	local keeper: Model
	if template then
		keeper = template:Clone()
		keeper:PivotTo(feet * CFrame.new(0, NpcBuilder.PivotHeight(1), 0))
	else
		keeper = NpcBuilder.Build({
			name = "Station Shopkeeper",
			scale = 1,
			skin = Palette.Skin,
			shirt = Palette.DeepGreen,
			pants = Palette.DarkWood,
			hat = "ElfHat",
			hatColor = Palette.Red,
			humanoid = false,
		}, feet)
	end
	keeper.Name = "Station Shopkeeper"
	keeper.Parent = model
	local entries = SafeZoneService.ShopEntries
	for index, entry in entries do
		local spacing = math.min(4.6, 44 / math.max(1, #entries - 1)) -- stays on the 48-stud counter
		local offsetZ = (index - (#entries + 1) / 2) * spacing
		local stand = station_piece(
			model,
			`Stand_{entry.key}`,
			Vector3.new(1.6, 1.6, 1.6),
			origin * CFrame.new(1.2, 4.3, offsetZ),
			Palette.Gold,
			Enum.Material.Neon,
			{
				CanCollide = false,
			}
		)
		stand.Transparency = 0.2
		self:BindShopStand(stand, entry)
	end
end

function SafeZoneService.CanUse(self: SafeZoneService, player: Player, stand: BasePart): boolean
	local root = RunUtil.GetRoot(player)
	return root ~= nil
		and stand:IsDescendantOf(self.run.folder)
		and RunUtil.GetRunForPlayer(player) == self.run
		and RunUtil.IsUp(self.run, player)
		and (root.Position - stand.Position).Magnitude <= ExpressConfig.Stops.ServiceRange
end

function SafeZoneService.BindShopStand(
	self: SafeZoneService,
	stand: BasePart,
	entry: ShopEntry,
	stock: { [string]: number }?
)
	local prompt = BuildUtil.Prompt(
		stand,
		"Buy",
		entry.label,
		ExpressConfig.Stops.PromptHold,
		Enum.KeyCode.E,
		ExpressConfig.Stops.ServiceRange
	)
	prompt.Name = "ShopPrompt"
	local function refresh()
		local cost = self:_price(entry, stock ~= nil)
		prompt.ActionText = if stock then `Buy ({cost} JB · {stock[entry.key]} left)` else `Buy ({cost} JB)`
		prompt.Enabled = not stock or (stock[entry.key] or 0) > 0
	end
	refresh()
	prompt.Triggered:Connect(function(player)
		if self:Purchase(player, entry, stand, stock) then
			refresh()
		end
	end)
end

-- Prices are read at use time so a host (Core) can override ExpressConfig.Shop / Cars after this module loads.
function SafeZoneService.PriceOf(entry: ShopEntry): number
	if entry.kind == "Car" then
		local car = ExpressConfig.Cars[entry.key]
		return if car then car.Cost else entry.cost
	end
	return ExpressConfig.Shop[entry.key] or entry.cost
end

function SafeZoneService._price(self: SafeZoneService, entry: ShopEntry, town: boolean): number
	local ratio = if town then ExpressConfig.Stops.TownPriceRatio else 1
	local discount = if entry.kind == "Car" then 1 else RunUtil.Modifier(self.run, "ShopPrice")
	return math.floor(SafeZoneService.PriceOf(entry) * ratio * discount + 0.5)
end

function SafeZoneService.Purchase(
	self: SafeZoneService,
	player: Player,
	entry: ShopEntry,
	stand: BasePart,
	stock: { [string]: number }?
): boolean
	local run = self.run
	-- Hired hands (Quartermaster Bertie) discount shop items; cars are charged by ExtraCarManager at list price.
	local cost = self:_price(entry, stock ~= nil)
	if not self:CanUse(player, stand) or (stock and (stock[entry.key] or 0) <= 0) then
		return false
	end
	local now = os.clock()
	if now - (self.lastPurchase[player] or -math.huge) < ExpressConfig.Stops.PurchaseCooldown then
		return false
	end
	self.lastPurchase[player] = now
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
		if stock then
			stock[entry.key] -= 1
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

function SafeZoneService._buildSanctuary(self: SafeZoneService, station: Station): Instance
	local run = self.run
	local laneX = run.laneX
	local finish = station.z
	local gateZ = ExpressConfig.Bosses.Krampus.GateZ
	local model = self:_buildStation(station)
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
			Vector3.new(47, 22, 4),
			CFrame.new(laneX + side * 44.5, 11, gateZ),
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
		for mx = 23, 63, 5 do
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
	end
	local arch = station_piece(
		model,
		"GateArch",
		Vector3.new(14, 6, 6),
		CFrame.new(laneX, 31, gateZ) * CFrame.Angles(0, math.pi, 0),
		Palette.DeepRed,
		Enum.Material.Brick
	)
	BuildUtil.Sign(arch, "NORTH POLE SANCTUARY", Enum.NormalId.Back, Palette.Gold)
	local sign = station_piece(
		model,
		"SanctuarySign",
		Vector3.new(30, 6, 1),
		CFrame.new(laneX, 40, gateZ - 2) * CFrame.Angles(0, math.pi, 0),
		Palette.DeepGreen,
		Enum.Material.Wood,
		{
			CanCollide = false,
		}
	)
	BuildUtil.Sign(sign, "NORTH POLE SANCTUARY — LAST LIGHT OF CHRISTMAS", Enum.NormalId.Back, Palette.Gold)

	station_piece(
		model,
		"Plaza",
		Vector3.new(60, 1, 160),
		CFrame.new(laneX - 38, 0.5, finish + 20),
		Palette.Snow,
		Enum.Material.Snow
	)
	local beacon = station_piece(
		model,
		"Beacon",
		Vector3.new(4, 60, 4),
		CFrame.new(laneX - 40, 31, finish + 80),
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
	if run.turrets then
		run.turrets:RecoverDeputies()
	end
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

function SafeZoneService._sellItems(self: SafeZoneService, region: CFrame, size: Vector3, ratio: number)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { self.run.itemsFolder }
	local parts = workspace:GetPartBoundsInBox(region, size + Vector3.new(0, 5, 0), params)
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
		local payout = RunUtil.Payout(self.run, total * ratio * bonus * RunUtil.Modifier(self.run, "Sell"))
		RunUtil.AddBucks(self.run, payout)
		RunUtil.Toast(self.run, `Sold {count} item(s) for {payout} Jingle Bucks!`, "Good")
		RunUtil.Fx(self.run, { kind = "Sold", position = region.Position, amount = payout })
	end
end

function SafeZoneService.Step(self: SafeZoneService, _dt: number)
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

	for _, candidate in self.stations do
		if candidate.model and candidate.model.Parent and candidate.sellRegion then
			self:_sellItems(candidate.sellRegion, ZoneConfig.SellPadSize, 1)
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
	table.clear(self.builtListeners)
	table.clear(self.dockListeners)
	self.OnVictory = nil
end

return SafeZoneService
