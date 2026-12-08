--!strict
-- Every North Pole Express pacing and balance number lives here, so tuning never needs a code change.
-- Distances are studs (1 stud = 1 m for the 60 km route); times are seconds.

local RouteConfig = require(script.Parent.RouteConfig)

local ExpressConfig = {}

ExpressConfig.Track = table.freeze({
	StartZ = 40, -- locomotive front at run start
	FinishZ = 60000, -- 60.0 km: North Pole Sanctuary
	EndZ = 60140, -- buffer stop inside the Sanctuary; the train can never pass this
	LaneSpacing = 3000, -- each concurrent run gets its own lane along X
	FirstLaneX = 3000, -- keeps lanes clear of anything at the world origin
	GroundY = 0,
	RailGauge = 8, -- wide gauge so the big drivers show outside the frame of the 14-wide cars
	RailTopY = 1.3,
	ChunkLength = 200,
	ChunksAhead = 6,
	ChunksBehind = 2,
	PlayerKeepRadius = 320, -- chunks near any run player stay loaded
	WorldHalfWidth = 380,
	FeatureSpawnAhead = 900,
	FeatureDespawnBehind = 700,
})

-- What the crew rides (look only: TrainController, cars, fuel, furnace and HUD work the same either way).
--   "Sleigh"  Santa's big sleigh pulled by a reindeer team (uploaded mesh AssetIds.Meshes.SantaSleigh), cars on
--             runners, and a packed sled trail instead of rails. Owner's Dec 3 theme pick.
--   "Train"   the steam locomotive on rails.
-- Client text should say Nouns.* instead of hard-coding "train"/"locomotive".
ExpressConfig.Vehicle = table.freeze({
	Kind = "Sleigh",
	Nouns = table.freeze({
		Vehicle = "Sleigh",
		Lead = "Santa's Sleigh",
		Car = "Sled",
		Driver = "Sleigh Driver",
		Fuel = "Magic Stove",
	}),
})

ExpressConfig.Train = table.freeze({
	Speeds = table.freeze({ REVERSE = -14, STOP = 0, HALF = 28, FULL = 55 }) :: { [string]: number },
	ThrottleOrder = table.freeze({ "REVERSE", "STOP", "HALF", "FULL" }) :: { string },
	Acceleration = 5.5,
	-- Playtest: stopping took too long and coasted past houses. Easing off the throttle brakes at Braking; holding
	-- the brake (S at an empty throttle) brakes at FullBraking: FULL to a stop in about 1.4 s.
	Braking = 24,
	FullBraking = 40,
	BrakeHoldSeconds = 0.4, -- a brake request lasts this long; the driver's client repeats it while S is held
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
	CarryMode = "ClientDelta",
})

ExpressConfig.Fuel = table.freeze({
	-- ~2.8 km at full throttle (1 fuel ≈ 61 m at FULL, 67 m at HALF). Sleighbell Halt is at 4 km, so every crew
	-- buys coal at the depot before leaving (Depot.CoalPrice; a sack is 25 fuel, ~1.6 km). There is no free coal.
	Start = 50,
	Max = 100,
	BurnPerSecond = table.freeze({ REVERSE = 0.4, STOP = 0.02, HALF = 0.42, FULL = 0.9 }) :: { [string]: number },
	NightMultiplier = 1.15,
	FurnaceReach = 9, -- an item this close to the furnace mouth burns on drop
	StoveWarmRadius = 10, -- standing this close to the furnace mouth thaws the Frosted slow
	FurnaceDropInRadius = 3.8, -- physical drop-in radius inside/against the stove mouth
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
	DaySeconds = 360, -- 6 min twilight
	NightSeconds = 240, -- 4 min blizzard night (about 12 nights in a 2-hour run)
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
	-- Fare: every rider costs Ornaments up front (x the archetype's Ornament multiplier), paid back by the
	-- delivery payout. Short on Ornaments? The rest is paid in Jingle Bucks, so a ride is never refused. A
	-- rider who dies, is kicked off or turns out to be a Mimic keeps the fare.
	FareOrnaments = 2,
	FareBucksPerOrnament = 15,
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
	RestockCount = 4, -- free presents from each station's Present Pile, refilled every time the train docks there
	RestockCooldown = 90, -- seconds after an unload before a dock refills it (stop-start at one platform isn't a visit)
	ThrowMinSpeed = 20, -- a flick slower than this is just a drop
	ThrowMaxSpeed = 75,
	ThrowLift = 12,
	CannonAimAssist = 16, -- a chimney this close to the aim line is locked on
	CannonFlightSpeed = 70,
	BossDrop = "GoldenGift",
	-- Unwrapping: hold R on any present to open it for a random item (LootTables.PresentUnwrap / GoldenUnwrap)
	-- or, sometimes, a weapon. The present's delivery money is lost: a gamble against a sure payout.
	Unwrap = table.freeze({
		HoldSeconds = 1,
		RevealDelay = 0.75, -- the client plays the shake-and-pop while the server waits to drop the prize
		WeaponChance = 0.12,
		GoldenWeaponChance = 0.4,
		Weapons = table.freeze({
			"CandyCaneRifle",
			"IcicleShotgun",
			"PeppermintRevolver",
			"FrostbiteCarbine",
			"PresentBomb",
		}),
	}),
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
	CaughtAmbush = 2, -- monsters drawn by the commotion...
	CaughtAmbushDelay = 3, -- ...arriving outside the house this many seconds later
	CaughtFine = 60, -- Jingle Bucks the crew pays when someone is caught (plus the held present is taken back)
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

-- Safe Stops (World/SafeStopBuilder): one at the end of each of legs 1-5 (RouteConfig.Route.Spine), named and
-- dressed after the leg variant the run rolled, plus two with their own name and theme that close the longest
-- gaps at either end of the line (owner, Dec 4: a stop every 8 to 12 minutes; 0-8 km and 50-60 km had none).
export type StationDef = { Z: number, Name: string, Theme: string? }
local STATIONS: { StationDef } = {
	{ Z = 4000, Name = "Sleighbell Halt", Theme = "Candy" },
	{ Z = 8000, Name = "Candy Cane Junction" },
	{ Z = 18000, Name = "Lowlands Station" },
	{ Z = 28000, Name = "Highlands Station" },
	{ Z = 40000, Name = "Deep Woods Station" },
	{ Z = 50000, Name = "Long Night Station" },
	{ Z = 55000, Name = "Last Watch Fort", Theme = "Fort" },
}
for _, station in STATIONS do
	table.freeze(station)
end

ExpressConfig.SafeZones = table.freeze({
	Stations = table.freeze(STATIONS),
	SanctuaryName = "North Pole Sanctuary",
	StationHalfLength = 170, -- the locomotive must stop within this many studs of the station marker
	-- Enemies never spawn this close to a station. They may walk in, though: the Station Guards shoot them.
	SafeRadius = 140,
	DockMaxSpeed = 2,
	RepairFraction = 0.5, -- of missing car health, restored on the first stop at each station
	SellPadSize = Vector3.new(14, 1, 14),
	VictoryOrnaments = 50,
	HealCost = 40, -- Infirmary: heal one crew member to full
	RepairCost = 150, -- Repair Yard: restore every car to full
	-- Station Guards (six per stop, on the corner towers and the gate walks): unkillable, never shoot players,
	-- aim like the deployed Snowball Turret (TurretService.Acquire).
	Guards = table.freeze({
		Range = 80,
		Damage = 34,
		FireInterval = 0.8,
	}),
})

export type BossDef = {
	SpawnAtTrainZ: number,
	GateZ: number,
	Enemy: string,
}

ExpressConfig.Bosses = table.freeze({
	Snowman = table.freeze({ SpawnAtTrainZ = 17000, GateZ = 17700, Enemy = "AbominableSnowman" }),
	NutcrackerKing = table.freeze({ SpawnAtTrainZ = 39000, GateZ = 39700, Enemy = "NutcrackerKing" }),
	Krampus = table.freeze({ SpawnAtTrainZ = 59000, GateZ = 59700, Enemy = "Krampus" }),
}) :: { [string]: BossDef }

ExpressConfig.BossMechanics = table.freeze({
	NutcrackerKing = table.freeze({
		VolleyInterval = table.freeze({ 7, 9 }), -- phase 1: marks up to 3 crew, then fires on each mark
		VolleyTargets = 3,
		VolleyRadius = 6,
		VolleyDamage = 24,
		VolleyTelegraph = 1.3,
		SummonInterval = 16,
		SummonCount = 3, -- Nutcracker soldiers
		PhaseTwoAt = 0.5,
		CannonInterval = 5, -- phase 2: a wide cannon blast at the crew's centre
		CannonRadius = 11,
		CannonDamage = 34,
		CannonTelegraph = 1.6,
		PhaseTwoSpeed = 1.2,
		AmmoDrops = 3, -- ammo boxes knocked loose at phase two
	}),
	Snowman = table.freeze({
		BoulderInterval = table.freeze({ 6, 8 }),
		BoulderRange = 110,
		BoulderMinRange = 14,
		BoulderRadius = 7,
		BoulderDamage = 30,
		BoulderTelegraph = 1.4,
		SlamRadius = 19, -- his fists land well ahead of a 4.6-scale body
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
		ChainRadius = 15, -- phase 2 chain sweep (arms span ~14 studs at scale 4)
		ChainDamage = 28,
		ChainTelegraph = 1,
		ChainCooldown = 9,
	}),
})

-- Mid-leg Halts (RouteConfig Route.Rolls.Halt, World/HaltPlaces): small service stops between Safe Stops.
ExpressConfig.Halts = table.freeze({
	TrackGap = 16, -- studs from the track centre to the halt's near edge
	FishPerHole = 1, -- Ice-Fishing Camp: each hole gives this many Frozen Fish per run
	CoalPerFish = 1, -- coal sacks the camp's fisher trades for each fish left by his barrel
	BarterRadius = 9, -- fish within this many studs of the barrel are traded
	StableRepair = 0.5, -- Reindeer Livery: share of the locomotive's missing health restored, once per run
	StableReach = 200, -- the locomotive must be stopped this close (along the line) to be patched
})

ExpressConfig.Poi = table.freeze({
	Kinds = table.freeze({ "SnowedInCabin", "AbandonedToyShop", "FrozenDepot" }),
	MinOffset = 55,
	MaxOffset = 95,
	AmbushRadius = 130,
})

-- Route content (spine, leg variants, biomes, places, station themes, hired hands, side quests, rare finds)
-- lives in RouteConfig and is re-exported here so every tuning number is still read from ExpressConfig.
export type RouteEntry = RouteConfig.RouteEntry
export type RouteRoll = RouteConfig.RouteRoll
export type RouteSlot = RouteConfig.RouteSlot
export type RouteLeg = RouteConfig.RouteLeg
export type SpineLeg = RouteConfig.SpineLeg
export type VariantDef = RouteConfig.VariantDef
export type DangerDef = RouteConfig.DangerDef
export type BiomeDef = RouteConfig.BiomeDef
export type PropSpec = RouteConfig.PropSpec
export type PlaceDef = RouteConfig.PlaceDef
export type StationTheme = RouteConfig.StationTheme
export type HandDef = RouteConfig.HandDef
export type SideQuestDef = RouteConfig.SideQuestDef
ExpressConfig.Route = RouteConfig.Route
ExpressConfig.Variants = RouteConfig.Variants
ExpressConfig.Biomes = RouteConfig.Biomes
ExpressConfig.Places = RouteConfig.Places
ExpressConfig.StationThemes = RouteConfig.StationThemes
ExpressConfig.Hands = RouteConfig.Hands
ExpressConfig.Hiring = RouteConfig.Hiring
ExpressConfig.SideQuests = RouteConfig.SideQuests
ExpressConfig.Vault = RouteConfig.Vault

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
		CoalCrate = table.freeze({
			DisplayName = "Coal Crate",
			Fuel = 45,
			Sell = 18,
			Size = Vector3.new(3, 2.2, 3),
		}),
		StarShard = table.freeze({
			DisplayName = "Star Shard",
			Fuel = 0,
			Sell = 500,
			Size = Vector3.new(1.4, 1.4, 1.4),
		}),
		MailSack = table.freeze({
			DisplayName = "Mail Sack",
			Fuel = 4,
			Sell = 0,
			Size = Vector3.new(2, 1.6, 1.4),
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
		-- Dec 3 trail supplies (ChatGPT's items): heals, armor and the rare hidden Candy Bond.
		Bandage = 2,
		HotCocoa = 2,
		KnitHelmet = 1,
		CandyBond = 1,
	}),
	AbandonedToyShop = table.freeze({
		GiftCrate = 5,
		GoldenGift = 1,
		AmmoBox = 2,
		Medkit = 1,
		Coal = 1,
		PaddedCoat = 1,
		CandyBond = 1,
	}),
	FrozenDepot = table.freeze({
		Coal = 6,
		Firewood = 2,
		AmmoBox = 3,
		GiftCrate = 1,
		SteelShutter = 2,
		RepairPlanks = 2,
		Bandage = 1,
		CandyBond = 1,
	}),
	EnemyDrop = table.freeze({ Coal = 2, AmmoBox = 3, Medkit = 1, RepairPlanks = 1, GiftCrate = 1 }),
	SleighCrashSite = table.freeze({ GiftCrate = 3, AmmoBox = 2, Medkit = 2, SteelShutter = 1, HotCocoa = 1 }),
	VaultHoard = table.freeze({ GoldenGift = 5, StarShard = 1, GiftCrate = 2, CandyBond = 2 }),
	-- What an unwrapped present turns into (Presents.Unwrap).
	PresentUnwrap = table.freeze({
		Medkit = 3,
		AmmoBox = 3,
		Coal = 2,
		Firewood = 2,
		RepairPlanks = 2,
		SteelShutter = 1,
		StarlightCoal = 1,
	}),
	GoldenUnwrap = table.freeze({
		StarShard = 2,
		StarlightCoal = 3,
		Medkit = 2,
		AmmoBox = 2,
		SteelShutter = 1,
	}),
}) :: { [string]: { [string]: number } }

ExpressConfig.LootCounts = table.freeze({
	SnowedInCabin = table.freeze({ 3, 5 }),
	AbandonedToyShop = table.freeze({ 4, 6 }),
	FrozenDepot = table.freeze({ 4, 6 }),
	SleighCrashSite = table.freeze({ 2, 3 }),
}) :: { [string]: { number } }

-- Every route place with its own loot table gets one under its kind (RouteConfig.Places).
do
	local merged = table.clone(ExpressConfig.LootTables)
	local counts = table.clone(ExpressConfig.LootCounts)
	for kind, def in RouteConfig.Places do
		if def.Loot and not merged[kind] then
			merged[kind] = table.freeze(table.clone(def.Loot))
		end
		if def.LootCount and not counts[kind] then
			counts[kind] = table.freeze(table.clone(def.LootCount))
		end
	end
	ExpressConfig.LootTables = table.freeze(merged)
	ExpressConfig.LootCounts = table.freeze(counts)
end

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
	CarDamage: number?, -- multiplier on damage dealt to train cars (Gingerbread Brutes wreck them)
	Swarm: { number }?, -- ambient spawns arrive as a group of this size
	-- Lobbed attack: a telegraph ring marks where it lands; step out of it in time to dodge.
	Lob: {
		Range: number,
		MinRange: number,
		Radius: number,
		Damage: number,
		Telegraph: number,
		Cooldown: number,
		Slow: number?,
	}?,
	Aura: { Radius: number, Speed: number, Damage: number }?, -- buffs other enemies nearby while alive
	Stealth: number?, -- nearly invisible until a crew member is within this many studs
	Look: { [string]: any }?, -- appearance for EnemyService (skin, shirt, pants, hat, hatColor, eyeColor, ...)
}

ExpressConfig.Enemies = (
	table.freeze({
		ElfZombie = table.freeze({
			DisplayName = "Naughty Elf",
			Health = 60,
			WalkSpeed = 15.5,
			Damage = 10,
			AttackCooldown = 1.1,
			Reach = 5,
			Aggro = 140,
			Bounty = 10,
			Scale = 0.8,
			IsBoss = false,
		}),
		FrostWalker = table.freeze({
			DisplayName = "Frostbitten Elf",
			Health = 65,
			WalkSpeed = 14,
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
		-- Route enemies (RouteConfig variant rosters decide where each one appears).
		GingerbreadBrute = table.freeze({
			DisplayName = "Gingerbread Brute",
			Health = 260,
			WalkSpeed = 11,
			Damage = 22,
			AttackCooldown = 2,
			Reach = 6.5,
			Aggro = 140,
			Bounty = 30,
			Scale = 1.5,
			IsBoss = false,
			CarDamage = 2,
			Look = table.freeze({
				skin = Color3.fromRGB(160, 98, 54),
				shirt = Color3.fromRGB(160, 98, 54),
				pants = Color3.fromRGB(150, 90, 50),
				hat = "None",
				eyeColor = Color3.fromRGB(250, 250, 250),
				scarf = Color3.fromRGB(230, 40, 50),
			}),
		}),
		IcicleImp = table.freeze({
			DisplayName = "Icicle Imp",
			Health = 30,
			WalkSpeed = 24,
			Damage = 6,
			AttackCooldown = 0.8,
			Reach = 4,
			Aggro = 170,
			Bounty = 6,
			Scale = 0.55,
			IsBoss = false,
			Leaps = true,
			Swarm = table.freeze({ 3, 5 }),
			Look = table.freeze({
				skin = Color3.fromRGB(170, 230, 255),
				shirt = Color3.fromRGB(110, 200, 245),
				pants = Color3.fromRGB(90, 170, 220),
				hat = "Horns",
				hatColor = Color3.fromRGB(220, 245, 255),
				eyeColor = Color3.fromRGB(40, 120, 255),
				material = Enum.Material.Ice,
			}),
		}),
		Yeti = table.freeze({
			DisplayName = "Yeti",
			Health = 220,
			WalkSpeed = 13,
			Damage = 18,
			AttackCooldown = 1.6,
			Reach = 7,
			Aggro = 190,
			Bounty = 35,
			Scale = 1.6,
			IsBoss = false,
			Lob = table.freeze({
				Range = 90,
				MinRange = 16,
				Radius = 7,
				Damage = 26,
				Telegraph = 1.4,
				Cooldown = 6,
			}),
			Look = table.freeze({
				skin = Color3.fromRGB(225, 232, 240),
				shirt = Color3.fromRGB(215, 222, 232),
				pants = Color3.fromRGB(205, 212, 222),
				hat = "None",
				eyeColor = Color3.fromRGB(60, 160, 255),
				material = Enum.Material.Snow,
			}),
		}),
		ToyDrummer = table.freeze({
			DisplayName = "Toy Soldier Drummer",
			Health = 80,
			WalkSpeed = 14,
			Damage = 8,
			AttackCooldown = 1.4,
			Reach = 5,
			Aggro = 150,
			Bounty = 25,
			Scale = 1,
			IsBoss = false,
			Aura = table.freeze({ Radius = 40, Speed = 1.3, Damage = 1.25 }),
			Look = table.freeze({
				skin = Color3.fromRGB(234, 192, 160),
				shirt = Color3.fromRGB(30, 60, 160),
				pants = Color3.fromRGB(250, 250, 250),
				hat = "Helmet",
				hatColor = Color3.fromRGB(176, 28, 36),
				eyeColor = Color3.fromRGB(16, 16, 18),
			}),
		}),
		IceWitch = table.freeze({
			DisplayName = "Ice Witch",
			Health = 90,
			WalkSpeed = 14,
			Damage = 8,
			AttackCooldown = 1.5,
			Reach = 5,
			Aggro = 180,
			Bounty = 28,
			Scale = 1,
			IsBoss = false,
			Lob = table.freeze({
				Range = 85,
				MinRange = 10,
				Radius = 8,
				Damage = 20,
				Telegraph = 1.1,
				Cooldown = 4.5,
				Slow = 0.55,
			}),
			Look = table.freeze({
				skin = Color3.fromRGB(200, 220, 240),
				shirt = Color3.fromRGB(70, 60, 140),
				pants = Color3.fromRGB(50, 40, 110),
				hat = "ElfHat",
				hatColor = Color3.fromRGB(50, 40, 110),
				eyeColor = Color3.fromRGB(110, 230, 255),
			}),
		}),
		ShadowElf = table.freeze({
			DisplayName = "Shadow Elf",
			Health = 70,
			WalkSpeed = 22,
			Damage = 15,
			AttackCooldown = 0.9,
			Reach = 5,
			Aggro = 160,
			Bounty = 22,
			Scale = 0.85,
			IsBoss = false,
			Stealth = 28,
			Look = table.freeze({
				skin = Color3.fromRGB(40, 36, 48),
				shirt = Color3.fromRGB(20, 18, 26),
				pants = Color3.fromRGB(20, 18, 26),
				hat = "ElfHat",
				hatColor = Color3.fromRGB(20, 18, 26),
				eyeColor = Color3.fromRGB(255, 60, 40),
			}),
		}),
		FrostWolf = table.freeze({
			DisplayName = "Frost Wolf",
			Health = 48,
			WalkSpeed = 26,
			Damage = 9,
			AttackCooldown = 0.9,
			Reach = 4.5,
			Aggro = 220,
			Bounty = 9,
			Scale = 1,
			IsBoss = false,
			Leaps = true,
			Swarm = table.freeze({ 3, 4 }), -- they hunt in packs
			Look = table.freeze({
				skin = Color3.fromRGB(176, 190, 206),
				shirt = Color3.fromRGB(150, 164, 182),
				pants = Color3.fromRGB(120, 134, 152),
				hat = "None",
				eyeColor = Color3.fromRGB(110, 220, 255),
			}),
		}),
		NutcrackerKing = table.freeze({
			DisplayName = "The Nutcracker King",
			Health = 4200,
			WalkSpeed = 13,
			Damage = 32,
			AttackCooldown = 1.6,
			Reach = 11,
			Aggro = 280,
			Bounty = 700,
			Scale = 3.3, -- a giant: bosses tower over the crew
			IsBoss = true,
			Look = table.freeze({
				skin = Color3.fromRGB(234, 192, 160),
				shirt = Color3.fromRGB(176, 28, 36),
				pants = Color3.fromRGB(16, 16, 18),
				hat = "Helmet",
				hatColor = Color3.fromRGB(240, 190, 60),
				eyeColor = Color3.fromRGB(16, 16, 18),
				scarf = Color3.fromRGB(240, 190, 60),
			}),
		}),
		AbominableSnowman = table.freeze({
			DisplayName = "Abominable Snowman",
			Health = 2600,
			WalkSpeed = 15,
			Damage = 35,
			AttackCooldown = 1.8,
			Reach = 17,
			Aggro = 260,
			Bounty = 400,
			Scale = 4.6, -- a giant: bosses tower over the crew
			IsBoss = true,
		}),
		Krampus = table.freeze({
			DisplayName = "Krampus",
			Health = 6000,
			WalkSpeed = 15.5,
			Damage = 40,
			AttackCooldown = 1.5,
			Reach = 15,
			Aggro = 300,
			Bounty = 1000,
			Scale = 4, -- a giant: bosses tower over the crew
			IsBoss = true,
		}),
	}) :: any
) :: { [string]: EnemyDef }

ExpressConfig.Spawning = table.freeze({
	MaxAliveBase = 10,
	MaxAlivePerPlayer = 4,
	HardCap = 45, -- absolute ceiling per run, forced spawns included (bosses exempt)
	-- Playtest 1: "not seeing any enemies". Leg 1 by day was one lone elf every ~80 s, 30-90 studs off to the side,
	-- passed before anyone saw it. Daytime now comes twice as often, in ones and twos, close to the line.
	DayInterval = 28,
	NightInterval = 18,
	DayGroup = table.freeze({ 1, 2 }),
	NightGroup = table.freeze({ 1, 2 }),
	SpawnAheadMin = 90,
	SpawnAheadMax = 220,
	SpawnSideMin = 12,
	SpawnSideMax = 45,
	-- A scripted first encounter once the train is this far past the depot (studs), so every run meets the Krew early.
	FirstEncounterAt = 450,
	FirstEncounterGroup = 3,
	DespawnDistance = 520,
	LeapRange = 14,
	LeapCooldown = 12,
	BossHealthPerExtraPlayer = 0.35,
	-- Enemy strength and spawn rate come from the leg's Danger (RouteConfig.Route.Spine), on top of difficulty.
	EliteHealth = 1.6, -- an Elite has this much more health...
	EliteDamage = 1.25, -- ...hits this much harder...
	EliteBounty = 2, -- ...and is worth this much more
	NightDangerStep = 0.04, -- every night after the first adds this much to night spawn rate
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
	Duration: number?, -- Snow Globe: seconds enemies stay frozen
	Freeze: number?, -- Snow Globe: damage multiplier on frozen enemies
}

ExpressConfig.Weapons = (
	table.freeze({
		Sack = table.freeze({
			DisplayName = "Sack",
			Kind = "Sack",
			Damage = 0,
			Cooldown = 0.25,
			Range = 14,
		}),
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
	-- Playtest 1: an auto-aiming turret from the first second trivialised leg 1. Turrets now fire only when a player
	-- sits in the gunner's seat and aims; a small assist cone helps on phones.
	Manned = true,
	AimAssistDegrees = 6,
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
	-- Placing a character at the depot, a station or a stopped train asks the player's device to keep it frozen
	-- until it can see the ground there (GroundHoldClient), so a phone on a live server never falls through a depot
	-- it has not loaded yet. The hold is always lifted after this long, whatever happens.
	PlaceHoldCap = 3, -- playtest: 8 s frozen in place read as a bug
	-- A crew member below this height fell through the world: they are brought back, not killed.
	VoidCatchY = -60,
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
			Description = "Immune to Frostbitten Elf chills, moves 10% faster, 125 health.",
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

-- Physics-first carry: players start with hands empty for grabbing loot and a Snow Shovel in slot 1.
-- Playtest 1: "no bag?". Every player starts with the Sack (10 slots: Store / Unstore in ItemDragService).
ExpressConfig.BaseLoadout = table.freeze({ "SnowShovel", "Sack" })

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
	-- The experience owner gets the commands in a published copy too (the friends' test place). LAUNCH: set false.
	CreatorCommands = false,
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

-- Dec 3 gameplay additions extend the original frozen catalogs.
ExpressConfig.TrailSupplies = (
	table.freeze({
		Bandage = {
			DisplayName = "Bandage Roll",
			Fuel = 0,
			Sell = 6,
			Heal = 25,
			Size = Vector3.new(1, 0.7, 1),
		},
		HotCocoa = { DisplayName = "Hot Cocoa", Fuel = 0, Sell = 8, Heal = 35, Size = Vector3.new(1, 1.2, 1) },
		KnitHelmet = { DisplayName = "Knit Helmet", Fuel = 0, Sell = 24, Size = Vector3.new(1.5, 1, 1.5) },
		PaddedCoat = { DisplayName = "Padded Coat", Fuel = 0, Sell = 45, Size = Vector3.new(2, 1, 1.5) },
		CandyBond = { DisplayName = "Candy Bond", Fuel = 0, Sell = 0, Size = Vector3.new(1.6, 0.2, 1) },
		BanditRifle = {
			DisplayName = "Dropped Candy Cane Rifle",
			Fuel = 0,
			Sell = 55,
			Size = Vector3.new(3, 0.5, 0.6),
		},
	}) :: any
) :: { [string]: ItemDef }
do
	local items: { [string]: ItemDef } = table.clone(ExpressConfig.Items)
	for id, def in ExpressConfig.TrailSupplies do
		items[id] = table.freeze(def)
	end
	ExpressConfig.Items = table.freeze(items)
end
ExpressConfig.Outfitter =
	table.freeze({ Bandage = 18, HotCocoa = 26, KnitHelmet = 90, PaddedCoat = 160 }) :: { [string]: number }
ExpressConfig.Armor = table.freeze({ KnitHelmet = 0.12, PaddedCoat = 0.23 }) :: { [string]: number }
ExpressConfig.CargoWeight = table.freeze({
	GoldIngot = 12,
	CoalCrate = 10,
	GiftCrate = 6,
	SteelShutter = 8,
	RepairPlanks = 4,
	Coal = 4,
}) :: { [string]: number }
ExpressConfig.Trail = table.freeze({
	BondOrnaments = 12,
	WeightPenalty = 0.025,
	MinimumWalkFactor = 0.55,
	MountSpeed = 68,
	MountModel = "ReindeerModel",
	BanditChance = 0.24,
	RifleDropChance = 0.22,
	BountyStart = 1800,
	BountySpacing = 8000,
	BountyNames = table.freeze({ "Peppermint Jack", "Black-Ice Belle", "The Tinsel Kid" }),
	FortifyLimit = 8,
	PlankHealth = 55,
	SteelHealth = 100,
})
do
	local enemies = table.clone(ExpressConfig.Enemies)
	local bandit = table.clone(enemies.Nutcracker)
	bandit.DisplayName = "Krew Raider"
	bandit.RangedRange = 95
	bandit.Look = table.freeze({
		skin = Color3.fromRGB(179, 128, 90),
		shirt = Color3.fromRGB(85, 45, 42),
		pants = Color3.fromRGB(48, 52, 66),
		hat = "None",
		scarf = Color3.fromRGB(142, 23, 37),
		eyeColor = Color3.fromRGB(255, 202, 115),
	})
	enemies.NightBandit = table.freeze(bandit)
	local outlaw = table.clone(bandit)
	outlaw.DisplayName = "Wanted Krew Boss"
	outlaw.Bounty = 90
	enemies.BountyOutlaw = table.freeze(outlaw)
	ExpressConfig.Enemies = table.freeze(enemies)
end

ExpressConfig.DefenseSupplies = (
	table.freeze({
		LightningRod = {
			DisplayName = "Lightning Rod",
			Fuel = 0,
			Sell = 45,
			Size = Vector3.new(0.8, 4.5, 0.8),
		},
		BarbedWire = {
			DisplayName = "Barbed Wire Coil",
			Fuel = 0,
			Sell = 22,
			Size = Vector3.new(2.6, 1.1, 1.4),
		},
	}) :: any
) :: { [string]: ItemDef }
do
	local items: { [string]: ItemDef } = table.clone(ExpressConfig.Items)
	for id, def in ExpressConfig.DefenseSupplies do
		items[id] = table.freeze(def)
	end
	ExpressConfig.Items = table.freeze(items)
end
ExpressConfig.StormDefenses = table.freeze({
	LightningRodCost = 85,
	BarbedWireCost = 35,
	RudolphBounty = 450,
	RudolphOrnaments = 30,
})

ExpressConfig.CorpseFuel = (
	table.freeze({
		FrozenRemains = {
			DisplayName = "Frozen Remains",
			Fuel = 10,
			Sell = 0,
			Size = Vector3.new(2.2, 1.0, 1.4),
		},
		-- Caught through the ice at an Ice-Fishing Camp halt; its fisher trades them for coal.
		FrozenFish = {
			DisplayName = "Frozen Fish",
			Fuel = 0,
			Sell = 6,
			Size = Vector3.new(1.8, 0.5, 0.8),
		},
	}) :: any
) :: { [string]: ItemDef }
do
	local items: { [string]: ItemDef } = table.clone(ExpressConfig.Items)
	for id, def in ExpressConfig.CorpseFuel do
		items[id] = table.freeze(def)
	end
	ExpressConfig.Items = table.freeze(items)

	local weights = table.clone(ExpressConfig.CargoWeight)
	weights.FrozenRemains = 7
	weights.FrozenFish = 2
	ExpressConfig.CargoWeight = table.freeze(weights)
end
ExpressConfig.HitFeel = table.freeze({
	KnockbackImpulse = 34,
	HeavyKnockbackImpulse = 58,
	StaggerSeconds = 0.22,
	CorpseDropChance = 0.65,
	-- Slain enemies that leave remains stay as icy ragdolls (Gameplay/RagdollRemains); a run keeps at most this many
	-- before the oldest loose one is compacted into the Frozen Remains block.
	RagdollCap = 6,
})

ExpressConfig.BountyLoot = (
	table.freeze({
		OutlawBadge = {
			DisplayName = "Outlaw Bounty Badge",
			Fuel = 0,
			Sell = 140,
			Size = Vector3.new(1.2, 0.25, 1.2),
		},
	}) :: any
) :: { [string]: ItemDef }
do
	local items: { [string]: ItemDef } = table.clone(ExpressConfig.Items)
	for id, def in ExpressConfig.BountyLoot do
		items[id] = table.freeze(def)
	end
	ExpressConfig.Items = table.freeze(items)
end

ExpressConfig.ArmorExtra = (
	table.freeze({
		FrostChestplate = {
			DisplayName = "Frost Chestplate",
			Fuel = 0,
			Sell = 68,
			Size = Vector3.new(2, 1.4, 1.2),
		},
	}) :: any
) :: { [string]: ItemDef }
do
	local items: { [string]: ItemDef } = table.clone(ExpressConfig.Items)
	for id, def in ExpressConfig.ArmorExtra do
		items[id] = table.freeze(def)
	end
	ExpressConfig.Items = table.freeze(items)

	local armor = table.clone(ExpressConfig.Armor)
	armor.FrostChestplate = 0.20
	ExpressConfig.Armor = table.freeze(armor) :: { [string]: number }

	local outfitter = table.clone(ExpressConfig.Outfitter)
	outfitter.FrostChestplate = 220
	ExpressConfig.Outfitter = table.freeze(outfitter) :: { [string]: number }
end

ExpressConfig.VaultLoot = (
	table.freeze({
		GoldIngot = {
			DisplayName = "Gold Ingot",
			Fuel = 0,
			Sell = 120,
			Size = Vector3.new(2, 0.7, 1),
		},
	}) :: any
) :: { [string]: ItemDef }
do
	local items: { [string]: ItemDef } = table.clone(ExpressConfig.Items)
	for id, def in ExpressConfig.VaultLoot do
		items[id] = table.freeze(def)
	end
	ExpressConfig.Items = table.freeze(items)
end

-- Snow Towns (World/TownService): one loot table per building, looked up as `Town<key>`. The Toy Bank's lobby
-- holds only a little; the vault itself (BankVaultService) is where the gold is.
ExpressConfig.TownLoot = table.freeze({
	TownBank = table.freeze({ GoldenGift = 2, CandyBond = 2, GiftCrate = 1, AmmoBox = 1 }),
	TownPostOffice = table.freeze({ GiftCrate = 5, GoldenGift = 2, CandyBond = 1, HotCocoa = 1 }),
	TownSheriff = table.freeze({
		AmmoBox = 4,
		OutlawBadge = 1,
		KnitHelmet = 2,
		PaddedCoat = 1,
		CandyBond = 1,
		BarbedWire = 1,
	}),
	TownStore = table.freeze({
		Coal = 4,
		Firewood = 3,
		RepairPlanks = 3,
		GiftCrate = 2,
		HotCocoa = 2,
		LightningRod = 1,
	}),
	TownGunsmith = table.freeze({
		AmmoBox = 6,
		BanditRifle = 2,
		SteelShutter = 1,
		BarbedWire = 1,
		FrostChestplate = 1,
	}),
	TownClinic = table.freeze({ Bandage = 4, Medkit = 4, HotCocoa = 3 }),
	TownSaloon = table.freeze({
		GiftCrate = 3,
		GoldenGift = 1,
		CandyBond = 2,
		HotCocoa = 2,
		StarlightCoal = 1,
		Coal = 2,
	}),
}) :: { [string]: { [string]: number } }
ExpressConfig.TownLootCounts = table.freeze({
	TownBank = table.freeze({ 2, 3 }),
	TownPostOffice = table.freeze({ 3, 5 }),
	TownSheriff = table.freeze({ 3, 4 }),
	TownStore = table.freeze({ 4, 6 }),
	TownGunsmith = table.freeze({ 3, 5 }),
	TownClinic = table.freeze({ 3, 5 }),
	TownSaloon = table.freeze({ 4, 6 }),
}) :: { [string]: { number } }
do
	local merged = table.clone(ExpressConfig.LootTables)
	local counts = table.clone(ExpressConfig.LootCounts)
	for name, weights in ExpressConfig.TownLoot do
		local present: { [string]: number } = {}
		for itemId, weight in weights do
			-- Skip any item another lane renames or drops, rather than spawning nothing.
			if ExpressConfig.Items[itemId] then
				present[itemId] = weight
			end
		end
		merged[name] = table.freeze(present)
		counts[name] = ExpressConfig.TownLootCounts[name]
	end
	ExpressConfig.LootTables = table.freeze(merged)
	ExpressConfig.LootCounts = table.freeze(counts)
end

-- The Aurora Reindeer (World/AuroraReindeer, Dead Rails' unicorn): a rare glowing reindeer off the line. It
-- grazes, bolts when someone comes near, and tires after RunSeconds; hold the catch prompt beside it and it
-- becomes heavy AuroraReindeer cargo that sells at a station for a fortune.
ExpressConfig.Aurora = table.freeze({
	Chance = 0.45, -- per run
	MinZ = 9000,
	MaxZ = 55000,
	OffsetMin = 60, -- studs off the line
	OffsetMax = 130,
	AnnounceAhead = 450, -- toast when the train front is this close
	FleeRadius = 40,
	FleeSpeed = 21, -- walk 16, sprint ~23, reindeer mount 68
	WanderSpeed = 4,
	RunSeconds = 5,
	RestSeconds = 3,
	CatchHold = 2,
	CatchRange = 10,
	LeashRadius = 220, -- never strays further than this from where it was found
	VanishBehind = 500, -- gone once the train's rear is this far past it
})
do
	local items = table.clone(ExpressConfig.Items)
	items.AuroraReindeer = table.freeze({
		DisplayName = "Aurora Reindeer",
		Fuel = 0,
		Sell = 1500,
		Size = Vector3.new(2.6, 2.4, 4.6),
	})
	ExpressConfig.Items = table.freeze(items)
	local weights = table.clone(ExpressConfig.CargoWeight)
	weights.AuroraReindeer = 14
	ExpressConfig.CargoWeight = table.freeze(weights)
end

-- The starting depot is a small trading post: buy coal at the Coal Bin, supplies at the Outfitter counter, and sell
-- anything dropped on the sell pad (station rules and prices).
ExpressConfig.Depot = table.freeze({
	CoalPrice = 35,
})

ExpressConfig.StarterGuide = table.freeze({
	Duration = 120,
	SaleReach = 9,
	DepartureSpeed = 5,
	FuelItem = "Coal",
})

return ExpressConfig
