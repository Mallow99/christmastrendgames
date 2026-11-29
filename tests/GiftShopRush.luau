--!strict
-- Rush mode (R1-R3) through the real loop: unlock, the four-correct first Rush (25 -> 150, then the Bench
-- leaves 30), the server cutoff, boosts ignored, six of six, no repeat first clear, disconnect safety,
-- and personal-best ordering.

local Harness = require("./support/GiftShopHarness")
local Rush = require("../src/shared/GiftShop/Rush")
local Tuning = require("../src/shared/Config/Tuning")

-- Locked until the teddy and the Rack; off entirely while the flag is off
local off = Harness.new()
off.Join()
off.PlayFirstSession()
off.Send("StartRush")
assert(off.View().Rush == nil and off.View().RushUnlocked == false, "Rush stays off while its flag is off")

local h = Harness.new({ Flags = { Rush = true } })
h.Join()
h.Send("StartRush")
assert(h.View().Rush == nil and h.View().RushUnlocked == false, "no Rush before the teddy and the Rack")
h.PlayFirstSession()
assert(h.Coins() == 25 and h.View().RushUnlocked == true, "Rush unlocks after the teddy")

-- Four-correct first Rush: 20 + 25 + 20 + 30 = 95, plus the 30-Coin first clear: 25 -> 150
local orderBefore = h.View().Order.Id
h.Send("StartRush")
local first = h.View().Rush
assert(first.Ticket == 1 and first.Total == 6 and first.SecondsLeft == Tuning.Rush.DurationSeconds, "start")
assert(h.Status.RushActive == true and h.Status.StoreAllowed == false, "the store closes during Rush")
h.WrapCurrent()
h.Send("BuyFixture", "WrappingBench")
assert(h.Coins() == 25, "normal orders and purchases pause during Rush")
h.RushWrap(false)
assert(
	h.Coins() == 25 and h.View().Feedback.Rush == true and h.View().Rush.Ticket == 1,
	"a wrong Rush wrap pays 0"
)
for _ = 1, 4 do
	h.RushWrap()
end
assert(h.Coins() == 150, `four correct plus first clear should reach 150, got {h.Coins()}`)
assert(
	h.View().Payout.Bonus == Tuning.Rush.FirstClearCoins,
	"the fourth handoff carries the first-clear bonus"
)
assert(h.Events.RushStarted == 1 and h.Events.RushCleared == 1, "Rush events logged")

-- The server deadline ends the run; a late handoff pays nothing
h.Advance(Tuning.Rush.DurationSeconds)
local result = h.View().RushResult
assert(
	h.View().Rush == nil and result and result.Correct == 4 and result.FirstClearCoins == 30,
	"deadline ends it"
)
assert(h.Status.RushActive == false and h.Status.StoreAllowed == true, "the store reopens after Rush")
h.Send("RushWrap", { Ticket = 5, Paper = "CreamSnow", Ribbon = "RedBow" })
assert(h.Coins() == 150, "nothing pays after the cutoff")
assert(h.View().Order.Id == orderBefore, "the normal ticket waits untouched")

-- Buy the Bench and keep 30 (DESIGN.md Route A)
h.Send("BuyFixture", "WrappingBench")
assert(h.Coins() == 30, "Bench leaves 30")

-- A late request finishes the run even if the timer hasn't fired yet
h.Send("StartRush")
h.RushWrap()
h.Now += Tuning.Rush.DurationSeconds
local late = h.Coins()
-- Straight to the runtime, so the deadline timer hasn't run yet when the late handoff arrives
local lateTicket = h.View().Rush
local lateRecipe = h.Shared.Recipes.ByKey[lateTicket.Recipe]
h.Runtime:Receive(
	h.Player,
	"RushWrap",
	{ Ticket = lateTicket.Ticket, Paper = lateRecipe.Paper, Ribbon = lateRecipe.Ribbon }
)
assert(
	h.Coins() == late and h.View().Rush == nil and h.View().RushResult.Correct == 1,
	"the cutoff is enforced"
)
h.Advance(1) -- the stale timer must not end a later run or double-publish

-- Every boost owned: Rush still pays base only, uses no charges, never repeats the first clear
h.Passes.DoubleCash = true
h.Passes.MasterWrapper = true
local profileData = h.Profiles[h.Player].Data
profileData.Charges.ExtraTips = 3
profileData.Loops.GiftShop.NewSeason = true
local before = h.Coins()
h.Send("StartRush")
local expected = 0
for _, recipe in Rush.Tickets() do
	expected += Tuning.RecipeValues[recipe]
	h.RushWrap()
end
assert(h.Coins() - before == expected, `six tickets pay base only ({expected}), got {h.Coins() - before}`)
assert(h.Profiles[h.Player].Data.Charges.ExtraTips == 3, "Rush uses no Extra Tips charge")
local perfect = h.View().RushResult
assert(
	perfect.Correct == 6 and perfect.SilverBow == true and perfect.FirstClearCoins == 0,
	"six of six, no repeat"
)
assert(h.Save().Rush.SilverBow == true and h.Save().Rush.Best[Tuning.Rush.SetId].Correct == 6, "saved record")

-- Disconnect mid-Rush: confirmed handoffs stay paid, the run is gone, the first clear is still spent
h.Send("StartRush")
h.RushWrap()
local paid = h.Coins()
local saved = h.Leave()
h.Join(saved)
assert(h.Coins() == paid and h.View().Rush == nil, "confirmed Rush pay survives a disconnect")
assert(
	h.Save().Rush.FirstClear == true and h.Save().Rush.Best[Tuning.Rush.SetId].Correct == 6,
	"records kept"
)

-- Personal best: more correct wins, then the faster time
assert(Rush.IsBetter({ Correct = 4, Seconds = 30 }, { Correct = 4, Seconds = 40 }), "faster tie-break")
assert(Rush.IsBetter({ Correct = 5, Seconds = 59 }, { Correct = 4, Seconds = 10 }), "more correct first")
assert(not Rush.IsBetter({ Correct = 0, Seconds = 0 }, nil), "an empty run sets no best")

print(
	"Rush: unlock, 25 -> 150 first clear, Bench keeps 30, cutoff, base-only boosts, 6/6 Silver Bow, disconnect passed"
)
