--!strict

return table.freeze({
	StorePurchases = false,
	Rush = false,
	Apprentice = false,
	NewSeason = false,
	ShowcasePicker = false,
	Holiday = false,
	-- Shows the holiday dressing (Config/Decor.Holiday) before the window opens, without holiday orders.
	HolidayDecor = false,
	-- Tycoon phase 1 (docs/TYCOON.md): shelves, restocking, supplier crates, supply sales, wraps use supplies.
	StoreEconomy = false,
	-- Tycoon phase 2 (docs/TYCOON.md): the in-game year, Tax Day and the off-season. Needs StoreEconomy.
	TycoonYear = false,
})
