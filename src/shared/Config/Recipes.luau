--!strict
-- Gift recipes: what each order asks for and which art shows it. Base Coins live in Tuning.RecipeValues.
-- Keys are saved (mastery, first appearances) and must stay stable. Gift and Parcel name the asset keys
-- under assets/Gifts and assets/Parcels (docs/ASSETS.md).

export type Unlock = "Start" | "StockRack" | "WrappingBench" | "ExpressCounter" | "Holiday"
export type Recipe = {
	Key: string,
	Name: string,
	Paper: string,
	Ribbon: string,
	Unlock: Unlock,
	Gift: string,
	Parcel: string,
}

local list: { Recipe } = {
	{
		Key = "BoxedToy",
		Name = "Boxed Toy",
		Paper = "Cranberry",
		Ribbon = "GoldStar",
		Unlock = "Start",
		Gift = "BoxedToy",
		Parcel = "Cube",
	},
	{
		Key = "CookieTin",
		Name = "Cookie Tin",
		Paper = "CreamSnow",
		Ribbon = "RedBow",
		Unlock = "Start",
		Gift = "CookieTin",
		Parcel = "FlatTin",
	},
	{
		Key = "OversizedTeddy",
		Name = "Oversized Teddy",
		Paper = "PinePlaid",
		Ribbon = "GoldStar",
		Unlock = "StockRack",
		Gift = "OversizedTeddy",
		Parcel = "Teddy",
	},
	{
		Key = "SledKit",
		Name = "Sled Kit",
		Paper = "PinePlaid",
		Ribbon = "WhiteLoop",
		Unlock = "StockRack",
		Gift = "SledKit",
		Parcel = "LongBox",
	},
	{
		Key = "ScarfBox",
		Name = "Scarf Box",
		Paper = "CreamSnow",
		Ribbon = "WhiteLoop",
		Unlock = "WrappingBench",
		Gift = "ScarfBox",
		Parcel = "WideBox",
	},
	{
		Key = "RibbonTower",
		Name = "Ribbon Tower",
		Paper = "Cranberry",
		Ribbon = "RedBow",
		Unlock = "ExpressCounter",
		Gift = "RibbonTower",
		Parcel = "Tiered",
	},
	{
		Key = "SleighParcel",
		Name = "Sleigh Parcel",
		Paper = "Cranberry",
		Ribbon = "GoldStar",
		Unlock = "Holiday",
		Gift = "SleighParcel",
		Parcel = "SoftTall",
	},
}

local byKey: { [string]: Recipe } = {}
for _, recipe in list do
	table.freeze(recipe)
	assert(byKey[recipe.Key] == nil, `duplicate recipe {recipe.Key}`)
	byKey[recipe.Key] = recipe
end

return table.freeze({
	List = table.freeze(list),
	ByKey = table.freeze(byKey),
	-- Orders 1 and 2, with tutorial cues.
	Tutorial = table.freeze({ "BoxedToy", "CookieTin" }),
	-- The signature order, scripted right after the Stock Rack.
	Showpiece = "OversizedTeddy",
	-- Predictable mix once first appearances are done, by the highest fixture owned. The index restarts when
	-- the tier changes; the orders are chosen so the DESIGN.md ledgers hold (25, 25, 20, 25 after the teddy;
	-- 25 then alternating 20/25 after the Bench).
	Rotations = table.freeze({
		Start = table.freeze({ "BoxedToy", "CookieTin" }),
		StockRack = table.freeze({ "OversizedTeddy", "BoxedToy", "SledKit", "CookieTin" }),
		WrappingBench = table.freeze({ "SledKit", "BoxedToy", "ScarfBox", "CookieTin" }),
		ExpressCounter = table.freeze({
			"RibbonTower",
			"BoxedToy",
			"SledKit",
			"CookieTin",
			"ScarfBox",
			"OversizedTeddy",
		}),
	}),
})
