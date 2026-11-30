--!strict
-- Pure state machine and copy for the walkable shop's opening start screen and skippable solo
-- loan-letter cutscene (docs/BIBLE.md §4). Keeping transitions pure lets Lune verify every path
-- (Solo first run, Solo repeat, Partner, Skip from Letter, Skip from Sweep, phase exit) without Studio.

local Currency = require("../Config/Currency")
local Shop = require("../Config/Shop")

export type Stage = "Hidden" | "Menu" | "Letter" | "Sweep" | "Done"
export type Mode = "Solo" | "Partner"

export type State = {
	Stage: Stage,
	PendingMode: Mode?,
	IntroSeen: boolean,
}

export type ChoiceResult = {
	Action: "ShowLetter" | "StartNow",
	Mode: Mode,
}

export type CompletionResult = {
	Mode: Mode,
	MarkIntroSeen: boolean,
}

export type LetterCopy = {
	Heading: string,
	Body: string,
	Footer: string,
}

local OpeningFlow = {}

-- Short, skippable beats so watching the full intro still leaves 50+ seconds for the 60 s first-sale bar.
OpeningFlow.Timings = table.freeze({
	LetterAutoSeconds = 6.0,
	SweepSeconds = 2.5,
})

function OpeningFlow.New(): State
	return {
		Stage = "Hidden",
		PendingMode = nil,
		IntroSeen = false,
	}
end

function OpeningFlow.LetterCopy(): LetterCopy
	local loan = Shop.Run.OpeningLoan
	local currency = Currency.Name
	return {
		Heading = "Holly Lane Bank · Opening Notice",
		Body = `Your great-aunt's gift shop on Holly Lane is yours. It needs work. The bank has lent you {loan} {currency} to open. First payment due Dec 26.`,
		Footer = "Walk inside, grab paper and ribbon from the walls, and wrap your first customer's gift.",
	}
end

function OpeningFlow.SyncSnapshot(state: State, runView: any?): Stage
	if type(runView) ~= "table" or runView.Phase ~= "Start" then
		state.PendingMode = nil
		state.Stage = "Hidden"
		return state.Stage
	end
	state.IntroSeen = runView.IntroSeen == true
	if state.Stage == "Hidden" or state.Stage == "Done" then
		state.PendingMode = nil
		state.Stage = "Menu"
	end
	return state.Stage
end

function OpeningFlow.ChooseMode(state: State, mode: Mode): ChoiceResult?
	if state.Stage ~= "Menu" then
		return nil
	end
	if mode ~= "Solo" and mode ~= "Partner" then
		return nil
	end
	if mode == "Solo" and not state.IntroSeen then
		state.Stage = "Letter"
		state.PendingMode = "Solo"
		return { Action = "ShowLetter", Mode = "Solo" }
	end
	state.Stage = "Done"
	state.PendingMode = nil
	return { Action = "StartNow", Mode = mode }
end

function OpeningFlow.AdvanceLetter(state: State): boolean
	if state.Stage ~= "Letter" then
		return false
	end
	state.Stage = "Sweep"
	return true
end

function OpeningFlow.FinishSweep(state: State): CompletionResult?
	if state.Stage ~= "Sweep" then
		return nil
	end
	local mode: Mode = state.PendingMode or "Solo"
	local mark = not state.IntroSeen
	state.Stage = "Done"
	state.PendingMode = nil
	return { Mode = mode, MarkIntroSeen = mark }
end

function OpeningFlow.Skip(state: State): CompletionResult?
	if state.Stage ~= "Letter" and state.Stage ~= "Sweep" then
		return nil
	end
	local mode: Mode = state.PendingMode or "Solo"
	local mark = not state.IntroSeen
	state.Stage = "Done"
	state.PendingMode = nil
	return { Mode = mode, MarkIntroSeen = mark }
end

return table.freeze(OpeningFlow)
