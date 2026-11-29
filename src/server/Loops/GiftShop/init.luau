--!strict
-- Live wiring for the Gift Shop loop. The logic lives in Loop.luau, which tests drive with fakes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Analytics = require(ServerScriptService.Services.AnalyticsService)
local EventWindow = require(ReplicatedStorage.Utils.EventWindow)
local Loop = require(script.Loop)
local World = require(script.World)

return Loop.Create({
	Shared = {
		Orders = require(ReplicatedStorage.GiftShop.Orders),
		Payout = require(ReplicatedStorage.GiftShop.Payout),
		Progress = require(ReplicatedStorage.GiftShop.Progress),
		Recipes = require(ReplicatedStorage.Config.Recipes),
		Materials = require(ReplicatedStorage.Config.Materials),
		Fixtures = require(ReplicatedStorage.Config.Fixtures),
		Funnel = require(ReplicatedStorage.Config.Funnel),
		Tuning = require(ReplicatedStorage.Config.Tuning),
		Rush = require(ReplicatedStorage.GiftShop.Rush),
		FeatureFlags = require(ReplicatedStorage.Config.FeatureFlags),
		Cosmetics = require(ReplicatedStorage.GiftShop.Cosmetics),
		CosmeticsConfig = require(ReplicatedStorage.Config.Cosmetics),
		Offers = require(ReplicatedStorage.Config.Offers),
		Stock = require(ReplicatedStorage.GiftShop.Stock),
		Store = require(ReplicatedStorage.Config.Store),
		Rating = require(ReplicatedStorage.GiftShop.Rating),
		Year = require(ReplicatedStorage.GiftShop.Year),
	},
	Analytics = Analytics,
	World = World,
	IsHolidayOpen = function()
		return EventWindow.IsHolidayOpen()
	end,
	Now = os.clock,
	Schedule = function(seconds, callback)
		task.delay(seconds, callback)
	end,
	IsStudio = function()
		return RunService:IsStudio()
	end,
})
