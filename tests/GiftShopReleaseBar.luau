--!strict
-- Release-bar timings (docs/PLAN.md, Dec 18): seconds from the shop opening to the first payout and to the
-- Stock Rack, logged once per player with an on-time or late count against Tuning.Targets.

local Harness = require("./support/GiftShopHarness")
local Tuning = require("../src/shared/Config/Tuning")

local targets = Tuning.Targets

-- A quick player: both on time, with the seconds logged
local quick = Harness.new()
quick.Join()
quick.Advance(4)
quick.WrapCurrent() -- 1 s animation guard + 0.25 s send
local paidAt = quick.EventValues.FirstPayoutSeconds
assert(paidAt == 5.3, `first payout after 5.25 s logs 5.3 (one decimal), got {paidAt}`)
assert(quick.Events.FirstPayoutOnTime == 1 and quick.Events.FirstPayoutLate == nil, "paid on time")
quick.WrapCurrent()
quick.Send("BuyFixture", "StockRack")
local rackAt = assert(quick.EventValues.StockRackSeconds, "Rack timing logged")
assert(rackAt > paidAt and rackAt <= targets.PhoneTestRackSeconds, "Rack timing is since the shop opened")
assert(quick.Events.StockRackOnTime == 1 and quick.Events.StockRackLate == nil, "Rack on time")

-- Logged once per player: later payouts and a rejoin add nothing
quick.WrapCurrent()
local saved = quick.Leave()
quick.Join(saved)
quick.WrapCurrent()
assert(quick.Events.FirstPayoutSeconds == 1 and quick.Events.StockRackSeconds == 1, "once per player")

-- A slow player: both late
local slow = Harness.new()
slow.Join()
slow.Advance(targets.PhoneTestPayoutSeconds)
slow.WrapCurrent()
assert(slow.Events.FirstPayoutLate == 1 and slow.Events.FirstPayoutOnTime == nil, "a late first payout")
slow.Advance(targets.PhoneTestRackSeconds)
slow.WrapCurrent()
slow.Send("BuyFixture", "StockRack")
assert(slow.Events.StockRackLate == 1 and slow.Events.StockRackOnTime == nil, "a late Rack")

print("Release bar: first payout and Rack timings logged once, on time and late counted against Targets")
