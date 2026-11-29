--!strict

local FeatureFlags = require("../Config/FeatureFlags")
local Tuning = require("../Config/Tuning")

local EventWindow = {}

function EventWindow.IsOpen(enabled: boolean, startsAt: number, endsAt: number, now: number): boolean
	return enabled and startsAt <= now and now < endsAt
end

function EventWindow.IsHolidayOpen(now: number?): boolean
	return EventWindow.IsOpen(FeatureFlags.Holiday, Tuning.EVENT_START, Tuning.EVENT_END, now or os.time())
end

return table.freeze(EventWindow)
