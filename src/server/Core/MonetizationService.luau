--!strict

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ClassConfig = require(ReplicatedStorage.Contracts.ClassConfig)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local CodeService = require("./CodeService")
local DataService = require("./DataService")
local GiftService = require("./GiftService")
local PassEntitlement = require("./PassEntitlement")
local GroupBonusService = require("./GroupBonusService")
local RateLimiter = require("./RateLimiter")
local QuestService = require("./QuestService")
local RunBridge = require("./RunBridge")

type Receipt = { PlayerId: number, ProductId: number, PurchaseId: string }

local MonetizationService = {}
local lastPrompt: { [Player]: number } = {}
local spending: { [Player]: boolean } = {}

local function idsFor<T>(offers: { [string]: T }, getId: (T) -> number, category: string): { [number]: string }
	local index: { [number]: string } = {}
	local duplicates: { [number]: boolean } = {}
	for key, offer in offers do
		local id = getId(offer)
		if id > 0 and id < math.huge and id % 1 == 0 then
			if index[id] or duplicates[id] then
				warn(
					`[North Pole Express] Duplicate {category} ID {id}; prompts and grants for this ID are disabled.`
				)
				index[id] = nil
				duplicates[id] = true
			else
				index[id] = key
			end
		end
	end
	return index
end

local function applyReceipt(player: Player, purchaseId: string, product: Config.Product): boolean
	local function saved(data: Types.Profile): boolean
		return data.ProcessedReceipts[purchaseId] == true
	end
	if DataService.HasSaved(player, saved) then
		return true
	end
	local current = DataService.Get(player)
	if not current then
		return false
	end
	if not current.ProcessedReceipts[purchaseId] then
		local edited = DataService.Edit(player, function(data)
			data.Ornaments += product.Ornaments or 0
			data.ReviveTokens += product.Revives or 0
			data.ExtraCarCredits += product.Cars or 0
			if product.GiftPass then
				data.GiftCredits[product.GiftPass] = (data.GiftCredits[product.GiftPass] or 0) + 1
			end
			data.ProcessedReceipts[purchaseId] = true
			return true
		end)
		if not edited then
			return false
		end
	end
	return DataService.SaveUntil(player, saved)
end

local function spendCredit(
	player: Player,
	field: Types.Credit,
	perform: (Player) -> (boolean, string?)
): (boolean, string?)
	if spending[player] or player:GetAttribute("ExpressRunId") == nil then
		return false, "This action requires an active run."
	end
	spending[player] = true
	local attemptId = HttpService:GenerateGUID(false)
	local used, reason = DataService.Edit(player, function(data)
		if data[field] < 1 then
			return false,
				if field == "ReviveTokens" then "You have no revive tokens." else "You have no car credits."
		end
		data[field] -= 1
		data.PendingCreditUses[attemptId] = field
		return true
	end)
	if not used then
		spending[player] = nil
		return false, reason
	end
	local ok, applied, failure = pcall(perform, player)
	DataService.ResolveCredit(player, attemptId, ok and applied == true)
	spending[player] = nil
	return ok and applied == true, if ok then failure else "The train could not use this credit."
end

function MonetizationService.Start()
	local remote = Remotes.Get().ShopAction
	local allow = RateLimiter.New(8, 4)
	local productIds = idsFor(Config.DevProducts, function(offer)
		return offer.Id
	end, "developer product")
	local passIds = idsFor(Config.Gamepasses, function(offer)
		return offer.Id
	end, "gamepass")
	local isStudio = RunService:IsStudio()

	local function reply(player: Player, message: string)
		if player.Parent == Players then
			remote:FireClient(player, { kind = "Message", text = message })
		end
	end

	local function refreshOne(player: Player, key: string, pass: Config.Pass)
		if passIds[pass.Id] ~= key or not DataService.IsWritable(player) then
			return
		end
		local ok, owns =
			pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.Id)
		local current = DataService.Get(player)
		if ok and owns and current and not current.Entitlements[key] then
			DataService.Edit(player, function(data)
				PassEntitlement.Grant(data, key, pass)
				return true
			end)
		end
	end

	DataService.Loaded:Connect(function(player: Player)
		for key, pass in Config.Gamepasses do
			refreshOne(player, key, pass)
		end
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, purchased)
		local key = passIds[id]
		if key and purchased then
			refreshOne(player, key, Config.Gamepasses[key])
		end
	end)

	MarketplaceService.ProcessReceipt = function(receipt: Receipt)
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		local key = productIds[receipt.ProductId]
		if not player or not key or receipt.PurchaseId == "" then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local product = Config.DevProducts[key]
		if not applyReceipt(player, receipt.PurchaseId, product) then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if player.Parent == Players then
			remote:FireClient(player, { kind = "ProductGranted", key = key })
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local function prompt(player: Player, key: string, product: Config.Product?, pass: Config.Pass?)
		if not DataService.IsWritable(player) then
			reply(player, "The shop needs a writable save.")
			return
		end
		local now = os.clock()
		if now - (lastPrompt[player] or -math.huge) < 2 then
			return
		end
		lastPrompt[player] = now
		local offer = product or pass
		if not offer then
			return
		end
		if product and product.GiftPass and not GiftService.CanSend(player) then
			reply(player, "Roblox gifting is unavailable for this account right now.")
			return
		end
		if not DataService.IsWritable(player) then
			reply(player, "The shop needs a writable save.")
			return
		end
		if pass then
			local current = DataService.Get(player)
			if current and PassEntitlement.Has(current, key, pass) then
				reply(player, "You already own this item.")
				return
			end
		end
		if offer.Id == 0 and isStudio then
			if product then
				if
					applyReceipt(player, "Studio_" .. HttpService:GenerateGUID(false), product)
					and player.Parent == Players
				then
					remote:FireClient(player, { kind = "ProductGranted", key = key })
					reply(player, "Studio test purchase granted.")
				end
			elseif pass then
				local ok, reason = DataService.Edit(player, function(data)
					PassEntitlement.Grant(data, key, pass)
					return true
				end)
				reply(
					player,
					if ok then "Studio test pass granted." else reason or "The pass is unavailable."
				)
			end
			return
		end
		local index = if product then productIds else passIds
		if index[offer.Id] ~= key then
			reply(player, "This purchase is currently unavailable.")
			return
		end
		local ok = if product
			then pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, offer.Id)
			else pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, player, offer.Id)
		if not ok then
			reply(player, "The Roblox purchase prompt could not open.")
		end
	end

	remote.OnServerEvent:Connect(function(player, request)
		if not allow(player) or type(request) ~= "table" then
			return
		end
		local action, key = request.action, request.key
		if action == "Sync" then
			DataService.Publish(player)
			return
		elseif action == "RefreshGroup" then
			local hasBonus = GroupBonusService.Refresh(player)
			reply(
				player,
				if hasBonus
					then "Frost Aura and group earnings bonus active."
					else "Group membership could not be verified yet."
			)
			return
		elseif action == "UseRevive" then
			local ok, reason = spendCredit(player, "ReviveTokens", RunBridge.RevivePlayer)
			if ok and player.Parent == Players then
				remote:FireClient(player, { kind = "Revived" })
			end
			reply(player, if ok then "Revive used." else reason or "Revive unavailable.")
			return
		elseif action == "UseExtraCar" then
			local ok, reason = spendCredit(player, "ExtraCarCredits", RunBridge.AttachExtraCar)
			reply(player, if ok then "Extra passenger car attached." else reason or "Car unavailable.")
			return
		elseif action == "OnboardingSeen" then
			DataService.Edit(player, function(data)
				data.OnboardingSeen = true
				return true
			end)
			return
		end
		if type(key) ~= "string" or #key > 48 then
			return
		end
		if action == "SendGift" then
			local _, message = GiftService.Send(player, key, request.recipient)
			reply(player, message or "Gift sending is unavailable.")
		elseif action == "RedeemCode" then
			local _, message = CodeService.Redeem(player, key)
			reply(player, message or "This code is unavailable.")
		elseif action == "BuyHolidayOffer" then
			local _, message = CodeService.Purchase(player, key)
			reply(player, message or "This holiday offer is unavailable.")
		elseif action == "ClaimQuest" then
			local _, message = QuestService.Claim(player, key)
			reply(player, message or "This quest reward is unavailable.")
		elseif action == "BuyProduct" then
			prompt(player, key, Config.DevProducts[key], nil)
		elseif action == "BuyPass" then
			prompt(player, key, nil, Config.Gamepasses[key])
		elseif (action == "UnlockClass" or action == "EquipClass") and ClassConfig.ById[key] then
			if player:GetAttribute("ExpressRunId") ~= nil then
				reply(player, "Change your class at the lodge.")
				return
			end
			local class = ClassConfig.ById[key]
			local ok, reason = DataService.Edit(player, function(data)
				if not data.OwnedClasses[key] then
					if action == "EquipClass" then
						return false, "Unlock this class before equipping it."
					end
					if data.Ornaments < class.Ornaments then
						return false, "You need more Ornaments."
					end
					data.Ornaments -= class.Ornaments
					data.OwnedClasses[key] = true
				end
				data.SelectedClass = key
				return true
			end)
			reply(player, if ok then class.Name .. " equipped." else reason or "Class selection failed.")
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastPrompt[player] = nil
		spending[player] = nil
	end)
end

return table.freeze(MonetizationService)
