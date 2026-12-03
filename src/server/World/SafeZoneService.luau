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
			xMax = 90, -- room for the theme's decor behind the station house
			zMin = config.Z - 130,
			zMax = config.Z + 130,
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

-- Voxel dressing for the 14 x 12 x 36 station house whose ground centre is `base` (its -X face looks at
-- the platform): stone plinth, dark corner pilasters, a lit window row with sills and lintels, a framed
-- door with a step, a stepped snow roof and a brick chimney. Trim is CanQuery-off and never coplanar.
local function dressStationHouse(model: Model, base: CFrame, theme: any)
	local deco = { CanCollide = false, CanQuery = false }
	local dark = (theme.House :: Color3):Lerp(Color3.new(0, 0, 0), 0.4)
	local face = -7 -- local X of the platform-facing wall
	station_piece(
		model,
		"HousePlinth",
		Vector3.new(14.8, 1.2, 36.8),
		base * CFrame.new(0, 0.6, 0),
		Palette.Stone,
		Enum.Material.Slate
	)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			station_piece(
				model,
				"HousePilaster",
				Vector3.new(1.4, 11.9, 1.4),
				base * CFrame.new(sx * 7, 6.05, sz * 18),
				dark,
				Enum.Material.Wood,
				deco
			)
		end
	end
	for _, dz in { -13, -7, 7, 13 } do
		station_piece(
			model,
			"HouseWindow",
			Vector3.new(0.2, 4, 3),
			base * CFrame.new(face - 0.1, 6.5, dz),
			Palette.Warm,
			Enum.Material.Neon,
			deco
		)
		station_piece(
			model,
			"HouseWindowSill",
			Vector3.new(0.7, 0.4, 3.8),
			base * CFrame.new(face - 0.35, 4.3, dz),
			dark,
			Enum.Material.Wood,
			deco
		)
		station_piece(
			model,
			"HouseWindowLintel",
			Vector3.new(0.5, 0.5, 3.8),
			base * CFrame.new(face - 0.25, 8.75, dz),
			dark,
			Enum.Material.Wood,
			deco
		)
	end
	station_piece(
		model,
		"HouseDoor",
		Vector3.new(0.2, 7, 4),
		base * CFrame.new(face - 0.1, 4.7, 0),
		Palette.DarkWood,
		Enum.Material.WoodPlanks,
		deco
	)
	for _, dz in { -2.3, 2.3 } do
		station_piece(
			model,
			"HouseDoorFrame",
			Vector3.new(0.4, 7.5, 0.6),
			base * CFrame.new(face - 0.2, 4.95, dz),
			dark,
			Enum.Material.Wood,
			deco
		)
	end
	station_piece(
		model,
		"HouseDoorFrame",
		Vector3.new(0.4, 0.6, 5.2),
		base * CFrame.new(face - 0.2, 8.5, 0),
		dark,
		Enum.Material.Wood,
		deco
	)
	station_piece(
		model,
		"HouseStep",
		Vector3.new(2, 0.6, 6),
		base * CFrame.new(face - 1.4, 0.3, 0),
		Palette.Stone,
		Enum.Material.Slate
	)
	-- Stepped snow roof on top of the StationRoof slab (12 → 13).
	station_piece(
		model,
		"HouseRoofStep",
		Vector3.new(12, 0.8, 34),
		base * CFrame.new(0, 13.4, 0),
		Palette.Snow,
		Enum.Material.Snow,
		deco
	)
	station_piece(
		model,
		"HouseRoofStep",
		Vector3.new(6, 0.8, 30),
		base * CFrame.new(0, 14.2, 0),
		theme.Roof,
		Enum.Material.Slate,
		deco
	)
	station_piece(
		model,
		"HouseChimney",
		Vector3.new(2.4, 5, 2.4),
		base * CFrame.new(4, 15.5, 10),
		Palette.Stone,
		Enum.Material.Brick,
		deco
	)
end

function SafeZoneService._buildStation(self: SafeZoneService, station: Station): Instance
	local run = self.run
	local laneX = run.laneX
	local z = station.z
	local model = BuildUtil.Model(`Station_{station.index}`, run.world:GetFeatureFolder())
	model:SetAttribute("SafeZone", true)
	model:SetAttribute("StationName", station.name)
	model:SetAttribute("StationTheme", station.theme)
	local theme = ExpressConfig.StationThemes[station.theme] or ExpressConfig.StationThemes.Junction

	local platformLength = ZoneConfig.StationHalfLength * 2 - 40
	station_piece(
		model,
		"Platform",
		Vector3.new(PLATFORM_WIDTH, PLATFORM_HEIGHT, platformLength),
		CFrame.new(laneX + PLATFORM_X, PLATFORM_HEIGHT / 2, z),
		theme.Platform,
		theme.PlatformMaterial
	)
	station_piece(
		model,
		"PlatformEdge",
		Vector3.new(0.6, 0.2, platformLength),
		CFrame.new(laneX + PLATFORM_X - PLATFORM_WIDTH / 2 + 0.6, PLATFORM_HEIGHT + 0.1, z),
		Palette.Gold,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	-- Ramps at both ends so the crew can walk up from the snow.
	for _, dir in { -1, 1 } do
		station_piece(
			model,
			"Ramp",
			Vector3.new(PLATFORM_WIDTH, 0.8, 14),
			CFrame.new(laneX + PLATFORM_X, PLATFORM_HEIGHT / 2, z + dir * (platformLength / 2 + 6))
				* CFrame.Angles(math.rad(dir * 16), 0, 0),
			theme.Platform,
			theme.PlatformMaterial
		)
	end
	-- Canopy.
	for offset = -60, 60, 30 do
		station_piece(
			model,
			"CanopyPost",
			Vector3.new(0.8, 10, 0.8),
			CFrame.new(laneX + PLATFORM_X + 6, PLATFORM_HEIGHT + 5, z + offset),
			theme.Canopy,
			Enum.Material.Metal
		)
		local lamp = station_piece(
			model,
			"Lamp",
			Vector3.new(1.2, 1, 1.2),
			CFrame.new(laneX + PLATFORM_X + 4, PLATFORM_HEIGHT + 9, z + offset),
			theme.Lamp,
			Enum.Material.Neon,
			{
				CanCollide = false,
			}
		)
		BuildUtil.PointLight(lamp, theme.Lamp, 2, 30)
	end
	station_piece(
		model,
		"Canopy",
		Vector3.new(16, 0.6, 140),
		CFrame.new(laneX + PLATFORM_X + 3, PLATFORM_HEIGHT + 10.3, z),
		theme.Canopy,
		Enum.Material.Metal
	)
	station_piece(
		model,
		"CanopySnow",
		Vector3.new(15, 0.5, 138),
		CFrame.new(laneX + PLATFORM_X + 3, PLATFORM_HEIGHT + 10.9, z),
		Palette.Snow,
		Enum.Material.Snow,
		{
			CanCollide = false,
		}
	)

	-- Station house with the name board.
	station_piece(
		model,
		"StationHouse",
		Vector3.new(14, 12, 36),
		CFrame.new(laneX + 40, 6, z + 10),
		theme.House,
		theme.HouseMaterial
	)
	station_piece(
		model,
		"StationRoof",
		Vector3.new(16, 1, 38),
		CFrame.new(laneX + 40, 12.5, z + 10),
		theme.Roof,
		Enum.Material.Slate
	)
	dressStationHouse(model, CFrame.new(laneX + 40, 0, z + 10), theme)
	-- Platform canopy fascia with alternating red/white voxel bunting along the track edge.
	local deco = { CanCollide = false, CanQuery = false }
	station_piece(
		model,
		"CanopyFascia",
		Vector3.new(0.4, 1, 140),
		CFrame.new(laneX + PLATFORM_X - 5.2, PLATFORM_HEIGHT + 10.1, z),
		theme.Canopy,
		Enum.Material.Metal,
		deco
	)
	local flag = 0
	for dz = -66.5, 66.5, 7 do
		flag += 1
		station_piece(
			model,
			"Bunting",
			Vector3.new(0.2, 1, 1.2),
			CFrame.new(laneX + PLATFORM_X - 5.5, PLATFORM_HEIGHT + 9.1, z + dz),
			if flag % 2 == 0 then Palette.White else Palette.Red,
			Enum.Material.Fabric,
			deco
		)
	end
	local board = station_piece(
		model,
		"NameBoard",
		Vector3.new(0.6, 4, 24),
		CFrame.new(laneX + 32.7, 14.5, z + 10),
		theme.Canopy,
		Enum.Material.Wood
	)
	BuildUtil.Sign(board, `{station.name} — SAFE ZONE`, Enum.NormalId.Left, Palette.Gold)
	christmasTree(model, Vector3.new(laneX + 40, 0, z - 40), 1.4)
	StationDecor.Build(model, CFrame.new(laneX, 0, z), theme, Random.new(self.run.seed + station.index * 31))

	-- Sell pad.
	local sellCF = CFrame.new(laneX + PLATFORM_X, PLATFORM_HEIGHT + 0.15, z - 45)
	local sellPad = station_piece(
		model,
		"SellPad",
		Vector3.new(ZoneConfig.SellPadSize.X, 0.3, ZoneConfig.SellPadSize.Z),
		sellCF,
		Color3.fromRGB(60, 220, 120),
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	sellPad.Transparency = 0.35
	local sellSign = station_piece(
		model,
		"SellSign",
		Vector3.new(0.4, 3, 10),
		CFrame.new(laneX + PLATFORM_X + 8, PLATFORM_HEIGHT + 4.5, z - 45),
		Palette.DeepGreen,
		Enum.Material.Wood,
		{
			CanCollide = true,
		}
	)
	for _, dz in { -4, 4 } do
		station_piece(
			model,
			"SellSignPost",
			Vector3.new(0.45, 4.5, 0.45),
			CFrame.new(laneX + PLATFORM_X + 8, PLATFORM_HEIGHT + 2.25, z - 45 + dz),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	BuildUtil.Sign(sellSign, "SELL PAD — loot & found presents", Enum.NormalId.Left, Palette.White)
	self:_buildPresentPile(model, station, CFrame.new(laneX + PLATFORM_X + 4, PLATFORM_HEIGHT, z - 22))
	station.sellRegion = sellCF * CFrame.new(0, 2.5, 0)

	-- Kid delivery zone.
	local deliveryCF = CFrame.new(laneX + PLATFORM_X, PLATFORM_HEIGHT + 0.15, z + 20)
	local deliveryPad = station_piece(
		model,
		"KidDeliveryZone",
		Vector3.new(16, 0.3, 24),
		deliveryCF,
		Palette.Gold,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	deliveryPad.Transparency = 0.4
	local deliverySign = station_piece(
		model,
		"DeliverySign",
		Vector3.new(0.4, 3, 12),
		CFrame.new(laneX + PLATFORM_X + 8, PLATFORM_HEIGHT + 4.5, z + 20),
		Palette.DeepRed,
		Enum.Material.Wood,
		{
			CanCollide = true,
		}
	)
	for _, dz in { -5, 5 } do
		station_piece(
			model,
			"DeliverySignPost",
			Vector3.new(0.45, 4.5, 0.45),
			CFrame.new(laneX + PLATFORM_X + 8, PLATFORM_HEIGHT + 2.25, z + 20 + dz),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	BuildUtil.Sign(deliverySign, "KID DELIVERY — stop the train here", Enum.NormalId.Left, Palette.Gold)
	station.deliveryCFrame = deliveryCF

	self:_buildShop(model, CFrame.new(laneX + PLATFORM_X + 6, PLATFORM_HEIGHT, z + 62))

	station.model = model
	station.spawnCFrame = CFrame.new(laneX + PLATFORM_X, PLATFORM_HEIGHT, z)
	-- Boards (Hiring, Quests) stand along the back edge of the platform, facing the track.
	local anchor = CFrame.new(laneX + PLATFORM_X + PLATFORM_WIDTH / 2 - 2, PLATFORM_HEIGHT, z)
	for _, listener in self.builtListeners do
		local ok, message = pcall(function()
			listener(station, model, anchor)
		end)
		if not ok then
			warn(`[SafeZoneService] station listener failed: {message}`)
		end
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
	local awning = station_piece(
		model,
		"ShopAwning",
		Vector3.new(8, 0.4, 50),
		origin * CFrame.new(1, 8, 0),
		Palette.Red,
		Enum.Material.Fabric,
		{
			CanCollide = false,
		}
	)
	awning:SetAttribute("Placeholder", true)
	local header = station_piece(
		model,
		"ShopHeader",
		Vector3.new(0.4, 2.4, 14),
		origin * CFrame.new(-2.9, 9.5, 0),
		Palette.DeepGreen,
		Enum.Material.Wood,
		{
			CanCollide = false,
		}
	)
	BuildUtil.Sign(header, "SANTA'S SUPPLY SHOP", Enum.NormalId.Left, Palette.Gold)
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
		local prompt = BuildUtil.Prompt(
			stand,
			`Buy ({SafeZoneService.PriceOf(entry)} JB)`,
			entry.label,
			0.3,
			Enum.KeyCode.E,
			8
		)
		prompt.Name = "ShopPrompt"
		prompt.Triggered:Connect(function(player: Player)
			self:Purchase(player, entry)
		end)
	end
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
	if RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player) then
		return false
	end
	local now = os.clock()
	if now - (self.lastPurchase[player] or -math.huge) < 0.6 then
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
	pad.Transparency = 0.4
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

function SafeZoneService._sellItems(self: SafeZoneService, station: Station)
	local region = station.sellRegion
	if not region then
		return
	end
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
			self:_sellItems(candidate)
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
