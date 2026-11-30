--!strict

local Tuning = require("../src/shared/Config/Tuning")
local Offers = require("../src/shared/Config/Offers")
local FeatureFlags = require("../src/shared/Config/FeatureFlags")

local prices = { 99, 79, 99, 49, 29 }
assert(#Offers == #prices, "expected five launch offers")
local keys: { [string]: boolean } = {}
local platformIds: { [string]: boolean } = {}
for index, offer in Offers do
	assert(
		not keys[offer.Key] and offer.Id >= 0 and offer.Id % 1 == 0 and offer.PriceNote == prices[index],
		"offer keys, platform IDs and price notes must match the lineup"
	)
	keys[offer.Key] = true
	if offer.Id > 0 then
		local platformKey = `{offer.Kind}:{offer.Id}`
		assert(not platformIds[platformKey], "a platform item must resolve to one offer")
		platformIds[platformKey] = true
	end
	if offer.Kind == "Product" then
		local grant = assert(offer.ChargeGrant, "a consumable needs its grant")
		assert(grant.Amount == 20 and grant.Key == "ExtraTips", "Extra Tips grants twenty charges")
	else
		assert(offer.ChargeGrant == nil, "passes cannot grant product charges")
	end
	if offer.WalkableActive then
		assert(
			offer.Key == "DoubleCash",
			"only implemented 2x Bucks pass previews before owner lineup sign-off"
		)
	end
end
assert(not FeatureFlags.StorePurchases, "checkout stays off until Creator Hub IDs and purchase tests pass")
for name, enabled in FeatureFlags do
	assert(type(enabled) == "boolean", `flag {name} must be true or false`)
end
assert(
	os.date("!%Y-%m-%d %H:%M", Tuning.EVENT_START) == "2026-12-19 06:00",
	"holiday opens at midnight Central"
)
assert(os.date("!%Y-%m-%d %H:%M", Tuning.EVENT_END) == "2027-01-04 05:59", "event closes at 11:59 PM Central")

local rushValues = { 20, 25, 20, 30, 25, 20 }
local recipeValues: { [string]: number } = Tuning.RecipeValues
assert(#Tuning.Rush.Tickets == #rushValues, "Rush needs six tickets")
for index, recipe in Tuning.Rush.Tickets do
	assert(recipeValues[recipe] == rushValues[index], "Rush ticket payout differs from the fixed set")
end
-- Walkable shop upgrades (Config/Shop.Upgrades): every key in Order has an entry with a whole, positive cost,
-- and decor that draws a customer type names a real type and a multiplier (Shop/Decor reads both unguarded).
local ShopConfig = require("../src/shared/Config/Shop")
local customerTypes: { [string]: boolean } = {}
for _, kind in ShopConfig.Customers.Types do
	customerTypes[kind.Key] = true
end
for _, key in ShopConfig.Upgrades.Order do
	local entry = (ShopConfig.Upgrades :: any)[key]
	assert(type(entry) == "table", `upgrade {key} is in Order but has no entry`)
	assert(type(entry.Name) == "string", `upgrade {key} needs a Name`)
	assert(
		type(entry.Cost) == "number" and entry.Cost > 0 and entry.Cost % 1 == 0,
		`upgrade {key} needs a whole Cost`
	)
	if entry.CustomerType ~= nil then
		assert(
			customerTypes[entry.CustomerType],
			`upgrade {key} draws an unknown customer type {entry.CustomerType}`
		)
		assert(
			type(entry.WeightMultiplier) == "number" and entry.WeightMultiplier > 0,
			`upgrade {key} needs a WeightMultiplier`
		)
		assert(
			entry.PatienceBonus == nil or (type(entry.PatienceBonus) == "number" and entry.PatienceBonus >= 0),
			`upgrade {key} PatienceBonus must be seconds`
		)
	end
end

assert(
	ShopConfig.World.WalkerUpdateHz >= 10 and ShopConfig.World.WalkerUpdateHz <= 30,
	"walkers move often enough to look like walking but well under the frame rate (replication cost)"
)

assert(
	ShopConfig.World.ClientWalking == false,
	"client-side walking stays off until it's been checked in Studio"
)

print("Launch offers, fixed Rush set, Central event times and shop upgrade config passed")
