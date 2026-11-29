--!strict
-- SetAtCounter through the real player flow: leaving the counter (menu, store) pauses Auto-wrap and lets the
-- Apprentice cover basic tickets at its own cadence; coming back gives Auto-wrap a fresh interval; repeated
-- reports never reset a timer or pay anything; both stop in Rush, in a New Season preview and on disconnect.

local Harness = require("./support/GiftShopHarness")
local Tuning = require("../src/shared/Config/Tuning")

local automation = Tuning.Automation

local function toRotation(h: any)
	for _ = 1, 20 do
		if h.View().Order and h.View().Order.Kind == "Rotation" then
			return
		end
		h.WrapCurrent()
	end
	error("setup: never reached a rotation ticket")
end

-- The signal alone does nothing: no Coins, no orders, no change for a repeat
local plain = Harness.new()
plain.Join()
plain.PlayFirstSession()
assert(plain.View().AtCounter == true, "players start at the counter")
local coins, orders = plain.Coins(), plain.Save().Orders
for _ = 1, 5 do
	plain.Send("SetAtCounter", false)
	plain.Send("SetAtCounter", true)
	plain.Send("SetAtCounter", true)
end
plain.Send("SetAtCounter", "away")
plain.Send("SetAtCounter", nil)
assert(plain.Coins() == coins and plain.Save().Orders == orders, "presence reports never pay")
assert(plain.View().AtCounter == true, "malformed reports are ignored")

-- Auto-wrap pauses while away and resumes on a fresh interval -------------------------------------
local a = Harness.new()
a.Join()
a.PlayFirstSession()
toRotation(a)
a.Passes.AutoWrap = true
a.Run(1)
a.Send("SetAutoWrap", true)
a.Run(automation.AutoWrapSeconds)
assert(a.View().Payout.Auto == "AutoWrap", "setup: Auto-wrap is running")

a.Send("SetAtCounter", false)
assert(a.View().AtCounter == false, "the snapshot shows the player away")
local awayOrders = a.Save().Orders
for _ = 1, 10 do
	a.Run(1)
	a.Send("SetAtCounter", false) -- repeated reports while away
end
assert(a.Save().Orders == awayOrders, "Auto-wrap pauses while the player is away")

a.Send("SetAtCounter", true)
a.Run(automation.AutoWrapSeconds - 1)
assert(a.Save().Orders == awayOrders, "nothing completes the instant the player returns")
a.Run(1)
assert(a.Save().Orders == awayOrders + 1, "Auto-wrap resumes after a fresh interval")

-- Repeated "at counter" reports don't reset its cadence
local steady = a.Save().Orders
for _ = 1, 9 do
	a.Run(1)
	a.Send("SetAtCounter", true)
end
assert(a.Save().Orders - steady >= 3, `repeats keep the cadence, got {a.Save().Orders - steady} orders`)

-- Apprentice: covers basic tickets while away, at its cadence ------------------------------------
local h = Harness.new({ Flags = { Apprentice = true, Rush = true } })
h.Join()
h.PlayFirstSession()
h.Profiles[h.Player].Data.Coins = 2000
for _, key in { "WrappingBench", "ExpressCounter", "Apprentice" } do
	h.Send("BuyFixture", key)
end
toRotation(h)

-- At the counter and busy: the Apprentice waits
local busy = h.Save().Orders
for _ = 1, 6 do
	h.Run(4)
	h.Send("Active")
end
assert(h.Save().Orders == busy, "setup: the Apprentice waits while the player is active")

-- Away in the store, with the client repeating its report and the store sending its own requests: the
-- Apprentice still covers, one basic order per ApprenticeSeconds
h.Send("SetAtCounter", false)
local away = h.Save().Orders
for _ = 1, automation.ApprenticeSeconds * 3 do
	h.Run(1)
	if h.Now % 2 < 1 then
		h.Send("SetAtCounter", false)
		h.Send("StoreOpened")
	end
end
local covered = h.Save().Orders - away
assert(covered >= 2 and covered <= 3, `the Apprentice covers at its cadence while away, got {covered}`)
assert(h.View().Payout.Auto == "Apprentice", "and it's the Apprentice doing it")

-- Auto-wrap owned and on, but away: the Apprentice covers, not Auto-wrap
h.Send("SetAtCounter", true)
h.Passes.AutoWrap = true
h.Run(1)
h.Send("SetAutoWrap", true)
h.Run(automation.AutoWrapSeconds)
assert(h.View().Payout.Auto == "AutoWrap", "setup: Auto-wrap runs at the counter")
h.Send("SetAtCounter", false)
local mixed = h.Save().Orders
h.Run(automation.ApprenticeSeconds * 2 + 1)
local mixedCovered = h.Save().Orders - mixed
assert(mixedCovered >= 1 and mixedCovered <= 2, `away, only the slower Apprentice works, got {mixedCovered}`)
assert(h.View().Payout.Auto == "Apprentice", "Auto-wrap stays paused while away")
h.Send("SetAtCounter", true)
h.Send("SetAutoWrap", false)

-- Back at the counter and idle: repeated "at counter" reports are not activity, so the Apprentice still helps
local idleStart = h.Save().Orders
for _ = 1, automation.IdleSeconds + automation.ApprenticeSeconds * 2 do
	h.Run(1)
	if h.Now % 2 < 1 then
		h.Send("SetAtCounter", true)
	end
end
local idleCovered = h.Save().Orders - idleStart
assert(idleCovered >= 2, `repeated reports don't hold the Apprentice back, got {idleCovered}`)

-- Both stop during Rush, even away
h.Send("StartRush")
h.Send("SetAtCounter", false)
local rushOrders = h.Save().Orders
h.Run(automation.ApprenticeSeconds * 3)
assert(h.Save().Orders == rushOrders, "nothing automatic during Rush")
h.Send("EndRush")
h.Send("SetAtCounter", true)

-- Both stop during a New Season preview, even away
local s = Harness.new({ Studio = true, Flags = { Apprentice = true, NewSeason = true } })
s.Join()
s.Send("Debug", { Command = "SkipTutorial" })
s.WrapCurrent()
toRotation(s)
s.Send("Debug", { Command = "FillSeasonBar" })
toRotation(s)
s.Send("PreviewNewSeason")
assert(s.View().SeasonPreview ~= nil, "setup: the preview is open")
s.Send("SetAtCounter", false)
local previewOrders = s.Save().Orders
s.Run(automation.ApprenticeSeconds * 3)
assert(s.Save().Orders == previewOrders, "nothing automatic while the preview is open")

-- Disconnect: nothing runs, and a rejoin starts at the counter
h.Send("SetAtCounter", false)
local saved = h.Leave()
h.Run(automation.ApprenticeSeconds * 5)
h.Join(saved)
assert(h.Coins() == saved.Coins, "nothing earned while disconnected")
assert(h.View().AtCounter == true, "a new session starts at the counter")

print(
	"Presence: Auto-wrap pauses away, Apprentice covers at its cadence, repeats change nothing, Rush/preview/disconnect stop both"
)
