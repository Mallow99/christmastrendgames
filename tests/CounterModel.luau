--!strict
-- Counter cues and Wrap-tap decisions (client rules that need no Roblox).

local CounterModel = require("../src/shared/GiftShop/CounterModel")

local tutorial: CounterModel.Order = { Id = 1, Recipe = "BoxedToy", Kind = "Tutorial", TutorialStep = 1 }
local normal: CounterModel.Order = { Id = 7, Recipe = "SledKit", Kind = "Rotation" }

local selection = CounterModel.NewSelection(1)
assert(CounterModel.Cue(tutorial, selection) == "Paper", "tutorial cues the paper first")
assert(CounterModel.CueText(tutorial, "Paper") == "Tap the Cranberry paper", "cue names the ticket's paper")
assert(CounterModel.OnWrap(tutorial, selection) == "Paper", "Wrap without paper points at the paper row")
selection.Paper = "PinePlaid"
assert(CounterModel.Cue(tutorial, selection) == "Ribbon", "then the ribbon")
assert(CounterModel.CueText(tutorial, "Ribbon") == "Tap the Gold ribbon", "cue names the ticket's ribbon")
assert(CounterModel.OnWrap(tutorial, selection) == "Ribbon", "Wrap without ribbon points at the ribbon row")
selection.Ribbon = "GoldStar"
assert(CounterModel.Cue(tutorial, selection) == "Wrap", "then Wrap")
-- A wrong paper is still sent: matching is the server's decision
assert(CounterModel.OnWrap(tutorial, selection) == "Send", "complete selection sends")

assert(CounterModel.Cue(normal, CounterModel.NewSelection(7)) == nil, "no cues after the tutorial")
assert(CounterModel.OnWrap(normal, selection) == "NoOrder", "a selection for another order never sends")
assert(CounterModel.OnWrap(nil, selection) == "NoOrder", "no order, no wrap")
print("Counter cues and Wrap decisions passed")
