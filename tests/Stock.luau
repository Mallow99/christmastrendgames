--!strict
-- Store stock rules (docs/TYCOON.md, phase 1): config sanity, the pre-stocked opening, selling, restocking,
-- supplier crates, starter stock, wrap supplies, what glows, demand-weighted wants, customer rolls, and
-- damaged saves.

local Stock = require("../src/shared/GiftShop/Stock")
local Store = require("../src/shared/Config/Store")
local Tuning = require("../src/shared/Config/Tuning")

-- Config: every line has a sale price above its supplier cost, so selling always earns something
local seen: { [string]: boolean } = {}
for _, line in Store.Lines do
	assert(not seen[line.Key], `duplicate line {line.Key}`)
	seen[line.Key] = true
	local price = Stock.Price(line.Key)
	assert(price and price > line.SupplierCost, `{line.Key}: sells for more than it costs`)
	assert(line.Demand > 0, `{line.Key}: needs some demand`)
	if line.Kind == "Gift" then
		assert(line.Price == nil, `{line.Key}: gift prices live in Tuning.RecipeValues`)
		assert((Tuning.RecipeValues :: any)[line.Key] ~= nil, `{line.Key}: needs a recipe value`)
	end
end
for _, key in Store.OpeningLines do
	assert(Stock.IsLine(key), `opening line {key} is configured`)
end
for _, key in Store.WrapSupplies do
	assert(Stock.Kind(key) == "Supply", `wrap supply {key} is a supply line`)
	assert(table.find(Store.OpeningLines, key), `wrap supply {key} is stocked from the start`)
end
assert(Stock.CrateCost("BoxedToy") == 11 * Store.CrateSize, "a crate costs the supplier price per unit")
assert(Stock.Price("Nope") == nil and Stock.CrateCost("Nope") == nil, "unknown lines have no price")

-- Opening: the first customer can be served at once, and supplies start generous
local stock = Stock.Opening()
local carried = table.concat(Stock.Carried(stock), ",")
assert(
	carried == "BoxedToy,CookieTin,GiftBoxes,PaperRoll,RibbonSpool",
	`opening lines in config order: {carried}`
)
assert(stock.BoxedToy.Shelf == Store.ShelfCapacity, "full shelves")
assert(stock.BoxedToy.Backroom == Store.CrateSize * Store.OpeningCrates, "a crate of each gift")
assert(stock.PaperRoll.Backroom == Store.OpeningSupplyUnits, "plenty of supplies")
assert(Stock.WrapsLeft(stock) == Store.OpeningSupplyUnits, "that many wraps before supplies run out")
assert(#Stock.NeedsRestock(stock) == 0 and #Stock.NeedsReorder(stock) == 0, "nothing glows at the start")

-- Selling empties a shelf; an empty shelf can't sell
for _ = 1, Store.ShelfCapacity do
	assert(Stock.Sell(stock, "BoxedToy"), "sells from a stocked shelf")
end
assert(not Stock.Sell(stock, "BoxedToy"), "an empty shelf can't sell")
assert(not Stock.Sell(stock, "SledKit"), "a line the store doesn't carry can't sell")
assert(Stock.NeedsRestock(stock)[1] == "BoxedToy", "the empty shelf glows for a restock")

-- Restocking moves at most a shelf's worth from the backroom
assert(Stock.Restock(stock, "BoxedToy") == Store.ShelfCapacity, "a full shelf's worth moves")
assert(stock.BoxedToy.Backroom == Store.CrateSize - Store.ShelfCapacity, "taken from the backroom")
assert(Stock.Restock(stock, "BoxedToy") == 0, "a full shelf takes nothing")
assert(Stock.NeedsReorder(stock)[1] == "BoxedToy", "a low backroom glows for a reorder")
for _ = 1, Store.ShelfCapacity do
	Stock.Sell(stock, "BoxedToy")
end
assert(Stock.Restock(stock, "BoxedToy") == Store.CrateSize - Store.ShelfCapacity, "only what's left moves")
assert(stock.BoxedToy.Backroom == 0, "backroom empty")

-- A supplier crate lands in the backroom of a carried line only
assert(Stock.Receive(stock, "BoxedToy", Store.CrateSize), "a crate arrives")
assert(stock.BoxedToy.Backroom == Store.CrateSize, "into the backroom")
assert(not Stock.Receive(stock, "SledKit", Store.CrateSize), "not for a line the store doesn't carry")
assert(not Stock.Receive(stock, "BoxedToy", 0) and not Stock.Receive(stock, "BoxedToy", 2.5), "bad amounts")

-- Carrying a new line: empty, or stocked when an upgrade unlocks it
assert(Stock.Carry(stock, "SledKit") and not Stock.Carry(stock, "SledKit"), "carry once")
assert(not Stock.Carry(stock, "Nope"), "only configured lines")
assert(stock.SledKit.Shelf == 0 and stock.SledKit.Backroom == 0, "a new line starts empty")
assert(table.find(Stock.NeedsReorder(stock), "SledKit") ~= nil, "and glows for its first crate")
assert(Stock.Carry(stock, "ScarfBox", true), "an unlocked line can arrive stocked")
assert(stock.ScarfBox.Shelf == Store.ShelfCapacity, "with a full shelf")
assert(stock.ScarfBox.Backroom == Store.CrateSize * Store.StarterCrates, "and its starter crates")

-- Wrapping uses one box, sheet of paper and length of ribbon from the backroom
local wrap = Stock.Opening()
local shelfBefore = wrap.PaperRoll.Shelf
assert(Stock.UseWrapSupplies(wrap), "supplies cover a wrap")
assert(Stock.WrapsLeft(wrap) == Store.OpeningSupplyUnits - 1, "one of each used")
assert(wrap.PaperRoll.Shelf == shelfBefore, "wrapping never takes the customers' shelf stock")
wrap.RibbonSpool.Backroom = 0
local paperBefore = wrap.PaperRoll.Backroom
local used, missing = Stock.UseWrapSupplies(wrap)
assert(not used and missing == "RibbonSpool", "out of ribbon: nothing wraps, and it says what's missing")
assert(wrap.PaperRoll.Backroom == paperBefore, "and nothing else is used up")
assert(Stock.WrapsLeft(wrap) == 0, "no wraps left")
assert(select(2, Stock.UseWrapSupplies({})) == "GiftBoxes", "a store without supplies can't wrap")

-- Wants follow demand among carried lines of one kind, in config order
-- (opening gifts: BoxedToy 3, CookieTin 3; opening supplies: 2 each)
local wantStock = Stock.Opening()
assert(Stock.Want(wantStock, 0, "Gift") == "BoxedToy", "the first slice")
assert(Stock.Want(wantStock, 2.99 / 6, "Gift") == "BoxedToy", "still the first slice")
assert(Stock.Want(wantStock, 3 / 6, "Gift") == "CookieTin", "the second slice")
assert(Stock.Want(wantStock, 0.9999, "Supply") == "RibbonSpool", "the last supply slice")
assert(Stock.Want(wantStock, 5, "Gift") == "CookieTin", "rolls above 1 are clamped")
assert(Stock.Want(wantStock, -1) == "BoxedToy", "rolls below 0 are clamped")
assert(Stock.Want({}, 0.5) == nil, "a store that carries nothing has no customers")
assert(
	Stock.Want({ BoxedToy = { Shelf = 1, Backroom = 0 } }, 0.5, "Supply") == nil,
	"no supply lines, no want"
)
local counts: { [string]: number } = {}
for index = 0, 599 do
	local key = assert(Stock.Want(wantStock, index / 600, "Gift"))
	counts[key] = (counts[key] or 0) + 1
end
assert(counts.BoxedToy == 300 and counts.CookieTin == 300, "exact demand shares")

-- Customer rolls repeat for the same customer and spread out across customers
assert(Stock.Roll(5, 0) == Stock.Roll(5, 0), "the same customer rolls the same")
local buckets: { [number]: number } = {}
for n = 1, 2000 do
	local r = Stock.Roll(n, 0)
	assert(r >= 0 and r < 1, "rolls stay in [0, 1)")
	local bucket = math.floor(r * 4)
	buckets[bucket] = (buckets[bucket] or 0) + 1
end
for bucket = 0, 3 do
	assert((buckets[bucket] or 0) > 350, `rolls spread evenly (quarter {bucket} got {buckets[bucket] or 0})`)
end
assert(Stock.Roll(9, 0) ~= Stock.Roll(9, 1), "a customer's second try differs from the first")

-- Damaged saves: unknown lines dropped, bad counts zeroed, good values kept
local repaired = Stock.Ensure({
	BoxedToy = { Shelf = 3, Backroom = 5 },
	CookieTin = { Shelf = -2, Backroom = 1.5 },
	Nope = { Shelf = 9, Backroom = 9 },
	SledKit = "full",
	[7] = { Shelf = 1, Backroom = 1 },
	PaperRoll = { Shelf = math.huge, Backroom = 0 / 0 },
})
assert(repaired.BoxedToy.Shelf == 3 and repaired.BoxedToy.Backroom == 5, "good values kept")
assert(repaired.CookieTin.Shelf == 0 and repaired.CookieTin.Backroom == 0, "bad counts zeroed")
assert(repaired.PaperRoll.Shelf == 0 and repaired.PaperRoll.Backroom == 0, "infinite and NaN zeroed")
assert(repaired.Nope == nil and repaired.SledKit == nil, "unknown or malformed lines dropped")
assert(next(Stock.Ensure(nil)) == nil and next(Stock.Ensure("x")) == nil, "nothing saved reads as no stock")

print(
	"Stock: config, opening, sell, restock, crates, starter stock, wrap supplies, wants, rolls, saves passed"
)
