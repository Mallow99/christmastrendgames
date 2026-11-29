--!strict
-- Personal 60-second Rush (docs/DESIGN.md): a fixed six-ticket set, base pay only, a one-time first-clear
-- reward, the Silver Bow at six of six, and a personal best per set. Every award is applied in the same
-- save transaction as the handoff that earned it, so a disconnect never loses one and none can repeat.
-- Pure: no Roblox services.

local Recipes = require("../Config/Recipes")
local Tuning = require("../Config/Tuning")

export type Run = {
	SetId: string,
	-- 1-based ticket being served; greater than the set size once every ticket is delivered.
	Index: number,
	StartedAt: number,
	EndsAt: number,
	Correct: number,
	-- Seconds from the start to the last correct handoff (the tie-break).
	Seconds: number,
}
export type Best = { Correct: number, Seconds: number }
export type Record = {
	Best: { [string]: Best },
	FirstClear: boolean,
	SilverBow: boolean,
}
export type Awards = {
	FirstClearCoins: number,
	SilverBow: boolean,
	NewBest: boolean,
}

local Rush = {}

function Rush.Tickets(): { string }
	return Tuning.Rush.Tickets
end

-- After the teddy and the Stock Rack (docs/DESIGN.md).
function Rush.IsUnlocked(save: any): boolean
	return save.Fixtures.StockRack == true and save.Seen[Recipes.Showpiece] == true
end

function Rush.Start(now: number): Run
	return {
		SetId = Tuning.Rush.SetId,
		Index = 1,
		StartedAt = now,
		EndsAt = now + Tuning.Rush.DurationSeconds,
		Correct = 0,
		Seconds = 0,
	}
end

function Rush.Recipe(run: Run): string?
	return Rush.Tickets()[run.Index]
end

-- A handoff counts only before the server deadline and while tickets remain.
function Rush.Accepts(run: Run, now: number): boolean
	return now < run.EndsAt and run.Index <= #Rush.Tickets()
end

function Rush.IsBetter(candidate: Best, current: Best?): boolean
	if not current then
		return candidate.Correct > 0
	end
	return candidate.Correct > current.Correct
		or (candidate.Correct == current.Correct and candidate.Seconds < current.Seconds)
end

-- Normalizes the saved Rush record in place.
function Rush.EnsureRecord(raw: any): Record
	local record: { [string]: any } = if type(raw) == "table" then raw else {}
	local best: { [string]: Best } = {}
	if type(record.Best) == "table" then
		for setId, entry in record.Best do
			if
				type(setId) == "string"
				and type(entry) == "table"
				and type(entry.Correct) == "number"
				and type(entry.Seconds) == "number"
			then
				best[setId] = { Correct = entry.Correct, Seconds = entry.Seconds }
			end
		end
	end
	record.Best = best
	record.FirstClear = record.FirstClear == true
	record.SilverBow = record.SilverBow == true
	return record :: any
end

-- Applies a correct handoff to a copy of the run and to the saved record; returns the new run and awards.
function Rush.RecordCorrect(run: Run, record: Record, now: number): (Run, Awards)
	local nextRun = table.clone(run)
	nextRun.Correct += 1
	nextRun.Index += 1
	nextRun.Seconds = now - run.StartedAt

	local awards: Awards = { FirstClearCoins = 0, SilverBow = false, NewBest = false }
	if nextRun.Correct >= Tuning.Rush.FirstClearCorrect and not record.FirstClear then
		record.FirstClear = true
		awards.FirstClearCoins = Tuning.Rush.FirstClearCoins
	end
	if nextRun.Correct >= #Rush.Tickets() and not record.SilverBow then
		record.SilverBow = true
		awards.SilverBow = true
	end
	local candidate: Best = { Correct = nextRun.Correct, Seconds = nextRun.Seconds }
	if Rush.IsBetter(candidate, record.Best[run.SetId]) then
		record.Best[run.SetId] = candidate
		awards.NewBest = true
	end
	return nextRun, awards
end

return table.freeze(Rush)
