--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lifecycle = require(ReplicatedStorage.Lifecycle)

local controllers: { Lifecycle.System } = {
	require(script.Parent.Controllers.UIController),
	require(script.Parent.Controllers.GiftShopController),
	require(script.Parent.Controllers.HolidayController),
	require(script.Parent.Controllers.SoundController),
}

return controllers
