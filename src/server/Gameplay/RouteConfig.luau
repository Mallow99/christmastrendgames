--!strict
-- Route content for the North Pole Express: the spine, every leg variant and biome, the places that can stand
-- along the line, station themes, hired hands, side quests and rare finds. ExpressConfig re-exports all of it,
-- so ExpressConfig stays the one place tuning is read from; this file only keeps the route data in one piece.
-- Distances are studs (1 stud = 1 m); times are seconds.

local RouteConfig = {}

---------------------------------------------------------------- types
export type RouteEntry = { Kind: string, Weight: number } -- Kind "@Name" rolls from table Name instead
export type RouteRoll = { RouteEntry }
export type RouteSlot = { Z: number, Roll: string, Fixed: boolean?, Side: number? } -- Side: -1 / 1 forces a side
export type DangerDef = {
	Health: number, -- enemy health multiplier
	Damage: number, -- enemy damage multiplier
	Spawn: number, -- ambient spawn rate multiplier
	Elite: number, -- chance an ordinary enemy spawns as an Elite
	Reward: number, -- side-quest and bounty reward multiplier
}
export type StationDef = { Name: string, Theme: string }
export type VariantDef = {
	Name: string,
	Blurb: string,
	Biome: string,
	Station: StationDef?, -- the Safe Zone that ends this leg (none on the final leg)
	Rolls: { [string]: RouteRoll }, -- override or extend the shared tables (every variant defines Local)
	Enemies: { Day: { [string]: number }, Night: { [string]: number } },
}
export type SpineLeg = {
	Key: string,
	StartZ: number,
	EndZ: number,
	Variants: { string },
	Danger: DangerDef,
	FuelBurn: number, -- climbs and storms burn more coal
	Boss: string?, -- ExpressConfig.Bosses key guarding the end of this leg
	Pattern: { string }, -- roll tables cycled over the leg's generated slots
	Fixed: { RouteSlot }?, -- slots at exact positions (they replace generated slots nearby)
	Limits: { [string]: { number } },
}
-- A resolved leg in a run's plan: the spine window plus the variant that was rolled for it.
export type RouteLeg = {
	Key: string,
	Variant: string,
	Name: string,
	Blurb: string,
	Biome: string,
	StartZ: number,
	EndZ: number,
	Danger: DangerDef,
	FuelBurn: number,
	Boss: string?,
	Station: StationDef?,
	Slots: { RouteSlot },
	Limits: { [string]: { number } },
}

---------------------------------------------------------------- the spine
-- Six legs, 60 km. Legs 1 and 6 never change; legs 2-5 each roll one of three variants. Stations stand at the
-- end of legs 1-5; the Abominable Snowman guards the end of leg 2, the Nutcracker King leg 4, Krampus leg 6.
-- Danger climbs leg by leg so the start is forgiving and the last two legs need real skill.

local STANDARD_LIMITS =
	{ Stop = { 5, 10 }, Loot = { 4, 9 }, Fuel = { 1, 3 }, Quest = { 1, 2 }, Hand = { 0, 1 } }
local function limits(extra: { [string]: { number } }): { [string]: { number } }
	local merged = table.clone(STANDARD_LIMITS)
	for key, value in extra do
		merged[key] = value
	end
	return merged
end

RouteConfig.Route = {
	Jitter = 120, -- every slot's Z moves by up to this much either way
	SlotShift = 60, -- if a slot's footprint is taken, services retry this much further along (up to 5 times)
	SlotSpacing = 480, -- generated slots along a leg (the main lever on run length)
	SlotMarginStart = 600, -- first generated slot this far past the leg start (and its station)
	SlotMarginEnd = 600, -- last generated slot this far before the leg end, or before the boss gate
	SupplyBeforeBoss = 420, -- a fixed Supply slot this far before every boss gate
	LegMarkerOffset = 260, -- a leg's roadside sign stands this far past its start (leg 1 has the depot sign)
	MaxHands = 3,

	Spine = {
		{
			Key = "Foothills",
			StartZ = 0,
			EndZ = 8000,
			Variants = { "Pinewood" },
			Danger = { Health = 0.6, Damage = 0.55, Spawn = 0.55, Elite = 0, Reward = 0.8 },
			FuelBurn = 1,
			Pattern = { "Gentle", "Gentle", "Open", "Gentle", "Wayside", "Open" },
			Fixed = {
				{ Z = 700, Roll = "Stop", Fixed = true }, -- the first passenger always waits here
				{ Z = 1250, Roll = "Cabin", Fixed = true }, -- and the first loot right after
			},
			Limits = limits({ Blockade = { 0, 0 } }),
		},
		{
			Key = "Lowlands",
			StartZ = 8000,
			EndZ = 18000,
			Variants = { "FrozenLakes", "WinterWonderland", "FrostedCaves" },
			Danger = { Health = 0.8, Damage = 0.75, Spawn = 0.8, Elite = 0, Reward = 1 },
			FuelBurn = 1,
			Boss = "Snowman",
			Pattern = { "Open", "Open", "Rough", "Open", "Wayside", "Open", "Rare", "Open" },
			-- A mid-leg Halt (fuel or repairs) across the line from the leg's Snow Town: no stretch over ~10 min.
			Fixed = { { Z = 13000, Roll = "Halt", Fixed = true, Side = -1 } },
			Limits = limits({ Blockade = { 0, 1 } }),
		},
		{
			Key = "Highlands",
			StartZ = 18000,
			EndZ = 28000,
			Variants = { "IcefangRidge", "AuroraTundra", "GingerbreadRuins" },
			Danger = { Health = 1, Damage = 0.95, Spawn = 1, Elite = 0.03, Reward = 1.2 },
			FuelBurn = 1.1,
			Pattern = { "Open", "Rough", "Open", "Wayside", "Open", "Rare", "Rough", "Open" },
			-- A mid-leg Halt (fuel or repairs) across the line from the leg's Snow Town: no stretch over ~10 min.
			Fixed = { { Z = 23000, Roll = "Halt", Fixed = true, Side = -1 } },
			Limits = limits({ Blockade = { 1, 2 } }),
		},
		{
			Key = "DeepWoods",
			StartZ = 28000,
			EndZ = 40000,
			Variants = { "GlacierPass", "SugarplumMarsh", "TinselForest" },
			Danger = { Health = 1.2, Damage = 1.1, Spawn = 1.15, Elite = 0.08, Reward = 1.45 },
			FuelBurn = 1.1,
			Boss = "NutcrackerKing",
			Pattern = { "Open", "Rough", "Open", "Wayside", "Rough", "Open", "Rare", "Open" },
			-- A mid-leg Halt (fuel or repairs) across the line from the leg's Snow Town: no stretch over ~10 min.
			Fixed = { { Z = 34000, Roll = "Halt", Fixed = true, Side = -1 } },
			Limits = limits({ Blockade = { 1, 2 } }),
		},
		{
			Key = "LongNight",
			StartZ = 40000,
			EndZ = 50000,
			Variants = { "BlizzardSteppe", "FrozenGraveyard", "IceShelf" },
			Danger = { Health = 1.5, Damage = 1.3, Spawn = 1.3, Elite = 0.15, Reward = 1.75 },
			FuelBurn = 1.2,
			Pattern = { "Rough", "Open", "Haunted", "Wayside", "Rough", "Rare", "Open", "Haunted" },
			-- A mid-leg Halt (fuel or repairs) across the line from the leg's Snow Town: no stretch over ~10 min.
			Fixed = { { Z = 45000, Roll = "Halt", Fixed = true, Side = -1 } },
			Limits = limits({ Blockade = { 1, 2 } }),
		},
		{
			Key = "Blackwood",
			StartZ = 50000,
			EndZ = 60000,
			Variants = { "Blackwood" },
			Danger = { Health = 1.8, Damage = 1.5, Spawn = 1.45, Elite = 0.25, Reward = 2.1 },
			FuelBurn = 1.15,
			Boss = "Krampus",
			Pattern = { "Haunted", "Rough", "Open", "Haunted", "Wayside", "Rare", "Haunted", "Open" },
			Limits = limits({ Blockade = { 1, 3 } }),
		},
	} :: { SpineLeg },

	-- Shared roll tables. "@Local" rolls the leg variant's own places, "@RareFinds" the rare-find table.
	Rolls = {
		Stop = { { Kind = "PassengerStop", Weight = 100 } },
		-- Mid-leg Halts (Spine Fixed slots): a small service stop between two Safe Stops.
		Halt = { { Kind = "IceFishingCamp", Weight = 50 }, { Kind = "ReindeerLivery", Weight = 50 } },
		Cabin = { { Kind = "SnowedInCabin", Weight = 100 } },
		Gentle = {
			{ Kind = "PassengerStop", Weight = 45 },
			{ Kind = "SnowedInCabin", Weight = 12 },
			{ Kind = "AbandonedToyShop", Weight = 8 },
			{ Kind = "LoggingMill", Weight = 5 },
			{ Kind = "HuntingLodge", Weight = 4 },
			{ Kind = "@Local", Weight = 20 },
			{ Kind = "CoalTipple", Weight = 6 },
			{ Kind = "Quiet", Weight = 9 },
		},
		Open = {
			{ Kind = "PassengerStop", Weight = 38 },
			{ Kind = "SnowedInCabin", Weight = 7 },
			{ Kind = "AbandonedToyShop", Weight = 7 },
			{ Kind = "FrozenDepot", Weight = 7 },
			{ Kind = "FrozenTrainwreck", Weight = 4 },
			{ Kind = "Watchtower", Weight = 5 },
			{ Kind = "HuntingLodge", Weight = 4 },
			{ Kind = "@Local", Weight = 24 },
			{ Kind = "CoalTipple", Weight = 7 },
			{ Kind = "Quiet", Weight = 10 },
		},
		Rough = {
			{ Kind = "PassengerStop", Weight = 32 },
			{ Kind = "Blockade", Weight = 18 },
			{ Kind = "FrozenDepot", Weight = 10 },
			{ Kind = "AbandonedToyWorkshop", Weight = 6 },
			{ Kind = "BanditCamp", Weight = 6 },
			{ Kind = "AbandonedMine", Weight = 5 },
			{ Kind = "@Local", Weight = 22 },
			{ Kind = "CoalTipple", Weight = 8 },
			{ Kind = "Quiet", Weight = 10 },
		},
		Haunted = {
			{ Kind = "PassengerStop", Weight = 40 },
			{ Kind = "Blockade", Weight = 14 },
			{ Kind = "AbandonedToyShop", Weight = 10 },
			{ Kind = "AbandonedToyWorkshop", Weight = 6 },
			{ Kind = "@Local", Weight = 22 },
			{ Kind = "CoalTipple", Weight = 6 },
			{ Kind = "Quiet", Weight = 8 },
		},
		Rare = {
			{ Kind = "SleighCrashSite", Weight = 28 },
			{ Kind = "@RareFinds", Weight = 22 },
			{ Kind = "FrozenDepot", Weight = 14 },
			{ Kind = "@Local", Weight = 26 },
			{ Kind = "PassengerStop", Weight = 10 },
		},
		Supply = {
			{ Kind = "FrozenDepot", Weight = 45 },
			{ Kind = "AbandonedToyShop", Weight = 25 },
			{ Kind = "@Local", Weight = 30 },
		},
		Wayside = {
			{ Kind = "JobPost", Weight = 40 },
			{ Kind = "Wanderer", Weight = 30 },
			{ Kind = "PassengerStop", Weight = 30 },
		},
		-- Rare finds. Santa's Lost Vault is the jackpot: roughly one run in nine shows one.
		RareFinds = {
			{ Kind = "SantasVault", Weight = 4 },
			{ Kind = "DerailedTreasureTrain", Weight = 22 },
			{ Kind = "GildedSteamWreck", Weight = 22 },
			{ Kind = "AuroraShrine", Weight = 22 },
			{ Kind = "ReindeerStable", Weight = 20 },
		},
	} :: { [string]: RouteRoll },

	-- Slot kinds that are not places, by category. Places carry their own category in RouteConfig.Places.
	SlotKinds = {
		PassengerStop = "Stop",
		Blockade = "Blockade",
		Wanderer = "Hand", -- a hireable hand waiting by the line
		JobPost = "Quest", -- a roadside side-quest giver
		Quiet = "Quiet",
	} :: { [string]: string },

	-- Across the whole route.
	Limits = {
		Stop = { 30, 60 },
		Crash = { 1, 3 },
		Rare = { 0, 2 },
		Vault = { 0, 1 },
		Hand = { 1, 3 },
		Quest = { 5, 10 },
		Blockade = { 4, 9 },
	} :: { [string]: { number } },
}

---------------------------------------------------------------- leg variants
local function roster(day: { [string]: number }, night: { [string]: number })
	return { Day = day, Night = night }
end

RouteConfig.Variants = {
	Pinewood = {
		Name = "The Pinewood Foothills",
		Blurb = "Gentle country. Learn the train.",
		Biome = "Pinewood",
		Station = { Name = "Candy Cane Junction", Theme = "Junction" },
		Rolls = {
			Local = { { Kind = "LoggersCamp", Weight = 55 }, { Kind = "RangerTower", Weight = 45 } },
		},
		Enemies = roster({ ElfZombie = 10 }, { ElfZombie = 8, FrostWalker = 2, FrostWolf = 2 }),
	},
	-- Leg 2: the Lowlands.
	FrozenLakes = {
		Name = "The Frozen Lakes",
		Blurb = "Open ice. Whiteouts roll in fast out here.",
		Biome = "FrozenLakes",
		Station = { Name = "Icefisher's Landing", Theme = "IceHuts" },
		Rolls = {
			Local = { { Kind = "IceFishingShacks", Weight = 55 }, { Kind = "FrozenBarge", Weight = 45 } },
		},
		Enemies = roster(
			{ ElfZombie = 7, FrostWalker = 3 },
			{ ElfZombie = 5, FrostWalker = 4, IceWitch = 1 }
		),
	},
	WinterWonderland = {
		Name = "Winter Wonderland",
		Blurb = "Candy-cane forest. Sweet loot, and Gingerbread Brutes that wreck cars.",
		Biome = "WinterWonderland",
		Station = { Name = "Gumdrop Station", Theme = "Candy" },
		Rolls = {
			Local = { { Kind = "CandyFactory", Weight = 50 }, { Kind = "CarolersGazebo", Weight = 50 } },
		},
		Enemies = roster(
			{ ElfZombie = 6, GingerbreadBrute = 2, ToyDrummer = 1 },
			{ ElfZombie = 5, GingerbreadBrute = 3, ToyDrummer = 2 }
		),
	},
	FrostedCaves = {
		Name = "The Frosted Caves",
		Blurb = "Ice tunnels. Icicle Imps swarm in the dark.",
		Biome = "FrostedCaves",
		Station = { Name = "Crystal Grotto Halt", Theme = "Crystal" },
		Rolls = {
			Local = { { Kind = "CrystalMine", Weight = 55 }, { Kind = "IcicleDen", Weight = 45 } },
		},
		Enemies = roster({ IcicleImp = 6, ElfZombie = 4 }, { IcicleImp = 7, FrostWalker = 3 }),
	},
	-- Leg 3: the Highlands.
	IcefangRidge = {
		Name = "Icefang Ridge",
		Blurb = "A narrow canyon. Yetis throw from the cliffs.",
		Biome = "IcefangRidge",
		Station = { Name = "Frostbite Station", Theme = "Fort" },
		Rolls = {
			Local = { { Kind = "MinersOutpost", Weight = 55 }, { Kind = "CliffsideChapel", Weight = 45 } },
		},
		Enemies = roster(
			{ ElfZombie = 5, Yeti = 2, FrostWalker = 3 },
			{ Yeti = 3, FrostWalker = 4, Nutcracker = 2, FrostWolf = 3 }
		),
	},
	AuroraTundra = {
		Name = "The Aurora Tundra",
		Blurb = "Flat and wide open. Ice Witches see you coming.",
		Biome = "AuroraTundra",
		Station = { Name = "Aurora Camp", Theme = "Aurora" },
		Rolls = {
			Local = { { Kind = "NomadYurts", Weight = 50 }, { Kind = "WeatherStation", Weight = 50 } },
		},
		Enemies = roster(
			{ FrostWalker = 5, ElfZombie = 4, IceWitch = 1 },
			{ FrostWalker = 5, IceWitch = 3, ShadowElf = 2, FrostWolf = 2 }
		),
	},
	GingerbreadRuins = {
		Name = "The Gingerbread Ruins",
		Blurb = "A crumbled candy town. Rich pickings, heavy guards.",
		Biome = "GingerbreadRuins",
		Station = { Name = "Gingerbread Crossing", Theme = "Gingerbread" },
		Rolls = {
			Local = { { Kind = "GingerbreadManor", Weight = 50 }, { Kind = "BakeryRuins", Weight = 50 } },
		},
		Enemies = roster(
			{ GingerbreadBrute = 4, ElfZombie = 5, ToyDrummer = 1 },
			{ GingerbreadBrute = 4, ElfZombie = 4, ToyDrummer = 2 }
		),
	},
	-- Leg 4: the Deep Woods.
	GlacierPass = {
		Name = "Glacier Pass",
		Blurb = "Ice spires and avalanche country. Burns extra coal.",
		Biome = "GlacierPass",
		Station = { Name = "Glacier Watch", Theme = "GlacierWatch" },
		Rolls = {
			Local = { { Kind = "AvalancheShelter", Weight = 50 }, { Kind = "FrozenBridgeCamp", Weight = 50 } },
		},
		Enemies = roster(
			{ Yeti = 3, IcicleImp = 4, FrostWalker = 3 },
			{ Yeti = 4, IcicleImp = 4, IceWitch = 2 }
		),
	},
	SugarplumMarsh = {
		Name = "The Sugarplum Marsh",
		Blurb = "Purple fog over a frozen bog. Witches brew here.",
		Biome = "SugarplumMarsh",
		Station = { Name = "Sugarplum Depot", Theme = "Sugarplum" },
		Rolls = {
			Local = { { Kind = "WitchsCottage", Weight = 50 }, { Kind = "BogMill", Weight = 50 } },
		},
		Enemies = roster(
			{ ElfZombie = 5, IceWitch = 3, ToyDrummer = 1 },
			{ IceWitch = 4, ShadowElf = 3, ElfZombie = 3 }
		),
	},
	TinselForest = {
		Name = "The Tinsel Forest",
		Blurb = "Silver trees and marching Nutcracker regiments.",
		Biome = "TinselForest",
		Station = { Name = "Tinsel Hollow", Theme = "Tinsel" },
		Rolls = {
			Local = { { Kind = "OrnamentWorkshop", Weight = 50 }, { Kind = "TinselMine", Weight = 50 } },
		},
		Enemies = roster(
			{ Nutcracker = 5, ToyDrummer = 3, ElfZombie = 2 },
			{ Nutcracker = 5, ToyDrummer = 3, ShadowElf = 2 }
		),
	},
	-- Leg 5: the Long Night.
	BlizzardSteppe = {
		Name = "The Blizzard Steppe",
		Blurb = "Endless storm. Whiteouts twice as often.",
		Biome = "BlizzardSteppe",
		Station = { Name = "Stormbreak Outpost", Theme = "Stormbreak" },
		Rolls = {
			Local = { { Kind = "SupplyBunker", Weight = 50 }, { Kind = "StormShelter", Weight = 50 } },
		},
		Enemies = roster(
			{ FrostWalker = 5, Yeti = 3, IceWitch = 2 },
			{ FrostWalker = 4, Yeti = 3, IceWitch = 3, ShadowElf = 2, FrostWolf = 3 }
		),
	},
	FrozenGraveyard = {
		Name = "The Frozen Graveyard",
		Blurb = "Where old toys are buried. Shadow Elves hide in plain sight.",
		Biome = "FrozenGraveyard",
		Station = { Name = "Lantern Chapel", Theme = "Chapel" },
		Rolls = {
			Local = { { Kind = "Mausoleum", Weight = 50 }, { Kind = "ToyGraveyard", Weight = 50 } },
		},
		Enemies = roster(
			{ ShadowElf = 3, ElfZombie = 4, MimicHorror = 2 },
			{ ShadowElf = 5, MimicHorror = 3, IceWitch = 2 }
		),
	},
	IceShelf = {
		Name = "The Ice Shelf",
		Blurb = "Sea cliffs and wrecked icebreakers. Yetis everywhere.",
		Biome = "IceShelf",
		Station = { Name = "Shelf's End Lighthouse", Theme = "Lighthouse" },
		Rolls = {
			Local = { { Kind = "WreckedIcebreaker", Weight = 50 }, { Kind = "SealersHut", Weight = 50 } },
		},
		Enemies = roster(
			{ Yeti = 4, IcicleImp = 4, GingerbreadBrute = 1 },
			{ Yeti = 4, IcicleImp = 4, IceWitch = 2 }
		),
	},
	-- Leg 6: always Krampus's Blackwood.
	Blackwood = {
		Name = "Krampus's Blackwood",
		Blurb = "Dead trees and red lanterns. Everything here wants you dead.",
		Biome = "Blackwood",
		Rolls = {
			Local = { { Kind = "KrampusShrine", Weight = 45 }, { Kind = "CoalPits", Weight = 55 } },
		},
		Enemies = roster(
			{ ElfZombie = 3, ShadowElf = 3, Nutcracker = 2, GingerbreadBrute = 2 },
			{ ShadowElf = 4, IceWitch = 3, Yeti = 2, GingerbreadBrute = 2, ToyDrummer = 1, FrostWolf = 3 }
		),
	},
} :: { [string]: VariantDef }

---------------------------------------------------------------- biomes (scenery)
-- Props are built by World/BiomeProps. Count is per 200-stud chunk; Chance rolls once per chunk instead.
export type PropSpec = {
	Kind: string,
	Count: { number }?,
	Chance: number?,
	Color: Color3?,
	Color2: Color3?,
	Scale: { number }?,
}
export type BiomeDef = {
	Terrain: Enum.Material,
	Props: { PropSpec },
	WhiteoutMultiplier: number, -- scales the whiteout roll while the train is in this biome
}

local rgb = Color3.fromRGB

RouteConfig.Biomes = {
	Pinewood = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 0.6,
		Props = {
			{ Kind = "Mound", Count = { 2, 4 } },
			{ Kind = "Pine", Count = { 12, 18 }, Scale = { 0.8, 1.7 }, Color = rgb(30, 74, 52) },
			{ Kind = "Rock", Count = { 2, 5 }, Color = rgb(110, 112, 118) },
		},
	},
	FrozenLakes = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 1.5,
		Props = {
			{ Kind = "Mound", Count = { 1, 2 } },
			{ Kind = "Pine", Count = { 3, 6 }, Scale = { 0.7, 1.3 }, Color = rgb(40, 84, 74) },
			{ Kind = "Pond", Count = { 1, 3 }, Color = rgb(170, 214, 240) },
			{ Kind = "Rock", Count = { 1, 3 }, Color = rgb(128, 136, 148) },
		},
	},
	WinterWonderland = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 0.8,
		Props = {
			{ Kind = "Mound", Count = { 2, 3 } },
			{ Kind = "CandyCane", Count = { 6, 10 }, Color = rgb(230, 40, 50), Color2 = rgb(250, 250, 250) },
			{ Kind = "Gumdrop", Count = { 4, 7 } },
			{ Kind = "Pine", Count = { 4, 7 }, Scale = { 0.8, 1.4 }, Color = rgb(36, 110, 70) },
			{ Kind = "LightString", Chance = 0.6, Color = rgb(255, 200, 90) },
		},
	},
	FrostedCaves = {
		Terrain = Enum.Material.Glacier,
		WhiteoutMultiplier = 0.3, -- little weather under the ice
		Props = {
			{ Kind = "IceArch", Chance = 0.85, Color = rgb(150, 200, 230) },
			{ Kind = "Crystal", Count = { 5, 9 }, Color = rgb(110, 230, 255) },
			{ Kind = "Rock", Count = { 4, 7 }, Color = rgb(96, 110, 130) },
			{ Kind = "Cliffs", Color = rgb(120, 150, 175) },
		},
	},
	IcefangRidge = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 1,
		Props = {
			{ Kind = "Mound", Count = { 2, 4 } },
			{ Kind = "Pine", Count = { 5, 9 }, Scale = { 0.9, 1.9 }, Color = rgb(28, 66, 50) },
			{ Kind = "Rock", Count = { 5, 9 }, Color = rgb(92, 98, 112) },
			{ Kind = "Cliffs", Color = rgb(92, 98, 112) },
		},
	},
	AuroraTundra = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 1.2,
		Props = {
			{ Kind = "Mound", Count = { 3, 5 } },
			{ Kind = "Rock", Count = { 1, 3 }, Color = rgb(120, 126, 140) },
			{ Kind = "Pine", Count = { 0, 2 }, Scale = { 0.6, 1 }, Color = rgb(40, 80, 64) },
			{ Kind = "Ribbon", Chance = 0.7, Color = rgb(90, 255, 170), Color2 = rgb(170, 110, 255) },
		},
	},
	GingerbreadRuins = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 0.9,
		Props = {
			{ Kind = "Mound", Count = { 1, 3 } },
			{ Kind = "Ruin", Count = { 3, 5 }, Color = rgb(150, 92, 52), Color2 = rgb(250, 250, 250) },
			{ Kind = "CandyCane", Count = { 1, 3 }, Color = rgb(200, 40, 50), Color2 = rgb(240, 240, 240) },
			{ Kind = "Pine", Count = { 3, 6 }, Scale = { 0.8, 1.4 }, Color = rgb(34, 76, 54) },
		},
	},
	GlacierPass = {
		Terrain = Enum.Material.Glacier,
		WhiteoutMultiplier = 1.2,
		Props = {
			{ Kind = "Spire", Count = { 3, 6 }, Color = rgb(180, 225, 250) },
			{ Kind = "Rock", Count = { 3, 6 }, Color = rgb(110, 130, 150) },
			{ Kind = "Pine", Count = { 2, 4 }, Scale = { 0.8, 1.5 }, Color = rgb(36, 72, 64) },
			{ Kind = "Cliffs", Color = rgb(170, 210, 235) },
		},
	},
	SugarplumMarsh = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 1,
		Props = {
			{ Kind = "Pond", Count = { 2, 3 }, Color = rgb(150, 110, 190) },
			{ Kind = "Reeds", Count = { 6, 10 }, Color = rgb(120, 70, 120) },
			{ Kind = "DeadTree", Count = { 2, 4 }, Color = rgb(70, 50, 70) },
			{ Kind = "Lantern", Chance = 0.45, Color = rgb(190, 90, 255) },
		},
	},
	TinselForest = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 0.8,
		Props = {
			{ Kind = "Pine", Count = { 12, 16 }, Scale = { 0.9, 1.8 }, Color = rgb(190, 200, 215) },
			{ Kind = "Pine", Count = { 2, 4 }, Scale = { 0.9, 1.6 }, Color = rgb(220, 180, 70) },
			{ Kind = "LightString", Chance = 0.35, Color = rgb(255, 240, 200) },
		},
	},
	BlizzardSteppe = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 2,
		Props = {
			{ Kind = "Mound", Count = { 4, 6 } },
			{ Kind = "Fence", Count = { 1, 2 }, Color = rgb(80, 60, 46) },
			{ Kind = "Rock", Count = { 1, 3 }, Color = rgb(120, 124, 130) },
			{ Kind = "DeadTree", Count = { 0, 2 }, Color = rgb(60, 54, 50) },
		},
	},
	FrozenGraveyard = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 1.1,
		Props = {
			{ Kind = "Tombstone", Count = { 8, 14 }, Color = rgb(120, 124, 132) },
			{ Kind = "DeadTree", Count = { 4, 7 }, Color = rgb(50, 46, 46) },
			{ Kind = "Fence", Count = { 0, 1 }, Color = rgb(40, 40, 44) },
			{ Kind = "Lantern", Chance = 0.4, Color = rgb(255, 170, 80) },
		},
	},
	IceShelf = {
		Terrain = Enum.Material.Glacier,
		WhiteoutMultiplier = 1.4,
		Props = {
			{ Kind = "Pond", Count = { 1, 2 }, Color = rgb(60, 110, 150) },
			{ Kind = "Spire", Count = { 1, 3 }, Color = rgb(200, 230, 250) },
			{ Kind = "Rock", Count = { 2, 4 }, Color = rgb(100, 112, 128) },
			{ Kind = "ShelfCliff", Color = rgb(210, 235, 250) },
		},
	},
	Blackwood = {
		Terrain = Enum.Material.Snow,
		WhiteoutMultiplier = 1.25,
		Props = {
			{ Kind = "Mound", Count = { 1, 3 } },
			{ Kind = "Pine", Count = { 5, 9 }, Scale = { 1, 2 }, Color = rgb(20, 40, 34) },
			{ Kind = "DeadTree", Count = { 6, 10 }, Color = rgb(48, 42, 40) },
			{ Kind = "Rock", Count = { 2, 4 }, Color = rgb(70, 66, 72) },
			{ Kind = "Lantern", Chance = 0.5, Color = rgb(220, 40, 30) },
		},
	},
} :: { [string]: BiomeDef }

---------------------------------------------------------------- places
-- Every structure that can stand beside the line. Category feeds the route limits: Loot, Fuel, Crash, Rare,
-- Vault. Template picks a builder in World/PlaceBuilder ("Legacy" = the original hand-built POIs). Guards are
-- the ambush; when empty the leg's own enemy roster fills the guard points.
export type PlaceDef = {
	DisplayName: string,
	Tier: string?, -- rare finds: "Legendary" | "Mythic" (wiki)
	Category: string,
	Template: string,
	Footprint: Vector2, -- X across the line, Y along it
	Main: Color3?,
	Accent: Color3?,
	Roof: Color3?,
	Material: Enum.Material?,
	Loot: { [string]: number }?, -- loot table (defaults to SnowedInCabin's)
	LootCount: { number }?,
	Guards: { string }?,
	Guaranteed: { string }?, -- always spawned on top of the rolled loot
	Elites: number?, -- this many of the place's guards are Elites
}

local LOOT_FUEL = { Coal = 6, CoalCrate = 2, Firewood = 3, AmmoBox = 1, StarlightCoal = 0.3 }
local LOOT_GIFTS = { GiftCrate = 5, GoldenGift = 1, AmmoBox = 1, Medkit = 1 }
local LOOT_MEDIC = { Medkit = 4, AmmoBox = 2, Firewood = 2, GiftCrate = 1 }
local LOOT_ARMORY = { AmmoBox = 5, SteelShutter = 2, RepairPlanks = 2, Medkit = 1, Coal = 1 }
local LOOT_MIXED = { Coal = 3, Firewood = 2, GiftCrate = 2, AmmoBox = 2, Medkit = 1, RepairPlanks = 1 }

local function place(
	name: string,
	category: string,
	template: string,
	footprint: Vector2,
	main: Color3,
	accent: Color3,
	roof: Color3,
	loot: { [string]: number },
	count: { number },
	material: Enum.Material?
): PlaceDef
	return {
		DisplayName = name,
		Category = category,
		Template = template,
		Footprint = footprint,
		Main = main,
		Accent = accent,
		Roof = roof,
		Material = material,
		Loot = loot,
		LootCount = count,
	}
end

local WOOD, DARKWOOD, STONE = rgb(105, 70, 45), rgb(70, 45, 30), rgb(110, 112, 118)
local ICE, SNOW, RED, GREEN = rgb(170, 214, 240), rgb(236, 242, 250), rgb(176, 28, 36), rgb(28, 104, 58)
local GOLD, PURPLE, GINGER = rgb(240, 190, 60), rgb(110, 60, 140), rgb(160, 98, 54)

RouteConfig.Places = {
	-- The originals (hand-built in PoiFactory / TrackHazardService).
	SnowedInCabin = {
		DisplayName = "Snowed-In Cabin",
		Category = "Loot",
		Template = "Legacy",
		Footprint = Vector2.new(30, 26),
	},
	AbandonedToyShop = {
		DisplayName = "Abandoned Toy Shop",
		Category = "Loot",
		Template = "Legacy",
		Footprint = Vector2.new(36, 30),
	},
	FrozenDepot = {
		DisplayName = "Frozen Depot",
		Category = "Loot",
		Template = "Legacy",
		Footprint = Vector2.new(40, 34),
	},
	SleighCrashSite = {
		DisplayName = "Sleigh Crash Site",
		Category = "Crash",
		Template = "Legacy",
		Footprint = Vector2.new(40, 36),
	},
	-- Fuel stop, common everywhere.
	CoalTipple = place(
		"Coal Tipple",
		"Fuel",
		"Tipple",
		Vector2.new(30, 30),
		DARKWOOD,
		rgb(32, 32, 36),
		STONE,
		LOOT_FUEL,
		{ 5, 7 }
	),
	-- Pinewood.
	LoggersCamp = place(
		"Logger's Camp",
		"Loot",
		"Camp",
		Vector2.new(36, 32),
		WOOD,
		RED,
		GREEN,
		{ Firewood = 6, Coal = 2, Medkit = 1, AmmoBox = 1 },
		{ 4, 6 }
	),
	RangerTower = place(
		"Ranger Tower",
		"Loot",
		"Tower",
		Vector2.new(26, 26),
		WOOD,
		GREEN,
		DARKWOOD,
		LOOT_ARMORY,
		{ 3, 5 }
	),
	-- Frozen Lakes.
	IceFishingShacks = place(
		"Ice Fishing Shacks",
		"Loot",
		"Huts",
		Vector2.new(40, 34),
		rgb(70, 120, 150),
		RED,
		SNOW,
		LOOT_MIXED,
		{ 4, 6 }
	),
	FrozenBarge = place(
		"Frozen Coal Barge",
		"Loot",
		"Wreck",
		Vector2.new(44, 30),
		rgb(60, 66, 74),
		RED,
		rgb(32, 32, 36),
		LOOT_FUEL,
		{ 5, 7 }
	),
	-- Winter Wonderland.
	CandyFactory = place(
		"Candy Factory",
		"Loot",
		"Hall",
		Vector2.new(40, 34),
		rgb(240, 160, 190),
		RED,
		SNOW,
		LOOT_GIFTS,
		{ 5, 7 }
	),
	CarolersGazebo = place(
		"Carolers' Gazebo",
		"Loot",
		"Camp",
		Vector2.new(32, 30),
		SNOW,
		RED,
		GREEN,
		LOOT_MEDIC,
		{ 3, 5 }
	),
	-- Frosted Caves.
	CrystalMine = place(
		"Crystal Mine",
		"Loot",
		"Cave",
		Vector2.new(40, 34),
		rgb(96, 110, 130),
		rgb(110, 230, 255),
		ICE,
		{ Coal = 5, CoalCrate = 1, AmmoBox = 2, StarShard = 0.25 },
		{ 4, 6 },
		Enum.Material.Slate
	),
	IcicleDen = place(
		"Icicle Den",
		"Loot",
		"Cave",
		Vector2.new(36, 32),
		ICE,
		rgb(90, 200, 255),
		SNOW,
		LOOT_MIXED,
		{ 4, 6 },
		Enum.Material.Ice
	),
	-- Icefang Ridge.
	MinersOutpost = place(
		"Miners' Outpost",
		"Loot",
		"Yard",
		Vector2.new(40, 34),
		WOOD,
		rgb(200, 150, 40),
		STONE,
		LOOT_FUEL,
		{ 5, 7 }
	),
	CliffsideChapel = place(
		"Cliffside Chapel",
		"Loot",
		"Hall",
		Vector2.new(32, 34),
		STONE,
		GOLD,
		rgb(60, 66, 80),
		LOOT_MEDIC,
		{ 4, 6 },
		Enum.Material.Cobblestone
	),
	-- Aurora Tundra.
	NomadYurts = place(
		"Nomad Yurts",
		"Loot",
		"Huts",
		Vector2.new(40, 34),
		rgb(150, 110, 80),
		rgb(90, 255, 170),
		rgb(120, 80, 60),
		LOOT_MIXED,
		{ 4, 6 },
		Enum.Material.Fabric
	),
	WeatherStation = place(
		"Weather Station",
		"Loot",
		"Tower",
		Vector2.new(26, 26),
		rgb(200, 205, 210),
		RED,
		rgb(120, 126, 136),
		LOOT_ARMORY,
		{ 3, 5 },
		Enum.Material.Metal
	),
	-- Gingerbread Ruins.
	GingerbreadManor = place(
		"Gingerbread Manor",
		"Loot",
		"Hall",
		Vector2.new(42, 36),
		GINGER,
		SNOW,
		rgb(240, 160, 190),
		LOOT_GIFTS,
		{ 5, 7 }
	),
	BakeryRuins = place(
		"Bakery Ruins",
		"Loot",
		"Yard",
		Vector2.new(36, 32),
		GINGER,
		SNOW,
		rgb(110, 70, 40),
		LOOT_MEDIC,
		{ 4, 6 }
	),
	-- Glacier Pass.
	AvalancheShelter = place(
		"Avalanche Shelter",
		"Loot",
		"Hall",
		Vector2.new(36, 32),
		STONE,
		rgb(255, 140, 40),
		ICE,
		LOOT_ARMORY,
		{ 4, 6 },
		Enum.Material.Concrete
	),
	FrozenBridgeCamp = place(
		"Frozen Bridge Camp",
		"Loot",
		"Camp",
		Vector2.new(36, 32),
		WOOD,
		rgb(255, 140, 40),
		ICE,
		LOOT_FUEL,
		{ 4, 6 }
	),
	-- Sugarplum Marsh.
	WitchsCottage = place(
		"Witch's Cottage",
		"Loot",
		"Huts",
		Vector2.new(34, 32),
		rgb(80, 60, 90),
		rgb(190, 90, 255),
		PURPLE,
		{ Medkit = 3, GoldenGift = 1, GiftCrate = 2, AmmoBox = 1 },
		{ 3, 5 }
	),
	BogMill = place(
		"Bog Mill",
		"Loot",
		"Tower",
		Vector2.new(28, 28),
		DARKWOOD,
		rgb(190, 90, 255),
		PURPLE,
		LOOT_FUEL,
		{ 4, 6 }
	),
	-- Tinsel Forest.
	OrnamentWorkshop = place(
		"Ornament Workshop",
		"Loot",
		"Hall",
		Vector2.new(40, 34),
		rgb(190, 200, 215),
		GOLD,
		rgb(140, 150, 165),
		{ GiftCrate = 4, GoldenGift = 2, AmmoBox = 1, StarShard = 0.15 },
		{ 4, 6 },
		Enum.Material.Metal
	),
	TinselMine = place(
		"Tinsel Mine",
		"Loot",
		"Cave",
		Vector2.new(38, 32),
		rgb(140, 150, 165),
		GOLD,
		rgb(190, 200, 215),
		{ Coal = 4, CoalCrate = 1, GiftCrate = 1, AmmoBox = 2 },
		{ 4, 6 },
		Enum.Material.Slate
	),
	-- Blizzard Steppe.
	SupplyBunker = place(
		"Supply Bunker",
		"Loot",
		"Cave",
		Vector2.new(36, 30),
		rgb(90, 96, 90),
		rgb(255, 200, 60),
		rgb(70, 76, 70),
		LOOT_ARMORY,
		{ 5, 7 },
		Enum.Material.Concrete
	),
	StormShelter = place(
		"Storm Shelter",
		"Loot",
		"Huts",
		Vector2.new(36, 32),
		WOOD,
		rgb(255, 200, 60),
		STONE,
		LOOT_MEDIC,
		{ 4, 6 }
	),
	-- Frozen Graveyard.
	Mausoleum = place(
		"Mausoleum",
		"Loot",
		"Hall",
		Vector2.new(34, 32),
		rgb(120, 124, 132),
		rgb(255, 170, 80),
		rgb(70, 72, 80),
		{ GoldenGift = 2, Medkit = 2, GiftCrate = 2, AmmoBox = 1 },
		{ 3, 5 },
		Enum.Material.Marble
	),
	ToyGraveyard = place(
		"Toy Graveyard",
		"Loot",
		"Yard",
		Vector2.new(40, 34),
		rgb(90, 80, 80),
		RED,
		rgb(70, 60, 60),
		LOOT_GIFTS,
		{ 5, 7 }
	),
	-- Ice Shelf.
	WreckedIcebreaker = place(
		"Wrecked Icebreaker",
		"Loot",
		"Wreck",
		Vector2.new(46, 32),
		rgb(150, 40, 40),
		SNOW,
		rgb(60, 66, 74),
		{ Coal = 4, CoalCrate = 2, SteelShutter = 2, RepairPlanks = 2, AmmoBox = 1 },
		{ 5, 7 }
	),
	SealersHut = place(
		"Sealer's Hut",
		"Loot",
		"Huts",
		Vector2.new(34, 30),
		rgb(90, 110, 120),
		RED,
		SNOW,
		LOOT_MIXED,
		{ 4, 6 }
	),
	-- Blackwood.
	KrampusShrine = place(
		"Krampus Shrine",
		"Loot",
		"Tower",
		Vector2.new(28, 28),
		rgb(40, 30, 28),
		rgb(220, 40, 30),
		rgb(20, 16, 14),
		{ GoldenGift = 2, AmmoBox = 3, Medkit = 2 },
		{ 4, 6 },
		Enum.Material.Slate
	),
	CoalPits = place(
		"Coal Pits",
		"Loot",
		"Cave",
		Vector2.new(38, 32),
		rgb(40, 38, 40),
		rgb(255, 90, 40),
		rgb(30, 28, 30),
		LOOT_FUEL,
		{ 5, 8 },
		Enum.Material.Slate
	),
	-- Rare finds.
	GildedSteamWreck = place(
		"Gilded Steam Wreck",
		"Rare",
		"Wreck",
		Vector2.new(46, 30),
		rgb(30, 30, 36),
		GOLD,
		rgb(118, 18, 26),
		{ StarlightCoal = 3, SteelShutter = 2, RepairPlanks = 2, GoldenGift = 1, AmmoBox = 1 },
		{ 6, 8 }
	),
	AuroraShrine = {
		DisplayName = "Aurora Shrine",
		Tier = "Legendary",
		Category = "Rare",
		Template = "Shrine",
		Footprint = Vector2.new(24, 24),
		Main = rgb(120, 126, 140),
		Accent = rgb(90, 255, 170),
		Roof = rgb(170, 110, 255),
		Material = Enum.Material.Slate,
		Loot = {},
		LootCount = { 0, 0 },
	},
	DerailedTreasureTrain = place(
		"Derailed Treasure Train",
		"Rare",
		"Wreck",
		Vector2.new(50, 34),
		rgb(40, 60, 50),
		GOLD,
		rgb(30, 30, 34),
		{ GoldenGift = 3, CoalCrate = 3, StarlightCoal = 1, SteelShutter = 2, AmmoBox = 2, StarShard = 0.4 },
		{ 7, 9 }
	),
	ReindeerStable = place(
		"Reindeer Stable",
		"Rare",
		"Hall",
		Vector2.new(40, 34),
		rgb(150, 40, 40),
		GOLD,
		SNOW,
		{ Medkit = 3, GiftCrate = 2, Firewood = 2 },
		{ 4, 6 }
	),
	-- Shared roadside places (playtest 1 asked for more kinds of stop), on the existing templates.
	FrozenTrainwreck = place(
		"Frozen Trainwreck",
		"Loot",
		"Wreck",
		Vector2.new(50, 34),
		rgb(60, 70, 80),
		ICE,
		SNOW,
		{ CoalCrate = 2, Coal = 3, SteelShutter = 1, RepairPlanks = 2, AmmoBox = 1 },
		{ 4, 6 }
	),
	Watchtower = place(
		"Watchtower",
		"Loot",
		"Tower",
		Vector2.new(26, 26),
		DARKWOOD,
		RED,
		SNOW,
		{ AmmoBox = 4, Medkit = 1, Firewood = 1 },
		{ 3, 4 }
	),
	BanditCamp = place(
		"Bandit Camp",
		"Loot",
		"Camp",
		Vector2.new(36, 32),
		rgb(60, 50, 44),
		rgb(122, 18, 26),
		rgb(40, 36, 34),
		{ GiftCrate = 3, AmmoBox = 2, CandyBond = 0.5, Coal = 1 },
		{ 4, 6 }
	),
	LoggingMill = place(
		"Logging Mill",
		"Fuel",
		"Yard",
		Vector2.new(40, 34),
		WOOD,
		rgb(200, 120, 40),
		SNOW,
		{ Firewood = 6, Coal = 1, RepairPlanks = 2 },
		{ 4, 6 }
	),
	AbandonedMine = place(
		"Abandoned Mine",
		"Fuel",
		"Cave",
		Vector2.new(36, 30),
		STONE,
		rgb(255, 200, 60),
		rgb(70, 70, 76),
		{ Coal = 5, CoalCrate = 2, StarlightCoal = 0.4, AmmoBox = 1 },
		{ 4, 6 },
		Enum.Material.Slate
	),
	HuntingLodge = place(
		"Hunting Lodge",
		"Loot",
		"Hall",
		Vector2.new(40, 34),
		WOOD,
		GREEN,
		SNOW,
		{ Medkit = 2, HotCocoa = 2, Firewood = 2, AmmoBox = 2, GiftCrate = 1 },
		{ 4, 6 },
		Enum.Material.WoodPlanks
	),
	-- Mid-leg Halts (Route.Rolls.Halt): small calm stops beside the line with one service each (World/HaltPlaces).
	IceFishingCamp = place(
		"Ice-Fishing Camp",
		"Halt",
		"FishingCamp",
		Vector2.new(36, 30),
		WOOD,
		rgb(40, 90, 150),
		SNOW,
		{ Firewood = 3, Coal = 1, HotCocoa = 1 },
		{ 1, 2 }
	),
	ReindeerLivery = place(
		"Reindeer Livery",
		"Halt",
		"Stable",
		Vector2.new(38, 32),
		rgb(140, 44, 40),
		GOLD,
		SNOW,
		{ RepairPlanks = 2, Firewood = 2, Medkit = 1 },
		{ 1, 2 }
	),
	-- A Loot place with a sting: one of its guards is always an Elite.
	AbandonedToyWorkshop = (function(): PlaceDef
		local def = place(
			"Abandoned Toy Workshop",
			"Loot",
			"ToyWorkshop",
			Vector2.new(40, 34),
			rgb(120, 70, 50),
			RED,
			SNOW,
			{ GiftCrate = 4, GoldenGift = 1, AmmoBox = 2, Medkit = 1, Coal = 1 },
			{ 5, 7 },
			Enum.Material.WoodPlanks
		)
		def.Elites = 1
		return def
	end)(),
	SantasVault = {
		DisplayName = "Santa's Lost Vault",
		Category = "Vault",
		Template = "Vault",
		Footprint = Vector2.new(34, 30),
		Main = rgb(120, 126, 136),
		Accent = GOLD,
		Roof = RED,
		Material = Enum.Material.DiamondPlate,
	},
} :: { [string]: PlaceDef }

-- Wiki tiers for the rare finds.
for _, kind in { "DerailedTreasureTrain", "GildedSteamWreck", "AuroraShrine", "ReindeerStable" } do
	RouteConfig.Places[kind].Tier = "Legendary"
end
RouteConfig.Places.SantasVault.Tier = "Mythic"

---------------------------------------------------------------- station themes
export type StationTheme = {
	Platform: Color3,
	PlatformMaterial: Enum.Material,
	Canopy: Color3,
	House: Color3,
	HouseMaterial: Enum.Material,
	Roof: Color3,
	Lamp: Color3,
	Decor: { string }, -- World/StationDecor builders
	DecorColor: Color3,
	DecorColor2: Color3,
}

RouteConfig.StationThemes = {
	Junction = {
		Platform = STONE,
		PlatformMaterial = Enum.Material.Concrete,
		Canopy = rgb(118, 18, 26),
		House = rgb(170, 120, 80),
		HouseMaterial = Enum.Material.Brick,
		Roof = rgb(18, 66, 40),
		Lamp = rgb(255, 196, 120),
		Decor = { "Trees", "CandyCanes" },
		DecorColor = RED,
		DecorColor2 = SNOW,
	},
	IceHuts = {
		Platform = rgb(150, 190, 215),
		PlatformMaterial = Enum.Material.Ice,
		Canopy = rgb(60, 110, 150),
		House = rgb(200, 190, 170),
		HouseMaterial = Enum.Material.WoodPlanks,
		Roof = rgb(70, 120, 150),
		Lamp = rgb(200, 235, 255),
		Decor = { "Huts", "Lanterns" },
		DecorColor = rgb(70, 120, 150),
		DecorColor2 = rgb(255, 220, 150),
	},
	Candy = {
		Platform = rgb(240, 170, 200),
		PlatformMaterial = Enum.Material.SmoothPlastic,
		Canopy = rgb(220, 40, 60),
		House = GINGER,
		HouseMaterial = Enum.Material.Wood,
		Roof = SNOW,
		Lamp = rgb(255, 180, 220),
		Decor = { "CandyCanes", "Gumdrops" },
		DecorColor = rgb(230, 40, 50),
		DecorColor2 = SNOW,
	},
	Crystal = {
		Platform = rgb(70, 80, 96),
		PlatformMaterial = Enum.Material.Slate,
		Canopy = rgb(40, 50, 66),
		House = rgb(90, 100, 120),
		HouseMaterial = Enum.Material.Slate,
		Roof = rgb(60, 70, 90),
		Lamp = rgb(110, 230, 255),
		Decor = { "Crystals" },
		DecorColor = rgb(110, 230, 255),
		DecorColor2 = rgb(170, 140, 255),
	},
	Fort = {
		Platform = STONE,
		PlatformMaterial = Enum.Material.Cobblestone,
		Canopy = rgb(70, 74, 84),
		House = rgb(120, 124, 132),
		HouseMaterial = Enum.Material.Cobblestone,
		Roof = rgb(118, 18, 26),
		Lamp = rgb(255, 170, 90),
		Decor = { "Walls", "Lanterns" },
		DecorColor = rgb(100, 104, 112),
		DecorColor2 = rgb(255, 170, 90),
	},
	Aurora = {
		Platform = rgb(130, 110, 90),
		PlatformMaterial = Enum.Material.WoodPlanks,
		Canopy = rgb(60, 50, 90),
		House = rgb(150, 110, 80),
		HouseMaterial = Enum.Material.Fabric,
		Roof = rgb(90, 60, 120),
		Lamp = rgb(90, 255, 170),
		Decor = { "Tents", "Lanterns" },
		DecorColor = rgb(150, 110, 80),
		DecorColor2 = rgb(90, 255, 170),
	},
	Gingerbread = {
		Platform = rgb(140, 90, 55),
		PlatformMaterial = Enum.Material.Wood,
		Canopy = SNOW,
		House = GINGER,
		HouseMaterial = Enum.Material.Wood,
		Roof = rgb(240, 160, 190),
		Lamp = rgb(255, 210, 150),
		Decor = { "Huts", "CandyCanes" },
		DecorColor = GINGER,
		DecorColor2 = SNOW,
	},
	GlacierWatch = {
		Platform = rgb(180, 215, 235),
		PlatformMaterial = Enum.Material.Glacier,
		Canopy = rgb(90, 120, 150),
		House = rgb(140, 150, 160),
		HouseMaterial = Enum.Material.Concrete,
		Roof = rgb(255, 140, 40),
		Lamp = rgb(255, 160, 80),
		Decor = { "Walls", "Crystals" },
		DecorColor = rgb(180, 225, 250),
		DecorColor2 = rgb(200, 240, 255),
	},
	Sugarplum = {
		Platform = rgb(110, 80, 130),
		PlatformMaterial = Enum.Material.WoodPlanks,
		Canopy = PURPLE,
		House = rgb(80, 60, 90),
		HouseMaterial = Enum.Material.WoodPlanks,
		Roof = rgb(190, 90, 255),
		Lamp = rgb(200, 120, 255),
		Decor = { "Lanterns", "Huts" },
		DecorColor = rgb(80, 60, 90),
		DecorColor2 = rgb(200, 120, 255),
	},
	Tinsel = {
		Platform = rgb(190, 200, 215),
		PlatformMaterial = Enum.Material.Marble,
		Canopy = GOLD,
		House = rgb(220, 225, 235),
		HouseMaterial = Enum.Material.Marble,
		Roof = GOLD,
		Lamp = rgb(255, 240, 200),
		Decor = { "Trees", "Lanterns" },
		DecorColor = rgb(200, 210, 225),
		DecorColor2 = GOLD,
	},
	Stormbreak = {
		Platform = rgb(100, 100, 100),
		PlatformMaterial = Enum.Material.DiamondPlate,
		Canopy = rgb(60, 60, 60),
		House = rgb(90, 96, 90),
		HouseMaterial = Enum.Material.Concrete,
		Roof = rgb(255, 200, 60),
		Lamp = rgb(255, 210, 120),
		Decor = { "Walls", "Tents" },
		DecorColor = rgb(80, 60, 46),
		DecorColor2 = rgb(255, 200, 60),
	},
	Chapel = {
		Platform = rgb(90, 92, 100),
		PlatformMaterial = Enum.Material.Cobblestone,
		Canopy = rgb(30, 30, 36),
		House = rgb(120, 124, 132),
		HouseMaterial = Enum.Material.Marble,
		Roof = rgb(40, 40, 48),
		Lamp = rgb(255, 170, 80),
		Decor = { "Tombstones", "Lanterns" },
		DecorColor = rgb(120, 124, 132),
		DecorColor2 = rgb(255, 170, 80),
	},
	Lighthouse = {
		Platform = rgb(150, 170, 185),
		PlatformMaterial = Enum.Material.WoodPlanks,
		Canopy = rgb(150, 40, 40),
		House = SNOW,
		HouseMaterial = Enum.Material.WoodPlanks,
		Roof = rgb(150, 40, 40),
		Lamp = rgb(255, 240, 180),
		Decor = { "Tower", "Huts" },
		DecorColor = rgb(150, 40, 40),
		DecorColor2 = rgb(255, 240, 180),
	},
} :: { [string]: StationTheme }

---------------------------------------------------------------- hired hands
-- Unique NPCs who ride the train and work for the crew. At most Route.MaxHands at once; each can be hired once
-- per run; knocked out by monsters, they recover at the next Safe Zone. Station Hiring Boards offer two; a Wanderer by the line offers one at half price; Blitzen is only
-- ever found at a Reindeer Stable.
export type HandDef = {
	DisplayName: string,
	Role: string,
	Tier: string, -- "Common" | "Rare" | "Epic" | "Legendary" (wiki)
	Description: string,
	WhereFound: string, -- (wiki)
	Cost: number,
	StableOnly: boolean?,
	Effects: { [string]: number }?, -- run modifiers: FuelBurn, Speed, Sell, ShopPrice (multipliers)
	Ability: string?, -- HandService behaviour: Snipe, Heal, Repair, Scout, Stoke
	Params: { [string]: number }?,
	Shirt: Color3,
	Pants: Color3,
	Hat: string,
	HatColor: Color3,
}

RouteConfig.Hands = {
	StokerSam = {
		Tier = "Common",
		WhereFound = "Station Hiring Boards; roadside Wanderers",
		DisplayName = "Stoker Sam",
		Role = "Fireman",
		Description = "Burns 15% less fuel and shovels loose coal and wood in the cab into the furnace.",
		Cost = 300,
		Effects = { FuelBurn = 0.85 },
		Ability = "Stoke",
		Params = { Radius = 16, Interval = 2 },
		Shirt = rgb(60, 60, 64),
		Pants = rgb(40, 40, 44),
		Hat = "Helmet",
		HatColor = rgb(40, 40, 44),
	},
	SharpshooterHolly = {
		Tier = "Rare",
		WhereFound = "Station Hiring Boards; roadside Wanderers",
		DisplayName = "Sharpshooter Holly",
		Role = "Marksman",
		Description = "Picks off the nearest enemy every 1.6 s from the train.",
		Cost = 450,
		Ability = "Snipe",
		Params = { Range = 95, Interval = 1.6, Damage = 26 },
		Shirt = rgb(18, 66, 40),
		Pants = rgb(60, 50, 40),
		Hat = "ElfHat",
		HatColor = RED,
	},
	NurseNoelle = {
		Tier = "Rare",
		WhereFound = "Station Hiring Boards; roadside Wanderers",
		DisplayName = "Nurse Noelle",
		Role = "Medic",
		Description = "Heals every crew member near the train 3 HP a second; every revive is 35% quicker.",
		Cost = 350,
		Ability = "Heal",
		Params = { Radius = 40, PerSecond = 3, ReviveMultiplier = 0.65 },
		Shirt = SNOW,
		Pants = SNOW,
		Hat = "ElfHat",
		HatColor = RED,
	},
	TinkerTobias = {
		Tier = "Common",
		WhereFound = "Station Hiring Boards; roadside Wanderers",
		DisplayName = "Tinker Tobias",
		Role = "Mechanic",
		Description = "Patches the most damaged car 6 HP a second.",
		Cost = 350,
		Ability = "Repair",
		Params = { PerSecond = 6 },
		Shirt = rgb(70, 90, 130),
		Pants = rgb(60, 60, 70),
		Hat = "Helmet",
		HatColor = rgb(200, 150, 40),
	},
	ScoutWren = {
		Tier = "Common",
		WhereFound = "Station Hiring Boards; roadside Wanderers",
		DisplayName = "Scout Wren",
		Role = "Lookout",
		Description = "Calls out every place, blockade and rare find 1.5 km ahead.",
		Cost = 250,
		Ability = "Scout",
		Params = { Ahead = 1500 },
		Shirt = rgb(150, 110, 70),
		Pants = rgb(80, 60, 40),
		Hat = "None",
		HatColor = rgb(80, 60, 40),
	},
	QuartermasterBertie = {
		Tier = "Epic",
		WhereFound = "Station Hiring Boards; roadside Wanderers",
		DisplayName = "Quartermaster Bertie",
		Role = "Trader",
		Description = "Haggles: loot sells for 20% more and the station shops charge 15% less. Hears rumours of rare finds 2.5 km ahead.",
		Cost = 300,
		Effects = { Sell = 1.2, ShopPrice = 0.85 },
		Ability = "Rumour",
		Params = { Ahead = 2500 },
		Shirt = rgb(118, 18, 26),
		Pants = rgb(40, 30, 30),
		Hat = "None",
		HatColor = GOLD,
	},
	EngineerIda = {
		Tier = "Epic",
		WhereFound = "Station Hiring Boards; roadside Wanderers",
		DisplayName = "Engineer Ida",
		Role = "Engineer",
		Description = "Tunes the boiler: the train runs 8% faster.",
		Cost = 400,
		Effects = { Speed = 1.08 },
		Shirt = rgb(60, 80, 110),
		Pants = rgb(40, 50, 70),
		Hat = "Helmet",
		HatColor = rgb(60, 80, 110),
	},
	Blitzen = {
		Tier = "Legendary",
		WhereFound = "Reindeer Stable (rare find) only",
		DisplayName = "Blitzen the Reindeer",
		Role = "Reindeer",
		Description = "A runaway reindeer who pulls with the engine: +15% speed. Only found in a Reindeer Stable.",
		Cost = 0,
		StableOnly = true,
		Effects = { Speed = 1.15 },
		Shirt = rgb(120, 80, 50),
		Pants = rgb(100, 66, 40),
		Hat = "Horns",
		HatColor = rgb(80, 56, 36),
	},
} :: { [string]: HandDef }

RouteConfig.Hiring = {
	OffersPerStation = 2,
	WandererDiscount = 0.5,
	PromptDistance = 12,
	-- Hands can be knocked out: monsters this close to a hand hurt it; at 0 it stops working (no ability, no
	-- passive effect) until the train next docks at a Safe Zone.
	HandMaxHealth = 120,
	HandHitRange = 5,
	HandHitDamage = 12, -- per second of contact
}

---------------------------------------------------------------- side quests
-- In-run jobs (separate from Core's daily quests). Station Quest Boards offer two on the first dock; a Job Post
-- by the line offers one. Up to MaxActive at once; each targets the next station. Rewards scale with the leg's
-- Danger.Reward.
export type SideQuestDef = {
	Title: string,
	Tier: string, -- (wiki)
	WhereFound: string, -- (wiki)
	Item: string?, -- cargo spawned on accept (Courier-style quests)
	FreeHire: boolean?, -- also grants one free Hired Hand
	Text: string, -- {count} {enemy} {station} {place} {km}; doubles as the wiki description
	Count: { number }?,
	Bucks: number,
	Ornaments: number,
	Items: { string }?,
}

RouteConfig.SideQuests = {
	MaxActive = 3,
	OffersPerBoard = 2,
	ParcelLeftBehindSeconds = 20, -- quest cargo this far from the train for this long is lost
	ParcelLeftBehindDistance = 300,
	Types = {
		Courier = {
			Tier = "Common",
			WhereFound = "Station Quest Boards; roadside Job Posts",
			Item = "MailSack",
			Title = "Special Delivery",
			Text = "Carry the Mail Sack to {station}. Keep it out of the furnace!",
			Bucks = 180,
			Ornaments = 6,
		},
		Bounty = {
			Tier = "Common",
			WhereFound = "Station Quest Boards; roadside Job Posts",
			Title = "Bounty",
			Text = "Defeat {count} {enemy} before {station}.",
			Count = { 5, 9 },
			Bucks = 220,
			Ornaments = 8,
			Items = { "AmmoBox" },
		},
		Rescue = {
			Tier = "Common",
			WhereFound = "Station Quest Boards; roadside Job Posts",
			Title = "Rescue Run",
			Text = "Deliver {count} passengers at {station}.",
			Count = { 3, 6 },
			Bucks = 200,
			Ornaments = 8,
		},
		Salvage = {
			Tier = "Rare",
			WhereFound = "Station Quest Boards; roadside Job Posts",
			Title = "Salvage",
			Text = "Bring {count} Gift Crates to {station}.",
			Count = { 2, 3 },
			Bucks = 260,
			Ornaments = 7,
		},
		Scout = {
			Tier = "Common",
			WhereFound = "Station Quest Boards; roadside Job Posts",
			Title = "Scouting",
			Text = "Search the {place} at {km} km.",
			Bucks = 140,
			Ornaments = 5,
			Items = { "Medkit", "Coal" },
		},
		NightWatch = {
			Tier = "Rare",
			WhereFound = "Station Quest Boards; roadside Job Posts",
			Title = "Night Watch",
			Text = "Get through the next night without anyone going down. Pays a free Hired Hand too.",
			Bucks = 260,
			Ornaments = 10,
			FreeHire = true,
		},
		FragileExpress = {
			Tier = "Epic",
			WhereFound = "Station Quest Boards; roadside Job Posts",
			Item = "FragileParcel",
			Title = "Fragile Express",
			Text = "Carry the Fragile Parcel to {station} in one piece: don't burn it, sell it or leave it behind.",
			Bucks = 300,
			Ornaments = 12,
		},
		HouseCalls = {
			Tier = "Common",
			WhereFound = "Station Quest Boards; roadside Job Posts",
			Title = "House Calls",
			Text = "Deliver presents to {count} houses before {station}.",
			Count = { 3, 4 },
			Bucks = 160,
			Ornaments = 6,
		},
		SilentNight = {
			Tier = "Rare",
			WhereFound = "Station Quest Boards; roadside Job Posts",
			Title = "Silent Night",
			Text = "Deliver {count} presents before {station} without a single night owl catching you.",
			Count = { 3, 4 },
			Bucks = 220,
			Ornaments = 9,
		},
	} :: { [string]: SideQuestDef },
}

---------------------------------------------------------------- rare finds
RouteConfig.Vault = {
	CrackSeconds = 5, -- hold the prompt this long to start cracking
	DefendSeconds = 45, -- then hold the area while the alarm draws enemies in
	DefendRadius = 40, -- someone Up must stay this close or the timer pauses
	Waves = 3,
	WaveSize = { 4, 6 },
	GoldenGifts = { 4, 6 },
	StarShards = { 1, 2 },
	StarlightCoal = { 1, 2 },
	ShrineOrnaments = 5,
	Ornaments = 30,
}

return RouteConfig
