--!strict
-- Remaining DESIGN.md acceptance checks that run without Studio: the Sleigh Parcel's window, its one-delivery
-- display piece and Holiday Bell kept after the event; the Express Counter's next-order preview through the
-- loop; exact-balance purchases; the holiday countdown data; and the order-error event.

local Harness = require("./support/GiftShopHarness")
local Tuning = require("../src/shared/Config/Tuning")

-- Sleigh Parcel only inside the holiday window, after the Rack
local closed = Harness.new()
closed.Join()
closed.PlayFirstSession()
for _ = 1, 8 do
	assert(closed.View().Order.Recipe ~= "SleighParcel", "no Sleigh Parcel outside the window")
	closed.WrapCurrent()
end
assert(
	closed.View().Holiday.Open == false and closed.View().Holiday.EndsAt == Tuning.EVENT_END,
	"countdown data"
)

local open = Harness.new({ Holiday = true })
open.Join()
open.WrapCurrent()
open.WrapCurrent()
assert(open.View().Order == nil, "still waiting for the Rack: the Sleigh never jumps the teddy")
open.Send("BuyFixture", "StockRack")
open.WrapCurrent() -- teddy
open.WrapCurrent() -- Sled Kit first appearance
local sleigh = open.View().Order
assert(sleigh.Recipe == "SleighParcel" and sleigh.Kind == "FirstAppearance", "the Sleigh Parcel arrives next")
local coins = open.Coins()
open.WrapCurrent()
assert(open.Coins() - coins == Tuning.RecipeValues.SleighParcel, "it pays its base value")
assert(table.find(open.View().Mastered, "SleighParcel") ~= nil, "one delivery puts the Sleigh on the shelf")
assert(open.Save().Cosmetics.HolidayBell == true, "and earns the Holiday Bell")
assert(open.View().Holiday.Open == true, "countdown data shows the window open")

-- After the event: no more Sleigh orders, but the display piece and the bell stay
local saved = open.Leave()
local after = Harness.new({ Holiday = false })
after.Join(saved)
for _ = 1, 8 do
	assert(after.View().Order.Recipe ~= "SleighParcel", "no Sleigh Parcel after the event")
	after.WrapCurrent()
end
assert(table.find(after.View().Mastered, "SleighParcel") ~= nil, "the Sleigh display stays")
assert(after.Save().Cosmetics.HolidayBell == true, "the Holiday Bell stays")

-- Express Counter: the snapshot previews the order that actually comes next
local express = Harness.new()
express.Join()
express.PlayFirstSession()
express.Profiles[express.Player].Data.Coins = Tuning.FixtureCosts.WrappingBench
express.Send("BuyFixture", "WrappingBench")
assert(express.Coins() == 0, "exact balance buys the Bench")
express.Send("BuyFixture", "WrappingBench")
assert(express.Coins() == 0, "repeating a bought upgrade charges nothing")
assert(express.View().Preview == nil, "no preview before the Express Counter")
express.Profiles[express.Player].Data.Coins = Tuning.FixtureCosts.ExpressCounter
express.Send("BuyFixture", "ExpressCounter")
for _ = 1, 6 do
	local preview = express.View().Preview
	assert(preview ~= nil, "the Express Counter shows the next order")
	express.WrapCurrent()
	assert(express.View().Order.Recipe == preview, `the preview ({preview}) matches the next ticket`)
end

-- A failed save is reported as an order error (a stale order is not)
local broken = Harness.new()
broken.Join()
local order = broken.View().Order
broken.Profiles[broken.Player].Data.Loops.GiftShop = "corrupt" :: any
broken.Send("Wrap", { OrderId = order.Id, Paper = "Cranberry", Ribbon = "GoldStar" })
assert(broken.Events.OrderError == 1 and broken.Coins() == 0, "a failed save pays nothing and is reported")

print(
	"Acceptance: Sleigh window, display and bell kept, Express preview, exact balance, countdown, order errors passed"
)
