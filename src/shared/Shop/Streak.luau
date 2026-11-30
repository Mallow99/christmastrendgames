--!strict
-- The daily streak (Config/Shop.Streak). Pure: the loop keeps the streak on the run (Shop/Run) and passes the
-- current Unix time.

export type Streak = { Day: number, Count: number }

local Streak = {}

-- The day number for a Unix time, with days turning at local midnight (UTC + offsetHours).
function Streak.DayOf(unix: number, offsetHours: number): number
	return math.floor((unix + offsetHours * 3600) / 86400)
end

-- Claims today's reward if it hasn't been claimed: a visit the day after the last claim continues the streak,
-- anything later starts it over. Changes `streak` in place. Returns the reward (0 if already claimed today).
function Streak.Claim(streak: Streak, today: number, rewards: { number }): number
	if streak.Day >= today or #rewards == 0 then
		return 0
	end
	streak.Count = if streak.Day == today - 1 then streak.Count + 1 else 1
	streak.Day = today
	return rewards[(streak.Count - 1) % #rewards + 1]
end

-- The local calendar date (month, day, year) for a Unix time, with the same offset as DayOf.
function Streak.DateOf(unix: number, offsetHours: number): (number, number, number)
	local date = os.date("!*t", math.floor(unix + offsetHours * 3600)) :: any
	return date.month, date.day, date.year
end

return table.freeze(Streak)
