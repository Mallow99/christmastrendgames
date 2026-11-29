--!strict

local Build = require("../src/shared/Config/Build")
local Logger = require("../src/server/Services/AnalyticsService/Logger")

assert(Build.GetVersion(27, false) == "place:27", "live analytics must use the published place version")
assert(Build.GetVersion(27, true) == "studio:dev", "Studio must use the source tag")
assert(Build.GetVersion(0, false) == "unpublished:dev", "unpublished sessions must use the source tag")

local player = { Name = "TestPlayer" }
local buildVersion = Build.GetVersion(27, false)
local stepCalls = 0
local eventValues = {}
local transport: Logger.Transport<typeof(player)> = {
	LogOnboardingFunnelStepEvent = function(actualPlayer, index, name, fields)
		stepCalls += 1
		assert(actualPlayer == player and index == 1 and name == "Spawn ready", "wrong funnel arguments")
		assert(
			fields.CustomField01 == "place:27" and fields.BuildVersion == nil,
			"wrong funnel custom fields"
		)
	end,
	LogCustomEvent = function(actualPlayer, name, value, fields)
		table.insert(eventValues, value)
		assert(actualPlayer == player and name == "Rush started", "wrong custom event arguments")
		assert(fields.CustomField01 == "place:27" and fields.BuildVersion == nil, "wrong event custom fields")
	end,
}

local analytics = Logger.New(transport, "CustomField01", buildVersion)
assert(analytics.BuildVersion == buildVersion, "wrong analytics build version")
assert(analytics:Step(player, 1, "Spawn ready"), "valid step should reach the adapter")
assert(analytics:Event(player, "Rush started"), "count event should reach the adapter")
assert(analytics:Event(player, "Rush started", 0), "zero-valued event should reach the adapter")
assert(analytics:Event(player, "Rush started", 4.5), "fractional value should reach the adapter")
assert(not analytics:Step(player, 0, "Spawn ready"), "zero is outside Roblox's funnel step range")
assert(not analytics:Step(player, 101, "Spawn ready"), "101 is outside Roblox's funnel step range")
assert(not analytics:Step(player, 1.5, "Spawn ready"), "funnel steps must be integers")
assert(not analytics:Step(player, 1, ""), "funnel step names must be present")
assert(not analytics:Event(player, ""), "event names must be present")
assert(not analytics:Event(player, "Rush started", math.huge), "event values must be finite")
assert(not analytics:Event(player, "Rush started", 0 / 0), "event values must not be NaN")
assert(stepCalls == 1 and #eventValues == 3, "invalid calls must not reach the transport")
assert(
	eventValues[1] == 1 and eventValues[2] == 0 and eventValues[3] == 4.5,
	"wrong default or explicit values"
)

local offline = Logger.New(nil, "CustomField01", Build.GetVersion(0, true))
assert(offline.BuildVersion == "studio:dev", "offline metadata must use the source tag")
assert(not offline:Step(player, 1, "Spawn ready"), "an offline step should report that it was skipped")
assert(not offline:Event(player, "Rush started"), "an offline event should report that it was skipped")

local failingTransport: Logger.Transport<typeof(player)> = {
	LogOnboardingFunnelStepEvent = function()
		error("simulated analytics failure")
	end,
	LogCustomEvent = function()
		error("simulated analytics failure")
	end,
}
local failing = Logger.New(failingTransport, "CustomField01", buildVersion)
assert(not failing:Step(player, 1, "Spawn ready"), "adapter step failure must not throw")
assert(not failing:Event(player, "Rush started"), "adapter event failure must not throw")

print("Analytics adapter, build version, and failure handling passed")
