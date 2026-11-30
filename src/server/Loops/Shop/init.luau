--!strict
-- Live wiring for the walkable shop loop. The logic lives in Loop.luau, which tests drive with a fake world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Analytics = require(ServerScriptService.Services.AnalyticsService)
local EventWindow = require(ReplicatedStorage.Utils.EventWindow)
local FeatureFlags = require(ReplicatedStorage.Config.FeatureFlags)
local Tuning = require(ReplicatedStorage.Config.Tuning)
local Loop = require(script.Loop)
local World = require(script.World)

local random = Random.new()

return Loop.Create({
	Shared = {
		Floor = require(ReplicatedStorage.Shop.Floor),
		Stock = require(ReplicatedStorage.GiftShop.Stock),
		Store = require(ReplicatedStorage.Config.Store),
		Shop = require(ReplicatedStorage.Config.Shop),
		Save = require(ReplicatedStorage.Shop.Save),
		Recipes = require(ReplicatedStorage.Config.Recipes),
		Materials = require(ReplicatedStorage.Config.Materials),
		Customers = require(ReplicatedStorage.Shop.Customers),
		Rating = require(ReplicatedStorage.GiftShop.Rating),
		Orders = require(ReplicatedStorage.Shop.Orders),
		Staff = require(ReplicatedStorage.Shop.Staff),
		Run = require(ReplicatedStorage.Shop.Run),
		Lines = require(ReplicatedStorage.Shop.Lines),
		Year = require(ReplicatedStorage.GiftShop.Year),
		Streak = require(ReplicatedStorage.Shop.Streak),
	},
	World = World,
	Analytics = Analytics,
	Now = os.clock,
	Holiday = {
		Now = os.time,
		IsOpen = EventWindow.IsHolidayOpen,
		EndsAt = Tuning.EVENT_END,
		PreviewDecor = FeatureFlags.HolidayDecor,
		StudioPreviewSeconds = Tuning.HolidayPreviewSeconds,
	},
	Schedule = function(seconds, callback)
		task.delay(seconds, callback)
	end,
	Random = function()
		return random:NextNumber()
	end,
	IsStudio = function()
		return RunService:IsStudio()
	end,
})
