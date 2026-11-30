--!strict

local Currency = require("./Currency")
local Tuning = require("./Tuning")

export type Offer = {
	Key: string,
	Name: string,
	Kind: "Pass" | "Product",
	Id: number,
	PriceNote: number,
	Description: string,
	ChargeGrant: { Key: string, Amount: number }?,
	-- Only offers tagged WalkableActive appear in the walkable shop's store preview while checkout stays off.
	WalkableActive: boolean?,
}

local offers: { Offer } = {
	{
		Key = "DoubleCash",
		Name = `2x {Currency.Name}`,
		Kind = "Pass",
		Id = 0,
		PriceNote = 99,
		Description = `Earn double {Currency.Name} on every gift sale in your shop.`,
		WalkableActive = true,
	},
	{
		Key = "AutoWrap",
		Name = "Auto-wrap",
		Kind = "Pass",
		Id = 0,
		PriceNote = 79,
		Description = "Wrap familiar gifts automatically while you stand at the counter. New gifts are yours to wrap.",
	},
	{
		Key = "MasterWrapper",
		Name = "Master Wrapper",
		Kind = "Pass",
		Id = 0,
		PriceNote = 99,
		Description = `Earn {Tuning.Commerce.MasterBonus * 100}% extra base Coins for wrapping normal orders by hand.`,
	},
	{
		Key = "GoldScissors",
		Name = "Gold Scissors",
		Kind = "Pass",
		Id = 0,
		PriceNote = 49,
		Description = "Equip gold scissors. A gold flash marks the moment the bow lands.",
	},
	{
		Key = "ExtraTips",
		Name = "Extra Tips 20",
		Kind = "Product",
		Id = 0,
		PriceNote = 29,
		Description = `Earn +{Tuning.Commerce.TipBonus} Coins on each of your next {Tuning.Commerce.TipCharges} normal orders wrapped by hand.`,
		ChargeGrant = table.freeze({ Key = "ExtraTips", Amount = Tuning.Commerce.TipCharges }),
	},
}

for _, offer in offers do
	table.freeze(offer)
end

return table.freeze(offers)
