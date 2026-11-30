--!strict
-- Pure state-machine tests for OpeningFlow (start screen, solo loan letter, camera sweep, skip,
-- repeat solo without letter, Partner mode, and server phase sync).

local Currency = require("../src/shared/Config/Currency")
local OpeningFlow = require("../src/shared/Shop/OpeningFlow")
local Shop = require("../src/shared/Config/Shop")

assert(Shop.Run.BasicStartButton == false, "OpeningController replaces RunController's BasicStartButton")

-- Loan letter copy reads configured opening loan and Bucks currency name.
local copy = OpeningFlow.LetterCopy()
assert(copy.Body:find(tostring(Shop.Run.OpeningLoan), 1, true) ~= nil, "letter shows OpeningLoan from config")
assert(copy.Body:find(Currency.Name, 1, true) ~= nil, "letter uses Currency.Name (Bucks)")
assert(copy.Body:find("Dec 26", 1, true) ~= nil, "letter mentions Dec 26 first payment")
assert(
	OpeningFlow.Timings.LetterAutoSeconds + OpeningFlow.Timings.SweepSeconds <= 15,
	"full unskipped intro stays well under 15 seconds"
)

-- First-time Solo flow: Menu -> Letter -> Sweep -> Done (marks IntroSeen).
do
	local state = OpeningFlow.New()
	assert(state.Stage == "Hidden", "starts hidden before snapshot")
	assert(
		OpeningFlow.SyncSnapshot(state, { Phase = "Start", IntroSeen = false }) == "Menu",
		"Start opens Menu"
	)
	local choice = assert(OpeningFlow.ChooseMode(state, "Solo"), "Solo choice valid")
	assert(choice.Action == "ShowLetter" and state.Stage == "Letter", "first Solo shows loan letter")
	assert(
		OpeningFlow.SyncSnapshot(state, { Phase = "Start", IntroSeen = false }) == "Letter",
		"stays on Letter"
	)
	assert(OpeningFlow.AdvanceLetter(state) and state.Stage == "Sweep", "letter advances to camera sweep")
	assert(
		OpeningFlow.SyncSnapshot(state, { Phase = "Start", IntroSeen = false }) == "Sweep",
		"stays on Sweep"
	)
	local done = assert(OpeningFlow.FinishSweep(state), "sweep finishes")
	assert(
		done.Mode == "Solo" and done.MarkIntroSeen == true and state.Stage == "Done",
		"marks IntroSeen and starts Solo"
	)
	assert(
		OpeningFlow.SyncSnapshot(state, { Phase = "Season", IntroSeen = true }) == "Hidden",
		"hides once Season starts"
	)
end

-- Skip from Letter and Skip from Sweep both finish cleanly and mark IntroSeen.
do
	local state = OpeningFlow.New()
	OpeningFlow.SyncSnapshot(state, { Phase = "Start", IntroSeen = false })
	OpeningFlow.ChooseMode(state, "Solo")
	local skipped = assert(OpeningFlow.Skip(state), "can skip directly from Letter")
	assert(
		skipped.Mode == "Solo" and skipped.MarkIntroSeen == true and state.Stage == "Done",
		"skip finishes"
	)

	local state2 = OpeningFlow.New()
	OpeningFlow.SyncSnapshot(state2, { Phase = "Start", IntroSeen = false })
	OpeningFlow.ChooseMode(state2, "Solo")
	OpeningFlow.AdvanceLetter(state2)
	local skipped2 = assert(OpeningFlow.Skip(state2), "can skip mid-sweep")
	assert(
		skipped2.Mode == "Solo" and skipped2.MarkIntroSeen == true and state2.Stage == "Done",
		"sweep skip finishes"
	)
end

-- Repeat Solo (IntroSeen == true) and Partner skip the loan letter immediately.
do
	local state = OpeningFlow.New()
	OpeningFlow.SyncSnapshot(state, { Phase = "Start", IntroSeen = true })
	local choice = assert(OpeningFlow.ChooseMode(state, "Solo"), "repeat Solo valid")
	assert(
		choice.Action == "StartNow" and choice.Mode == "Solo" and state.Stage == "Done",
		"repeat Solo skips letter"
	)

	local partnerState = OpeningFlow.New()
	OpeningFlow.SyncSnapshot(partnerState, { Phase = "Start", IntroSeen = false })
	local partnerChoice = assert(OpeningFlow.ChooseMode(partnerState, "Partner"), "Partner valid")
	assert(
		partnerChoice.Action == "StartNow"
			and partnerChoice.Mode == "Partner"
			and partnerState.Stage == "Done",
		"Partner skips solo letter"
	)
end

-- Resetting back to Start re-opens the menu cleanly; leaving Start mid-letter hides cleanly.
do
	local state = OpeningFlow.New()
	OpeningFlow.SyncSnapshot(state, { Phase = "Start", IntroSeen = false })
	OpeningFlow.ChooseMode(state, "Solo")
	assert(
		OpeningFlow.SyncSnapshot(state, { Phase = "Season", IntroSeen = false }) == "Hidden",
		"leaves Letter on Season"
	)
	assert(
		OpeningFlow.SyncSnapshot(state, { Phase = "Start", IntroSeen = false }) == "Menu",
		"re-opens Menu on reset"
	)
end

print("OpeningFlow: menu, solo letter, camera sweep, skip, repeat solo, partner, and phase sync passed")
