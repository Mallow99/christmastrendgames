--!strict
-- Store economy for the tycoon direction (docs/TYCOON.md), phase 1: what the store can carry, what the supplier
-- charges, and how shelves and crates work. Gift sale prices stay in Tuning.RecipeValues (one source);
-- supplies carry their own price. Every number is a starting guess for prototypes/tycoon to test.
-- Not used by the game yet.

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
	{ Key = "GiftBoxes", Kind = "Supply", SupplierCost = 4, Demand = 2, Price = 8 },
	{ Key = "PaperRoll", Kind = "Supply", SupplierCost = 3, Demand = 2, Price = 6 },
	{ Key = "RibbonSpool", Kind = "Supply", SupplierCost = 2, Demand = 2, Price = 5 },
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
	OpeningLines = table.freeze({ "BoxedToy", "CookieTin", "PaperRoll" }),
	OpeningCrates = 1,
})
