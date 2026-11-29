--!strict
-- Store economy for the tycoon direction (docs/TYCOON.md), phase 1, behind FeatureFlags.StoreEconomy: what the
-- store can carry, what the supplier charges, and how shelves and crates work. Gift sale prices stay in
-- Tuning.RecipeValues (one source); supplies carry their own price. One supply unit is one wrap's worth (a box,
-- a sheet of paper, a length of ribbon). Every number is a starting guess for prototypes/tycoon to test.

export type Kind = "Gift" | "Supply"

export type Line = {
	Key: string,
	Kind: Kind, -- gifts are wrapped at the counter; supplies are quick register sales
	SupplierCost: number, -- Coins per unit from the supplier
	Demand: number, -- relative chance a customer wants it
	Price: number?, -- supplies only; gifts use Tuning.RecipeValues
}

local lines: { Line } = {
	{ Key = "BoxedToy", Kind = "Gift", SupplierCost = 11, Demand = 3 },
	{ Key = "CookieTin", Kind = "Gift", SupplierCost = 11, Demand = 3 },
	{ Key = "OversizedTeddy", Kind = "Gift", SupplierCost = 14, Demand = 1 },
	{ Key = "SledKit", Kind = "Gift", SupplierCost = 14, Demand = 2 },
	{ Key = "ScarfBox", Kind = "Gift", SupplierCost = 14, Demand = 2 },
	{ Key = "RibbonTower", Kind = "Gift", SupplierCost = 17, Demand = 1 },
	{ Key = "GiftBoxes", Kind = "Supply", SupplierCost = 1, Demand = 2, Price = 4 },
	{ Key = "PaperRoll", Kind = "Supply", SupplierCost = 1, Demand = 2, Price = 3 },
	{ Key = "RibbonSpool", Kind = "Supply", SupplierCost = 1, Demand = 2, Price = 3 },
}

for _, line in lines do
	table.freeze(line)
end

return table.freeze({
	Lines = table.freeze(lines),
	CrateSize = 8, -- units per supplier reorder
	ShelfCapacity = 6, -- units one shelf slot holds
	ReorderBelow = 4, -- a line's crate glows when its backroom holds fewer than this
	-- The store opens pre-stocked with these lines (full shelves plus OpeningCrates in the backroom), so the
	-- first customer is served at once and the first minute doesn't change.
	OpeningLines = table.freeze({ "BoxedToy", "CookieTin", "GiftBoxes", "PaperRoll", "RibbonSpool" }),
	OpeningCrates = 1,
	-- Supplies start generous in the backroom (owner: "you start with a lot, then you run out").
	OpeningSupplyUnits = 40,
	-- Every gift wrap uses one unit of each of these from the backroom.
	WrapSupplies = table.freeze({ "GiftBoxes", "PaperRoll", "RibbonSpool" }),
	-- When a fixture unlocks a gift line, it arrives stocked: a full shelf plus this many crates.
	StarterCrates = 1,
	-- How many customers in a row may walk away from empty shelves before the counter waits for a restock.
	WantTries = 6,
	-- A supply customer comes to the register about this often while the store has supplies on the shelf.
	SupplyCustomerSeconds = 15,

	-- Star rating (owner: "how well you're rated is how much business you get"). Every customer leaves a
	-- review from 1 to 5; the rating is the average of the last Window reviews. It switches on once the teddy
	-- is done, so the first minute stays exactly as it is.
	Rating = table.freeze({
		Window = 20,
		OpeningStars = 4, -- a new store starts with OpeningReviews reviews of this many stars
		OpeningReviews = 5,
		WrapFastSeconds = 8, -- a gift wrapped within this long of the ticket appearing loses nothing for speed
		WrapSlowSeconds = 20, -- slower than this loses a second star; each wrong or blocked wrap loses one
		RegisterFastSeconds = 6, -- a supply customer rung up this fast leaves 5 stars, within Slow 4, else 3
		RegisterSlowSeconds = 15,
		RegisterPatienceSeconds = 30, -- left waiting longer, a supply customer gives up
		WalkAwayStars = 1, -- a customer who found an empty shelf
		GaveUpStars = 2, -- a supply customer who gave up waiting
		HelperStars = 4, -- served by Auto-wrap or the Apprentice
		-- By rounded rating (1 to 5 stars): the happy-customer tip on gift sales (share of base) and how often
		-- supply customers come (multiplies SupplyCustomerSeconds; lower is busier).
		TipShare = table.freeze({ 0, 0, 0.05, 0.1, 0.2 }),
		SupplyPace = table.freeze({ 3, 2, 1, 0.8, 0.6 }),
	}),

	-- The in-game year (tycoon phase 2, FeatureFlags.TycoonYear). The season runs Nov 1 to Dec 24 over
	-- SeasonSeconds of play (the clock starts after the teddy and only runs while the player is in the game).
	-- Tax Day closes it: pay the year's quota or go bankrupt. Then the off-season: big buys, production plans,
	-- and "Open for the season", when the warehouses and machines make their goods automatically.
	Year = table.freeze({
		SeasonSeconds = 15 * 60,
		SeasonDays = 54, -- Nov 1 to Dec 24
		-- "Tax Day in 3 weeks" from Dec 3. While it shows, in-season upgrades can't take the player below the quota
		-- (restocks and reorders still can), so a kid can't spend their way into bankruptcy at the last minute.
		TaxWarningDays = 21,
		QuotaBase = 200, -- year one's quota in Bucks: generous on purpose (prototypes and docs/PACING.md)
		QuotaGrowth = 1.5, -- each year's quota is this times the last, rounded to 10
		-- Big buys, only in the off-season, in this order. Warehouses each make WarehouseUnits of a chosen
		-- gift at OwnCostShare of its sale price; the supply machine makes SupplyMachineUnits of each wrap supply;
		-- bulk deals cut supplier crate prices.
		Upgrades = table.freeze({
			table.freeze({ Key = "Warehouse1", Name = "First warehouse", Cost = 1500, Kind = "Warehouse" }),
			table.freeze({ Key = "BulkDeals", Name = "Bulk supplier deal", Cost = 900, Kind = "Machine" }),
			table.freeze({
				Key = "SupplyMachine",
				Name = "Wrapping supply machine",
				Cost = 2000,
				Kind = "Machine",
			}),
			table.freeze({ Key = "Warehouse2", Name = "Second warehouse", Cost = 4000, Kind = "Warehouse" }),
			table.freeze({ Key = "Warehouse3", Name = "Third warehouse", Cost = 9000, Kind = "Warehouse" }),
		}),
		WarehouseUnits = 40,
		OwnCostShare = 0.2,
		SupplyMachineUnits = 60,
		BulkDealShare = 0.75, -- supplier crates cost this share of their price with the deal
	}),
})
