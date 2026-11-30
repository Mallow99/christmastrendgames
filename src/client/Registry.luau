--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lifecycle = require(ReplicatedStorage.Lifecycle)

local controllers: { Lifecycle.System } = {
	require(script.Parent.Controllers.UIController),
	require(script.Parent.Controllers.ShopController),
	require(script.Parent.Controllers.ComputerController),
	require(script.Parent.Controllers.RunController),
	require(script.Parent.Controllers.OpeningController),
	-- Off with the fixed-counter loop (Nov 29): GiftShopController, HolidayController and SoundController read
	-- the GiftShop snapshot. Holiday and sound come back once the walkable shop publishes those blocks.
}

return controllers
