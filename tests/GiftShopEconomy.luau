--!strict
-- Tycoon phase 1 (docs/TYCOON.md) through the real loop, with FeatureFlags.StoreEconomy on: the first minute
-- is unchanged; gifts sell off shelves and use a box, paper and ribbon; upgrades arrive stocked; customers only
-- want what's stocked; empty shelves wait for a restock; supplier crates cost Bucks; supply customers ring up
-- once; running out of supplies stops wraps until a reorder; Auto-wrap and Rush obey the same rules; rejoin
-- keeps the stock; an existing shop opens with stock for what it already owns. Off, nothing changes.

local Harness = require("./support/GiftShopHarness")
local Store = require("../src/shared/Config/Store")
local Stock = require("../src/shared/GiftShop/Stock")
local Tuning = require("../src/shared/Config/Tuning")

local function stockOf(h: any): any
	return h.Save().Stock
end
local function lineOf(h: any, key: string): any
	for _, line in h.View().Store.Lines do
		if line.Key == key then
			return line
		end
	end
	return nil
end

-- Off: no store block, no stock
local off = Harness.new()
off.Join()
off.PlayFirstSession()
assert(off.View().Store == nil and next(stockOf(off)) == nil, "with the flag off nothing changes")

-- The first minute: same ledger, now selling off shelves and using supplies
local h = Harness.new({ Flags = { StoreEconomy = true, Rush = true } })
h.Join()
local store = h.View().Store
assert(store and #store.Lines == #Store.OpeningLines, "opens pre-stocked")
assert(store.WrapsLeft == Store.OpeningSupplyUnits, "with plenty of supplies")
assert(h.View().Order.Recipe == "BoxedToy" and h.View().Order.Kind == "Tutorial", "the same first ticket")
h.PlayFirstSession()
assert(h.Coins() == 25, `the first-session ledger holds (20, 20, Rack 40, teddy 25), got {h.Coins()}`)
assert(lineOf(h, "BoxedToy").Shelf == Store.ShelfCapacity - 1, "the toy left its shelf")
assert(lineOf(h, "OversizedTeddy").Shelf == Store.ShelfCapacity - 1, "the Rack brought a stocked teddy line")
assert(lineOf(h, "SledKit") and lineOf(h, "SledKit").Shelf == Store.ShelfCapacity, "and Sled Kits")
assert(h.View().Store.WrapsLeft == Store.OpeningSupplyUnits - 3, "three wraps, three of each supply")

-- Customers only want gifts on a shelf
while h.View().Order.Kind ~= "Rotation" do
	h.WrapCurrent()
end
for _, key in Stock.Carried(stockOf(h)) do
	if Stock.Kind(key) == "Gift" and key ~= "CookieTin" then
		stockOf(h)[key].Shelf = 0
	end
end
h.WrapCurrent() -- the ticket already on the counter completes
for _ = 1, 3 do
	assert(h.View().Order.Recipe == "CookieTin", "only the stocked gift is wanted")
	h.WrapCurrent()
end

-- Every gift shelf empty: the counter waits for a restock, which brings the next customer
stockOf(h).CookieTin.Shelf = 1
h.WrapCurrent()
assert(h.View().Order == nil and h.View().WaitingFor == "Restock", "empty shelves, no customer")
local restockable = h.View().Store.NeedsRestock
assert(#restockable > 0, "the shelves that can be refilled glow")
local first = restockable[1]
h.Send("Restock", first)
assert(lineOf(h, first).Shelf > 0 and h.View().Order ~= nil, "a restock brings the next customer")
h.Send("Restock", "Nope")
h.Send("Restock", 5)

-- Supplier crates cost Bucks
h.Profiles[h.Player].Data.Coins = 1000
local backroom = lineOf(h, "ScarfBox") and lineOf(h, "ScarfBox").Backroom
assert(backroom == nil, "setup: Scarf Box isn't carried before the Bench")
local toyBefore = lineOf(h, "BoxedToy").Backroom
h.Send("Reorder", "BoxedToy")
assert(lineOf(h, "BoxedToy").Backroom == toyBefore + Store.CrateSize, "a crate lands in the backroom")
assert(h.Coins() == 1000 - Stock.CrateCost("BoxedToy"), "and costs its crate price")
h.Send("Reorder", "ScarfBox")
assert(h.Coins() == 1000 - Stock.CrateCost("BoxedToy"), "lines the store doesn't carry can't be ordered")
h.Profiles[h.Player].Data.Coins = 3
h.Send("Reorder", "BoxedToy")
assert(lineOf(h, "BoxedToy").Backroom == toyBefore + Store.CrateSize and h.Coins() == 3, "no Bucks, no crate")
h.Send("Reorder", { "BoxedToy" })

-- Out of ribbon: a correct wrap pays nothing and says why; a reorder fixes it
h.Profiles[h.Player].Data.Coins = 500
stockOf(h).RibbonSpool.Backroom = 0
local ticket = h.View().Order.Id
local coins = h.Coins()
h.WrapCurrent()
local feedback = h.View().Feedback
assert(feedback and feedback.OutOf == "RibbonSpool", "the wrap reports the missing supply")
assert(h.Coins() == coins and h.View().Order.Id == ticket, "nothing paid, the ticket stays")
assert(h.View().Store.WrapsLeft == 0, "no wraps left")
h.Send("Reorder", "RibbonSpool")
h.WrapCurrent()
assert(
	h.View().Order.Id == ticket + 1 and h.Coins() > coins - Stock.CrateCost("RibbonSpool"),
	"wrapping again"
)

-- Supply customers: one at a time, rung up once
h.Run(Store.SupplyCustomerSeconds)
local customer = h.View().Store.SupplyCustomer
assert(customer, "a supply customer comes to the register")
local supplyShelf = lineOf(h, customer.Line).Shelf
coins = h.Coins()
h.Send("RingUp", customer.Seq + 1)
assert(h.Coins() == coins, "a stale register tap sells nothing")
h.Send("RingUp", customer.Seq)
assert(h.Coins() == coins + Stock.Price(customer.Line), "rung up at its price")
assert(lineOf(h, customer.Line).Shelf == supplyShelf - 1, "off the supply shelf")
assert(h.View().Store.Sale.Line == customer.Line and h.View().Store.SupplyCustomer == nil, "sale shown")
h.Send("RingUp", customer.Seq)
assert(h.Coins() == coins + Stock.Price(customer.Line), "never twice")
h.Send("RingUp", "one")

-- Rush pauses the store: no restocks, reorders, register sales or new supply customers
h.Run(Store.SupplyCustomerSeconds)
local waiting = h.View().Store.SupplyCustomer
h.Send("StartRush")
assert(h.View().Rush, "setup: Rush running")
local frozen = Harness.DeepCopy(stockOf(h))
coins = h.Coins()
h.Send("Reorder", "BoxedToy")
h.Send("Restock", "BoxedToy")
if waiting then
	h.Send("RingUp", waiting.Seq)
end
assert(h.Coins() == coins, "no store business during Rush")
for _ = 1, 6 do
	h.RushWrap()
end
for key, line in frozen do
	assert(
		stockOf(h)[key].Shelf == line.Shelf and stockOf(h)[key].Backroom == line.Backroom,
		`Rush used no {key}`
	)
end

-- Auto-wrap sells and wraps by the same rules, and stops when supplies run out
local a = Harness.new({ Flags = { StoreEconomy = true } })
a.Join()
a.PlayFirstSession()
while a.View().Order.Kind ~= "Rotation" do
	a.WrapCurrent()
end
a.Passes.AutoWrap = true
a.Run(1)
a.Send("SetAutoWrap", true)
local wraps = a.View().Store.WrapsLeft
local orders = a.Save().Orders
a.Run(Tuning.Automation.AutoWrapSeconds * 2)
assert(a.Save().Orders == orders + 2 and a.View().Store.WrapsLeft == wraps - 2, "Auto-wrap uses supplies too")
stockOf(a).GiftBoxes.Backroom = 0
local stalled = a.Save().Orders
a.Run(Tuning.Automation.AutoWrapSeconds * 3)
assert(a.Save().Orders == stalled, "out of boxes, Auto-wrap waits for a reorder")

-- A rejoin keeps the stock exactly
local saved = a.Leave()
a.Join(saved)
for key, line in saved.Loops.GiftShop.Stock do
	assert(
		stockOf(a)[key].Shelf == line.Shelf and stockOf(a)[key].Backroom == line.Backroom,
		`{key} survives`
	)
end

-- An existing shop (from before the switch) opens with stock for everything it already owns
local veteran = Harness.new({ Flags = { StoreEconomy = true } })
veteran.Join({
	Version = 1,
	Coins = 300,
	Charges = {},
	Receipts = {},
	Loops = {
		GiftShop = {
			Orders = 12,
			Tutorial = 2,
			Fixtures = { StockRack = true, WrappingBench = true },
			Seen = {
				BoxedToy = true,
				CookieTin = true,
				OversizedTeddy = true,
				SledKit = true,
				ScarfBox = true,
			},
		},
	},
})
for _, key in { "BoxedToy", "CookieTin", "OversizedTeddy", "SledKit", "ScarfBox", "PaperRoll" } do
	assert(lineOf(veteran, key) and lineOf(veteran, key).Shelf > 0, `an existing shop stocks {key}`)
end
assert(lineOf(veteran, "RibbonTower") == nil, "but nothing it hasn't unlocked")
assert(veteran.View().Order and veteran.Coins() == 300, "and keeps serving with its Bucks intact")

print(
	"Economy: first minute, shelves, restock wait, crates, supplies, register, Rush, Auto-wrap, rejoin passed"
)
