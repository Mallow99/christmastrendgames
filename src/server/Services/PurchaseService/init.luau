--!strict

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Offers = require(ReplicatedStorage.Config.Offers)
local Tuning = require(ReplicatedStorage.Config.Tuning)

local Charges = require(script.Charges)
local PassOwnership = require(script.PassOwnership)
local ReceiptProcessor = require(script.ReceiptProcessor)

type DataService = {
	GetProfile: (self: any, player: Player) -> ReceiptProcessor.Profile?,
	Publish: (self: any, player: Player) -> (),
}

local PurchaseService = {
	Name = "PurchaseService",
	_dataService = nil :: DataService?,
	_passes = nil :: PassOwnership.Cache?,
	_receipts = nil :: ReceiptProcessor.Processor?,
	_connections = {} :: { RBXScriptConnection },
	_running = false,
}

type Service = typeof(PurchaseService)

function PurchaseService.Init(self: Service, systems: { [string]: any })
	self._dataService = assert(systems.DataService, "PurchaseService requires DataService")

	local passIdsByKey: { [string]: number } = {}
	local products: { [number]: ReceiptProcessor.ChargeGrant } = {}
	for _, offer in Offers do
		if offer.Kind == "Pass" then
			passIdsByKey[offer.Key] = offer.Id
		elseif offer.Id > 0 and offer.Id % 1 == 0 and offer.ChargeGrant then
			products[offer.Id] = offer.ChargeGrant
		end
	end

	self._passes = PassOwnership.new(passIdsByKey, function(player, passId)
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
	end, function(callback)
		task.spawn(callback)
	end)
	self._receipts = ReceiptProcessor.new(
		products,
		Tuning.Data.ReceiptTimeoutSeconds,
		Tuning.Data.SavePollSeconds,
		os.clock,
		function(seconds)
			task.wait(seconds)
		end
	)
end

function PurchaseService.Start(self: Service)
	local dataService = assert(self._dataService, "PurchaseService requires Init before Start")
	local passes = assert(self._passes, "Pass ownership cache did not initialize")
	local receipts = assert(self._receipts, "Receipt processor did not initialize")
	self._running = true

	-- This callback remains available for outstanding purchases while storefront prompts are disabled.
	MarketplaceService.ProcessReceipt = function(receipt)
		if not self._running then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		if not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		local saved, addedCharges = receipts:Process({
			ProductId = receipt.ProductId,
			PurchaseId = receipt.PurchaseId,
		}, function()
			if self._running and player.Parent == Players then
				return dataService:GetProfile(player), true
			end
			return nil, false
		end)
		if addedCharges then
			dataService:Publish(player)
		end
		return if saved
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end

	table.insert(
		self._connections,
		Players.PlayerAdded:Connect(function(player)
			passes:AddPlayer(player)
		end)
	)
	table.insert(
		self._connections,
		Players.PlayerRemoving:Connect(function(player)
			passes:RemovePlayer(player)
		end)
	)
	table.insert(
		self._connections,
		MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId)
			passes:PromptFinished(player, passId)
		end)
	)

	for _, player in Players:GetPlayers() do
		passes:AddPlayer(player)
	end
end

function PurchaseService.Destroy(self: Service)
	self._running = false
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
	if self._passes then
		self._passes:Clear()
	end
end

function PurchaseService.OwnsPass(self: Service, player: Player, offerKey: string): (boolean, boolean)
	local passes = self._passes
	if not passes then
		return false, false
	end
	return passes:OwnsPass(player, offerKey)
end

function PurchaseService.GetCharges(self: Service, player: Player, chargeKey: string): number
	local dataService = self._dataService
	local profile = if dataService then dataService:GetProfile(player) else nil
	return if profile then Charges.Get(profile.Data, chargeKey) else 0
end

-- Applies to the same draft as a server-validated payout so the two changes can be committed together.
function PurchaseService.ConsumeCharge(data: Charges.Data, chargeKey: string): boolean
	return Charges.Consume(data, chargeKey)
end

return PurchaseService
