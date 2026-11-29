--!strict
-- Drives the real Gift Shop loop through the production loop Runtime with a fake profile store, world,
-- analytics and purchase service: the first session, wrong and repeated wraps, the Stock Rack gate, the
-- funnel, rejoin, boosted payouts with an Extra Tips charge, and payload validation.

local Loop = require("../src/server/Loops/GiftShop/Loop")
local Runtime = require("../src/server/Services/LoopService/Runtime")

local Shared = {
	Orders = require("../src/shared/GiftShop/Orders"),
	Payout = require("../src/shared/GiftShop/Payout"),
	Progress = require("../src/shared/GiftShop/Progress"),
	Recipes = require("../src/shared/Config/Recipes"),
	Materials = require("../src/shared/Config/Materials"),
	Fixtures = require("../src/shared/Config/Fixtures"),
	Funnel = require("../src/shared/Config/Funnel"),
	Tuning = require("../src/shared/Config/Tuning"),
	Rush = require("../src/shared/GiftShop/Rush"),
	FeatureFlags = require("../src/shared/Config/FeatureFlags"),
	Cosmetics = require("../src/shared/GiftShop/Cosmetics"),
	CosmeticsConfig = require("../src/shared/Config/Cosmetics"),
	Offers = require("../src/shared/Config/Offers"),
	Stock = require("../src/shared/GiftShop/Stock"),
	Store = require("../src/shared/Config/Store"),
	Rating = require("../src/shared/GiftShop/Rating"),
	Year = require("../src/shared/GiftShop/Year"),
}
local Funnel = Shared.Funnel
local Recipes = Shared.Recipes

type Profile = { Data: Runtime.ProfileData }

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, entry in value do
		copy[key] = deepCopy(entry)
	end
	return copy
end

local alice: Player = { Name = "Alice", UserId = 1 } :: any
local profiles: { [Player]: Profile } = {}
local snapshots: { [Player]: Runtime.Snapshot? } = {}
local steps: { [number]: number } = {}
local events: { [string]: number } = {}
local status: { [string]: any } = {}
local shown: { [string]: number } = {}
local mounts, unmounts = 0, 0
local ownedPasses: { [string]: boolean } = {}
local now = 0

local function loadProfile(player: Player, data: Runtime.ProfileData)
	profiles[player] = { Data = data }
end

local data: Runtime.DataService = {
	GetProfile = function(_, player)
		return profiles[player]
	end,
	GetData = function(_, player)
		local profile = profiles[player]
		return if profile then profile.Data else nil
	end,
	AddCoins = function(_, player, amount)
		profiles[player].Data.Coins += amount
		return true, nil
	end,
	TrySpendCoins = function(_, player, amount)
		local profileData = profiles[player].Data
		if profileData.Coins < amount then
			return false, "InsufficientCoins"
		end
		profileData.Coins -= amount
		return true, nil
	end,
	Update = function(_, player, edit)
		local profile = profiles[player]
		local draft = deepCopy(profile.Data)
		local ok, reason = edit(draft)
		if ok then
			profile.Data = draft
		end
		return ok, reason
	end,
}

local definition = Loop.Create({
	Shared = Shared,
	Analytics = {
		Step = function(_, _player, index, name)
			assert(Funnel.Names[index] == name, "funnel step name matches its index")
			steps[index] = (steps[index] or 0) + 1
			return true
		end,
		Event = function(_, _player, name)
			events[name] = (events[name] or 0) + 1
			return true
		end,
	},
	World = {
		Mount = function(_player)
			mounts += 1
			return "Shop1"
		end,
		Unmount = function(_player)
			unmounts += 1
		end,
		ShowFixture = function(_player, key)
			shown[key] = (shown[key] or 0) + 1
		end,
		ClearFixtures = function() end,
		SetDecor = function() end,
		SetStatus = function(_player, values)
			for key, value in values do
				status[key] = value
			end
		end,
	},
	IsHolidayOpen = function()
		return false
	end,
	Now = function()
		return now
	end,
	Schedule = function() end,
	IsStudio = function()
		return false
	end,
})

local runtime = Runtime.new(definition, data, function(player, snapshot)
	snapshots[player] = snapshot
end, function()
	return now
end)
runtime:Start({
	DataService = data,
	PurchaseService = {
		OwnsPass = function(_, _player, key)
			return ownedPasses[key] == true, true
		end,
		ConsumeCharge = function(draft, key)
			local count = draft.Charges[key] or 0
			if count < 1 then
				return false
			end
			draft.Charges[key] = count - 1
			return true
		end,
	},
})

local function send(action: string, payload: unknown?)
	now += 1 -- stay clear of the per-player request limit
	runtime:Receive(alice, action, payload)
end
local function view(): { [string]: any }
	return assert(snapshots[alice], "expected a snapshot") :: any
end
local function coins(): number
	return profiles[alice].Data.Coins
end
local function wrapCurrent(): number
	local order = assert(view().Order, "expected an order")
	local recipe = Recipes.ByKey[order.Recipe]
	send("Wrap", { OrderId = order.Id, Paper = recipe.Paper, Ribbon = recipe.Ribbon })
	return order.Id
end

-- Fresh player
loadProfile(alice, { Version = 1, Coins = 0, Charges = {}, Receipts = {}, Loops = {} })
runtime:RefreshPlayer(alice)
local first = view()
assert(mounts == 1 and first.Plot == "Shop1", "the shop is mounted on join")
assert(first.Order.Id == 1 and first.Order.Recipe == "BoxedToy" and first.Order.TutorialStep == 1, "order 1")
assert(
	status.StoreUnlocked == false and status.StoreAllowed == true and status.RushActive == false,
	"HUD status"
)
assert(steps[Funnel.SpawnReady] == 1 and steps[Funnel.FirstTicket] == 1, "spawn and first ticket logged")
assert(
	first.NextFixture.Key == "StockRack" and first.NextFixture.Cost == 40,
	"the next fixture's price shows"
)

-- Wrong paper: the ticket stays, nothing is paid, the wrong field is flagged
send("Wrap", { OrderId = 1, Paper = "PinePlaid", Ribbon = "GoldStar" })
assert(coins() == 0 and view().Order.Id == 1, "a wrong wrap pays nothing and keeps the ticket")
assert(view().Feedback.Paper == false and view().Feedback.Ribbon == true, "the wrong field is flagged")

-- Correct wrap pays base once; repeated taps on the same order pay nothing
wrapCurrent()
send("Wrap", { OrderId = 1, Paper = "Cranberry", Ribbon = "GoldStar" })
send("Wrap", { OrderId = 1, Paper = "Cranberry", Ribbon = "GoldStar" })
assert(coins() == 20 and view().Payout.Amount == 20 and view().Payout.OrderId == 1, "order 1 pays 20 once")
assert(
	view().Order.Id == 2 and view().Order.Recipe == "CookieTin" and view().Feedback == nil,
	"one new ticket"
)

-- Order 2, then the counter waits for the Stock Rack
send("Selected")
wrapCurrent()
assert(coins() == 40 and view().Order == nil and view().WaitingFor == "StockRack", "waits for the Rack at 40")
assert(steps[Funnel.FirstSelection] == 1 and steps[Funnel.FirstWrap] == 1, "selection and wrap logged once")
assert(steps[Funnel.FirstPayout] == 1 and steps[Funnel.SecondPayout] == 1, "payouts logged once")

-- Only the next fixture on the ladder can be bought
send("BuyFixture", "WrappingBench")
assert(coins() == 40 and shown.WrappingBench == nil, "can't skip the ladder")
send("BuyFixture", "StockRack")
send("BuyFixture", "StockRack")
assert(coins() == 0 and shown.StockRack == 1, "the Rack costs 40 once and appears once")
assert(status.StoreUnlocked == true and steps[Funnel.StockRack] == 1, "the store unlocks with the Rack")
assert(view().Order.Id == 3 and view().Order.Recipe == "OversizedTeddy", "the teddy is order 3")

-- The teddy pays 25 and is auto-mastered
wrapCurrent()
local mastery = Shared.Tuning.Showcase.MasteryDeliveries
assert(coins() == 25 and profiles[alice].Data.Loops.GiftShop.Mastery.OversizedTeddy == mastery, "teddy")
assert(steps[Funnel.Teddy] == 1 and steps[Funnel.AfterTeddy] == nil, "teddy logged")
send("Selected")
assert(steps[Funnel.AfterTeddy] == 1 and steps[Funnel.FirstSelection] == 1, "choosing after the teddy counts")
send("StoreOpened")
send("StoreOpened")
assert(steps[Funnel.StoreOpened] == 1, "store opened logged once")
assert(view().Order.Recipe == "SledKit", "Sled Kit's first appearance follows the teddy")

-- Not enough Coins for the Bench: nothing changes
send("BuyFixture", "WrappingBench")
assert(coins() == 25 and shown.WrappingBench == nil, "no purchase without the Coins")

-- Rejoin: the same save gives the same ticket, the Rack reappears and Rejoined is logged
runtime:RemovePlayer(alice)
assert(unmounts == 1 and snapshots[alice] == nil, "leaving unmounts and clears the client view")
loadProfile(alice, deepCopy(profiles[alice].Data))
runtime:RefreshPlayer(alice)
assert(view().Order.Id == 4 and view().Order.Recipe == "SledKit", "rejoin restores the next ticket")
assert(shown.StockRack == 2 and steps[Funnel.Rejoined] == 1 and steps[Funnel.SpawnReady] == 1, "rejoin")

-- Boosts: 2x Cash, Master Wrapper, New Season and one Extra Tips charge on a 25 order pay 73
ownedPasses.DoubleCash = true
ownedPasses.MasterWrapper = true
local profileData = profiles[alice].Data
profileData.Charges.ExtraTips = 2
profileData.Loops.GiftShop.NewSeason = true
local before = coins()
wrapCurrent()
assert(coins() - before == 73 and profileData ~= profiles[alice].Data, "stacked payout")
assert(profiles[alice].Data.Charges.ExtraTips == 1, "exactly one charge used")
assert(view().Payout.Tip == Shared.Tuning.Commerce.TipBonus, "the tip shows in the payout")

-- Malformed requests are dropped by validation
local beforeBad = coins()
local current = view().Order
for _, payload in
	{
		{ OrderId = current.Id, Paper = "GoldStar", Ribbon = "GoldStar" },
		{ OrderId = current.Id + 0.5, Paper = "PinePlaid", Ribbon = "GoldStar" },
		{ OrderId = "1", Paper = "PinePlaid", Ribbon = "GoldStar" },
		"Wrap",
	} :: { any }
do
	send("Wrap", payload)
end
send("BuyFixture", 7)
send("Selected", "extra")
assert(coins() == beforeBad and view().Order.Id == current.Id, "invalid payloads change nothing")

for index, count in steps do
	assert(count == 1, `funnel step {index} logged {count} times`)
end
runtime:Stop()
print(
	"Gift Shop loop: first session, Rack gate, wrong and repeated wraps, funnel, rejoin and 73-Coin stack passed"
)
