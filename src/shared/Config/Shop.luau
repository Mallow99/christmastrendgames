--!strict
-- The walkable shop (docs/BIBLE.md): shelf slots, wrapping rolls and the opening layout. Placeholder numbers,
-- tuned once the owner has walked it in Studio.

local Tuning = require("./Tuning")

return table.freeze({
	ShelfSlots = 6, -- shelf units on the sales floor (Storefront.Shelves.Shelf1..6)
	-- Each shelf holds one gift line; the store opens with these on the first shelves.
	OpeningShelves = table.freeze({ "BoxedToy", "CookieTin" }),
	-- A paper roll or ribbon spool grabbed from the wrapping wall covers this many wraps, taken from the
	-- backroom's PaperRoll / RibbonSpool stock when grabbed. A player can carry several.
	UsesPerRoll = 8,
	-- The counter's Wrap prompt with no roll held out uses the matching roll from the player's hands (phones: no
	-- hotbar juggling). A roll held out is always used as-is, so a wrong one still costs patience.
	AutoPickRoll = true,
	-- Which supply line each tool kind draws from.
	RollSupply = table.freeze({ Paper = "PaperRoll", Ribbon = "RibbonSpool" }),
	-- The colours on the wrapping wall (keys of Config/Materials).
	Papers = table.freeze({ "Cranberry", "CreamSnow", "PinePlaid" }),
	Ribbons = table.freeze({ "GoldStar", "RedBow", "WhiteLoop" }),
	-- Customers (docs/BIBLE.md, Dec 1). They walk in from the street, browse the shelf with the gift they want,
	-- take one, queue at the wrap counter and wait for it to be wrapped in the paper and ribbon on their bubble.
	-- Walk and browse times are seconds; the world paces each walk to take exactly that long.
	Customers = table.freeze({
		TickSeconds = 0.25, -- how often the loop moves customers along
		MaxInShop = 5, -- customers inside at once (not counting those walking out)
		QueueSpots = 4, -- CustomerSpot at the counter, then Queue1..3
		-- Seconds between arrivals by the rounded star rating (1 to 5): a better shop is busier. The first
		-- customer of each visit is already inside when the player arrives.
		ArrivalSeconds = table.freeze({ 40, 30, 22, 16, 12 }),
		-- Each gift line on the shelves beyond the opening two brings this share more customers, so new
		-- product lines grow the business (and wrapping speed becomes what limits it).
		LineBoost = 0.25,
		WalkInSeconds = 6, -- along the sidewalk and in through the door
		ToShelfSeconds = 3,
		BrowseSeconds = 4,
		ToQueueSeconds = 3,
		QueueStepSeconds = 1, -- shuffling forward one spot
		LeaveSeconds = 6,
		-- Patience runs from joining the queue; a wrong roll costs WrongRollSeconds of it. At zero they walk out.
		PatienceSeconds = 60,
		WrongRollSeconds = 6,
		-- Reviews: 5 stars, one off for a wrap slower than FastSeconds (from reaching the counter), another
		-- for slower than SlowSeconds, and one per wrong roll. Walking out leaves WalkOutStars.
		WrapFastSeconds = 15,
		WrapSlowSeconds = 35,
		WalkOutStars = 1,
		-- Wraps' worth of paper a gift uses (big gifts take more); anything not listed uses 1. Ribbon is always 1.
		PaperUses = table.freeze({ OversizedTeddy = 3 } :: { [string]: number }),
		-- Customer types (docs/BIBLE.md: "what you stock decides who comes in"). A type comes more often for each
		-- line it likes on the shelves (Weight × (1 + liked lines)); it asks for a liked line LikeBoost times
		-- more often than others; its patience is PatienceSeconds × Patience.
		Types = table.freeze({
			table.freeze({
				Key = "Kid",
				Name = "Kid",
				Weight = 3,
				Patience = 0.9,
				Likes = table.freeze({ "BoxedToy", "SledKit" }),
			}),
			table.freeze({
				Key = "Grandparent",
				Name = "Grandparent",
				Weight = 2,
				Patience = 1.5,
				Likes = table.freeze({ "CookieTin", "ScarfBox" }),
			}),
			table.freeze({
				Key = "Couple",
				Name = "Couple",
				Weight = 1,
				Patience = 1,
				Likes = table.freeze({ "OversizedTeddy", "RibbonTower" }),
			}),
		}),
		LikeBoost = 4,
		-- Rare golden customers (docs/BIBLE.md) glow, pay GoldenPay times the price and never leave below
		-- GoldenMinStars. The tutorial's first customer is never golden.
		GoldenChance = 0.06,
		GoldenPay = 3,
		GoldenMinStars = 4,
		-- Busy days on the calendar (docs/BIBLE.md): the time between customers is multiplied by Pace all day,
		-- and everyone gets the toast once that year.
		Events = table.freeze({
			table.freeze({
				Key = "BlackFriday",
				Month = "Nov",
				Day = 28,
				Pace = 0.5,
				Text = "Black Friday! Twice the customers today",
			}),
			table.freeze({
				Key = "ChristmasEve",
				Month = "Dec",
				Day = 24,
				Pace = 0.35,
				Text = "Christmas Eve rush! Last day before Payment Day",
			}),
		}),
		-- The first customer of a brand-new shop wants this (if it's on a shelf), so the tutorial is predictable.
		FirstWish = table.freeze({ Line = "BoxedToy", Paper = "Cranberry", Ribbon = "GoldStar" }),
	}),
	-- New product lines, bought at the computer in this order during a run (the first upgrade: docs/BIBLE.md
	-- §4, "first upgrade within 90 seconds"). Each arrives stocked (a full shelf plus Config/Store.StarterCrates
	-- crates) on the first empty shelf. A new business starts without them.
	Lines = table.freeze({
		table.freeze({ Line = "OversizedTeddy", Cost = 60 }),
		table.freeze({ Line = "SledKit", Cost = 180 }),
		table.freeze({ Line = "ScarfBox", Cost = 320 }),
		table.freeze({ Line = "RibbonTower", Cost = 500 }),
	}),
	-- The walkable shop's onboarding funnel (AnalyticsService steps, once per player, emitted strictly in order so
	-- Roblox never backfills skipped milestones). Returning sessions log a standalone PlayerRejoined custom event
	-- instead of a funnel step. Timed steps also log <Name>Seconds and <Name>OnTime or <Name>Late.
	Funnel = table.freeze({
		Steps = table.freeze({
			"ShopOpened",
			"RunStarted",
			"FirstRoll",
			"FirstPaper",
			"FirstSale",
			"FirstProduct",
			"SecondSale",
			"FirstStock",
			"FirstOrder",
			"FirstPaymentDay",
		}),
		Names = table.freeze({
			"Shop opened",
			"Run started",
			"First roll grabbed",
			"First paper on a gift",
			"First sale",
			"First new product",
			"Second sale",
			"First shelf stocked",
			"First supplier order",
			"First Payment Day",
		}),
		-- FirstSaleSeconds / FirstUpgradeSeconds count from joining (false: the start screen and loan letter
		-- included, as a player experiences it) or from pressing Start Solo / Partner (true). Owner's call.
		TimeFromRunStart = false,
		Timed = table.freeze({
			FirstSale = table.freeze({ Name = "FirstSale", Target = Tuning.Targets.PhoneTestPayoutSeconds }),
			FirstProduct = table.freeze({
				Name = "FirstUpgrade",
				Target = Tuning.Targets.PhoneTestRackSeconds,
			}),
		}),
	}),
	-- The first-time banner: after the first sale it points at the first new line until it's bought or this
	-- many gifts have sold.
	-- Daily streak (docs/TASKS.md Later: "Daily reward streak"): the first visit each day pays Legacy (between-runs
	-- currency, so it speeds up permanent unlocks without easing a run's loans). Consecutive days climb the
	-- Rewards list and loop at the end; a missed day starts over. Days turn at local midnight UTC+DayOffsetHours
	-- (US Central). Off until the owner decides.
	Streak = table.freeze({
		Enabled = false,
		Rewards = table.freeze({ 1, 1, 2, 2, 3, 3, 5 }),
		DayOffsetHours = -6,
	}),
	-- The free Christmas present (docs/TASKS.md Later, holiday extras): a visit on Dec 25 (Central) pays Legacy
	-- once a year. Not buyable. Off until the owner decides.
	ChristmasGift = table.freeze({ Enabled = false, Legacy = 10, Month = 12, Day = 25 }),
	Tutorial = table.freeze({
		UpgradeHintUntilSales = 6,
		-- The guide beam (Shop/Guide, GuideController) also points at an empty shelf's crates for this many sales.
		GuideStockUntilSales = 12,
	}),
	-- Ordering at the backroom computer (docs/BIBLE.md, Dec 2). A gift order is one supplier crate
	-- (Config/Store.CrateSize units at Stock.CrateCost); the truck leaves it at the loading door for the player
	-- to carry in. A supply order (paper, ribbon, boxes) is a box that goes straight onto the backroom stock.
	Orders = table.freeze({
		DeliverySeconds = 20, -- the truck's trip
		MaxPending = 4, -- orders on the way at once
		DockSlots = 4, -- crates waiting at the loading door; the truck waits for room
		SupplyUnits = 24, -- wraps' worth in one box of paper or ribbon (or 24 gift boxes)
		-- Names on the computer screen for lines that aren't gifts (gifts use Config/Recipes).
		Names = table.freeze({
			PaperRoll = "Wrapping paper",
			RibbonSpool = "Ribbon",
			GiftBoxes = "Gift boxes",
		} :: { [string]: string }),
	}),
	-- Staff hired at the computer (docs/BIBLE.md, Dec 2). A hire fee for now; pay per season comes with the run
	-- calendar (Dec 3). The stocker fills the emptiest shelf from the backroom every few seconds; the wrapper
	-- takes over a customer left at the counter too long, using the backroom's paper and ribbon, and earns a
	-- fixed review.
	Staff = table.freeze({
		Roles = table.freeze({ "Stocker", "Wrapper" }),
		Stocker = table.freeze({ Name = "Stocker", Cost = 150, Seconds = 8 }),
		Wrapper = table.freeze({ Name = "Wrapper", Cost = 250, Seconds = 20, StationSeconds = 12, Stars = 4 }),
	}),
	-- In-season shop upgrades bought at the backroom computer (reset on bankruptcy like staff and product lines;
	-- guarded by the Payment Day 3-week warning spend guard).
	Upgrades = table.freeze({
		Order = table.freeze({ "SecondWrapStation", "Fireplace", "ToyTrain", "WindowLights", "GoldRolls" }),
		SecondWrapStation = table.freeze({
			Key = "SecondWrapStation",
			Name = "Second wrap station",
			Description = "Serve two customers side-by-side; hired wrapper works faster",
			Cost = 300,
		}),
		Fireplace = table.freeze({
			Name = "Cozy fireplace",
			Description = "Grandparents visit and wait longer",
			Cost = 160,
			Asset = "ShopFireplace",
			CustomerType = "Grandparent",
			WeightMultiplier = 1.5,
			PatienceBonus = 15,
		}),
		ToyTrain = table.freeze({
			Name = "Toy train",
			Description = "More kids visit",
			Cost = 120,
			Asset = "ShopToyTrain",
			CustomerType = "Kid",
			WeightMultiplier = 1.5,
		}),
		WindowLights = table.freeze({
			Name = "Window lights",
			Description = "More couples visit",
			Cost = 140,
			Asset = "ShopWindowLights",
			CustomerType = "Couple",
			WeightMultiplier = 1.5,
		}),
		GoldRolls = table.freeze({
			Name = "Gold roll trim",
			Description = "Gold ends on rolls and spools",
			Cost = 100,
		}),
	}),
	-- The run (docs/BIBLE.md, Dec 3): a roguelite business. The bank lends the opening loan; each Payment Day
	-- (the end of each season, on the calendar of Config/Store.Year) takes that year's payment. Can't pay:
	-- bankrupt, and the run is over. Payments grow each year so a first run usually ends around year 2–3.
	-- Legacy, earned from how far a run got, buys permanent unlocks that make the next run go further.
	Run = table.freeze({
		OpeningLoan = 500, -- Bucks lent when a run starts
		Interest = 0.1, -- year one's payment is the loan plus this share, rounded to 10
		PaymentGrowth = 1.6, -- each later year's payment is this times the last, rounded to 10
		SaveSeconds = 5, -- how often the season clock is saved while it runs
		-- Legacy earned at the end of a run: per year paid off, per gift sold this run, per star of the rating.
		LegacyPerYear = 10,
		LegacyPerSale = 0.2,
		LegacyPerStar = 2,
		-- Permanent unlocks, bought with Legacy between runs. Effects (read by the loop):
		--   Stocker: the run starts with a stocker hired. Loan: the opening loan is LoanBonus bigger.
		--   Rolls: each roll or spool grabbed covers RollBonus more wraps.
		Unlocks = table.freeze({
			table.freeze({ Key = "HeadStart", Name = "Stocker from day one", Cost = 25, Effect = "Stocker" }),
			table.freeze({ Key = "BigLoan", Name = "A bigger first loan", Cost = 20, Effect = "Loan" }),
			table.freeze({ Key = "DeepRolls", Name = "Longer paper rolls", Cost = 30, Effect = "Rolls" }),
		}),
		LoanBonus = 250,
		RollBonus = 4,
		-- The credit line (docs/BIBLE.md: real seasonal shops borrow against a limit to buy stock and repay
		-- from sales). Borrow Step Bucks at a time during a season, up to the limit; it's repaid with simple
		-- interest on Payment Day, on top of the year's payment. The limit grows each year paid on time.
		Credit = table.freeze({ Step = 100, Limit = 300, LimitPerYear = 200, Interest = 0.1 }),
		-- Expansion loans (docs/BIBLE.md): off-season, a big buy (Config/Store.Year.Upgrades: warehouses,
		-- machines) can be borrowed instead of paid. The cost plus Interest is repaid in equal installments
		-- over the next Years Payment Days, on top of each year's payment.
		Expansion = table.freeze({ Interest = 0.15, Years = 3 }),
		-- What the warehouses make is billed on Payment Day (not paid when the season opens, which would take
		-- the cash needed for stock), and each warehouse draws WarehouseDraw more customers ("made in Holly
		-- Lane"), so making your own things grows margin and volume together.
		WarehouseDraw = 0.5,
		-- RunController fallback for the Start phase; off now that OpeningController owns Start and the loan letter.
		BasicStartButton = false,
	}),
	-- Co-op (docs/BIBLE.md): a run started "with a Partner" opens a "Help out" prompt on the shop's front door.
	Coop = table.freeze({
		-- Only the owner's Roblox friends can join (always skipped in Studio, where test players aren't friends).
		FriendsOnly = true,
	}),
	-- The Roblox side (src/server/Loops/Shop/World.luau and ShopController). Distances are in studs.
	World = table.freeze({
		StreetKey = "HollyLane", -- assets/Street/<key>
		WarehouseKey = "Warehouse", -- assets/Street/<key>
		WarehouseForSaleKey = "WarehouseForSale",
		StorefrontKey = "Storefront", -- assets/Shop/<key>
		CrateKey = "Crate", -- assets/Props/<key>
		RollKeys = table.freeze({ Paper = "PaperRoll", Ribbon = "RibbonSpool" }), -- assets/Props/<key>
		PromptDistance = 8, -- how close a walk-up prompt shows
		RespawnSeconds = 3, -- after a fall or reset, back outside the shop
		SpawnWaitSeconds = 2, -- how long to wait for a new character to be parented before placing it
		-- Plots beyond the street's (more players than Plots/Plot<n>) go in rows behind it, this far apart.
		OverflowRowSpacing = 60,
		-- A gift on a shelf fills this share of its cell in the shelf's Display grid.
		ShelfItemFill = 0.85,
		-- Backroom crates stand in a row inside the CratePile marker, this far apart.
		CrateSpacing = 3,
		-- Where a carried crate sits, relative to the character's root (forward is -Z).
		CarryOffset = table.freeze({ 0, -0.4, -1.8 }),
		NoticeSeconds = 2.5, -- how long a notice toast stays up
		CustomerKey = "Customer", -- assets/Characters/<key>
		-- Customers appear on the sidewalk this far to either side of the shop's door, and leave the same way.
		SidewalkApproach = 40,
		BubbleLift = 7.5, -- studs above a customer's feet for the wish bubble
		HeldGiftSize = 1.6, -- a gift or parcel in a customer's hands fits a cube this big
		CounterFill = 0.85, -- the gift on the wrap counter fills this share of the WrapSpot marker
		PaidSeconds = 2, -- the "+20 ★★★★★" over a paying customer
		WrongFlashSeconds = 0.5, -- the bubble shakes after a wrong roll
		LowPatience = 0.3, -- the patience bar turns red below this share
		GoldenGlowFill = 0.6, -- how see-through a golden customer's glow is (0 solid, 1 none)
		-- Walking customers bob and sway a little each step instead of gliding.
		WalkStepsPerSecond = 2,
		-- How often the server moves walking customers. Every move of every part replicates to every client, so
		-- this is capped below the frame rate to keep a full 6-shop server light on phones' networks; walking
		-- client-side from a server path is the later fix (docs/LAUNCH.md).
		WalkerUpdateHz = 20,
		-- Clients animate customers' walks themselves (WalkerController, from the path the server publishes);
		-- the server only places each walk's end. Off until it's been checked in Studio (docs/PLAYTEST.md).
		ClientWalking = false,
		WalkBob = 0.25, -- studs up at each step
		WalkSway = 4, -- degrees of side-to-side lean
	}),
})
