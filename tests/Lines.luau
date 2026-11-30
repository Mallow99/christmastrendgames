--!strict
-- New product lines (src/shared/Shop/Lines.luau): offered in order, added stocked on the first empty shelf, only
-- the next one, and not without an empty shelf.

local Lines = require("../src/shared/Shop/Lines")
local Shop = require("../src/shared/Config/Shop")
local Stock = require("../src/shared/GiftShop/Stock")
local Store = require("../src/shared/Config/Store")

local stock = Stock.Opening()
local shelves: { [number]: string } = { "BoxedToy", "CookieTin" }
local first = Lines.Next(stock)
assert(first and first.Line == Shop.Lines[1].Line and first.Cost == Shop.Lines[1].Cost, "the first offer")
assert(select(2, Lines.Add(stock, shelves, Shop.Lines[2].Line)) == "NotNext", "in order")
local ok, _, slot = Lines.Add(stock, shelves, first.Line)
assert(ok and slot == 3 and shelves[3] == first.Line, "on the first empty shelf")
assert(
	stock[first.Line].Shelf == Store.ShelfCapacity
		and stock[first.Line].Backroom == Store.CrateSize * Store.StarterCrates,
	"stocked"
)
assert((Lines.Next(stock) :: any).Line == Shop.Lines[2].Line, "then the next")
shelves[4], shelves[5], shelves[6] = "x", "y", "z"
assert(select(2, Lines.Add(stock, shelves, Shop.Lines[2].Line)) == "NoShelf", "needs an empty shelf")
shelves[4], shelves[5], shelves[6] = nil, nil, nil
for index = 2, #Shop.Lines do
	assert(Lines.Add(stock, shelves, Shop.Lines[index].Line), `line {index}`)
end
assert(Lines.Next(stock) == nil, "everything carried")
assert(#Shop.Lines + 2 <= Shop.ShelfSlots, "every line fits on a shelf")

print("Lines: in order, stocked on the first empty shelf, only the next, needs a shelf")
