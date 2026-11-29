--!strict
-- Gift Shop rules: payout stacking, the first-session ledger, the skip-Rush and Express ledgers, order
-- sequencing and save normalization. Every amount comes from Tuning; the expected totals are DESIGN.md's.

local Orders = require("../src/shared/GiftShop/Orders")
local Payout = require("../src/shared/GiftShop/Payout")
local Progress = require("../src/shared/GiftShop/Progress")
local Recipes = require("../src/shared/Config/Recipes")
local Materials = require("../src/shared/Config/Materials")
local Tuning = require("../src/shared/Config/Tuning")

local recipeValues: { [string]: number } = Tuning.RecipeValues
local fixtureCosts: { [string]: number } = Tuning.FixtureCosts
local closed: Orders.Context = { HolidayOpen = false }
local none: Payout.Boosts = { DoubleCash = false, MasterWrapper = false, NewSeason = false, Tip = false }

-- Payout stacking (DESIGN.md worked examples on a 25-Coin order)
local function boosts(overrides: { [string]: boolean }): Payout.Boosts
	local result = table.clone(none)
	for key, value in overrides do
		(result :: any)[key] = value
	end
	return result
end
local cases: { { any } } = {
	{ "nothing", "Manual", none, 25 },
	{ "2x Cash", "Manual", boosts({ DoubleCash = true }), 50 },
	{ "Master Wrapper + Tips", "Manual", boosts({ MasterWrapper = true, Tip = true }), 46 },
	{ "2x + Master + Tips", "Manual", boosts({ DoubleCash = true, MasterWrapper = true, Tip = true }), 71 },
	{
		"everything + New Season",
		"Manual",
		boosts({ DoubleCash = true, MasterWrapper = true, NewSeason = true, Tip = true }),
		73,
	},
	{ "Auto-wrap with 2x Cash", "Auto", boosts({ DoubleCash = true, MasterWrapper = true, Tip = true }), 50 },
	{
		"Rush with every boost",
		"Rush",
		boosts({ DoubleCash = true, MasterWrapper = true, NewSeason = true, Tip = true }),
		25,
	},
}
for _, case in cases do
	local result = Payout.Compute(25, case[2], case[3])
	assert(result.Total == case[4], `{case[1]}: expected {case[4]}, got {result.Total}`)
end
assert(Payout.Compute(25, "Manual", boosts({ Tip = true })).UsesTip, "a manual order uses one charge")
assert(not Payout.Compute(25, "Auto", boosts({ Tip = true })).UsesTip, "Auto-wrap never uses a charge")
assert(not Payout.Compute(25, "Rush", boosts({ Tip = true })).UsesTip, "Rush never uses a charge")

-- A tiny simulation of the shop: wrap the next order, or buy the next fixture.
local save = Progress.Read(nil)
local coins = 0
local function wrapNext(): Orders.Order
	local order = assert(Orders.Next(save, closed), "expected an order")
	local preview = Orders.Preview(save, closed, order)
	coins += Payout.Compute(recipeValues[order.Recipe], "Manual", none).Total
	Orders.Complete(save, order)
	if preview then
		local actual = assert(Orders.Next(save, closed), "expected a following order")
		assert(actual.Recipe == preview.Recipe, "the Express preview matches the order that follows")
	end
	return order
end
local function buyNext(expected: string)
	local fixture = assert(Progress.NextFixture(save), "expected a fixture on the ladder")
	assert(fixture.Key == expected, `expected {expected}, ladder offers {fixture.Key}`)
	local cost = fixtureCosts[fixture.Key]
	assert(coins >= cost, `cannot afford {fixture.Key}`)
	coins -= cost
	save.Fixtures[fixture.Key] = true
end

-- First session: balances 20, 40, 0, 25; teddy is order 3
local first = wrapNext()
assert(
	first.Recipe == "BoxedToy" and first.Kind == "Tutorial" and first.TutorialStep == 1 and coins == 20,
	"order 1"
)
local second = wrapNext()
assert(second.Recipe == "CookieTin" and second.TutorialStep == 2 and coins == 40, "order 2")
local waiting, waitingFor = Orders.Next(save, closed)
assert(waiting == nil and waitingFor == "StockRack", "the counter waits for the Stock Rack")
buyNext("StockRack")
assert(coins == 0, "Rack at exactly 40 leaves 0")
local teddy = wrapNext()
assert(
	teddy.Recipe == "OversizedTeddy" and teddy.Kind == "Showpiece" and teddy.Id == 3 and coins == 25,
	"teddy"
)

-- Skip Rush: from 25, orders 25, 25, 20, 25 reach exactly 120, then the Bench
local skipRush = { 25, 25, 20, 25 }
for index, value in skipRush do
	local order = wrapNext()
	assert(recipeValues[order.Recipe] == value, `skip-Rush order {index} pays {recipeValues[order.Recipe]}`)
	if index == 1 then
		assert(order.Recipe == "SledKit" and order.Kind == "FirstAppearance", "Sled Kit's first appearance")
	end
end
assert(coins == 120, `skip-Rush total {coins}`)
buyNext("WrappingBench")
assert(coins == 0, "Bench at exactly 120")

-- Express ledger (Route A starts from 30 after the Bench): ten orders reach 260, Express leaves 10
coins = 30
local scarf = wrapNext()
assert(
	scarf.Recipe == "ScarfBox" and scarf.Kind == "FirstAppearance",
	"Scarf Box first appears after the Bench"
)
for _ = 2, 10 do
	wrapNext()
end
assert(coins == 260, `Express ledger total {coins}`)
buyNext("ExpressCounter")
assert(coins == 10, "Express at 250 leaves 10")
local tower = assert(Orders.Next(save, closed))
assert(
	tower.Recipe == "RibbonTower" and tower.Kind == "FirstAppearance",
	"Ribbon Tower first appears after Express"
)
assert(Progress.NextFixture(save) == nil, "Apprentice stays off the ladder while its flag is off")

-- Basic orders (Auto-wrap and Apprentice) exclude scripted, first-appearance and holiday orders
assert(
	not Orders.IsBasic(first) and not Orders.IsBasic(teddy) and not Orders.IsBasic(tower),
	"scripted orders"
)
Orders.Complete(save, tower)
local rotation = assert(Orders.Next(save, closed))
assert(rotation.Kind == "Rotation" and Orders.IsBasic(rotation), "rotation orders are basic")

-- Holiday: the Sleigh Parcel appears only inside the window and after the Rack, first as a scripted order
local open: Orders.Context = { HolidayOpen = true }
local sleigh = assert(Orders.Next(save, open))
assert(sleigh.Recipe == "SleighParcel" and sleigh.Kind == "FirstAppearance", "Sleigh Parcel first appearance")
local early = Progress.Read({ Tutorial = 2, Seen = { BoxedToy = true, CookieTin = true } })
assert(not Orders.IsAvailable("SleighParcel", early, open), "no Sleigh Parcel before the Rack")

-- After a New Season reset (fixtures gone, teddy already seen) the counter never waits for the Rack
local season = Progress.Read({
	Tutorial = 2,
	Orders = 40,
	Seen = { BoxedToy = true, CookieTin = true, OversizedTeddy = true, SledKit = true },
})
local afterSeason, blocker = Orders.Next(season, closed)
assert(
	afterSeason and blocker == nil and afterSeason.Recipe == "BoxedToy",
	"starter rotation after New Season"
)

-- Damaged saves read as a fresh shop
local damaged = Progress.Read({ Orders = -3, Fixtures = { StockRack = "yes" }, Mastery = { BoxedToy = 1.5 } })
assert(
	damaged.Orders == 0 and damaged.Fixtures.StockRack == nil and damaged.Mastery.BoxedToy == 0,
	"normalize"
)

-- Content data is complete: every recipe has a value and real materials
for _, recipe in Recipes.List do
	assert(recipeValues[recipe.Key] ~= nil, `{recipe.Key} has no Tuning value`)
	local paper = Materials.ByKey[recipe.Paper]
	local ribbon = Materials.ByKey[recipe.Ribbon]
	assert(paper and paper.Kind == "Paper", `{recipe.Key} paper`)
	assert(ribbon and ribbon.Kind == "Ribbon", `{recipe.Key} ribbon`)
end
assert(#Materials.Papers == Tuning.Counter.SwatchesPerRow, "one row of papers")
assert(#Materials.Ribbons == Tuning.Counter.SwatchesPerRow, "one row of ribbons")

print("Gift Shop rules: stacking 73/50/25, ledgers 20/40/0/25, 120 and 260, sequencing and saves passed")
