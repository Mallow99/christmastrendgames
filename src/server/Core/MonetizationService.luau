--!strict

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local DevClock = require(ReplicatedStorage.Utils.DevClock)
local ClassConfig = require(ReplicatedStorage.Contracts.ClassConfig)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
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
type Prompt = { kind: "Product" | "Pass", id: number, expiresAt: number }

local MonetizationService = {}
local lastPrompt: { [Player]: number } = {}
local spending: { [Player]: boolean } = {}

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
	local productIds, duplicateProducts = Config.IndexIds(Config.DevProducts, function(offer)
		return offer.Id
	end)
	local passIds, duplicatePasses = Config.IndexIds(Config.Gamepasses, function(offer)
		return offer.Id
	end)
	for id in duplicateProducts do
		warn(`[North Pole Express] Duplicate developer product ID {id}; this ID is disabled.`)
	end
	for id in duplicatePasses do
		warn(`[North Pole Express] Duplicate gamepass ID {id}; this ID is disabled.`)
	end
	local isStudio = RunService:IsStudio()

	local function reply(player: Player, message: string)
		if player.Parent == Players then
			remote:FireClient(player, { kind = "Message", text = message })
		end
	end

	local prompts: { [Player]: Prompt } = {}
	local pendingReceipts: { [Player]: { [string]: string } } = {}
	local pendingPasses: { [Player]: { [string]: boolean } } = {}

	local function closePrompt(player: Player, kind: "Product" | "Pass", id: number)
		local active = prompts[player]
		if active and active.kind == kind and active.id == id then
			prompts[player] = nil
		end
	end

	local function finishReceiptNotice(player: Player, purchaseId: string)
		local pending = pendingReceipts[player]
		local key = pending and pending[purchaseId]
		if pending and key then
			pending[purchaseId] = nil
			if next(pending) == nil then
				pendingReceipts[player] = nil
			end
			if key == "WelcomePack" or key == "CalendarCatchup" then
				closePrompt(player, "Product", Config.DevProducts[key].Id)
			end
			if player.Parent == Players then
				remote:FireClient(player, { kind = "ProductGranted", key = key })
			end
		end
	end

	DataService.Saved:Connect(function(_userId: number, _stats: Types.LifetimeStats, player: Player)
		local pending = pendingReceipts[player]
		if pending then
			for purchaseId in pending do
				if
					DataService.HasSaved(player, function(snapshot)
						return snapshot.ProcessedReceipts[purchaseId] == true
					end)
				then
					finishReceiptNotice(player, purchaseId)
				end
			end
		end
	end)

	local function applyReceipt(
		player: Player,
		purchaseId: string,
		key: string,
		product: Config.Product
	): boolean
		local function saved(data: Types.Profile): boolean
			return data.ProcessedReceipts[purchaseId] == true
		end
		if DataService.HasSaved(player, saved) then
			finishReceiptNotice(player, purchaseId)
			return true
		end
		local current = DataService.Get(player)
		if not current then
			return false
		end
		if not current.ProcessedReceipts[purchaseId] then
			local edited = DataService.Edit(player, function(data)
				if key == "WelcomePack" then
					-- A late paid repeat receipt still receives the supplies. The fuel perk is permanent and never stacks.
					data.StarterPackBought = true
				elseif key == "CalendarCatchup" or key == "AdventEarly" then
					data.CalendarTickets += 1
				end
				data.Ornaments += product.Ornaments or 0
				data.DonatedRobux += product.DonationRobux or 0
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
			local pending = pendingReceipts[player]
			if not pending then
				pending = {}
				pendingReceipts[player] = pending
			end
			pending[purchaseId] = key
		end
		if not DataService.SaveUntil(player, saved) then
			return false
		end
		finishReceiptNotice(player, purchaseId)
		return true
	end

	local function grantPass(player: Player, key: string, pass: Config.Pass): boolean
		local current = DataService.Get(player)
		if current and current.Entitlements[key] then
			return true
		end
		local granted = DataService.Edit(player, function(data)
			PassEntitlement.Grant(data, key, pass)
			return true
		end)
		return granted
	end

	local function refreshOne(player: Player, key: string, pass: Config.Pass, retry: boolean)
		local current = DataService.Get(player)
		if
			not current
			or current.Entitlements[key]
			or passIds[pass.Id] ~= key
			or not DataService.IsWritable(player)
		then
			return
		end
		local ok, owns =
			pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.Id)
		if ok and owns then
			grantPass(player, key, pass)
		elseif not ok and retry then
			task.delay(GameConfig.PassLookupRetrySec, refreshOne, player, key, pass, false)
		end
	end

	-- The experience owner's save can carry passes granted by the /pass test command (it ran on live servers while
	-- creator commands were on before launch). Playtest: the owner started every run with the Armored Caboose turret
	-- without ever buying it. On a live server, the owner keeps only the passes Roblox says they own.
	local function isExperienceOwner(player: Player): boolean
		local ok, owner = pcall(function()
			if game.CreatorId == 0 then
				return false
			elseif game.CreatorType == Enum.CreatorType.User then
				return player.UserId == game.CreatorId
			end
			local info = game:GetService("GroupService"):GetGroupInfoAsync(game.CreatorId)
			return info.Owner ~= nil and info.Owner.Id == player.UserId
		end)
		return ok and owner == true
	end

	local function dropOwnerTestPasses(player: Player)
		if RunService:IsStudio() or not GameConfig.DropOwnerTestPasses or not isExperienceOwner(player) then
			return
		end
		local current = DataService.Get(player)
		if not current then
			return
		end
		local unowned: { string } = {}
		for key, pass in Config.Gamepasses do
			if current.Entitlements[key] and pass.Id > 0 then
				local ok, owns = pcall(
					MarketplaceService.UserOwnsGamePassAsync,
					MarketplaceService,
					player.UserId,
					pass.Id
				)
				if ok and not owns then
					table.insert(unowned, key)
				end
			end
		end
		if #unowned == 0 then
			return
		end
		DataService.Edit(player, function(data)
			for _, key in unowned do
				data.Entitlements[key] = nil
			end
			return true
		end)
		print(`[Monetization] dropped owner test passes not owned on Roblox: {table.concat(unowned, ", ")}`)
	end

	DataService.BecameWritable:Connect(function(player: Player)
		task.spawn(dropOwnerTestPasses, player)
		local pending = pendingPasses[player]
		if pending then
			for key in pending do
				if grantPass(player, key, Config.Gamepasses[key]) then
					pending[key] = nil
				end
			end
			if next(pending) == nil then
				pendingPasses[player] = nil
			end
		end
		for key, pass in Config.Gamepasses do
			refreshOne(player, key, pass, true)
		end
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, purchased)
		closePrompt(player, "Pass", id)
		local key = passIds[id]
		-- Roblox vouches for the final pass outcome on the server. Keep it until the profile is writable.
		if
			key
			and purchased
			and player.Parent == Players
			and not grantPass(player, key, Config.Gamepasses[key])
		then
			local pending = pendingPasses[player]
			if not pending then
				pending = {}
				pendingPasses[player] = pending
			end
			pending[key] = true
		end
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, id, purchased)
		local player = Players:GetPlayerByUserId(userId)
		if player then
			local key = productIds[id]
			-- Keep a contextual offer pending while Roblox delivers a successful purchase receipt.
			if purchased and (key == "WelcomePack" or key == "CalendarCatchup") then
				return
			end
			closePrompt(player, "Product", id)
		end
	end)

	MarketplaceService.ProcessReceipt = function(receipt: Receipt)
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		local key = productIds[receipt.ProductId]
		if not player or not key or receipt.PurchaseId == "" then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local product = Config.DevProducts[key]
		if not applyReceipt(player, receipt.PurchaseId, key, product) then
			return Enum.ProductPurchaseDecision.NotProcessedYet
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
		local profile = DataService.Get(player)
		if not profile then
			return
		end
		if key == "StarterPack" then
			reply(player, "This earlier starter offer has ended.")
			return
		elseif key == "WelcomePack" then
			if
				profile.StarterPackBought
				or profile.RunsCompleted < 1
				or player:GetAttribute("ExpressRunId") ~= nil
			then
				reply(player, "The Starter Pack is available once at the lodge after a completed run.")
				return
			end
		elseif key == "AdventEarly" then
			reply(player, "Use the holiday calendar for missed dates.")
			return
		elseif key == "CalendarCatchup" then
			local epochNow = DevClock.Epoch()
			local startAt = if profile.CalendarStartAt > 0
				then profile.CalendarStartAt
				else Config.Calendar.DayStart(epochNow)
			local schedule = Config.Calendar.ForStart(startAt)
			if
				epochNow >= schedule.CatchupSalesEnd
				or profile.CalendarTickets > 0
				or not Config.Calendar.HasMissedDay(profile.CalendarClaims, epochNow, startAt)
				or player:GetAttribute("ExpressRunId") ~= nil
			then
				reply(player, "A ticket is available when you have an unopened past date at the lodge.")
				return
			end
		end
		if pass and PassEntitlement.Has(profile, key, pass) then
			reply(player, "You already own this item.")
			return
		end
		if offer.Id == 0 and isStudio then
			if product then
				if
					applyReceipt(player, "Studio_" .. HttpService:GenerateGUID(false), key, product)
					and player.Parent == Players
				then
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
		local active = prompts[player]
		if active and os.clock() < active.expiresAt then
			reply(player, "Finish the open Roblox purchase first.")
			return
		end
		local prompting: Prompt = {
			kind = if product then "Product" else "Pass",
			id = offer.Id,
			expiresAt = os.clock() + GameConfig.PurchasePromptTimeoutSec,
		}
		prompts[player] = prompting
		local ok = if product
			then pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, offer.Id)
			else pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, player, offer.Id)
		if not ok then
			if prompts[player] == prompting then
				prompts[player] = nil
			end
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
		if action == "EquipTrainLivery" then
			if player:GetAttribute("ExpressRunId") ~= nil or not Config.TrainLiveries[key] then
				return
			end
			local ok, message = DataService.Edit(player, function(data)
				if not data.OwnedTrainLiveries[key] then
					return false, "Unlock this livery before equipping it."
				end
				data.SelectedTrainLivery = key
				return true
			end)
			reply(
				player,
				if ok
					then Config.TrainLiveries[key].Name .. " equipped."
					else message or "Livery unavailable."
			)
		elseif action == "SendGift" then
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
					local price = class.Ornaments
					if price == nil then
						return false, "Complete this class’s milestone to unlock it."
					end
					if data.Ornaments < price then
						return false, "You need more Ornaments."
					end
					data.Ornaments -= price
					data.OwnedClasses[key] = true
				end
				data.SelectedClass = key
				return true
			end)
			reply(
				player,
				if ok then class.DisplayName .. " equipped." else reason or "Class selection failed."
			)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastPrompt[player] = nil
		spending[player] = nil
		prompts[player] = nil
		pendingReceipts[player] = nil
		pendingPasses[player] = nil
	end)
end

return table.freeze(MonetizationService)
