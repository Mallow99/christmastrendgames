--!strict
-- The first-sale guide (src/shared/Shop/Guide.luau): points at the paper the counter customer wants, then the
-- counter once it's in hand, then the ribbon, then the counter again; and stops after the first sale, outside a
-- season, or when nobody is at station 1.

local Guide = require("../src/shared/Shop/Guide")

local function snapshot(overrides: { [string]: any }?): any
	local base: { [string]: any } = {
		Served = 0,
		Run = { Phase = "Season" },
		Rolls = {},
		Customers = {
			{ Id = 2, Stage = "ToQueue", Spot = 2, Bubble = true, Paper = "PinePlaid", Ribbon = "RedBow" },
			{
				Id = 1,
				Stage = "Waiting",
				Spot = 1,
				Bubble = true,
				Paper = "Cranberry",
				Ribbon = "GoldStar",
				PaperOn = false,
				RibbonOn = false,
			},
		},
	}
	for key, value in overrides or {} do
		base[key] = value
	end
	return base
end

-- Nothing in hand: the paper the counter customer wants (not the queued customer's)
local target = assert(Guide.Target(snapshot()), "a target with someone at the counter")
assert(target.Kind == "Roll" and target.RollKind == "Paper" and target.Material == "Cranberry", "their paper")

-- The wrong roll in hand still points at the right one; the right one points at the counter
target = assert(Guide.Target(snapshot({ Rolls = { { Kind = "Paper", Material = "PinePlaid", Uses = 8 } } })))
assert(target.Kind == "Roll" and target.Material == "Cranberry", "wrong paper: still the wall")
target = assert(Guide.Target(snapshot({ Rolls = { { Kind = "Paper", Material = "Cranberry", Uses = 8 } } })))
assert(target.Kind == "Counter", "right paper in hand: the counter")
target = assert(Guide.Target(snapshot({ Rolls = { { Kind = "Paper", Material = "Cranberry", Uses = 0 } } })))
assert(target.Kind == "Roll", "an empty roll doesn't count")

-- Paper on: the ribbon next, then the counter
local papered = snapshot()
papered.Customers[2].PaperOn = true
target = assert(Guide.Target(papered))
assert(
	target.Kind == "Roll" and target.RollKind == "Ribbon" and target.Material == "GoldStar",
	"their ribbon"
)
papered.Rolls = { { Kind = "Ribbon", Material = "GoldStar", Uses = 8 } }
assert(assert(Guide.Target(papered)).Kind == "Counter", "ribbon in hand: the counter")

-- No guide: after the first sale, outside a season, nobody at station 1, or a bad snapshot
assert(Guide.Target(snapshot({ Served = 1 })) == nil, "no wrap guide after the first sale")
assert(Guide.Target(snapshot({ Run = { Phase = "Start" } })) == nil, "not on the start screen")
assert(Guide.Target(snapshot({ Run = { Phase = "OffSeason" } })) == nil, "not in the off-season")
assert(Guide.Target(snapshot({ Customers = {} })) == nil, "nobody waiting")
local walking = snapshot()
walking.Customers[2].Stage = "ToQueue"
assert(Guide.Target(walking) == nil, "still walking to the counter")
assert(Guide.Target(nil) == nil and Guide.Target({}) == nil, "no snapshot")

-- After the first sale: the computer while the first new line is on offer and the banner shows it
local Shop = require("../src/shared/Config/Shop")
local Store = require("../src/shared/Config/Store")
local firstLine = Shop.Lines[1].Line
local function after(overrides: { [string]: any }): any
	local base = snapshot({
		Served = 1,
		NextLine = { Line = firstLine, Name = "Teddy", Cost = 60 },
		Shelves = { "BoxedToy", "CookieTin", false, false, false, false },
		Lines = {
			{ Key = "BoxedToy", Kind = "Gift", Shelf = 4, Backroom = 6 },
			{ Key = "CookieTin", Kind = "Gift", Shelf = 6, Backroom = 6 },
		},
	})
	for key, value in overrides do
		base[key] = value
	end
	return base
end
assert(assert(Guide.Target(after({}))).Kind == "Computer", "the computer for the first new line")
assert(
	Guide.Target(after({ Served = Shop.Tutorial.UpgradeHintUntilSales })) == nil,
	"not once the banner has given up"
)
assert(
	Guide.Target(after({ NextLine = { Line = Shop.Lines[2].Line, Name = "Sled", Cost = 180 } })) == nil,
	"not for later lines"
)

-- Restocking: an empty shelf with crates in back points at the crates, then the shelf once one is in hand
local empty = {
	{ Key = "BoxedToy", Kind = "Gift", Shelf = 0, Backroom = 6 },
	{ Key = "CookieTin", Kind = "Gift", Shelf = 6, Backroom = 6 },
}
assert(assert(Guide.Target(after({ NextLine = false, Lines = empty }))).Kind == "Crates", "the crates")
local toShelf = assert(
	Guide.Target(after({ NextLine = false, Lines = empty, Carrying = { Line = "BoxedToy", Units = 6 } }))
)
assert(toShelf.Kind == "Shelf" and toShelf.Slot == 1, "then the toy shelf")
local full = {
	{ Key = "BoxedToy", Kind = "Gift", Shelf = Store.ShelfCapacity, Backroom = 0 },
	{ Key = "CookieTin", Kind = "Gift", Shelf = 6, Backroom = 6 },
}
assert(
	Guide.Target(after({ NextLine = false, Lines = full, Carrying = { Line = "BoxedToy", Units = 6 } }))
		== nil,
	"a full shelf: nothing to point at"
)
local soldOut = {
	{ Key = "BoxedToy", Kind = "Gift", Shelf = 0, Backroom = 0 },
	{ Key = "CookieTin", Kind = "Gift", Shelf = 6, Backroom = 6 },
}
assert(
	Guide.Target(after({ NextLine = false, Lines = soldOut })) == nil,
	"nothing in back: no crates to show"
)
assert(
	Guide.Target(after({ NextLine = false, Lines = empty, Served = Shop.Tutorial.GuideStockUntilSales }))
		== nil,
	"only for the first few sales"
)

print(
	"Guide: paper, counter, ribbon, counter; computer for the first line; crates then shelf; stops when done"
)
