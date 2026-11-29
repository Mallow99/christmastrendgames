--!strict
-- Cosmetic slots and items from docs/DESIGN.md as data. Keys are saved and must stay stable. How each item
-- looks is the art pass's job (docs/ASSETS.md); the shop's counter parts carry matching CosmeticSlot
-- attributes (CounterTrim, Nameplate, CounterProp).

export type Source = "Starter" | "Earned" | "Pass"
export type Item = {
	Key: string,
	Slot: string,
	Name: string,
	Source: Source,
	-- How to get it, for the picker.
	Unlock: string,
	-- Offers.luau key for pass items.
	Offer: string?,
}

local slots = { "Scissors", "CounterTrim", "CounterProp", "Apron", "Nameplate", "WrapFinish" }

local items: { Item } = {
	{ Key = "SteelScissors", Slot = "Scissors", Name = "Steel", Source = "Starter", Unlock = "Starter" },
	{
		Key = "MintHandle",
		Slot = "Scissors",
		Name = "Mint Handle",
		Source = "Earned",
		Unlock = "Wrap 5 orders",
	},
	{
		Key = "BronzeShears",
		Slot = "Scissors",
		Name = "Bronze Shears",
		Source = "Earned",
		Unlock = "Clear a Rush",
	},
	{
		Key = "GoldScissors",
		Slot = "Scissors",
		Name = "Gold Scissors",
		Source = "Pass",
		Unlock = "Gold Scissors pass",
		Offer = "GoldScissors",
	},
	{ Key = "PineTrim", Slot = "CounterTrim", Name = "Pine", Source = "Starter", Unlock = "Starter" },
	{
		Key = "PlaidTrim",
		Slot = "CounterTrim",
		Name = "Plaid",
		Source = "Earned",
		Unlock = "Buy the Stock Rack",
	},
	{
		Key = "EmptyStand",
		Slot = "CounterProp",
		Name = "Empty stand",
		Source = "Starter",
		Unlock = "Starter",
	},
	{
		Key = "HolidayBell",
		Slot = "CounterProp",
		Name = "Holiday Bell",
		Source = "Earned",
		Unlock = "Deliver a Sleigh Parcel",
	},
	{
		Key = "FounderPlaque",
		Slot = "CounterProp",
		Name = "Founder Plaque",
		Source = "Earned",
		Unlock = "Start a New Season",
	},
	{ Key = "ForestApron", Slot = "Apron", Name = "Forest green", Source = "Starter", Unlock = "Starter" },
	{ Key = "CreamApron", Slot = "Apron", Name = "Cream", Source = "Earned", Unlock = "Master 5 gifts" },
	{ Key = "PlainWood", Slot = "Nameplate", Name = "Plain Wood", Source = "Starter", Unlock = "Starter" },
	{
		Key = "SilverBow",
		Slot = "Nameplate",
		Name = "Silver Bow",
		Source = "Earned",
		Unlock = "Get 6 of 6 in a Rush",
	},
	{ Key = "PlainKraft", Slot = "WrapFinish", Name = "Plain kraft", Source = "Starter", Unlock = "Starter" },
	{
		Key = "Starlight",
		Slot = "WrapFinish",
		Name = "Starlight",
		Source = "Earned",
		Unlock = "Start a New Season",
	},
}

local byKey: { [string]: Item } = {}
local starters: { [string]: string } = {}
for _, item in items do
	table.freeze(item)
	assert(byKey[item.Key] == nil, `duplicate cosmetic {item.Key}`)
	byKey[item.Key] = item
	if item.Source == "Starter" then
		starters[item.Slot] = item.Key
	end
end
for _, slot in slots do
	assert(starters[slot], `slot {slot} needs a starter`)
end

return table.freeze({
	Slots = table.freeze(slots),
	Items = table.freeze(items),
	ByKey = table.freeze(byKey),
	-- The starter item for each slot.
	Starters = table.freeze(starters),
})
