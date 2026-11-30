--!strict
-- Staff (src/shared/Shop/Staff.luau): roles and costs, hiring once, saved roles cleaned, the stocker filling the
-- emptiest shelf that has backroom stock, and the wrapper taking a customer left at the counter (only after the
-- wait, only with supplies, using the teddy's extra paper).

local Customers = require("../src/shared/Shop/Customers")
local Shop = require("../src/shared/Config/Shop")
local Staff = require("../src/shared/Shop/Staff")
local Stock = require("../src/shared/GiftShop/Stock")
local Store = require("../src/shared/Config/Store")

local config = Shop.Staff

assert(Staff.IsRole("Stocker") and Staff.IsRole("Wrapper") and not Staff.IsRole("Cashier"), "roles")
assert(Staff.Cost("Stocker") == config.Stocker.Cost and Staff.Cost("Nope") == nil, "costs")

local hired = Staff.Ensure({ Stocker = true, Wizard = true, Wrapper = "yes" })
assert(hired.Stocker and hired.Wizard == nil and hired.Wrapper == nil, "saved roles cleaned")
assert(select(2, Staff.Hire(hired, "Stocker")) == "Hired", "once")
assert(select(2, Staff.Hire(hired, "Wizard")) == "Unknown", "real roles only")
assert(Staff.Hire(hired, "Wrapper") and hired.Wrapper, "hired")

-- The stocker: the emptiest shelf with backroom stock
local stock = Stock.Opening()
local shelves = { "BoxedToy", "CookieTin" }
stock.BoxedToy.Shelf, stock.CookieTin.Shelf = 4, 1
local line, moved = Staff.Restock(stock, shelves)
assert(line == "CookieTin" and moved == Store.ShelfCapacity - 1, "cookies first, filled")
assert(stock.CookieTin.Shelf == Store.ShelfCapacity, "full")
stock.BoxedToy.Backroom = 0
assert(Staff.Restock(stock, shelves) == nil, "nothing to move: toys have no backroom stock, cookies are full")

-- The wrapper: only a customer who's waited long enough, only with supplies
local customer: any = {
	Wants = "BoxedToy",
	ReadyAt = 100,
	PaperOn = false,
	RibbonOn = false,
	Outcome = nil,
}
assert(not Staff.TryWrap(stock, customer, 100 + config.Wrapper.Seconds - 1), "the player gets the first go")
local paper, ribbon = stock.PaperRoll.Backroom, stock.RibbonSpool.Backroom
assert(Staff.TryWrap(stock, customer, 100 + config.Wrapper.Seconds), "then the wrapper steps in")
assert(customer.PaperOn and customer.RibbonOn, "wrapped")
assert(
	stock.PaperRoll.Backroom == paper - 1 and stock.RibbonSpool.Backroom == ribbon - 1,
	"from the backroom"
)
local teddy: any = { Wants = "OversizedTeddy", ReadyAt = 0, PaperOn = false, RibbonOn = false }
stock.PaperRoll.Backroom = Customers.PaperUses("OversizedTeddy") - 1
assert(
	not Staff.CanWrap(stock, "OversizedTeddy") and not Staff.TryWrap(stock, teddy, 1000),
	"not enough paper"
)
stock.PaperRoll.Backroom = Customers.PaperUses("OversizedTeddy")
assert(Staff.TryWrap(stock, teddy, 1000) and stock.PaperRoll.Backroom == 0, "the teddy takes three")
local second: any = { Wants = "BoxedToy", QueuedAt = 50, PaperOn = false, RibbonOn = false }
stock.PaperRoll.Backroom, stock.RibbonSpool.Backroom = 10, 10
assert(not Staff.TryWrap(stock, second, 50 + config.Wrapper.Seconds - 1), "second in line: not yet")
assert(Staff.TryWrap(stock, second, 50 + config.Wrapper.Seconds), "then the wrapper takes them from the line")
local gone: any = { Wants = "BoxedToy", ReadyAt = 0, Outcome = "GaveUp" }
stock.PaperRoll.Backroom = 10
assert(not Staff.TryWrap(stock, gone, 1000), "not someone already leaving")

print("Staff: roles, hiring once, saved roles, the stocker's emptiest shelf, the wrapper after the wait")
