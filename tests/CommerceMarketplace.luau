--!strict

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Charges = require("../src/server/Services/PurchaseService/Charges")
local PassOwnership = require("../src/server/Services/PurchaseService/PassOwnership")
local ReceiptProcessor = require("../src/server/Services/PurchaseService/ReceiptProcessor")
local FeatureFlags = require("../src/shared/Config/FeatureFlags")
local Offers = require("../src/shared/Config/Offers")
local Tuning = require("../src/shared/Config/Tuning")

local passId = 101
local productId = 202
local userId = 303

type Listener = (...any) -> ()
type Connection = { Disconnect: () -> () }
type Signal = {
	Listener: Listener?,
	Connect: (Signal, Listener) -> Connection,
	Fire: (Signal, ...any) -> (),
}

local function event(): Signal
	return {
		Connect = function(self: Signal, listener: Listener)
			assert(not self.Listener, "This check expects a single subscriber")
			self.Listener = listener
			return {
				Disconnect = function()
					self.Listener = nil
				end,
			}
		end,
		Fire = function(self: Signal, ...: any)
			local listener = self.Listener
			if listener then
				listener(...)
			end
		end,
	}
end

local function loadModule(path: string, environment: { [string]: any }): any
	return luau.load(fs.readFile(path), { debugName = path, environment = environment })()
end

local playerAdded, playerRemoving = event(), event()
local passPromptFinished, productPromptFinished = event(), event()
local player: { Parent: any, UserId: number } = { Parent = nil, UserId = userId }
local players = {
	PlayerAdded = playerAdded,
	PlayerRemoving = playerRemoving,
	GetPlayers = function()
		return { player }
	end,
	GetPlayerByUserId = function(_self, id: number)
		return if id == userId then player else nil
	end,
}
player.Parent = players

local ownershipChecks = 0
local platformOwns = false
local productInfo: { [string]: any }? = {}
local priceChecks = 0
local onClient = true
local marketplace = {
	PromptGamePassPurchaseFinished = passPromptFinished,
	PromptProductPurchaseFinished = productPromptFinished,
	UserOwnsGamePassAsync = function(_self, id: number, pass: number)
		assert(id == userId and pass == passId, "Only the configured pass should reach MarketplaceService")
		ownershipChecks += 1
		return platformOwns
	end,
	GetProductInfoAsync = function(_self, id: number, kind: string)
		priceChecks += 1
		assert(
			kind == (if id == passId then "GamePass" else "Product"),
			"Price queried with the wrong InfoType"
		)
		assert(productInfo, "Simulated price lookup error")
		return productInfo
	end,
	ProcessReceipt = nil :: (({ [string]: any }) -> string)?,
}

local configuredOffers = {}
local passOffer: Offers.Offer? = nil
local productOffer: Offers.Offer? = nil
for _, offer in Offers do
	assert(offer.Id == 0, "Shipping offer IDs must be placeholders")
	local configured = table.clone(offer)
	if offer.Key == "DoubleCash" then
		configured.Id = passId
		passOffer = configured
	elseif offer.Key == "ExtraTips" then
		configured.Id = productId
		productOffer = configured
	end
	table.insert(configuredOffers, configured)
end
assert(passOffer and productOffer, "Missing configured test offers")
assert(not FeatureFlags.StorePurchases, "Storefront prompts are disabled for code-only B3")

-- Analytics fake: records PurchaseConfirmed values and can be made to fail.
local confirmations: { number } = {}
local analyticsFails = false
local analytics = {
	Event = function(_self, subject, name: string, value: number?)
		assert(subject == player, "Analytics reports the buying player")
		if analyticsFails then
			error("Simulated analytics failure")
		end
		if name == "PurchaseConfirmed" then
			table.insert(confirmations, value or -1)
		end
		return true
	end,
}
local function indexOf(key: string): number
	for index, offer in Offers do
		if offer.Key == key then
			return index
		end
	end
	error(`no offer {key}`)
end

local modules: { [string]: any } = {
	AnalyticsService = analytics,
	Charges = Charges,
	PassOwnership = PassOwnership,
	ReceiptProcessor = ReceiptProcessor,
	Offers = configuredOffers,
	Tuning = Tuning,
	FeatureFlags = FeatureFlags,
}
local services: { [string]: any } = {
	MarketplaceService = marketplace,
	Players = players,
	ReplicatedStorage = { Config = { Offers = "Offers", Tuning = "Tuning", FeatureFlags = "FeatureFlags" } },
	RunService = {
		IsClient = function()
			return onClient
		end,
	},
}
local game = {
	GetService = function(_self, key: string)
		return services[key]
	end,
}
local enum = {
	InfoType = { GamePass = "GamePass", Product = "Product" },
	ProductPurchaseDecision = { PurchaseGranted = "PurchaseGranted", NotProcessedYet = "NotProcessedYet" },
}

local profile = {
	Data = { Charges = {} :: { [string]: number }, Receipts = {} :: { [string]: boolean } },
	LastSavedData = { Charges = {} :: { [string]: number }, Receipts = {} :: { [string]: boolean } },
	IsActive = function()
		return true
	end,
}
local saveRequests = 0
local publications = 0
function profile:Save()
	saveRequests += 1
end
local service = loadModule("src/server/Services/PurchaseService/init.luau", {
	game = game,
	Enum = enum,
	script = {
		Charges = "Charges",
		PassOwnership = "PassOwnership",
		ReceiptProcessor = "ReceiptProcessor",
		Parent = { AnalyticsService = "AnalyticsService" },
	},
	require = function(name)
		return modules[name]
	end,
	task = {
		spawn = function(callback)
			callback()
		end,
		wait = function()
			assert(saveRequests == 1, "The adapter should request a save before waiting for persistence")
			profile.LastSavedData = {
				Charges = table.clone(profile.Data.Charges),
				Receipts = table.clone(profile.Data.Receipts),
			}
		end,
	},
})
service:Init({
	DataService = {
		GetProfile = function()
			return profile
		end,
		Publish = function()
			publications += 1
		end,
	},
})
service:Start()
local processReceipt = marketplace.ProcessReceipt
assert(processReceipt, "Start must install the server receipt handler with the store disabled")

local owned, known = service:OwnsPass(player, passOffer.Key)
assert(
	not owned and known and ownershipChecks == 1,
	"An existing player gets one platform pass check on start"
)
local placeholderOwned, placeholderKnown = service:OwnsPass(player, "AutoWrap")
assert(
	not placeholderOwned and placeholderKnown and ownershipChecks == 1,
	"Unconfigured passes remain dormant"
)
passPromptFinished:Fire(player, passId, false)
assert(
	not service:OwnsPass(player, passOffer.Key) and ownershipChecks == 2,
	"A cancelled pass prompt rechecks"
)
passPromptFinished:Fire(player, passId, true)
assert(#confirmations == 0, "A prompt that claims a purchase the platform doesn't confirm is not reported")
platformOwns = true
passPromptFinished:Fire(player, passId, true)
assert(
	service:OwnsPass(player, passOffer.Key) and ownershipChecks == 4,
	"A bought pass requires a platform check"
)
assert(
	#confirmations == 1 and confirmations[1] == indexOf("DoubleCash"),
	"A verified pass purchase is reported once, valued by its offer position"
)
passPromptFinished:Fire(player, passId, true)
assert(#confirmations == 1, "A repeated prompt for an owned pass is not reported again")

productPromptFinished:Fire(userId, productId, false)
productPromptFinished:Fire(userId, productId, true)
assert(
	saveRequests == 0 and service:GetCharges(player, productOffer.Key) == 0,
	"Prompt results cannot grant products"
)
assert(
	processReceipt({ PlayerId = userId, ProductId = 0, PurchaseId = "zero" }) == "NotProcessedYet",
	"An unconfigured product cannot be fulfilled"
)
assert(
	processReceipt({ PlayerId = 999, ProductId = productId, PurchaseId = "absent" }) == "NotProcessedYet",
	"An absent player leaves the receipt pending"
)
local receipt = { PlayerId = userId, ProductId = productId, PurchaseId = "test-receipt" }
assert(processReceipt(receipt) == "PurchaseGranted", "Only a durable known receipt grants the product")
assert(
	#confirmations == 2 and confirmations[2] == indexOf("ExtraTips"),
	"A durable new receipt is reported once, valued by its offer position"
)
assert(
	profile.LastSavedData.Receipts["test-receipt"] == true,
	"Grant acknowledgement requires a saved marker"
)
assert(
	service:GetCharges(player, productOffer.Key) == Tuning.Commerce.TipCharges,
	"The offer grants its configured bundle"
)
assert(processReceipt(receipt) == "PurchaseGranted", "A replay acknowledges the saved receipt")
assert(saveRequests == 1 and publications == 1, "A replay cannot save or publish a second grant")
assert(#confirmations == 2, "A replay is never reported")

-- Analytics failing never touches the grant
analyticsFails = true
saveRequests = 0
local second = { PlayerId = userId, ProductId = productId, PurchaseId = "test-receipt-2" }
assert(processReceipt(second) == "PurchaseGranted", "The grant stands when analytics fails")
assert(
	service:GetCharges(player, productOffer.Key) == Tuning.Commerce.TipCharges * 2,
	"and the charges are added"
)
analyticsFails = false

service:Destroy()
assert(processReceipt(receipt) == "NotProcessedYet", "The callback defers during shutdown")
assert(
	not passPromptFinished.Listener and not playerAdded.Listener and not playerRemoving.Listener,
	"Destroy clears subscriptions"
)

local offerPrice = loadModule("src/shared/Utils/OfferPrice.luau", { game = game, Enum = enum })
assert(not offerPrice(Offers[1]) and priceChecks == 0, "Placeholder IDs avoid price lookup")
onClient = false
assert(not offerPrice(passOffer) and priceChecks == 0, "Server lookups cannot display a player's price")
onClient = true
productInfo = { PriceInRobux = 47 }
assert(offerPrice(passOffer) == 47, "A pass uses its platform price")
productInfo = { PriceInRobux = 23 }
assert(offerPrice(productOffer) == 23, "A product uses its platform price")
productInfo = { PriceInRobux = 47, IsForSale = false }
assert(not offerPrice(passOffer), "An off-sale item has no displayed price")
productInfo = {}
assert(not offerPrice(productOffer), "A missing price has no displayed fallback")
productInfo = nil
assert(not offerPrice(productOffer), "A failed lookup has no displayed fallback")

print("Commerce marketplace checks passed")
