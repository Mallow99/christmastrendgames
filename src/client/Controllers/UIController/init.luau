--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local config = ReplicatedStorage:WaitForChild("Config")
local utils = ReplicatedStorage:WaitForChild("Utils")
config:WaitForChild("Currency")
config:WaitForChild("FeatureFlags")
config:WaitForChild("Offers")
config:WaitForChild("Tuning")
config:WaitForChild("Theme")
utils:WaitForChild("FormatCoins")
utils:WaitForChild("HudLayout")
utils:WaitForChild("OfferPrice")

local FeatureFlags = require(ReplicatedStorage.Config.FeatureFlags)
local Lifecycle = require(ReplicatedStorage.Lifecycle)
local Offers = require(ReplicatedStorage.Config.Offers)
local Tuning = require(ReplicatedStorage.Config.Tuning)
local HudLayout = require(ReplicatedStorage.Utils.HudLayout)
local formatCoins = require(ReplicatedStorage.Utils.FormatCoins)
local getOfferPrice = require(ReplicatedStorage.Utils.OfferPrice)

local HudView = require(script.HudView)
local canOpenStore = require(script.StoreAvailability)

local mounted: HudView.View? = nil
local connections: { RBXScriptConnection } = {}
local priceLookups: { [string]: thread } = {}

local function storeIsAvailable(player: Player): boolean
	return canOpenStore(
		player:GetAttribute("DataReady"),
		player:GetAttribute("StoreUnlocked"),
		player:GetAttribute("StoreAllowed"),
		player:GetAttribute("RushActive")
	) and HudLayout.CanOpenModal(player:GetAttribute(HudLayout.ModalAttribute), "Store")
end

local function applyStoreState(player: Player, view: HudView.View, available: boolean, open: boolean)
	view.StorePanel.Visible = open
	view.StoreButton.Visible = available and not open
	-- Other client controllers can observe this without reaching into the store panel.
	view.Gui:SetAttribute("StoreOpen", open)
	if open then
		if player:GetAttribute(HudLayout.ModalAttribute) ~= "Store" then
			player:SetAttribute(HudLayout.ModalAttribute, "Store")
		end
	elseif player:GetAttribute(HudLayout.ModalAttribute) == "Store" then
		player:SetAttribute(HudLayout.ModalAttribute, "")
	end
end

local function loadPrices(view: HudView.View)
	for _, card in view.Cards do
		local key = card.Offer.Key
		if card.Offer.Id > 0 and not card.PriceLoaded and not priceLookups[key] then
			card.Price.Text = "Loading price…"
			priceLookups[key] = task.defer(function()
				local price = getOfferPrice(card.Offer)
				if mounted ~= view then
					return
				end
				priceLookups[key] = nil
				card.PriceLoaded = price ~= nil
				card.Price.Text = if price ~= nil then `{price} Robux` else "Price unavailable"
			end)
		end
	end
end

local function previewOffers(allOffers: { Offers.Offer }): { Offers.Offer }
	local active: { Offers.Offer } = {}
	for _, offer in allOffers do
		if offer.WalkableActive == true then
			table.insert(active, offer)
		end
	end
	return if #active > 0 then active else allOffers
end

local function start(_self: any)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local view =
		HudView.create(previewOffers(Offers), FeatureFlags.StorePurchases, Tuning.Counter.MinTouchPixels)
	mounted = view

	local watchedAttributes = {
		DataReady = true,
		Coins = true,
		StoreUnlocked = true,
		StoreAllowed = true,
		RushActive = true,
		[HudLayout.ModalAttribute] = true,
	}
	for _, card in view.Cards do
		if card.Charges then
			watchedAttributes[card.Charges.AttributeName] = true
		end
	end

	local function refresh()
		local dataReady = player:GetAttribute("DataReady") == true
		local coins = player:GetAttribute("Coins")
		view.Balance.Text = if dataReady and type(coins) == "number" then formatCoins(coins) else "—"

		for _, card in view.Cards do
			local display = card.Charges
			if display then
				local count = player:GetAttribute(display.AttributeName)
				display.Label.Text = if dataReady and type(count) == "number"
					then string.format("Charges left: %.0f", count)
					else "Charges left: —"
			end
		end

		local available = storeIsAvailable(player)
		local activeModal = player:GetAttribute(HudLayout.ModalAttribute)
		local keepOpen = available and view.StorePanel.Visible and activeModal == "Store"
		applyStoreState(player, view, available, keepOpen)
	end

	for attribute in watchedAttributes do
		table.insert(connections, player:GetAttributeChangedSignal(attribute):Connect(refresh))
	end
	table.insert(
		connections,
		view.StoreButton.Activated:Connect(function()
			if storeIsAvailable(player) and not view.StorePanel.Visible then
				applyStoreState(player, view, true, true)
				loadPrices(view)
			end
		end)
	)
	table.insert(
		connections,
		view.CloseButton.Activated:Connect(function()
			applyStoreState(player, view, storeIsAvailable(player), false)
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed or not view.StorePanel.Visible then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
				applyStoreState(player, view, storeIsAvailable(player), false)
			end
		end)
	)

	refresh()
	view.Gui.Parent = playerGui
end

local function destroy(_self: any)
	local view = mounted
	mounted = nil
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, lookup in priceLookups do
		task.cancel(lookup)
	end
	table.clear(priceLookups)
	if view then
		local player = Players.LocalPlayer
		if player then
			applyStoreState(player, view, false, false)
		end
		view.Gui:Destroy()
	end
end

local UIController: Lifecycle.System = {
	Name = "UIController",
	Start = start,
	Destroy = destroy,
}

return UIController
