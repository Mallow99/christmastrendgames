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
	DaySeconds = 360, -- 6 min twilight
	NightSeconds = 240, -- 4 min blizzard night (about 12 nights in a 2-hour run)
})

ExpressConfig.Rescue = table.freeze({
	PerStopMin = 1,
	PerStopMax = 3,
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

ExpressConfig.PassengerAbilities = table.freeze({
	EngineerSpeedBonus = 0.1, -- each Injured Elf Engineer aboard: +10% train speed
	MaxSpeedBonus = 0.3,
	CocoaHealPerSecond = 4, -- Hot Cocoa Vendor heals crew within CocoaRadius
	CocoaRadius = 22,
	GrandmaBlinkInterval = table.freeze({ 1.2, 2.2 }), -- Lantern Grandma makes Mimics in her car twitch constantly
	MimicTellCount = 2, -- tells per Mimic, drawn from RedEyes / BackwardsGlance / FrostBreath / NoFootprints / WrongShadow
})

ExpressConfig.SafeZones = table.freeze({
	-- One station at the end of each of legs 1-5 (RouteConfig.Route.Spine). Names and looks come from the leg
	-- variant the run rolled; these are fallbacks.
	Stations = table.freeze({
		table.freeze({ Z = 8000, Name = "Candy Cane Junction" }),
		table.freeze({ Z = 18000, Name = "Lowlands Station" }),
		table.freeze({ Z = 28000, Name = "Highlands Station" }),
		table.freeze({ Z = 40000, Name = "Deep Woods Station" }),
		table.freeze({ Z = 50000, Name = "Long Night Station" }),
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
		GiftCrate = table.freeze({
			DisplayName = "Gift Crate",
			Fuel = 6,
			Sell = 60,
			Size = Vector3.new(2.4, 2.4, 2.4),
		}),
		GoldenGift = table.freeze({
			DisplayName = "Golden Gift",
			Fuel = 0,
			Sell = 250,
			Size = Vector3.new(2, 2, 2),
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
	EnemyDrop = table.freeze({ Coal = 2, AmmoBox = 3, Medkit = 1, RepairPlanks = 1 }),
	SleighCrashSite = table.freeze({ GiftCrate = 3, AmmoBox = 2, Medkit = 2, SteelShutter = 1 }),
	VaultHoard = table.freeze({ GoldenGift = 5, StarShard = 1, GiftCrate = 2 }),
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
		NutcrackerKing = table.freeze({
			DisplayName = "The Nutcracker King",
			Health = 4200,
			WalkSpeed = 13,
			Damage = 32,
			AttackCooldown = 1.6,
			Reach = 9,
			Aggro = 280,
			Bounty = 700,
			Scale = 2.5,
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
	-- Enemy strength and spawn rate come from the leg's Danger (RouteConfig.Route.Spine), on top of difficulty.
	EliteHealth = 1.6, -- an Elite has this much more health...
	EliteDamage = 1.25, -- ...hits this much harder...
	EliteBounty = 2, -- ...and is worth this much more
	NightDangerStep = 0.04, -- every night after the first adds this much to night spawn rate
})

export type WeaponDef = {
	DisplayName: string,
	Kind: string, -- "Melee" | "Hitscan" | "Deployable" | "Throwable"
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
		MimicRate = 0.12,
		FuelBurn = 0.85,
		Payout = 0.9,
		StartBucks = 300,
	}),
	Normal = table.freeze({
		EnemyHealth = 1,
		EnemySpeed = 1,
		EnemyDamage = 1,
		SpawnRate = 1,
		MimicRate = 0.2,
		FuelBurn = 1,
		Payout = 1,
		StartBucks = 200,
	}),
	Hard = table.freeze({
		EnemyHealth = 1.4,
		EnemySpeed = 1.1,
		EnemyDamage = 1.3,
		SpawnRate = 1.35,
		MimicRate = 0.28,
		FuelBurn = 1.2,
		Payout = 1.5,
		StartBucks = 150,
	}),
	Nightmare = table.freeze({
		EnemyHealth = 1.9,
		EnemySpeed = 1.2,
		EnemyDamage = 1.6,
		SpawnRate = 1.75,
		MimicRate = 0.35,
		FuelBurn = 1.4,
		Payout = 2.2,
		StartBucks = 100,
	}),
}) :: { [string]: DifficultyProfile }

export type ClassPerks = {
	FuelBurn: number,
	ReviveHold: number?,
	RangedDamage: number,
	MeleeDamage: number,
	BossDamage: number, -- multiplier on damage dealt to bosses
	MaxHealth: number,
	ExtraLoadout: { string },
	SellBonus: number,
	StartBucks: number, -- added to the crew wallet at departure
}

-- Gameplay class keys. Agent 2's Core translates its `Contracts.ClassConfig` IDs to these names before StartRun
-- (RunBridge.gameplayClasses); `ClassConfigIds` below applies the same mapping when raw IDs arrive via
-- `options.classes`. Lookup is case-insensitive; unknown names get Conductor (the free baseline).
ExpressConfig.Classes = (
	table.freeze({
		Conductor = table.freeze({ -- ClassConfig "Traveler": the free seat
			FuelBurn = 1,
			RangedDamage = 1,
			MeleeDamage = 1,
			BossDamage = 1,
			MaxHealth = 100,
			ExtraLoadout = table.freeze({}),
			SellBonus = 1,
			StartBucks = 0,
		}),
		Engineer = table.freeze({ -- ClassConfig "Conductor": takes the controls
			FuelBurn = 0.8,
			RangedDamage = 1,
			MeleeDamage = 1,
			BossDamage = 1,
			MaxHealth = 100,
			ExtraLoadout = table.freeze({ "SnowballTurret" }),
			SellBonus = 1,
			StartBucks = 0,
		}),
		Medic = table.freeze({ -- ClassConfig "ElfMedic"
			FuelBurn = 1,
			ReviveHold = 1.5,
			RangedDamage = 1,
			MeleeDamage = 1,
			BossDamage = 1,
			MaxHealth = 110,
			ExtraLoadout = table.freeze({}),
			SellBonus = 1,
			StartBucks = 0,
		}),
		Gunner = table.freeze({ -- ClassConfig "SantasGuard": holds the line at range
			FuelBurn = 1,
			RangedDamage = 1.25,
			MeleeDamage = 1,
			BossDamage = 1,
			MaxHealth = 115,
			ExtraLoadout = table.freeze({ "IcicleShotgun" }),
			SellBonus = 1,
			StartBucks = 0,
		}),
		Brawler = table.freeze({ -- ClassConfig "KrampusHunter": tracks the monsters up close
			FuelBurn = 1,
			RangedDamage = 1,
			MeleeDamage = 1.5,
			BossDamage = 1.35,
			MaxHealth = 135,
			ExtraLoadout = table.freeze({ "PresentBomb" }),
			SellBonus = 1,
			StartBucks = 0,
		}),
		Scavenger = table.freeze({ -- ClassConfig "RichKid": a taste for train upgrades
			FuelBurn = 1,
			RangedDamage = 1,
			MeleeDamage = 1,
			BossDamage = 1,
			MaxHealth = 100,
			ExtraLoadout = table.freeze({}),
			SellBonus = 1.3,
			StartBucks = 150,
		}),
	}) :: any
) :: { [string]: ClassPerks }

ExpressConfig.DefaultClass = "Conductor"

-- Agent 2's ClassConfig IDs -> gameplay classes (identical to Core's RunBridge mapping).
ExpressConfig.ClassConfigIds = table.freeze({
	Traveler = "Conductor",
	Conductor = "Engineer",
	SantasGuard = "Gunner",
	ElfMedic = "Medic",
	KrampusHunter = "Brawler",
	RichKid = "Scavenger",
}) :: { [string]: string }

ExpressConfig.ClassAliases = table.freeze({
	conductor = "Conductor",
	default = "Conductor",
	traveler = "Conductor",
	engineer = "Engineer",
	stoker = "Engineer",
	medic = "Medic",
	elfmedic = "Medic",
	healer = "Medic",
	gunner = "Gunner",
	santasguard = "Gunner",
	guard = "Gunner",
	brawler = "Brawler",
	krampushunter = "Brawler",
	hunter = "Brawler",
	scavenger = "Scavenger",
	richkid = "Scavenger",
	scout = "Scavenger",
}) :: { [string]: string }

ExpressConfig.BaseLoadout = table.freeze({ "SnowShovel", "CandyCaneRifle" })

ExpressConfig.Shop = table.freeze({
	PassengerCar = 300,
	ArmoredFlatbed = 450,
	Coal = 40,
	AmmoBox = 30,
	Medkit = 60,
	SnowballTurret = 200,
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
