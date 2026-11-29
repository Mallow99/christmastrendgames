--!strict

local EventWindow = require("../src/shared/Utils/EventWindow")
local FeatureFlags = require("../src/shared/Config/FeatureFlags")
local Tuning = require("../src/shared/Config/Tuning")

local startTime, endTime = Tuning.EVENT_START, Tuning.EVENT_END
for _, case in
	{
		{ startTime - 1, false },
		{ startTime, true },
		{ endTime - 1, true },
		{ endTime, false },
		{ endTime + 1, false },
	}
do
	local when = case[1] :: number
	local expected = case[2] :: boolean
	assert(EventWindow.IsOpen(true, startTime, endTime, when) == expected, "enabled holiday boundary")
	assert(not EventWindow.IsOpen(false, startTime, endTime, when), "disabled release flag")
	assert(
		EventWindow.IsHolidayOpen(when) == (expected and FeatureFlags.Holiday),
		"shipping config uses window"
	)
end
print("Holiday flag and all five window boundaries passed")
