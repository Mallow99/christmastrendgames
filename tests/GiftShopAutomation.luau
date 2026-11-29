--!strict
-- Apprentice (W8) and Auto-wrap (C1) through the real loop: basic orders only, base plus 2x Cash, no Tips
-- charge, no mastery, the Apprentice only while the player is idle, both paused during Rush and on scripted
-- or first-appearance tickets, Auto-wrap only with the pass, and nothing earned offline.

local Harness = require("./support/GiftShopHarness")
local Tuning = require("../src/shared/Config/Tuning")

local automation = Tuning.Automation

-- Auto-wrap ------------------------------------------------------------------------------------------
local a = Harness.new({ Flags = { Rush = true } })
a.Join()
-- A pass bought (or confirmed late) mid-session republishes without any request from the client
assert(a.View().AutoWrap.Owned == false, "no pass yet")
a.Passes.AutoWrap = true
a.Run(1)
assert(a.View().AutoWrap.Owned == true, "the snapshot follows pass ownership")
a.Passes.AutoWrap = false
a.Run(1)
a.PlayFirstSession() -- next ticket: the Sled Kit's first appearance
a.Send("SetAutoWrap", true)
assert(a.View().AutoWrap.On == false, "Auto-wrap needs the pass")
a.Passes.AutoWrap = true
a.Passes.DoubleCash = true
a.Profiles[a.Player].Data.Charges.ExtraTips = 5
a.Send("SetAutoWrap", true)
assert(a.View().AutoWrap.On == true and a.Events.AutoWrapToggled == 1, "toggled on with the pass")

local firstAppearance = a.View().Order
assert(firstAppearance.Kind == "FirstAppearance", "setup: a first-appearance ticket")
a.Run(10)
assert(a.View().Order.Id == firstAppearance.Id, "Auto-wrap waits for the player on first appearances")
a.WrapCurrent() -- by hand (2x Cash applies, a Tips charge is used)
local tipsAfterManual = a.Profiles[a.Player].Data.Charges.ExtraTips

local basic = a.View().Order
assert(basic.Kind == "Rotation", "setup: a basic ticket")
local mastery = a.Save().Mastery[basic.Recipe] or 0
local before = a.Coins()
a.Run(automation.AutoWrapSeconds)
local payout = a.View().Payout
assert(payout.Auto == "AutoWrap" and payout.OrderId == basic.Id, "Auto-wrap completed the basic order")
local value = Tuning.RecipeValues[basic.Recipe]
assert(
	a.Coins() - before == value * 2,
	`Auto-wrap pays base plus 2x Cash ({value * 2}), got {a.Coins() - before}`
)
assert(a.Profiles[a.Player].Data.Charges.ExtraTips == tipsAfterManual, "no Tips charge used")
assert((a.Save().Mastery[basic.Recipe] or 0) == mastery, "no mastery progress")

-- About one order per AutoWrapSeconds
local orders = a.Save().Orders
a.Run(automation.AutoWrapSeconds * 3)
assert(a.Save().Orders - orders == 3, `three more auto orders, got {a.Save().Orders - orders}`)

-- Off in Rush
a.Send("StartRush")
local during = a.Save().Orders
a.Run(10)
assert(a.Save().Orders == during, "Auto-wrap pauses during Rush")
a.Send("EndRush")
a.Send("SetAutoWrap", false)
local off = a.Save().Orders
a.Run(10)
assert(a.Save().Orders == off, "toggled off, nothing happens")

-- Apprentice ----------------------------------------------------------------------------------------
local h = Harness.new({ Flags = { Apprentice = true, Rush = true } })
h.Join()
h.PlayFirstSession()
h.Profiles[h.Player].Data.Coins = 2000
for _, key in { "WrappingBench", "ExpressCounter", "Apprentice" } do
	h.Send("BuyFixture", key)
end
assert(h.View().Apprentice.Owned == true, "Apprentice owned")

-- Scripted and first-appearance tickets wait for the player even when idle
local scripted = h.View().Order
assert(scripted.Kind == "FirstAppearance", "setup: first appearance")
h.Run(automation.IdleSeconds + automation.ApprenticeSeconds * 2)
assert(h.View().Order.Id == scripted.Id, "the Apprentice never takes a first appearance")
while h.View().Order.Kind ~= "Rotation" do
	h.WrapCurrent()
end

-- Not while the player is active
local activeOrders = h.Save().Orders
for _ = 1, 6 do
	h.Run(4)
	h.Send("Active")
end
assert(h.Save().Orders == activeOrders, "the Apprentice waits while the player is active")
h.Send("Active", "extra")
assert(h.Save().Orders == activeOrders, "a malformed ping is ignored")

-- Idle: one basic order about every ApprenticeSeconds, base pay only, counted toward New Season
local base = Tuning.RecipeValues[h.View().Order.Recipe]
local seasonBar = h.Save().BaseSinceApprentice
local coins = h.Coins()
h.Run(automation.IdleSeconds)
assert(h.View().Payout.Auto == "Apprentice" and h.Coins() - coins == base, "the Apprentice pays base")
assert(h.Save().BaseSinceApprentice == seasonBar + base, "Apprentice orders count toward the New Season bar")
local idleOrders = h.Save().Orders
h.Run(automation.ApprenticeSeconds * 2)
assert(h.Save().Orders - idleOrders == 2, `two more Apprentice orders, got {h.Save().Orders - idleOrders}`)

-- Stops during Rush
h.Send("StartRush")
local rushOrders = h.Save().Orders
h.Run(automation.ApprenticeSeconds * 3)
assert(h.Save().Orders == rushOrders, "the Apprentice stops during Rush")
h.Send("EndRush")

-- Auto-wrap runs and the Apprentice idles
h.Passes.AutoWrap = true
h.Send("SetAutoWrap", true)
h.Run(automation.IdleSeconds + automation.ApprenticeSeconds)
assert(h.View().Payout.Auto == "AutoWrap", "with Auto-wrap on, the Apprentice idles")
h.Send("SetAutoWrap", false)

-- Nothing offline
local saved = h.Leave()
h.Run(120)
h.Join(saved)
assert(h.Coins() == saved.Coins, "no offline earnings")

print(
	"Automation: Auto-wrap 2x-only, no charges or mastery, Apprentice idle-only, both paused in Rush, none offline passed"
)
