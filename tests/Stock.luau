--!strict
-- Store stock rules (docs/TYCOON.md, phase 1): config sanity, the pre-stocked opening, selling, restocking,
-- supplier crates, what glows, demand-weighted wants, and damaged saves. Not used by the game yet.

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
assert(Stock.CrateCost("BoxedToy") == 11 * Store.CrateSize, "a crate costs the supplier price per unit")
assert(Stock.Price("Nope") == nil and Stock.CrateCost("Nope") == nil, "unknown lines have no price")

-- Opening: the first customer can be served at once
local stock = Stock.Opening()
assert(
	table.concat(Stock.Carried(stock), ",") == "BoxedToy,CookieTin,PaperRoll",
	"opening lines, config order"
)
assert(
	stock.BoxedToy.Shelf == Store.ShelfCapacity and stock.BoxedToy.Backroom == Store.CrateSize,
	"pre-stocked"
)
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

-- Carrying a new line starts it empty
assert(Stock.Carry(stock, "SledKit") and not Stock.Carry(stock, "SledKit"), "carry once")
assert(not Stock.Carry(stock, "Nope"), "only configured lines")
assert(stock.SledKit.Shelf == 0 and stock.SledKit.Backroom == 0, "a new line starts empty")
assert(table.find(Stock.NeedsReorder(stock), "SledKit") ~= nil, "and glows for its first crate")

-- Wants follow demand among carried lines, in config order
local wantStock = Stock.Opening() -- BoxedToy 3, CookieTin 3, PaperRoll 2 → total 8
assert(Stock.Want(wantStock, 0) == "BoxedToy", "the first slice")
assert(Stock.Want(wantStock, 2.99 / 8) == "BoxedToy", "still the first slice")
assert(Stock.Want(wantStock, 3 / 8) == "CookieTin", "the second slice")
assert(Stock.Want(wantStock, 0.9999) == "PaperRoll", "the last slice")
assert(
	Stock.Want(wantStock, 5) == "PaperRoll" and Stock.Want(wantStock, -1) == "BoxedToy",
	"rolls are clamped"
)
assert(Stock.Want({}, 0.5) == nil, "a store that carries nothing has no customers")
local counts: { [string]: number } = {}
for index = 0, 799 do
	local key = assert(Stock.Want(wantStock, index / 800))
	counts[key] = (counts[key] or 0) + 1
end
assert(counts.BoxedToy == 300 and counts.CookieTin == 300 and counts.PaperRoll == 200, "exact demand shares")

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

print("Stock: config, opening, sell, restock, crates, carry, demand-weighted wants and damaged saves passed")
