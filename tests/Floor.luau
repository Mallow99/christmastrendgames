--!strict
-- The walkable shop floor (docs/BIBLE.md): opening shelves, carrying crates, stocking shelves (including
-- claiming an empty shelf), putting crates back, and grabbing paper and ribbon rolls with uses.

local Floor = require("../src/shared/Shop/Floor")
local Shop = require("../src/shared/Config/Shop")
local Stock = require("../src/shared/GiftShop/Stock")
local Store = require("../src/shared/Config/Store")

local stock = Stock.Opening()
local shelves = Floor.OpeningShelves()
assert(shelves[1] == "BoxedToy" and shelves[2] == "CookieTin" and shelves[3] == nil, "opening shelves")
assert(
	Floor.SlotOf(shelves, "CookieTin") == 2 and Floor.SlotOf(shelves, "SledKit") == nil,
	"find a line's shelf"
)

-- Carry a crate and stock its shelf
stock.BoxedToy.Shelf = 1
local crate = assert(Floor.TakeCrate(stock, "BoxedToy"), "a crate of toys")
assert(crate.Units == Store.CrateSize and stock.BoxedToy.Backroom == 0, "a crate's worth leaves the backroom")
local moved, why = Floor.StockShelf(stock, shelves, 1, crate)
assert(moved == Store.ShelfCapacity - 1 and why == nil, "fills the shelf")
assert(
	stock.BoxedToy.Shelf == Store.ShelfCapacity and crate.Units == Store.CrateSize - moved,
	"the rest stays carried"
)
local again, full = Floor.StockShelf(stock, shelves, 1, crate)
assert(again == 0 and full == "ShelfFull", "a full shelf takes nothing")
local wrong, other = Floor.StockShelf(stock, shelves, 2, crate)
assert(wrong == 0 and other == "OtherLine", "toys don't go on the cookie shelf")
Floor.ReturnCrate(stock, crate)
assert(crate.Units == 0 and stock.BoxedToy.Backroom == Store.CrateSize - moved, "the rest goes back")
assert(Floor.TakeCrate(stock, "SledKit") == nil, "no crate of a line the store doesn't carry")

-- An empty shelf takes a new line, once
Stock.Carry(stock, "SledKit", true)
stock.SledKit.Shelf = 0
local sleds = assert(Floor.TakeCrate(stock, "SledKit"), "a crate of sleds")
local placed, placedWhy = Floor.StockShelf(stock, shelves, 3, sleds)
assert(placed > 0 and placedWhy == nil and shelves[3] == "SledKit", "an empty shelf becomes the sled shelf")
local second: Floor.Crate = Floor.TakeCrate(stock, "SledKit") or { Line = "SledKit", Units = 1 }
local dup, dupWhy = Floor.StockShelf(stock, shelves, 4, second)
assert(dup == 0 and dupWhy == "OnAnotherShelf" and shelves[4] == nil, "one shelf per line")
assert(select(2, Floor.StockShelf(stock, shelves, 7, second)) == "NoShelf", "only real shelves")

-- Wrapping rolls: grabbed with uses, taken from the backroom's supply
local paperBefore = stock.PaperRoll.Backroom
local roll = assert(Floor.GrabRoll(stock, "Paper", "Cranberry"), "a cranberry roll")
assert(
	roll.Uses == Shop.UsesPerRoll and stock.PaperRoll.Backroom == paperBefore - Shop.UsesPerRoll,
	"uses from stock"
)
assert(Floor.GrabRoll(stock, "Paper", "GoldStar") == nil, "ribbon colours aren't paper")
assert(Floor.GrabRoll(stock, "Ribbon", "GoldStar") ~= nil, "a gold ribbon spool")
assert(Floor.GrabRoll(stock, "Glitter", "Cranberry") == nil, "only paper and ribbon")
for _ = 1, Shop.UsesPerRoll do
	assert(Floor.UseRoll(roll), "each wrap uses one")
end
assert(not Floor.UseRoll(roll), "an empty roll wraps nothing")
stock.RibbonSpool.Backroom = 3
local short = assert(Floor.GrabRoll(stock, "Ribbon", "RedBow"), "a short spool")
assert(short.Uses == 3 and stock.RibbonSpool.Backroom == 0, "the last of the supply makes a short spool")
assert(Floor.GrabRoll(stock, "Ribbon", "RedBow") == nil, "then the wall is empty")

-- Saved shelves are cleaned: real slots, carried gift lines, no duplicates
local cleaned = Floor.EnsureShelves(
	{
		[1] = "BoxedToy",
		[2] = "BoxedToy",
		[3] = "PaperRoll",
		[4] = "Nope",
		["5"] = "CookieTin",
		[9] = "SledKit",
	} :: any,
	stock
)
assert(
	cleaned[1] == "BoxedToy" and cleaned[2] == nil and cleaned[3] == nil and cleaned[4] == nil,
	"dupes and junk dropped"
)
assert(cleaned[5] == "CookieTin" and cleaned[9] == nil, "string keys read, out-of-range slots dropped")

print(
	"Floor: opening shelves, carry and stock, claim an empty shelf, put back, rolls with uses, saves passed"
)
