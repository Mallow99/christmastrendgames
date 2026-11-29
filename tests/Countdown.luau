--!strict
-- H3 countdown text: unit boundaries, closed or finished windows, and the limited-ticket wording.

local Countdown = require("../src/shared/Utils/Countdown")
local Tuning = require("../src/shared/Config/Tuning")

local cases: { { number | string } } = {
	{ 0, "0s" },
	{ -5, "0s" },
	{ 9.9, "9s" },
	{ 59, "59s" },
	{ 60, "1m 00s" },
	{ 754, "12m 34s" },
	{ 3599, "59m 59s" },
	{ 3600, "1h 00m" },
	{ 3600 * 7 + 5 * 60, "7h 05m" },
	{ 86399, "23h 59m" },
	{ 86400, "1d 0h" },
	{ 86400 * 15 + 3600 * 23 + 59, "15d 23h" },
}
for _, case in cases do
	local seconds, expected = case[1] :: number, case[2] :: string
	local got = Countdown.Format(seconds)
	assert(got == expected, `Format({seconds}) should be {expected}, got {got}`)
end

local endsAt = Tuning.EVENT_END
local open = { Open = true, EndsAt = endsAt }
assert(Countdown.Label(nil, 0, nil) == nil, "no Holiday block, no badge")
assert(
	Countdown.Label({ Open = false, EndsAt = endsAt }, endsAt - 100, nil) == nil,
	"closed window, no badge"
)
assert(Countdown.Label(open, endsAt, nil) == nil, "nothing shows once the event has ended")
assert(Countdown.Label(open, endsAt + 10, "Sleigh Parcel") == nil, "even on a stale limited ticket")
assert(
	Countdown.Label(open, endsAt - 86400 * 2 - 3600, nil) == "Holiday event · ends in 2d 1h",
	"event badge while the window is open"
)
assert(
	Countdown.Label(open, endsAt - 90, "Sleigh Parcel") == "Limited · Sleigh Parcel · ends in 1m 30s",
	"limited ticket wording"
)

-- Dec 19 at midnight Central to Jan 3 at 11:59 PM leaves 15 days, 23 hours and 59 minutes
local atOpen = Countdown.Label(open, Tuning.EVENT_START, nil)
assert(atOpen == "Holiday event · ends in 15d 23h", `opening-day text, got {atOpen}`)

print("Countdown: units, closed and finished windows, limited-ticket wording passed")
