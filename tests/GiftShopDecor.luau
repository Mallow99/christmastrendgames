--!strict
-- H1 seasonal layer through the real loop: the holiday dressing (Config/Decor.Holiday) is added when the
-- holiday window opens, removed when it closes, shown on join while open, and shown early with
-- FeatureFlags.HolidayDecor without bringing holiday orders. The snapshot republishes when the window
-- changes so the client countdown (H3) follows it.

local Harness = require("./support/GiftShopHarness")

-- Closed window, flag off: the dressing never goes up
local closed = Harness.new()
closed.Join()
closed.Run(3)
assert(closed.Decor.Holiday == nil and closed.DecorChanges == 0, "no dressing outside the window")

-- The window opens mid-session: the next tick adds it and republishes the countdown data
local live = Harness.new()
live.Join()
assert(live.View().Holiday.Open == false, "starts closed")
live.Holiday = true
live.Run(1)
assert(live.Decor.Holiday == true and live.DecorChanges == 1, "the dressing goes up when the window opens")
assert(live.View().Holiday.Open == true, "the snapshot follows the window")
live.Run(5)
assert(live.DecorChanges == 1, "an unchanged window adds nothing more")
live.Holiday = false
live.Run(1)
assert(live.Decor.Holiday == false and live.DecorChanges == 2, "the dressing comes down when it closes")
assert(live.View().Holiday.Open == false, "and the snapshot shows it closed")

-- Joining while the window is open shows it at once, before any tick
local open = Harness.new({ Holiday = true })
open.Join()
assert(open.Decor.Holiday == true and open.DecorChanges == 1, "shown on join while open")
local saved = open.Leave()
open.Join(saved)
assert(open.Decor.Holiday == true and open.DecorChanges == 2, "a new session sets it up again")

-- The early-preview flag: dressing on, window still closed, so no Sleigh Parcel
local early = Harness.new({ Flags = { HolidayDecor = true } })
early.Join()
assert(early.Decor.Holiday == true, "HolidayDecor shows the dressing before the window")
assert(early.View().Holiday.Open == false, "the window itself stays closed")
early.PlayFirstSession()
for _ = 1, 8 do
	assert(early.View().Order.Recipe ~= "SleighParcel", "HolidayDecor never brings holiday orders")
	early.WrapCurrent()
end
early.Holiday = true
early.Run(1)
early.Holiday = false
early.Run(1)
assert(early.Decor.Holiday == true and early.DecorChanges == 1, "the flag keeps it up across window changes")

print(
	"Decor: holiday dressing follows the window, shows on join, early-preview flag, no stray holiday orders"
)
