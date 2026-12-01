--!strict
-- In-run extras: Hired Hands, Side Quests and Rare Finds. Kept apart from ExpressConfig so the route overhaul and
-- this content can land independently. Every entry carries the fields a wiki/Trello export needs: DisplayName,
-- Tier, Description and WhereFound, plus its concrete numbers.

local ExpeditionConfig = {}

export type HandDef = {
	DisplayName: string, -- the hand's own name (wiki page title)
	Role: string,
	Tier: string, -- "Common" | "Rare" | "Epic"
	Cost: number, -- Jingle Bucks at a Hired Hand Post
	Description: string,
	WhereFound: string,
	Ride: string, -- "Cab" | "Roof"
	Hat: string,
	Shirt: Color3,
}

ExpeditionConfig.HiredHands = table.freeze({
	MaxActive = 3, -- per train
	OffersPerPost = 2, -- each station's post offers this many (rolled per run)
	MaxHealth = 120,
	HitRange = 5, -- enemies this close to a hand hurt it
	HitDamage = 12, -- per second of contact
	-- Specialists. They ride for the whole run; knocked out, they recover at the next Safe Zone.
	Roster = (
			table.freeze({
				Stoker = table.freeze({
					DisplayName = "Bellows Bertie",
					Role = "Stoker",
					Tier = "Common",
					Cost = 160,
					Description = "Feeds coal and firewood riding in the train into the furnace whenever it drops below 35%.",
					WhereFound = "Hired Hand Post at any Safe Zone",
					Ride = "Cab",
					Hat = "Beanie",
					Shirt = Color3.fromRGB(70, 70, 80),
				}),
				Sharpshooter = table.freeze({
					DisplayName = "Tinsel-Eye Tess",
					Role = "Roof Sharpshooter",
					Tier = "Rare",
					Cost = 240,
					Description = "Rides the caboose roof and fires on the nearest monster in sight (18 damage every 1.2 s, 70 studs).",
					WhereFound = "Hired Hand Post at any Safe Zone",
					Ride = "Roof",
					Hat = "TopHat",
					Shirt = Color3.fromRGB(28, 104, 58),
				}),
				Tinkerer = table.freeze({
					DisplayName = "Sprocket",
					Role = "Rail Tinkerer",
					Tier = "Common",
					Cost = 180,
					Description = "Patches the most damaged car while the train rolls (6 health a second).",
					WhereFound = "Hired Hand Post at any Safe Zone",
					Ride = "Cab",
					Hat = "Helmet",
					Shirt = Color3.fromRGB(196, 158, 72),
				}),
				Quartermaster = table.freeze({
					DisplayName = "Ledger Lou",
					Role = "Quartermaster",
					Tier = "Epic",
					Cost = 260,
					Description = "Haggles 20% more out of every Sell Pad sale and hears rumours of Rare Finds ahead.",
					WhereFound = "Hired Hand Post at any Safe Zone",
					Ride = "Cab",
					Hat = "TopHat",
					Shirt = Color3.fromRGB(80, 40, 110),
				}),
				Medic = table.freeze({
					DisplayName = "Nurse Juniper",
					Role = "Tundra Medic",
					Tier = "Rare",
					Cost = 220,
					Description = "Heals crew within 25 studs (3 health a second) and makes every revive 35% quicker.",
					WhereFound = "Hired Hand Post at any Safe Zone",
					Ride = "Cab",
					Hat = "ElfHat",
					Shirt = Color3.fromRGB(250, 250, 250),
				}),
			}) :: any
		) :: { [string]: HandDef },
	StokerThreshold = 35, -- fuel %
	StokerInterval = 5,
	SharpshooterRange = 70,
	SharpshooterDamage = 18,
	SharpshooterInterval = 1.2,
	TinkererRepairPerSecond = 6,
	QuartermasterSellBonus = 1.2,
	QuartermasterRumourRange = 2500, -- studs ahead
	MedicRadius = 25,
	MedicHealPerSecond = 3,
	MedicReviveMultiplier = 0.65,
})

export type QuestDef = {
	DisplayName: string,
	Tier: string,
	Description: string, -- "{goal}" and "{station}" are filled in
	WhereFound: string,
	Goal: number,
	RewardBucks: number,
	RewardOrnaments: number,
	FreeHire: boolean?, -- also grants one free Hired Hand
}

ExpeditionConfig.SideQuests = table.freeze({
	-- One quest board per station; a crew holds one quest at a time. "By the next station" quests are judged when
	-- the train docks at the next Safe Zone.
	Types = (
			table.freeze({
				MonsterBounty = table.freeze({
					DisplayName = "Monster Bounty",
					Tier = "Common",
					Description = "Defeat {goal} monsters before reaching {station}.",
					WhereFound = "Quest Board at any Safe Zone",
					Goal = 15,
					RewardBucks = 150,
					RewardOrnaments = 4,
				}),
				HouseCalls = table.freeze({
					DisplayName = "House Calls",
					Tier = "Common",
					Description = "Deliver presents to {goal} houses before reaching {station}.",
					WhereFound = "Quest Board at any Safe Zone",
					Goal = 3,
					RewardBucks = 140,
					RewardOrnaments = 5,
				}),
				SilentNight = table.freeze({
					DisplayName = "Silent Night",
					Tier = "Rare",
					Description = "Deliver {goal} presents before {station} without a single night owl catching you.",
					WhereFound = "Quest Board at any Safe Zone",
					Goal = 3,
					RewardBucks = 200,
					RewardOrnaments = 8,
				}),
				GoodSamaritan = table.freeze({
					DisplayName = "Good Samaritan",
					Tier = "Common",
					Description = "Drop off {goal} riders at their stations before reaching {station}.",
					WhereFound = "Quest Board at any Safe Zone",
					Goal = 2,
					RewardBucks = 120,
					RewardOrnaments = 6,
				}),
				NightWatch = table.freeze({
					DisplayName = "Night Watch",
					Tier = "Rare",
					Description = "Survive the next night without a single train car breached.",
					WhereFound = "Quest Board at any Safe Zone",
					Goal = 1,
					RewardBucks = 180,
					RewardOrnaments = 6,
					FreeHire = true,
				}),
				FragileExpress = table.freeze({
					DisplayName = "Fragile Express",
					Tier = "Epic",
					Description = "Carry the Fragile Parcel to {station} in one piece (don't burn it, sell it or leave it behind).",
					WhereFound = "Quest Board at any Safe Zone",
					Goal = 1,
					RewardBucks = 260,
					RewardOrnaments = 10,
				}),
			}) :: any
		) :: { [string]: QuestDef },
	ParcelLeftBehindSeconds = 20, -- the parcel this far from the train for this long breaks the quest
	ParcelLeftBehindDistance = 300,
})

export type RareFindDef = {
	DisplayName: string,
	Tier: string, -- "Legendary" | "Mythic"
	Description: string,
	WhereFound: string,
	Weight: number,
	Footprint: Vector2,
}

ExpeditionConfig.RareFinds = table.freeze({
	PerRunMin = 1,
	PerRunMax = 2,
	FirstZ = 3500, -- never in the teaching stretch
	MinOffset = 50,
	MaxOffset = 70,
	MinGap = 4000, -- between two rare finds
	StationClearance = 400,
	Kinds = (
			table.freeze({
				SantasLostVault = table.freeze({
					DisplayName = "Santa's Lost Vault",
					Tier = "Mythic",
					Description = "A sealed workshop vault. Crack it open (hold, faster together), then survive the guard wave for Golden Presents, Starlight Coal, top-tier gear and Ornaments.",
					WhereFound = "Rare roadside find (at most one per run)",
					Weight = 30,
					Footprint = Vector2.new(30, 26),
				}),
				GildedSteamWreck = table.freeze({
					DisplayName = "Gilded Steam Wreck",
					Tier = "Legendary",
					Description = "A derailed luxury engine, guarded. Holds Starlight Coal, shutters, planks and a Golden Present.",
					WhereFound = "Rare roadside find",
					Weight = 40,
					Footprint = Vector2.new(40, 22),
				}),
				AuroraShrine = table.freeze({
					DisplayName = "Aurora Shrine",
					Tier = "Legendary",
					Description = "A glowing standing stone. Pray once: the train is fully repaired, the crew healed, any whiteout lifts, and the shrine leaves a Golden Present.",
					WhereFound = "Rare roadside find",
					Weight = 30,
					Footprint = Vector2.new(22, 22),
				}),
			}) :: any
		) :: { [string]: RareFindDef },
	VaultCrackSeconds = 8, -- one elf; each extra elf at the vault adds another elf's worth of speed
	VaultGuards = table.freeze({ "Nutcracker", "Nutcracker", "FrostWalker", "ElfZombie", "ElfZombie" }),
	VaultOrnaments = 15,
	ShrineOrnaments = 5,
})

return ExpeditionConfig
