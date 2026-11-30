--!strict
-- Supplier orders (src/shared/Shop/Orders.luau): units and costs from the store config, the catalog (gifts
-- first), placing orders up to the limit, the truck's arrival (gift crates to the dock, supplies straight to
-- the backroom), a full dock holding crates on the truck, picking crates up, and saved orders arriving on the
-- next visit.

local Orders = require("../src/shared/Shop/Orders")
local Shop = require("../src/shared/Config/Shop")
local Stock = require("../src/shared/GiftShop/Stock")
local Store = require("../src/shared/Config/Store")

local config = Shop.Orders

assert(
	Orders.Units("BoxedToy") == Store.CrateSize and Orders.Units("PaperRoll") == config.SupplyUnits,
	"units"
)
assert(Orders.Units("Nope") == nil and Orders.Cost("Nope") == nil, "unknown lines")
assert(
	Orders.Units("GiftBoxes") == nil and Orders.Cost("GiftBoxes") == nil,
	"unused GiftBoxes are not orderable in the walkable shop"
)
assert(Orders.Cost("BoxedToy") == Stock.CrateCost("BoxedToy"), "a gift order is one supplier crate")
local unit = (Stock.CrateCost("PaperRoll") :: number) / Store.CrateSize
assert(
	Orders.Cost("PaperRoll") == math.ceil(unit * config.SupplyUnits),
	"a supply box at the supplier's unit cost"
)
assert(
	(Orders.Cost("BoxedToy") :: number) < (Stock.Price("BoxedToy") :: number) * Store.CrateSize,
	"a crate sells for more than it costs"
)

local stock = Stock.Opening()
local catalog = Orders.Catalog(stock)
assert(#catalog == 4, "two opening gifts plus PaperRoll and RibbonSpool (no unused GiftBoxes)")
for _, item in catalog do
	assert(item.Line ~= "GiftBoxes", "GiftBoxes must not appear in computer catalog")
end
assert(catalog[1].Kind == "Gift" and catalog[#catalog].Kind == "Supply", "gifts first")
assert(catalog[1].Line == "BoxedToy" and catalog[2].Line == "CookieTin", "in store order")

local pending, dock = {}, {}
local order = Orders.Place(pending, "BoxedToy", 10)
assert(order and order.Due == 10 + config.DeliverySeconds and #pending == 1, "on the way")
assert(select(2, Orders.Place(pending, "Nope", 10)) == "Unknown", "only real lines")
assert(select(2, Orders.Place(pending, "GiftBoxes", 10)) == "Unknown", "GiftBoxes rejected")
Orders.Place(pending, "PaperRoll", 10)
assert(
	#Orders.Arrive(pending, dock, stock, 10 + config.DeliverySeconds - 1) == 0 and #pending == 2,
	"not yet"
)
local paper = stock.PaperRoll.Backroom
local arrived = Orders.Arrive(pending, dock, stock, 10 + config.DeliverySeconds)
assert(#arrived == 2 and #pending == 0, "the truck's here")
assert(
	#dock == 1 and dock[1].Line == "BoxedToy" and dock[1].Units == Store.CrateSize,
	"a crate at the loading door"
)
assert(stock.PaperRoll.Backroom == paper + config.SupplyUnits, "the paper went straight to the backroom")

-- The limit on orders, and a full dock
for _ = 2, config.MaxPending + 1 do
	Orders.Place(pending, "CookieTin", 20)
end
assert(#pending == config.MaxPending, "up to the limit")
assert(select(2, Orders.Place(pending, "CookieTin", 20)) == "TooMany", "then wait")
Orders.Arrive(pending, dock, stock, 1000)
assert(
	#dock == config.DockSlots and #pending == 1 + config.MaxPending - config.DockSlots,
	"a full dock keeps the rest on the truck"
)
local crate = Orders.TakeFromDock(dock, 1)
assert(crate and crate.Line == "BoxedToy" and #dock == config.DockSlots - 1, "picked up")
assert(
	Orders.TakeFromDock(dock, 0) == nil
		and Orders.TakeFromDock(dock, 99) == nil
		and Orders.TakeFromDock(dock, 1.5) == nil,
	"bad slots"
)
Orders.Arrive(pending, dock, stock, 1000)
assert(#dock == config.DockSlots and #pending == 0, "room again: the truck unloads")

-- Saved orders arrive on the next visit; junk is dropped
local savedPending, savedDock = Orders.Ensure({
	{ Line = "BoxedToy", Units = 8 },
	{ Line = "Nope", Units = 8 },
	{ Line = "CookieTin", Units = -1 },
	"junk",
}, { { Line = "CookieTin", Units = 8.7 }, { Units = 3 } }, stock, 500)
assert(#savedPending == 1 and savedPending[1].Due == 500, "due now")
assert(#savedDock == 1 and savedDock[1].Units == 8, "whole units")
assert(
	select(1, Orders.Ensure(nil, nil, stock, 0)) and #(select(1, Orders.Ensure(nil, nil, stock, 0))) == 0,
	"nothing saved"
)

print(
	"Orders: units and costs, catalog, place up to the limit, truck to dock or backroom, full dock, saved orders"
)
