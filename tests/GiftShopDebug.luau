--!strict
-- Studio-only debug commands: they work in Studio and do nothing in a live server.

local Harness = require("./support/GiftShopHarness")
local Tuning = require("../src/shared/Config/Tuning")

local live = Harness.new()
live.Join()
live.Send("Debug", { Command = "AddCoins", Amount = 5000 })
live.Send("Debug", { Command = "FillSeasonBar" })
local liveSave = live.Save()
assert(live.Coins() == 0, "no Coins outside Studio")
assert(liveSave == nil or liveSave.Fixtures.Apprentice == nil, "no shortcuts outside Studio")

local h = Harness.new({ Studio = true, Flags = { Apprentice = true, NewSeason = true } })
h.Join()
h.Send("Debug", { Command = "AddCoins", Amount = 5000 })
assert(h.Coins() == 5000, "AddCoins")
h.Send("Debug", { Command = "AddCoins", Amount = 10 ^ 9 })
assert(h.Coins() == 5000 + 100000, "AddCoins is capped")
h.Send("Debug", { Command = "AddCoins", Amount = -5 })
h.Send("Debug", { Command = "Nope" })
assert(h.Coins() == 105000, "bad commands change nothing")

h.Send("Debug", { Command = "SkipTutorial" })
assert(
	h.View().Order.Recipe == "OversizedTeddy" and h.Save().Fixtures.StockRack == true,
	"lands on the teddy"
)

h.Send("Debug", { Command = "FillSeasonBar" })
local season = h.View().NewSeason
assert(season.ShowProgress and season.Earned == Tuning.NewSeason.BaseCoinsRequired, "the bar is full")
h.Send("PreviewNewSeason")
assert(h.View().SeasonPreview.Eligible == true, "New Season is ready to test")

-- Holiday window, forced for this session only: dressing, countdown data and the Sleigh Parcel
assert(h.View().Holiday.Open == false and h.Decor.Holiday == nil, "window closed by default")
h.Send("Debug", { Command = "OpenHoliday" })
assert(h.View().Holiday.Open == true and h.Decor.Holiday == true, "OpenHoliday opens it at once")
h.Run(3)
assert(h.View().Holiday.Open == true and h.Decor.Holiday == true, "the tick keeps the forced window")
local sawSleigh = false
for _ = 1, 10 do
	if h.View().Order.Recipe == "SleighParcel" then
		sawSleigh = true
		break
	end
	h.WrapCurrent()
end
assert(sawSleigh, "the Sleigh Parcel turns up while the window is forced open")
h.Send("Debug", { Command = "CloseHoliday" })
assert(h.View().Holiday.Open == false and h.Decor.Holiday == false, "CloseHoliday closes it")
assert(h.View().Order.Recipe ~= "SleighParcel", "and takes the Sleigh ticket away")

local liveHoliday = Harness.new()
liveHoliday.Join()
liveHoliday.Send("Debug", { Command = "OpenHoliday" })
assert(liveHoliday.View().Holiday.Open == false, "no forced window outside Studio")

h.Send("Debug", { Command = "ResetShop" })
assert(
	h.Coins() == 0 and h.View().Order.Recipe == "BoxedToy" and h.View().Order.TutorialStep == 1,
	"fresh shop"
)
assert(next(h.Save().Fixtures) == nil and h.Save().NewSeason == false, "progress cleared")

print(
	"Studio debug commands: live servers ignore them; AddCoins, SkipTutorial, FillSeasonBar, Open/CloseHoliday, ResetShop passed"
)
