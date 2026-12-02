--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")

local productIds = Config.IndexIds(Config.DevProducts, function(offer)
	return offer.Id
end)
local passIds = Config.IndexIds(Config.Gamepasses, function(offer)
	return offer.Id
end)

local ShopButton = {}

function ShopButton.IsAvailable(action: "BuyProduct" | "BuyPass", key: string): boolean
	local product = action == "BuyProduct"
	local offer = if product then Config.DevProducts[key] else Config.Gamepasses[key]
	local index = if product then productIds else passIds
	return offer ~= nil and (index[offer.Id] == key or (offer.Id == 0 and RunService:IsStudio()))
end

function ShopButton.Create(
	parent: Instance,
	action: "BuyProduct" | "BuyPass",
	key: string,
	title: string?,
	bright: boolean?
): TextButton
	local product = action == "BuyProduct"
	local offer = if product then Config.DevProducts[key] else Config.Gamepasses[key]
	local configured = ShopButton.IsAvailable(action, key)
	local ready = configured and ClientState.Get().status == "Ready"
	local price = if configured then string.format("%d Robux", offer.Robux) else "Robux unavailable"
	local text = if title then title .. " · " .. price else price
	return Ui.Button(parent, text, function()
		Remotes.Get().ShopAction:FireServer({ action = action, key = key })
	end, bright, ready == true)
end

return table.freeze(ShopButton)
