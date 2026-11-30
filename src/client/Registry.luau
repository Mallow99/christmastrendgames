--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lifecycle = require(ReplicatedStorage.Lifecycle)

local controllers: { Lifecycle.System } = {
	require(script.Parent.Controllers.UIController),
	require(script.Parent.Controllers.ShopController),
	require(script.Parent.Controllers.ComputerController),
	require(script.Parent.Controllers.RunController),
	require(script.Parent.Controllers.OpeningController),
	require(script.Parent.Controllers.SoundController),
	require(script.Parent.Controllers.HolidayController),
	require(script.Parent.Controllers.GuideController),
	require(script.Parent.Controllers.WalkerController),
}

return controllers
