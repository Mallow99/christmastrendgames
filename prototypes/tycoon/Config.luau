--!strict
-- Placeholder economy for the tycoon prototype (docs/TYCOON.md). Nothing here ships; the numbers are
-- starting guesses for the simulator to test, not decisions.

export type Product = {
	Key: string,
	Kind: "Gift" | "Supply", -- gifts are wrapped at the counter; supplies are quick register sales
	Price: number, -- what a customer pays
	Demand: number, -- relative chance a customer wants it
}

return table.freeze({
	-- Prices of gifts match today's RecipeValues so the counter's numbers stay familiar.
	Products = table.freeze({
		{ Key = "BoxedToy", Kind = "Gift", Price = 20, Demand = 3 },
		{ Key = "CookieTin", Kind = "Gift", Price = 20, Demand = 3 },
		{ Key = "SledKit", Kind = "Gift", Price = 25, Demand = 2 },
		{ Key = "ScarfBox", Kind = "Gift", Price = 25, Demand = 2 },
		{ Key = "OversizedTeddy", Kind = "Gift", Price = 25, Demand = 1 },
		{ Key = "RibbonTower", Kind = "Gift", Price = 30, Demand = 1 },
		-- Premium lines for bigger stores (placeholders): a bigger store must raise what each sale is worth.
		{ Key = "ToyTrain", Kind = "Gift", Price = 50, Demand = 2 },
		{ Key = "Hamper", Kind = "Gift", Price = 70, Demand = 1 },
		{ Key = "GiftBoxes", Kind = "Supply", Price = 8, Demand = 2 },
		{ Key = "PaperRoll", Kind = "Supply", Price = 6, Demand = 2 },
		{ Key = "RibbonSpool", Kind = "Supply", Price = 5, Demand = 2 },
	} :: { Product }),

	SupplierShare = 0.55, -- supplier cost as a share of the sale price
	OwnShare = 0.2, -- warehouse-made cost as a share of the sale price
	CrateSize = 8, -- units per supplier reorder
	ShelfCapacity = 6, -- units a shelf slot holds
	StartCoins = 60,
	StartBackroomCrates = 1, -- free crates per stocked line at the very start (the pre-stocked store)

	SeasonSeconds = 12 * 60, -- the played part of each year
	DeliverySeconds = 8, -- a reorder arrives this long after the tap

	-- The store's lines, by store tier (year-end upgrade).
	StoreTiers = table.freeze({
		{ "BoxedToy", "CookieTin", "SledKit", "PaperRoll" },
		{
			"BoxedToy",
			"CookieTin",
			"SledKit",
			"ScarfBox",
			"OversizedTeddy",
			"RibbonTower",
			"PaperRoll",
			"GiftBoxes",
		},
		{
			"SledKit",
			"ScarfBox",
			"OversizedTeddy",
			"RibbonTower",
			"ToyTrain",
			"Hamper",
			"PaperRoll",
			"GiftBoxes",
			"RibbonSpool",
		},
	}),

	-- Year-end purchases, bought in this order when affordable.
	-- Temps serve customers alongside the player, so the business grows past what two hands can wrap.
	Ladder = table.freeze({
		{ Key = "Temp1", Cost = 500 },
		{ Key = "Store2", Cost = 900 },
		{ Key = "Warehouse1", Cost = 1800 },
		{ Key = "Temp2", Cost = 2400 },
		{ Key = "Store3", Cost = 3500 },
		{ Key = "Warehouse2", Cost = 5500 },
		{ Key = "Temp3", Cost = 7000 },
		{ Key = "Warehouse3", Cost = 9000 },
	}),
	TempSeconds = 12, -- a temp serves one customer this often (today's Apprentice cadence)
	WarehouseUnits = 70, -- made per warehouse per off-season, of the line it's assigned

	-- The simulated player (seconds per action).
	Player = table.freeze({
		GiftSale = 4.9, -- read the ticket, pick paper and ribbon, Wrap (0.9 s animation)
		SupplySale = 1.5,
		Restock = 1.5,
		Reorder = 1.5,
		ReorderBelow = 4, -- reorders a line when its backroom holds fewer than this
	}),
})
