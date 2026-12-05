--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local SocialConfig = require(ReplicatedStorage.Contracts.SocialConfig)
local ClientState = require("./ClientState")
local Ui = require("./Ui")

type Action = "BuyProduct" | "BuyPass"
type Purchase = { Action: Action, Key: string, Id: number, Deadline: number }
type Checkout = { Pending: Purchase?, Refresh: { [TextButton]: () -> () } }

local productIds = Config.IndexIds(Config.DevProducts, function(offer)
	return offer.Id
end)
local passIds = Config.IndexIds(Config.Gamepasses, function(offer)
	return offer.Id
end)
local checkouts: { [ScreenGui]: Checkout } = {}

local ShopButton = {}

function ShopButton.IsAvailable(action: Action, key: string): boolean
	local product = action == "BuyProduct"
	local offer = if product then Config.DevProducts[key] else Config.Gamepasses[key]
	local index = if product then productIds else passIds
	return offer ~= nil and (index[offer.Id] == key or (offer.Id == 0 and RunService:IsStudio()))
end

local function ownsPass(key: string, data: ClientState.Snapshot): boolean
	local offer = Config.Gamepasses[key]
	return offer ~= nil
		and (
			data.entitlements[key] == true
			or (offer.ClassId ~= nil and data.ownedClasses[offer.ClassId] == true)
			or (offer.LiveryId ~= nil and data.ownedTrainLiveries[offer.LiveryId] == true)
		)
end

function ShopButton.PassPerk(key: string): string?
	if key == "StartingPassengerCar" then
		return "Permanent. Your crew starts with one extra Passenger Car (+4 seats) if anyone owns this pass."
	elseif key == "ArmoredCaboose" then
		return "Permanent. If anyone in the crew owns the pass, the starting caboose is armored (+2 seats, barricades and a turret). Both car passes can apply."
	elseif key == "DoubleOrnaments" then
		return string.format(
			"Permanent. Finished-run Ornaments go from ×1 to ×2, then multiply by the Group bonus (+%g%% if eligible).",
			SocialConfig.GroupOrnamentsBonus * 100
		)
	end
	return nil
end

local function refresh(checkout: Checkout)
	for _, update in checkout.Refresh do
		update()
	end
end

local purchaseFailures = {
	["Finish the open Roblox purchase first."] = true,
	["The Roblox purchase prompt could not open."] = true,
	["This purchase is currently unavailable."] = true,
	["Roblox gifting is unavailable for this account right now."] = true,
	["The shop needs a writable save."] = true,
	["You already own this item."] = true,
	["The Starter Pack is available once at the lodge after a completed run."] = true,
	["A ticket is available when you have an unopened past date at the lodge."] = true,
}

local function getCheckout(screen: Ui.Screen): Checkout
	local existing = checkouts[screen.Gui]
	if existing then
		return existing
	end
	local MarketplaceService = game:GetService("MarketplaceService")
	local checkout: Checkout = { Pending = nil, Refresh = {} }
	checkouts[screen.Gui] = checkout
	local player = Players.LocalPlayer
	local function clear()
		checkout.Pending = nil
		refresh(checkout)
	end
	local function cancelled(action: Action, id: number, bought: boolean)
		local pending = checkout.Pending
		if pending and pending.Action == action and pending.Id == id and not bought then
			clear()
		end
	end
	screen.Track(MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who, id, bought)
		if who == player then
			cancelled("BuyPass", id, bought)
		end
	end))
	screen.Track(MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, id, bought)
		if userId == player.UserId then
			cancelled("BuyProduct", id, bought)
		end
	end))
	screen.Track(Remotes.Get().ShopAction.OnClientEvent:Connect(function(payload)
		local pending = checkout.Pending
		if not pending then
			return
		end
		local granted = payload.kind == "ProductGranted"
			and pending.Action == "BuyProduct"
			and payload.key == pending.Key
		local rejected = payload.kind == "Message" and purchaseFailures[payload.text]
		if granted or rejected then
			clear()
		end
	end))
	screen.Track(ClientState.Changed:Connect(function()
		local pending = checkout.Pending
		if pending and pending.Action == "BuyPass" and ownsPass(pending.Key, ClientState.Get()) then
			clear()
		else
			refresh(checkout)
		end
	end))
	screen.Track(RunService.Heartbeat:Connect(function()
		local pending = checkout.Pending
		if pending and os.clock() >= pending.Deadline then
			clear()
		end
	end))
	screen.OnDestroy(function()
		table.clear(checkout.Refresh)
		checkouts[screen.Gui] = nil
	end)
	return checkout
end

function ShopButton.Create(
	screen: Ui.Screen,
	parent: Instance,
	action: Action,
	key: string,
	title: string?,
	bright: boolean?
): TextButton
	local offer = if action == "BuyProduct" then Config.DevProducts[key] else Config.Gamepasses[key]
	local available = ShopButton.IsAvailable(action, key)
	local checkout = getCheckout(screen)
	local function canBuy(data: ClientState.Snapshot): boolean
		return available
			and data.status == "Ready"
			and checkout.Pending == nil
			and (action == "BuyProduct" or not ownsPass(key, data))
	end
	local button = Ui.Button(parent, "", function()
		if not canBuy(ClientState.Get()) then
			return
		end
		checkout.Pending = {
			Action = action,
			Key = key,
			Id = offer.Id,
			Deadline = os.clock() + (if offer.Id == 0 then 8 else GameConfig.PurchasePromptTimeoutSec),
		}
		refresh(checkout)
		Remotes.Get().ShopAction:FireServer({ action = action, key = key })
	end, bright)
	local function update()
		local data = ClientState.Get()
		local pending = checkout.Pending
		local state = if action == "BuyPass" and ownsPass(key, data)
			then "Owned"
			elseif pending and pending.Key == key and pending.Action == action then "Pending"
			elseif not available or data.status ~= "Ready" then "Unavailable"
			else string.format("%d Robux", offer.Robux)
		local enabled = canBuy(data)
		button.Text = if title then title .. " · " .. state else state
		button.Interactable = enabled
		button.Selectable = enabled
		button.TextColor3 = if enabled then Ui.Color.Ink else Ui.Color.Muted
	end
	checkout.Refresh[button] = update
	button.Destroying:Once(function()
		checkout.Refresh[button] = nil
	end)
	update()
	return button
end

return table.freeze(ShopButton)
