--!strict
-- Every North Pole Express pacing and balance number lives here, so tuning never needs a code change.
-- Distances are studs (1 stud = 1 m for the 20 km route); times are seconds.

local ExpressConfig = {}

ExpressConfig.Track = table.freeze({
	StartZ = 40, -- locomotive front at run start
	FinishZ = 20000, -- 20.0 km: North Pole Sanctuary
	EndZ = 20140, -- buffer stop inside the Sanctuary; the train can never pass this
	LaneSpacing = 3000, -- each concurrent run gets its own lane along X
	FirstLaneX = 3000, -- keeps lanes clear of anything at the world origin
	GroundY = 0,
	RailGauge = 5,
	RailTopY = 1.3,
	ChunkLength = 200,
	ChunksAhead = 6,
	ChunksBehind = 2,
	PlayerKeepRadius = 320, -- chunks near any run player stay loaded
	WorldHalfWidth = 380,
	FeatureSpawnAhead = 900,
	FeatureDespawnBehind = 700,
})

ExpressConfig.Train = table.freeze({
	Speeds = table.freeze({ REVERSE = -14, STOP = 0, HALF = 28, FULL = 55 }) :: { [string]: number },
	ThrottleOrder = table.freeze({ "REVERSE", "STOP", "HALF", "FULL" }) :: { string },
	Acceleration = 5.5,
	Braking = 16,
	CoastDecel = 2.5, -- out of fuel
	CouplingGap = 1.2,
	MaxExtraCars = 6,
	HornCooldown = 2.5,
	HornScareRadius = 32, -- a blast of the horn scatters ordinary enemies near the locomotive...
	HornScareSeconds = 2.5, -- ...for this long...
	HornScareCooldown = 12, -- ...at most this often (bosses ignore it)
	PlowMinSpeed = 14, -- the cowcatcher hits enemies on the rails above this speed...
	PlowDamage = 90, -- ...for this much at FULL (scales with speed), throwing them clear of the track
	PlowHalfWidth = 6,
	RootHeight = 3.4, -- chassis centre above ground
	StartCar = "Caboose",
	BlockerMargin = 6,
	BlockerSlamSpeed = 30, -- hitting a blockade above this damages the locomotive
	BlockerSlamDamage = 120,
	-- How riders stay on the moving train:
	--   "Conveyor"    the chassis carries train velocity; Roblox moves anything standing on it (default).
	--   "ClientDelta" each client glues its own character to the car under it every frame, the server carries
	--                 enemies standing on cars, and loot dropped inside a car auto-welds. Flip this if riding
	--                 feels slippery in Studio.
	CarryMode = "Conveyor",
})

ExpressConfig.Fuel = table.freeze({
	Start = 70,
	Max = 100,
	BurnPerSecond = table.freeze({ REVERSE = 0.4, STOP = 0.02, HALF = 0.42, FULL = 0.9 }) :: { [string]: number },
	NightMultiplier = 1.15,
	FurnaceReach = 9, -- an item this close to the furnace mouth burns on drop
})

export type CarDef = {
	Length: number,
	Seats: number,
	MaxHealth: number,
	Cost: number,
	DisplayName: string,
}

ExpressConfig.Cars = table.freeze({
	Locomotive = table.freeze({
		Length = 26,
		Seats = 0,
		MaxHealth = 1200,
		Cost = 0,
		DisplayName = "Locomotive",
	}),
	Caboose = table.freeze({ Length = 16, Seats = 2, MaxHealth = 350, Cost = 0, DisplayName = "Caboose" }),
	ArmoredCaboose = table.freeze({
		Length = 16,
		Seats = 4,
		MaxHealth = 700,
		Cost = 0,
		DisplayName = "Armored Caboose",
	}),
	PassengerCar = table.freeze({
		Length = 22,
		Seats = 4,
		MaxHealth = 450,
		Cost = 300,
		DisplayName = "Extra Passenger Car",
	}),
	ArmoredFlatbed = table.freeze({
		Length = 20,
		Seats = 0,
		MaxHealth = 800,
		Cost = 450,
		DisplayName = "Armored Turret Flatbed",
	}),
}) :: { [string]: CarDef }

ExpressConfig.CarAliases = table.freeze({
	PassengerCar = "PassengerCar",
	Passenger = "PassengerCar",
	ExtraPassengerCar = "PassengerCar",
	ArmoredFlatbed = "ArmoredFlatbed",
	Armored = "ArmoredFlatbed",
	Flatbed = "ArmoredFlatbed",
	Turret = "ArmoredFlatbed",
	ArmoredTurretFlatbed = "ArmoredFlatbed",
}) :: { [string]: string }

ExpressConfig.Cycle = table.freeze({
	DaySeconds = 180, -- 3 min twilight
	NightSeconds = 120, -- 2 min blizzard night
})

ExpressConfig.Rescue = table.freeze({
	-- Ride requests: someone by the tracks asks for a lift to a named station (where is up to the route plan,
	-- ExpressConfig.Route). The crew chooses: stop and let them on, or roll past.
	PerStopMin = 1,
	PerStopMax = 2,
	RequestDistance = 220, -- the crew hears the request when the locomotive gets this close
	FarDestinationChance = 0.3, -- asks to go one station further, for more
	FarDestinationBonus = 1.75,
	BoardMaxTrainSpeed = 4, -- the train must be (nearly) stopped to board
	BoardMaxTrainDistance = 90, -- nearest car must be this close to the passenger
	PromptDistance = 12,
	KidPayoutBucks = 100,
	KidPayoutOrnaments = 5,
	MimicKickBonus = 25,
	PassengerMaxHealth = 100,
	MimicMutateDamage = 25, -- dealt to every passenger in the mimic's car when it mutates
	NightMimicAmbushRadius = 24,
	FullText = "Train Full — Buy an Extra Passenger Car!",
})

ExpressConfig.Presents = table.freeze({
	StartAboard = 6, -- presents loaded in the cargo car at the depot
	PerExtraPlayer = 2,
	MaxStart = 14,
	RestockCount = 4, -- free presents from each station's Present Pile (once per station)
	ThrowMinSpeed = 20, -- a flick slower than this is just a drop
	ThrowMaxSpeed = 75,
	ThrowLift = 12,
	CannonAimAssist = 16, -- a chimney this close to the aim line is locked on
	CannonFlightSpeed = 70,
	BossDrop = "GoldenGift",
})

-- Houses along the line. Stop the train (or don't), then sneak a present under the tree without the house's
-- night owl seeing you, or flick it down the chimney. A spotted elf spoils the house for the rest of the night.
ExpressConfig.Houses = table.freeze({
	FirstZ = 420,
	Spacing = 640,
	Jitter = 150,
	MinOffset = 32,
	MaxOffset = 42,
	WantsMin = 1,
	WantsMax = 3,
	ChimneyCatchRadius = 4,
	ChimneyCatchHeight = 7,
	TreeRadius = 4.5,
	SneakBonus = 1.5, -- under the tree pays this much more than down the chimney
	CompleteOrnaments = 2, -- for filling a house's whole wish list
	AsleepChance = 0.3, -- houses with nobody awake
	WatcherRange = 26,
	WatcherFovDegrees = 90,
	NoticeSeconds = 1.4, -- in plain sight this long = caught (Stealth perks stretch it)
	NoticeDecayPerSecond = 0.5,
	SweepDegrees = 70,
	SweepPeriod = 7,
	CaughtAmbush = 3, -- monsters drawn by the commotion
	Families = table.freeze({
		"Hendersons",
		"Okafors",
		"Lindqvists",
		"Moraleses",
		"Nakamuras",
		"Abernathys",
		"Kowalskis",
		"Patels",
		"O'Briens",
		"Fontaines",
		"Reyeses",
		"Whitfields",
	}),
})

ExpressConfig.PassengerAbilities = table.freeze({
	EngineerSpeedBonus = 0.1, -- each Injured Elf Engineer aboard: +10% train speed
	MaxSpeedBonus = 0.3,
	CocoaHealPerSecond = 4, -- Hot Cocoa Vendor heals crew within CocoaRadius
	CocoaRadius = 22,
	GrandmaBlinkInterval = table.freeze({ 1.2, 2.2 }), -- Lantern Grandma makes Mimics in her car twitch constantly
	MimicTellCount = 2, -- tells per Mimic, drawn from RedEyes / BackwardsGlance / FrostBreath / NoFootprints / WrongShadow
})

ExpressConfig.SafeZones = table.freeze({
	Stations = table.freeze({
		table.freeze({ Z = 5000, Name = "Candy Cane Junction" }),
		table.freeze({ Z = 10000, Name = "Gingerbread Crossing" }),
		table.freeze({ Z = 15000, Name = "Frostbite Station" }),
	}),
	SanctuaryName = "North Pole Sanctuary",
	StationHalfLength = 170, -- the locomotive must stop within this many studs of the station marker
	SafeRadius = 140, -- enemies never spawn or linger this close to a station
	DockMaxSpeed = 2,
	RepairFraction = 0.5, -- of missing car health, restored on every station stop
	SellPadSize = Vector3.new(14, 1, 14),
	VictoryOrnaments = 50,
})

export type BossDef = {
	SpawnAtTrainZ: number,
	GateZ: number,
	Enemy: string,
}

ExpressConfig.Bosses = table.freeze({
	Snowman = table.freeze({ SpawnAtTrainZ = 9000, GateZ = 9700, Enemy = "AbominableSnowman" }),
	Krampus = table.freeze({ SpawnAtTrainZ = 19000, GateZ = 19700, Enemy = "Krampus" }),
}) :: { [string]: BossDef }

ExpressConfig.BossMechanics = table.freeze({
	Snowman = table.freeze({
		BoulderInterval = table.freeze({ 6, 8 }),
		BoulderRange = 110,
		BoulderMinRange = 14,
		BoulderRadius = 7,
		BoulderDamage = 30,
		BoulderTelegraph = 1.4,
		SlamRadius = 16,
		SlamDamage = 35,
		SlamTelegraph = 1.2,
		SlamCooldown = 7,
		EnrageAt = 0.5,
		EnrageSpeed = 1.25,
		EnrageIntervalScale = 0.7,
		EnrageAmmoDrops = 2, -- ammo boxes knocked loose when he enrages
	}),
	Krampus = table.freeze({
		SummonInterval = table.freeze({ 14, 10 }), -- phase 1, phase 2
		SummonCount = table.freeze({ 4, 6 }),
		PhaseTwoAt = 0.5,
		PhaseTwoArmor = 0.25, -- damage taken in phase 2 unless hitting the weak point or stunned
		WeakPointMultiplier = 3,
		StunHits = 3,
		StunWindow = 6,
		StunSeconds = 5,
		StunnedDamageMultiplier = 2,
		StunAmmoDrops = 2, -- ammo boxes spilled from his sack each time he is stunned
		ChainRadius = 12, -- phase 2 chain sweep
		ChainDamage = 28,
		ChainTelegraph = 1,
		ChainCooldown = 9,
	}),
})

ExpressConfig.Poi = table.freeze({
	Kinds = table.freeze({ "SnowedInCabin", "AbandonedToyShop", "FrozenDepot" }),
	MinOffset = 55,
	MaxOffset = 95,
	AmbushRadius = 130,
})

-- The route is a fixed spine with rolled slots (World/RouteGenerator). Legs, their biomes, the stations and the
-- bosses never move; every slot along a leg rolls one structure from its table, then each leg's Limits are
-- enforced (a minimum is filled from Quiet or over-supplied slots, a maximum is re-rolled away). Weights are
-- relative. Slot kinds: PassengerStop, SnowedInCabin, AbandonedToyShop, FrozenDepot, SleighCrashSite, Blockade,
-- Quiet (nothing). Categories for Limits: Stop, Loot (the three POIs), Crash, Blockade, Quiet.
export type RouteEntry = { Kind: string, Weight: number }
export type RouteRoll = { RouteEntry }
export type RouteSlot = { Z: number, Roll: string, Fixed: boolean? }
export type RouteLeg = {
	Key: string,
	Name: string,
	Blurb: string,
	Biome: string,
	StartZ: number,
	EndZ: number,
	Slots: { RouteSlot },
	Limits: { [string]: { number } },
}

ExpressConfig.Route = table.freeze({
	Jitter = 120, -- every slot's Z moves by up to this much either way
	SlotShift = 60, -- if a slot's footprint is taken, services retry this much further along (up to 5 times)
	Rolls = table.freeze({
		Stop = { { Kind = "PassengerStop", Weight = 100 } },
		Cabin = { { Kind = "SnowedInCabin", Weight = 100 } },
		Gentle = {
			{ Kind = "PassengerStop", Weight = 50 },
			{ Kind = "SnowedInCabin", Weight = 25 },
			{ Kind = "AbandonedToyShop", Weight = 15 },
			{ Kind = "Quiet", Weight = 10 },
		},
		Open = {
			{ Kind = "PassengerStop", Weight = 45 },
			{ Kind = "SnowedInCabin", Weight = 15 },
			{ Kind = "AbandonedToyShop", Weight = 15 },
			{ Kind = "FrozenDepot", Weight = 15 },
			{ Kind = "Quiet", Weight = 10 },
		},
		Rough = {
			{ Kind = "PassengerStop", Weight = 40 },
			{ Kind = "Blockade", Weight = 20 },
			{ Kind = "FrozenDepot", Weight = 15 },
			{ Kind = "AbandonedToyShop", Weight = 15 },
			{ Kind = "Quiet", Weight = 10 },
		},
		Haunted = {
			{ Kind = "PassengerStop", Weight = 45 },
			{ Kind = "Blockade", Weight = 15 },
			{ Kind = "AbandonedToyShop", Weight = 20 },
			{ Kind = "SnowedInCabin", Weight = 10 },
			{ Kind = "Quiet", Weight = 10 },
		},
		Rare = {
			{ Kind = "SleighCrashSite", Weight = 40 },
			{ Kind = "FrozenDepot", Weight = 25 },
			{ Kind = "AbandonedToyShop", Weight = 20 },
			{ Kind = "PassengerStop", Weight = 15 },
		},
		Supply = {
			{ Kind = "FrozenDepot", Weight = 50 },
			{ Kind = "AbandonedToyShop", Weight = 30 },
			{ Kind = "SnowedInCabin", Weight = 20 },
		}, -- stock up before a boss
	} :: { [string]: RouteRoll }),
	Legs = table.freeze({
		{
			Key = "Foothills",
			Name = "The Pinewood Foothills",
			Blurb = "Gentle country. Learn the train.",
			Biome = "Pinewood",
			StartZ = 0,
			EndZ = 5000, -- Candy Cane Junction
			Slots = {
				{ Z = 700, Roll = "Stop", Fixed = true }, -- the first passenger always waits here
				{ Z = 1250, Roll = "Cabin", Fixed = true }, -- and the first loot right after
				{ Z = 1800, Roll = "Gentle" },
				{ Z = 2350, Roll = "Gentle" },
				{ Z = 2900, Roll = "Open" },
				{ Z = 3450, Roll = "Gentle" },
				{ Z = 4000, Roll = "Open" },
				{ Z = 4500, Roll = "Open" },
			},
			Limits = { Stop = { 3, 5 }, Loot = { 2, 4 }, Blockade = { 0, 0 } },
		},
		{
			Key = "FrozenLakes",
			Name = "The Frozen Lakes",
			Blurb = "Open ice. Whiteouts roll in fast out here.",
			Biome = "FrozenLakes",
			StartZ = 5000,
			EndZ = 10000, -- Abominable Snowman at 9.7 km, Gingerbread Crossing at 10 km
			Slots = {
				{ Z = 5600, Roll = "Open" },
				{ Z = 6150, Roll = "Open" },
				{ Z = 6700, Roll = "Rare" },
				{ Z = 7250, Roll = "Open" },
				{ Z = 7800, Roll = "Open" },
				{ Z = 8350, Roll = "Rough" },
				{ Z = 8850, Roll = "Open" },
				{ Z = 9250, Roll = "Supply", Fixed = true },
			},
			Limits = { Stop = { 3, 5 }, Loot = { 2, 4 }, Blockade = { 0, 1 } },
		},
		{
			Key = "IcefangRidge",
			Name = "Icefang Ridge",
			Blurb = "A narrow canyon. Expect the line to be blocked.",
			Biome = "IcefangRidge",
			StartZ = 10000,
			EndZ = 15000, -- Frostbite Station
			Slots = {
				{ Z = 10600, Roll = "Open" },
				{ Z = 11150, Roll = "Rough" },
				{ Z = 11700, Roll = "Open" },
				{ Z = 12250, Roll = "Rare" },
				{ Z = 12800, Roll = "Rough" },
				{ Z = 13350, Roll = "Open" },
				{ Z = 13900, Roll = "Rough" },
				{ Z = 14450, Roll = "Open" },
			},
			Limits = { Stop = { 3, 5 }, Loot = { 2, 4 }, Blockade = { 1, 2 } },
		},
		{
			Key = "Blackwood",
			Name = "Krampus's Blackwood",
			Blurb = "Dead trees and red lanterns. Something is watching.",
			Biome = "Blackwood",
			StartZ = 15000,
			EndZ = 20000, -- Krampus at 19.7 km, the Sanctuary at 20 km
			Slots = {
				{ Z = 15600, Roll = "Haunted" },
				{ Z = 16150, Roll = "Open" },
				{ Z = 16700, Roll = "Haunted" },
				{ Z = 17250, Roll = "Rare" },
				{ Z = 17800, Roll = "Haunted" },
				{ Z = 18350, Roll = "Open" },
				{ Z = 18850, Roll = "Supply", Fixed = true },
			},
			Limits = { Stop = { 3, 5 }, Loot = { 2, 4 }, Blockade = { 1, 2 } },
		},
	} :: { RouteLeg }),
	-- Across the whole route.
	Limits = table.freeze({ Crash = { 1, 2 }, Blockade = { 2, 3 }, Stop = { 12, 18 } }),
	LegMarkerOffset = 260, -- a leg's roadside sign stands this far past its start (leg 1 has the depot sign)
})

export type BiomeDef = {
	Terrain: Enum.Material,
	Pines: { number },
	PineScale: { number },
	PineColor: Color3,
	Rocks: { number },
	RockColor: Color3,
	Mounds: { number },
	IceSheets: { number }, -- frozen ponds beside the line
	Cliffs: boolean, -- canyon walls on both sides
	DeadTrees: { number },
	LanternChance: number, -- per chunk: a red lantern post by the line
	WhiteoutMultiplier: number, -- scales the whiteout roll while the train is in this biome
}

ExpressConfig.Biomes = table.freeze({
	Pinewood = {
		Terrain = Enum.Material.Snow,
		Pines = { 12, 18 },
		PineScale = { 0.8, 1.7 },
		PineColor = Color3.fromRGB(30, 74, 52),
		Rocks = { 2, 5 },
		RockColor = Color3.fromRGB(110, 112, 118),
		Mounds = { 2, 4 },
		IceSheets = { 0, 0 },
		Cliffs = false,
		DeadTrees = { 0, 0 },
		LanternChance = 0,
		WhiteoutMultiplier = 0.6,
	},
	FrozenLakes = {
		Terrain = Enum.Material.Snow,
		Pines = { 3, 6 },
		PineScale = { 0.7, 1.3 },
		PineColor = Color3.fromRGB(40, 84, 74),
		Rocks = { 1, 3 },
		RockColor = Color3.fromRGB(128, 136, 148),
		Mounds = { 1, 2 },
		IceSheets = { 1, 3 },
		Cliffs = false,
		DeadTrees = { 0, 1 },
		LanternChance = 0,
		WhiteoutMultiplier = 1.5,
	},
	IcefangRidge = {
		Terrain = Enum.Material.Snow,
		Pines = { 5, 9 },
		PineScale = { 0.9, 1.9 },
		PineColor = Color3.fromRGB(28, 66, 50),
		Rocks = { 5, 9 },
		RockColor = Color3.fromRGB(92, 98, 112),
		Mounds = { 2, 4 },
		IceSheets = { 0, 0 },
		Cliffs = true,
		DeadTrees = { 0, 0 },
		LanternChance = 0,
		WhiteoutMultiplier = 1,
	},
	Blackwood = {
		Terrain = Enum.Material.Snow,
		Pines = { 5, 9 },
		PineScale = { 1, 2 },
		PineColor = Color3.fromRGB(20, 40, 34),
		Rocks = { 2, 4 },
		RockColor = Color3.fromRGB(70, 66, 72),
		Mounds = { 1, 3 },
		IceSheets = { 0, 0 },
		Cliffs = false,
		DeadTrees = { 6, 10 },
		LanternChance = 0.5,
		WhiteoutMultiplier = 1.25,
	},
} :: { [string]: BiomeDef })

export type ItemDef = {
	DisplayName: string,
	Fuel: number,
	Sell: number,
	Size: Vector3,
	Ammo: number?,
	Heal: number?,
	Repair: number?, -- Repair Planks: car health restored when welded on
	Shutter: boolean?, -- Steel Shutter Kit: welds over a car window
	Deliver: number?, -- presents: Jingle Bucks when delivered to a house (before bonuses)
}

-- Item physics are single parts so they drag, weld and burn cleanly.
ExpressConfig.Items = (
	table.freeze({
		Coal = table.freeze({
			DisplayName = "Coal Sack",
			Fuel = 25,
			Sell = 10,
			Size = Vector3.new(2.4, 1.6, 2),
		}),
		Firewood = table.freeze({
			DisplayName = "Firewood Bundle",
			Fuel = 12,
			Sell = 5,
			Size = Vector3.new(3.4, 1.2, 1.4),
		}),
		-- The cargo: loaded at the depot, restocked at stations, delivered to houses along the line.
		Present = table.freeze({
			DisplayName = "Present",
			Fuel = 6,
			Sell = 15,
			Deliver = 45,
			Size = Vector3.new(2, 2, 2),
		}),
		-- Found presents (POIs, monster drops): deliver them or turn them in at a Safe Zone.
		GiftCrate = table.freeze({
			DisplayName = "Lost Present",
			Fuel = 6,
			Sell = 60,
			Deliver = 90,
			Size = Vector3.new(2.4, 2.4, 2.4),
		}),
		GoldenGift = table.freeze({
			DisplayName = "Golden Present",
			Fuel = 0,
			Sell = 250,
			Deliver = 320,
			Size = Vector3.new(2, 2, 2),
		}),
		-- High-grade fuel from Rare Finds: burns hot and long.
		StarlightCoal = table.freeze({
			DisplayName = "Starlight Coal",
			Fuel = 60,
			Sell = 40,
			Size = Vector3.new(2, 1.4, 2),
		}),
		-- Side quest cargo (Fragile Express): worthless to sell, ruinous to burn.
		FragileParcel = table.freeze({
			DisplayName = "Fragile Parcel",
			Fuel = 2,
			Sell = 0,
			Size = Vector3.new(2.2, 1.6, 1.6),
		}),
		AmmoBox = table.freeze({
			DisplayName = "Ammo Box",
			Fuel = 0,
			Sell = 15,
			Ammo = 36,
			Size = Vector3.new(2, 1.2, 1.4),
		}),
		Medkit = table.freeze({
			DisplayName = "Candy Medkit",
			Fuel = 0,
			Sell = 20,
			Heal = 60,
			Size = Vector3.new(1.6, 1.2, 1.6),
		}),
		RepairPlanks = table.freeze({
			DisplayName = "Repair Planks",
			Fuel = 10,
			Sell = 10,
			Repair = 200,
			Size = Vector3.new(3.6, 0.6, 1.6),
		}),
		SteelShutter = table.freeze({
			DisplayName = "Steel Shutter Kit",
			Fuel = 0,
			Sell = 40,
			Shutter = true,
			Size = Vector3.new(3, 2.4, 0.4),
		}),
	}) :: any
) :: { [string]: ItemDef }

ExpressConfig.LootTables = table.freeze({
	SnowedInCabin = table.freeze({
		Firewood = 4,
		Coal = 3,
		GiftCrate = 2,
		Medkit = 2,
		AmmoBox = 2,
		RepairPlanks = 2,
	}),
	AbandonedToyShop = table.freeze({ GiftCrate = 5, GoldenGift = 1, AmmoBox = 2, Medkit = 1, Coal = 1 }),
	FrozenDepot = table.freeze({
		Coal = 6,
		Firewood = 2,
		AmmoBox = 3,
		GiftCrate = 1,
		SteelShutter = 2,
		RepairPlanks = 2,
	}),
	EnemyDrop = table.freeze({ Coal = 2, AmmoBox = 3, Medkit = 1, RepairPlanks = 1, GiftCrate = 1 }),
	SleighCrashSite = table.freeze({ GiftCrate = 3, AmmoBox = 2, Medkit = 2, SteelShutter = 1 }),
}) :: { [string]: { [string]: number } }

ExpressConfig.LootCounts = table.freeze({
	SnowedInCabin = table.freeze({ 3, 5 }),
	AbandonedToyShop = table.freeze({ 4, 6 }),
	FrozenDepot = table.freeze({ 4, 6 }),
	SleighCrashSite = table.freeze({ 2, 3 }),
}) :: { [string]: { number } }

ExpressConfig.Drag = table.freeze({
	GrabRange = 14,
	HoldBreakRange = 24,
	WeldSearchPadding = 3,
	Responsiveness = 35,
	MaxVelocity = 90,
	ActionsPerSecond = 10,
})

export type EnemyDef = {
	DisplayName: string,
	Health: number,
	WalkSpeed: number,
	Damage: number,
	AttackCooldown: number,
	Reach: number,
	Aggro: number,
	Bounty: number,
	Scale: number,
	IsBoss: boolean,
	Ranged: boolean?,
	RangedRange: number?,
	Leaps: boolean?,
	SlowOnHit: number?,
}

ExpressConfig.Enemies = (
	table.freeze({
		ElfZombie = table.freeze({
			DisplayName = "Christmas Elf Zombie",
			Health = 60,
			WalkSpeed = 19,
			Damage = 10,
			AttackCooldown = 1.1,
			Reach = 5,
			Aggro = 140,
			Bounty = 10,
			Scale = 0.8,
			IsBoss = false,
		}),
		FrostWalker = table.freeze({
			DisplayName = "Frost Walker",
			Health = 90,
			WalkSpeed = 15,
			Damage = 12,
			AttackCooldown = 1.3,
			Reach = 5.5,
			Aggro = 160,
			Bounty = 15,
			Scale = 1.1,
			IsBoss = false,
			Leaps = true,
			SlowOnHit = 0.6,
		}),
		Nutcracker = table.freeze({
			DisplayName = "Nutcracker",
			Health = 150,
			WalkSpeed = 12,
			Damage = 14,
			AttackCooldown = 2.6,
			Reach = 5,
			Aggro = 150,
			Bounty = 20,
			Scale = 1.15,
			IsBoss = false,
			Ranged = true,
			RangedRange = 75,
		}),
		MimicHorror = table.freeze({
			DisplayName = "Mimic Horror",
			Health = 110,
			WalkSpeed = 20,
			Damage = 16,
			AttackCooldown = 1,
			Reach = 5.5,
			Aggro = 140,
			Bounty = 25,
			Scale = 0.9,
			IsBoss = false,
		}),
		AbominableSnowman = table.freeze({
			DisplayName = "Abominable Snowman",
			Health = 2600,
			WalkSpeed = 15,
			Damage = 35,
			AttackCooldown = 1.8,
			Reach = 11,
			Aggro = 260,
			Bounty = 400,
			Scale = 2.6,
			IsBoss = true,
		}),
		Krampus = table.freeze({
			DisplayName = "Krampus",
			Health = 6000,
			WalkSpeed = 19,
			Damage = 40,
			AttackCooldown = 1.5,
			Reach = 10,
			Aggro = 300,
			Bounty = 1000,
			Scale = 2.4,
			IsBoss = true,
		}),
	}) :: any
) :: { [string]: EnemyDef }

ExpressConfig.Spawning = table.freeze({
	MaxAliveBase = 16,
	MaxAlivePerPlayer = 4,
	HardCap = 45, -- absolute ceiling per run, forced spawns included (bosses exempt)
	DayInterval = 26,
	NightInterval = 9,
	NightGroup = table.freeze({ 1, 3 }),
	SpawnAheadMin = 70,
	SpawnAheadMax = 220,
	SpawnSideMin = 30,
	SpawnSideMax = 90,
	DespawnDistance = 520,
	LeapRange = 45,
	LeapCooldown = 8,
	BossHealthPerExtraPlayer = 0.35,
	DistanceRamp = 0.5, -- enemy health grows by up to +50% over the 20 km
})

export type WeaponDef = {
	DisplayName: string,
	Kind: string, -- "Melee" | "Hitscan" | "Deployable" | "Throwable" | "Cannon"
	Damage: number,
	Cooldown: number,
	Range: number,
	Spread: number?,
	Pellets: number?,
	Magazine: number?,
	Reserve: number?,
	ReloadTime: number?,
	Arc: number?,
	Uses: number?,
}

ExpressConfig.Weapons = (
	table.freeze({
		SnowShovel = table.freeze({
			DisplayName = "Snow Shovel",
			Kind = "Melee",
			Damage = 34,
			Cooldown = 0.6,
			Range = 8,
			Arc = 75,
		}),
		CandyCaneRifle = table.freeze({
			DisplayName = "Candy-Cane Rifle",
			Kind = "Hitscan",
			Damage = 26,
			Cooldown = 0.2,
			Range = 320,
			Spread = 1.2,
			Pellets = 1,
			Magazine = 14,
			Reserve = 70,
			ReloadTime = 1.6,
		}),
		IcicleShotgun = table.freeze({
			DisplayName = "Icicle Shotgun",
			Kind = "Hitscan",
			Damage = 11,
			Cooldown = 0.9,
			Range = 70,
			Spread = 7,
			Pellets = 7,
			Magazine = 6,
			Reserve = 30,
			ReloadTime = 2.2,
		}),
		PresentBomb = table.freeze({
			DisplayName = "Present Bomb",
			Kind = "Throwable",
			Damage = 140,
			Cooldown = 1.2,
			Range = 18, -- blast radius
			Uses = 3,
		}),
		SnowballTurret = table.freeze({
			DisplayName = "Snowball Turret",
			Kind = "Deployable",
			Damage = 12,
			Cooldown = 1,
			Range = 22, -- placement reach
			Uses = 1,
		}),
		-- Lobs a present from the train's cargo down the chimney you aim at (Supply Shop upgrade).
		PresentCannon = table.freeze({
			DisplayName = "Present Cannon",
			Kind = "Cannon",
			Damage = 0,
			Cooldown = 1.5,
			Range = 170,
		}),
	}) :: any
) :: { [string]: WeaponDef }

ExpressConfig.Turret = table.freeze({
	Range = 75,
	FireInterval = 0.45,
	Damage = 12,
	SlowFactor = 0.7,
	SlowSeconds = 1.5,
	MaxHealth = 220,
	MaxPerRun = 10,
})

ExpressConfig.Hazards = table.freeze({
	CheckInterval = 35, -- seconds between whiteout rolls
	WhiteoutChanceDay = 0.18,
	WhiteoutChanceNight = 0.4,
	WhiteoutDuration = table.freeze({ 40, 70 }),
	WhiteoutVisibility = 0.3,
	WhiteoutFuelMultiplier = 1.5,
	WhiteoutCooldown = 90,
	BlockadePieceHealth = 100, -- 3 shovel swings per piece, 5 pieces; one Present Bomb clears it all
	BlockadeAmbush = table.freeze({ 3, 5 }),
	BlockadeTriggerDistance = 260,
	ShovelReach = 7,
	SleighGoldenGifts = table.freeze({ 2, 3 }),
	KeepClearOfStations = 450,
})

ExpressConfig.Throwables = table.freeze({
	ThrowSpeed = 62,
	ThrowLift = 22,
	Fuse = 1.5,
	MinFalloff = 0.3, -- damage fraction at the blast edge
})

ExpressConfig.Defenses = table.freeze({
	ShutterHealth = 120, -- max health added to a car per steel shutter
	ShutterReduction = 0.1, -- each shutter cuts incoming car damage by 10%...
	MaxShutterReduction = 0.5, -- ...up to 50%
	ShutterSnapRange = 10,
})

-- Anti-softlock rules: nobody gets permanently stuck, separated, or stranded without fuel.
ExpressConfig.Recovery = table.freeze({
	StuckSeconds = 1.6, -- enemy made no progress toward its target for this long -> jump and sidestep
	StuckProgress = 1.5, -- studs that count as progress
	DetourSeconds = 0.9,
	DetourDistance = 9,
	StuckDespawnSeconds = 8, -- non-bosses still stuck this long, with no crew close by, are removed
	StuckDespawnCrewDistance = 70,
	BossUnstickSeconds = 4, -- bosses hop toward their target instead
	LeftBehindDistance = 300, -- a crew member this far from every car...
	LeftBehindSeconds = 10, -- ...for this long is hauled back aboard
	LeftBehindDamage = 15, -- frostbite (never lethal)
	SupplyDropAfter = 25, -- seconds stopped with an empty furnace and nothing burnable nearby
	SupplyDropCooldown = 120,
	SupplyDropSearchRadius = 160,
	SupplyDropFreeCount = 3, -- the first drops bring 2 coal sacks, later ones 1
	-- Eliminated crew rejoin aboard after this long instead of spectating until the next Safe Zone (0 = off).
	-- Off by owner decision (Dec 1): elimination should carry real weight, so revives stay worth buying.
	EliminatedRespawnSeconds = 0,
})

ExpressConfig.Combat = table.freeze({
	MaxOriginOffset = 12, -- client-reported muzzle origin must be this close to the character
	ReviveWindow = 15,
	ReviveHold = 3,
	MedicReviveHold = 1.5,
	ReviveHealthFraction = 0.4,
	CrawlSpeed = 3,
	DefeatGrace = 2,
	BreachPassengerDamageFraction = 0.5,
})

export type DifficultyProfile = {
	EnemyHealth: number,
	EnemySpeed: number,
	EnemyDamage: number,
	SpawnRate: number,
	MimicRate: number,
	FuelBurn: number,
	Payout: number,
	StartBucks: number,
}

ExpressConfig.Difficulty = table.freeze({
	Easy = table.freeze({
		EnemyHealth = 0.75,
		EnemySpeed = 0.9,
		EnemyDamage = 0.7,
		SpawnRate = 0.75,
		MimicRate = 0.06,
		FuelBurn = 0.85,
		Payout = 0.9,
		StartBucks = 300,
	}),
	Normal = table.freeze({
		EnemyHealth = 1,
		EnemySpeed = 1,
		EnemyDamage = 1,
		SpawnRate = 1,
		MimicRate = 0.1,
		FuelBurn = 1,
		Payout = 1,
		StartBucks = 200,
	}),
	Hard = table.freeze({
		EnemyHealth = 1.4,
		EnemySpeed = 1.1,
		EnemyDamage = 1.3,
		SpawnRate = 1.35,
		MimicRate = 0.14,
		FuelBurn = 1.2,
		Payout = 1.5,
		StartBucks = 150,
	}),
	Nightmare = table.freeze({
		EnemyHealth = 1.9,
		EnemySpeed = 1.2,
		EnemyDamage = 1.6,
		SpawnRate = 1.75,
		MimicRate = 0.18,
		FuelBurn = 1.4,
		Payout = 2.2,
		StartBucks = 100,
	}),
}) :: { [string]: DifficultyProfile }

export type ClassPerks = {
	FuelBurn: number, -- crew-wide: the lowest value in the crew applies
	ReviveHold: number?, -- seconds to revive a teammate (default Combat.ReviveHold)
	RangedDamage: number,
	MeleeDamage: number,
	BossDamage: number, -- multiplier on damage dealt to bosses
	ThrowableDamage: number, -- Present Bomb damage
	TurretDamage: number, -- turrets this player deploys
	MaxHealth: number,
	WalkSpeed: number, -- multiplier on 16
	RegenPerSecond: number, -- health regained per second while up
	CarRepairPerSecond: number, -- repairs the car this player stands in
	FrostImmune: boolean, -- Frost Walker hits do not slow
	BountyBonus: number, -- Jingle Bucks from this player's kills
	SellBonus: number, -- crew-wide: the best value in the crew applies
	DeliveryBonus: number, -- crew-wide: present delivery payouts
	StealthBonus: number, -- houses take this much longer to notice this player
	MimicSense: number, -- Mimics within this many studs of this player show every tell, constantly
	LootFind: number, -- crew-wide: extra items at every loot stop
	StartBucks: number, -- added to the crew wallet at departure
	StartFuel: number, -- added to the furnace at departure
	TrainSpeed: number, -- crew-wide: train speed multiplier while this player is aboard the run
	ExtraLoadout: { string },
}

export type ClassInfo = {
	DisplayName: string,
	Rarity: string, -- "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic"
	Description: string,
	Ornaments: number?, -- suggested price (nil = not sold for Ornaments)
	Robux: number?, -- suggested price (nil = not sold for Robux)
}

local DEFAULT_PERKS: ClassPerks = {
	FuelBurn = 1,
	ReviveHold = nil,
	RangedDamage = 1,
	MeleeDamage = 1,
	BossDamage = 1,
	ThrowableDamage = 1,
	TurretDamage = 1,
	MaxHealth = 100,
	WalkSpeed = 1,
	RegenPerSecond = 0,
	CarRepairPerSecond = 0,
	FrostImmune = false,
	BountyBonus = 1,
	SellBonus = 1,
	DeliveryBonus = 1,
	StealthBonus = 1,
	MimicSense = 0,
	LootFind = 0,
	StartBucks = 0,
	StartFuel = 0,
	TrainSpeed = 1,
	ExtraLoadout = {},
}

ExpressConfig.Rarities = table.freeze({ "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" })

-- Every class is an elf role. Rarity marks how distinct a kit is, not raw power: classes are sidegrades, so a
-- Common elf is never useless next to a Legendary one. IDs match Agent 2's `Contracts.ClassConfig` (existing
-- IDs kept so saved ownership survives; display names updated to the elf theme).
local CLASS_DEFS: { [string]: { info: ClassInfo, perks: { [string]: any } } } = {
	-- Common
	Traveler = {
		info = {
			DisplayName = "Trainee Elf",
			Rarity = "Common",
			Description = "A free seat on the last delivery train. 100 health and a trusty Snow Shovel.",
			Ornaments = 0,
			Robux = nil,
		},
		perks = {},
	},
	CoalStoker = {
		info = {
			DisplayName = "Coal Stoker",
			Rarity = "Common",
			Description = "Adds 20% fuel to the furnace at departure. The crew burns 10% less fuel.",
			Ornaments = 30,
			Robux = nil,
		},
		perks = { StartFuel = 20, FuelBurn = 0.9 },
	},
	ToyPacker = {
		info = {
			DisplayName = "Toy Packer",
			Rarity = "Common",
			Description = "Presents delivered by the crew pay 15% more.",
			Ornaments = 35,
			Robux = nil,
		},
		perks = { DeliveryBonus = 1.15 },
	},
	SnowballScout = {
		info = {
			DisplayName = "Snowball Scout",
			Rarity = "Common",
			Description = "Moves 15% faster and starts with a Candy-Cane Rifle.",
			Ornaments = 40,
			Robux = nil,
		},
		perks = { WalkSpeed = 1.15, ExtraLoadout = { "CandyCaneRifle" } },
	},
	-- Uncommon
	Conductor = {
		info = {
			DisplayName = "Conductor",
			Rarity = "Uncommon",
			Description = "The crew burns 20% less fuel. Starts with a Snowball Turret.",
			Ornaments = 60,
			Robux = 99,
		},
		perks = { FuelBurn = 0.8, ExtraLoadout = { "SnowballTurret" } },
	},
	StockingStuffer = {
		info = {
			DisplayName = "Stocking Stuffer",
			Rarity = "Uncommon",
			Description = "Every loot stop holds one extra item for the crew.",
			Ornaments = 70,
			Robux = nil,
		},
		perks = { LootFind = 1 },
	},
	SledMechanic = {
		info = {
			DisplayName = "Sled Mechanic",
			Rarity = "Uncommon",
			Description = "Repairs the train car they stand in (5 health a second). 110 health.",
			Ornaments = 75,
			Robux = nil,
		},
		perks = { CarRepairPerSecond = 5, MaxHealth = 110 },
	},
	CocoaBrewer = {
		info = {
			DisplayName = "Cocoa Brewer",
			Rarity = "Uncommon",
			Description = "Slowly regains health (2 a second) and revives teammates faster.",
			Ornaments = 80,
			Robux = nil,
		},
		perks = { RegenPerSecond = 2, ReviveHold = 2.2 },
	},
	-- Rare
	ElfMedic = {
		info = {
			DisplayName = "Elf Medic",
			Rarity = "Rare",
			Description = "Revives teammates in one quick hold. 110 health.",
			Ornaments = 110,
			Robux = 149,
		},
		perks = { ReviveHold = 1.5, MaxHealth = 110 },
	},
	SantasGuard = {
		info = {
			DisplayName = "Santa's Guard",
			Rarity = "Rare",
			Description = "Deals 25% more ranged damage. 115 health. Starts with an Icicle Shotgun.",
			Ornaments = 120,
			Robux = 199,
		},
		perks = { RangedDamage = 1.25, MaxHealth = 115, ExtraLoadout = { "IcicleShotgun" } },
	},
	ReindeerWrangler = {
		info = {
			DisplayName = "Reindeer Wrangler",
			Rarity = "Rare",
			Description = "Immune to Frost Walker chills, moves 10% faster, 125 health.",
			Ornaments = 125,
			Robux = nil,
		},
		perks = { FrostImmune = true, WalkSpeed = 1.1, MaxHealth = 125 },
	},
	CandyCaneMarksman = {
		info = {
			DisplayName = "Candy-Cane Marksman",
			Rarity = "Rare",
			Description = "Starts with a Candy-Cane Rifle and deals 35% more ranged damage.",
			Ornaments = 130,
			Robux = nil,
		},
		perks = { RangedDamage = 1.35, ExtraLoadout = { "CandyCaneRifle" } },
	},
	LanternKeeper = {
		info = {
			DisplayName = "Lantern Keeper",
			Rarity = "Rare",
			Description = "Houses take twice as long to notice them sneaking in. Mimics near them twitch constantly.",
			Ornaments = 140,
			Robux = nil,
		},
		perks = { StealthBonus = 2, MimicSense = 20 },
	},
	-- Epic
	RichKid = {
		info = {
			DisplayName = "Rich Kid",
			Rarity = "Epic",
			Description = "Adds 150 Jingle Bucks to the crew wallet at departure. Loot sells for 30% more.",
			Ornaments = 180,
			Robux = 199,
		},
		perks = { StartBucks = 150, SellBonus = 1.3 },
	},
	KrampusHunter = {
		info = {
			DisplayName = "Krampus Hunter",
			Rarity = "Epic",
			Description = "50% more melee and 35% more boss damage. 135 health. Starts with Present Bombs.",
			Ornaments = 200,
			Robux = 249,
		},
		perks = { MeleeDamage = 1.5, BossDamage = 1.35, MaxHealth = 135, ExtraLoadout = { "PresentBomb" } },
	},
	NutcrackerCaptain = {
		info = {
			DisplayName = "Nutcracker Captain",
			Rarity = "Epic",
			Description = "30% more melee damage, 150 health, and double Jingle Bucks from kills.",
			Ornaments = 210,
			Robux = nil,
		},
		perks = { MeleeDamage = 1.3, MaxHealth = 150, BountyBonus = 2 },
	},
	PresentBomber = {
		info = {
			DisplayName = "Present Bomber",
			Rarity = "Epic",
			Description = "Starts with Present Bombs that hit 40% harder.",
			Ornaments = 220,
			Robux = nil,
		},
		perks = { ThrowableDamage = 1.4, ExtraLoadout = { "PresentBomb" } },
	},
	-- Legendary
	HeadElf = {
		info = {
			DisplayName = "Head Elf",
			Rarity = "Legendary",
			Description = "Leads the crew: deliveries pay 20% more and the crew burns 10% less fuel. Starts with a rifle.",
			Ornaments = 350,
			Robux = 399,
		},
		perks = { DeliveryBonus = 1.2, FuelBurn = 0.9, ExtraLoadout = { "CandyCaneRifle" } },
	},
	SnowQueensElf = {
		info = {
			DisplayName = "Snow Queen's Elf",
			Rarity = "Legendary",
			Description = "Turrets they place hit 60% harder. Immune to chills. Starts with a Snowball Turret.",
			Ornaments = 375,
			Robux = 399,
		},
		perks = { TurretDamage = 1.6, FrostImmune = true, ExtraLoadout = { "SnowballTurret" } },
	},
	SantasApprentice = {
		info = {
			DisplayName = "Santa's Apprentice",
			Rarity = "Legendary",
			Description = "15% more damage of every kind, 125 health, 10% faster. Starts with a rifle.",
			Ornaments = 400,
			Robux = 449,
		},
		perks = {
			RangedDamage = 1.15,
			MeleeDamage = 1.15,
			MaxHealth = 125,
			WalkSpeed = 1.1,
			ExtraLoadout = { "CandyCaneRifle" },
		},
	},
	-- Mythic (spin / event exclusives)
	RudolphsNavigator = {
		info = {
			DisplayName = "Rudolph's Navigator",
			Rarity = "Mythic",
			Description = "The train runs 10% faster while they ride. Houses take 50% longer to notice them.",
			Ornaments = nil,
			Robux = nil,
		},
		perks = { TrainSpeed = 1.1, StealthBonus = 1.5 },
	},
	ReformedGrinch = {
		info = {
			DisplayName = "Reformed Grinch",
			Rarity = "Mythic",
			Description = "Knows a thief: double Jingle Bucks from kills, 30% more melee damage, and every loot stop holds an extra item.",
			Ornaments = nil,
			Robux = nil,
		},
		perks = { BountyBonus = 2, MeleeDamage = 1.3, LootFind = 1 },
	},
}

local classes: { [string]: ClassPerks } = {}
local catalog: { [string]: ClassInfo } = {}
for id, def in CLASS_DEFS do
	local perks = table.clone(DEFAULT_PERKS) :: any
	for key, value in def.perks do
		perks[key] = value
	end
	perks.ExtraLoadout = table.freeze(table.clone(perks.ExtraLoadout))
	classes[id] = table.freeze(perks)
	catalog[id] = table.freeze(def.info)
end

ExpressConfig.Classes = table.freeze(classes) :: { [string]: ClassPerks }
ExpressConfig.ClassCatalog = table.freeze(catalog) :: { [string]: ClassInfo }
ExpressConfig.DefaultClass = "Traveler"

-- Older gameplay names (before class ids matched Core's) still resolve.
ExpressConfig.ClassAliases = table.freeze({
	default = "Traveler",
	trainee = "Traveler",
	engineer = "Conductor",
	stoker = "CoalStoker",
	medic = "ElfMedic",
	gunner = "SantasGuard",
	brawler = "KrampusHunter",
	scavenger = "RichKid",
	scout = "SnowballScout",
	grinch = "ReformedGrinch",
}) :: { [string]: string }

-- No ranged weapon at departure: rifles come from classes, the Supply Shop and loot.
ExpressConfig.BaseLoadout = table.freeze({ "SnowShovel" })

ExpressConfig.Shop = table.freeze({
	PassengerCar = 300,
	ArmoredFlatbed = 450,
	Coal = 40,
	AmmoBox = 30,
	Medkit = 60,
	SnowballTurret = 200,
	CandyCaneRifle = 250,
	PresentCannon = 400,
	PresentSack = 60,
	IcicleShotgun = 350,
	PresentBomb = 120,
	SteelShutter = 150,
	RepairPlanks = 80,
}) :: { [string]: number }

ExpressConfig.Debug = table.freeze({
	-- Chat commands (/help) are always on in Studio. List user IDs here to allow them in a private live test place.
	AllowedUserIds = table.freeze({}) :: { number },
})

ExpressConfig.Hud = table.freeze({
	Interval = 0.25,
	SafeZoneNearbyDistance = 400,
})

-- Placeholder audio: empty until the owner picks licensed sounds. Empty IDs are never played.
ExpressConfig.Sounds = table.freeze({
	Horn = "",
	Furnace = "",
	Rifle = "",
	Shovel = "",
	Explosion = "",
}) :: { [string]: string }

function ExpressConfig.ResolveDifficulty(name: string?): (string, DifficultyProfile)
	local key = if type(name) == "string" then name else "Normal"
	for candidate, profile in ExpressConfig.Difficulty do
		if string.lower(candidate) == string.lower(key) then
			return candidate, profile
		end
	end
	return "Normal", ExpressConfig.Difficulty.Normal
end

function ExpressConfig.ResolveClass(name: string?): (string, ClassPerks)
	local key = string.lower(if type(name) == "string" then name else "")
	key = string.gsub(key, "[^%a]", "")
	local resolved = ExpressConfig.ClassAliases[key]
	if not resolved then
		for candidate in ExpressConfig.Classes do
			if string.lower(candidate) == key then
				resolved = candidate
				break
			end
		end
	end
	resolved = resolved or ExpressConfig.DefaultClass
	return resolved, ExpressConfig.Classes[resolved]
end

function ExpressConfig.ResolveCarType(name: any): string?
	if type(name) ~= "string" then
		return nil
	end
	local compact = string.gsub(name, "[^%a]", "")
	local direct = ExpressConfig.CarAliases[compact]
	if direct then
		return direct
	end
	for alias, carType in ExpressConfig.CarAliases do
		if string.lower(alias) == string.lower(compact) then
			return carType
		end
	end
	return nil
end

return ExpressConfig
