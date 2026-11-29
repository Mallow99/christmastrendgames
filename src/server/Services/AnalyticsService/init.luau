--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RobloxAnalytics = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")

local Build = require(ReplicatedStorage.Config.Build)
local Logger = require(script.Logger)

local isStudio = RunService:IsStudio()
local placeVersion = game.PlaceVersion
local transport: Logger.Transport<Player>? = nil
if not isStudio and placeVersion > 0 then
	transport = {
		LogOnboardingFunnelStepEvent = function(player, index, name, fields)
			RobloxAnalytics:LogOnboardingFunnelStepEvent(player, index, name, fields)
		end,
		LogCustomEvent = function(player, name, value, fields)
			RobloxAnalytics:LogCustomEvent(player, name, value, fields)
		end,
	}
end

return Logger.New(
	transport,
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Build.GetVersion(placeVersion, isStudio)
)
