--!strict
-- Fuzz test for "zero crashes, zero lost saves": thousands of random, stale, out-of-order and malformed requests
-- through the real loop with every feature flag on, time passing at random, passes and the holiday window
-- flipping, and players leaving and rejoining. After every step it checks invariants:
--   no handler throws; Coins stay whole and never negative; the order count never goes backwards; a shown
--   order is always the next one by count; payouts are counted once; the save is already normalized; and a
--   rejoin gives back exactly what was saved.
-- Deterministic per seed, so a failure prints the seed and step to replay.

local Harness = require("./support/GiftShopHarness")
local Progress = require("../src/shared/GiftShop/Progress")
local Recipes = require("../src/shared/Config/Recipes")
local Fixtures = require("../src/shared/Config/Fixtures")
local Materials = require("../src/shared/Config/Materials")
local CosmeticsConfig = require("../src/shared/Config/Cosmetics")
local Offers = require("../src/shared/Config/Offers")

local SEEDS = { 11, 23, 37, 41, 59 }
local ECONOMY_SEEDS = { 71, 83 } -- the same game with the store economy on (docs/TYCOON.md)
local YEAR_SEEDS = { 97 } -- with the in-game year on too: Tax Days, off-seasons, bankruptcies
local STEPS = 2500

-- Stable text for any value (sorted keys), to compare saves
local function canon(value: any): string
	if type(value) ~= "table" then
		return if type(value) == "string" then string.format("%q", value) else tostring(value)
	end
	local keys = {}
	for key in value do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local parts = {}
	for _, key in keys do
		table.insert(parts, `{tostring(key)}={canon(value[key])}`)
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

local recipeKeys, materialKeys, fixtureKeys, cosmeticItems, offerKeys = {}, {}, {}, {}, {}
for _, recipe in Recipes.List or {} do
	table.insert(recipeKeys, recipe.Key)
end
if #recipeKeys == 0 then
	for key in Recipes.ByKey do
		table.insert(recipeKeys, key)
	end
	table.sort(recipeKeys)
end
for key in Materials.ByKey do
	table.insert(materialKeys, key)
end
table.sort(materialKeys)
for _, fixture in Fixtures.Ladder do
	table.insert(fixtureKeys, fixture.Key)
end
for _, item in CosmeticsConfig.Items do
	table.insert(cosmeticItems, item)
end
for _, offer in Offers do
	table.insert(offerKeys, offer.Key)
end

local garbage: { any } = {
	"x",
	"",
	0,
	-1,
	1e309,
	0 / 0,
	true,
	{},
	{ 1, 2, 3 },
	{ OrderId = "1" },
	{ OrderId = -5, Paper = 1, Ribbon = {} },
	{ Ticket = 0 / 0 },
	{ Revision = 1.5 },
	{ Slot = 5, Key = true },
	{ Recipe = "Nope", Paper = "Nope", Ribbon = "Nope" },
	{ Command = "AddCoins", Amount = 999999 },
	string.rep("A", 300),
}

local rejoins = 0
local events: { [string]: number } = {}

local function run(seed: number, economy: boolean?, inYears: boolean?)
	local state = seed
	local function random(): number
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
	local function pick<T>(list: { T }): T
		return list[math.floor(random() * #list) + 1]
	end

	local h = Harness.new({
		Flags = {
			Rush = true,
			Apprentice = true,
			NewSeason = true,
			ShowcasePicker = true,
			StorePurchases = true,
			StoreEconomy = economy == true,
			TycoonYear = inYears == true,
		},
	})
	h.Join()
	local lastOrders = 0
	local lastPayoutSeq = 0
	local lastWrap: any = nil
	local step = 0

	local function fail(message: string)
		error(`fuzz seed {seed}, step {step}: {message}`, 0)
	end
	local function check()
		local coins = h.Coins()
		if coins < 0 or coins % 1 ~= 0 then
			fail(`Coins went bad: {coins}`)
		end
		local view = h.View()
		local save = h.Save()
		if save then
			if save.Orders < lastOrders then
				fail(`order count went backwards: {lastOrders} -> {save.Orders}`)
			end
			lastOrders = save.Orders
			local copy = Harness.DeepCopy(save)
			if canon(Progress.Ensure(copy)) ~= canon(save) then
				fail("the saved Gift Shop data isn't normalized")
			end
			if view.Order and view.Order.Id ~= save.Orders + 1 then
				fail(`shown order {view.Order.Id} isn't the next one ({save.Orders + 1})`)
			end
		end
		local payout = view.Payout
		local seq = if payout then payout.Seq else 0
		if seq < lastPayoutSeq then
			fail("payout sequence went backwards")
		end
		lastPayoutSeq = seq
	end

	local function wrapPayload(correct: boolean): any
		local order = h.View().Order
		if not order then
			return nil
		end
		local recipe = Recipes.ByKey[order.Recipe]
		if correct then
			return { OrderId = order.Id, Paper = recipe.Paper, Ribbon = recipe.Ribbon }
		end
		return { OrderId = order.Id, Paper = pick(materialKeys), Ribbon = pick(materialKeys) }
	end

	for index = 1, STEPS do
		step = index
		local roll = random()
		local ok, problem = pcall(function()
			if roll < 0.28 then
				h.Advance(0.5 + random())
				local payload = wrapPayload(true)
				if payload then
					h.Send("Wrap", payload)
					lastWrap = payload
				end
			elseif roll < 0.30 and lastWrap and h.View().Order and h.View().Order.Id ~= lastWrap.OrderId then
				-- A stale tap: an earlier ticket's ID arriving late, with colours that happen to match the
				-- ticket now showing. It must never pay.
				h.Advance(1.5)
				local current = Recipes.ByKey[h.View().Order.Recipe]
				local coins, seq = h.Coins(), (h.View().Payout or { Seq = 0 }).Seq
				h.Send("Wrap", { OrderId = lastWrap.OrderId, Paper = current.Paper, Ribbon = current.Ribbon })
				if h.Coins() ~= coins or (h.View().Payout or { Seq = 0 }).Seq ~= seq then
					fail(`a stale wrap for order {lastWrap.OrderId} paid out`)
				end
			elseif roll < 0.33 then
				h.Send("Wrap", wrapPayload(false))
			elseif roll < 0.36 then
				h.Send("Wrap", pick(garbage))
			elseif roll < 0.42 then
				local nextFixture = h.View().NextFixture
				if nextFixture and random() < 0.5 then
					h.Profiles[h.Player].Data.Coins += nextFixture.Cost -- found money, so the ladder gets climbed
				end
				h.Send(
					"BuyFixture",
					if nextFixture and random() < 0.8 then nextFixture.Key else pick(fixtureKeys)
				)
			elseif roll < 0.43 then
				h.Send("BuyFixture", pick(garbage))
			elseif roll < 0.47 then
				local rush = h.View().Rush
				if rush then
					local recipe = Recipes.ByKey[rush.Recipe]
					local right = random() < 0.8
					h.Advance(0.6 + random())
					h.Send("RushWrap", {
						Ticket = if random() < 0.9 then rush.Ticket else rush.Ticket + 1,
						Paper = if right then recipe.Paper else pick(materialKeys),
						Ribbon = recipe.Ribbon,
					})
				else
					h.Send("StartRush")
				end
			elseif roll < 0.48 then
				h.Send(pick({ "EndRush", "RushWrap", "StartRush" }), pick(garbage))
			elseif roll < 0.51 then
				local preview = h.View().SeasonPreview
				local revision = if preview and preview.Revision
					then preview.Revision
					else math.floor(random() * 4)
				if random() < 0.3 then
					h.Profiles[h.Player].Data.Loops.GiftShop.BaseSinceApprentice = 5000
					h.Profiles[h.Player].Data.Loops.GiftShop.Fixtures.Apprentice = true
				end
				if random() < 0.4 then
					-- A player who goes for it: end any Rush, open the preview, confirm what it shows
					if h.View().Rush then
						h.Send("EndRush")
					end
					h.Send("PreviewNewSeason")
					local shown = h.View().SeasonPreview
					if shown then
						h.Send("ConfirmNewSeason", { Revision = shown.Revision })
					end
				else
					local action = pick({ "PreviewNewSeason", "ConfirmNewSeason", "CancelNewSeason" })
					h.Send(action, if action == "PreviewNewSeason" then nil else { Revision = revision })
				end
			elseif roll < 0.53 then
				h.Send(
					pick({ "SetAutoWrap", "SetAtCounter" }),
					if random() < 0.8 then random() < 0.5 else pick(garbage)
				)
			elseif roll < 0.56 then
				local item = pick(cosmeticItems)
				h.Send(
					"Equip",
					if random() < 0.8 then { Slot = item.Slot, Key = item.Key } else pick(garbage)
				)
			elseif roll < 0.58 then
				h.Send("SetDisplay", {
					Recipe = pick(recipeKeys),
					Paper = pick(materialKeys),
					Ribbon = pick(materialKeys),
				})
			elseif roll < 0.60 then
				h.Send("PurchasePromptShown", if random() < 0.7 then pick(offerKeys) else pick(garbage))
			elseif roll < 0.64 then
				h.Send("Active", if random() < 0.9 then nil else pick(garbage))
			elseif roll < 0.66 then
				h.Send(pick({ "Nope", "Debug", "__index", "StoreOpened", "Selected" }), pick(garbage))
			elseif roll < 0.67 then
				local offer = pick(offerKeys)
				h.Passes[offer] = not h.Passes[offer]
				h.Profiles[h.Player].Data.Charges.ExtraTips = math.floor(random() * 4)
			elseif roll < 0.68 then
				h.Holiday = not h.Holiday
			elseif roll < 0.69 then
				-- Leave and rejoin: exactly what was saved comes back
				local saved = h.Leave()
				local before = canon(saved)
				h.Advance(random() * 30)
				h.Join(saved)
				local after = Harness.DeepCopy(h.Profiles[h.Player].Data)
				after.Loops.GiftShop.Visits -= 1 -- the rejoin itself counts a visit
				-- and may log the "Rejoined" funnel step for the first time
				after.Loops.GiftShop.Funnel["11"] = saved.Loops.GiftShop.Funnel["11"]
				rejoins += 1
				if canon(after) ~= before then
					fail("a rejoin changed the saved data")
				end
				lastPayoutSeq = 0 -- a new session starts its own payout sequence
			elseif inYears and roll < 0.74 and h.View().Year.Phase == "OffSeason" then
				-- The off-season: sometimes buy the next big upgrade or plan production, then open
				local plan = h.View().Year
				if plan.NextUpgrade and random() < 0.4 then
					h.Profiles[h.Player].Data.Coins += plan.NextUpgrade.Cost
					h.Send("BuyUpgrade", plan.NextUpgrade.Key)
				end
				if #plan.Warehouses > 0 and random() < 0.5 then
					h.Send("SetProduction", { Warehouse = plan.Warehouses[1].Key, Line = pick(recipeKeys) })
				end
				h.Send(
					if random() < 0.9 then "OpenSeason" else "BuyUpgrade",
					if random() < 0.1 then pick(garbage) else nil
				)
			elseif economy and roll < 0.80 then
				-- Store economy: restock, reorder and ring up, mostly sensibly, sometimes not
				local store = h.View().Store
				local lines = {}
				for _, line in store.Lines do
					table.insert(lines, line.Key)
				end
				local pickLine = if #lines > 0 then pick(lines) else "BoxedToy"
				local which = random()
				if which < 0.35 then
					h.Send("Restock", if #store.NeedsRestock > 0 then store.NeedsRestock[1] else pickLine)
				elseif which < 0.7 then
					if random() < 0.5 then
						h.Profiles[h.Player].Data.Coins += 100
					end
					h.Send("Reorder", if #store.NeedsReorder > 0 then pick(store.NeedsReorder) else pickLine)
				elseif which < 0.9 then
					local customer = store.SupplyCustomer
					h.Send(
						"RingUp",
						if customer and random() < 0.8 then customer.Seq else math.floor(random() * 9)
					)
				else
					h.Send(pick({ "Restock", "Reorder", "RingUp" }), pick(garbage))
				end
			else
				h.Run(math.floor(random() * 6))
			end
		end)
		if not ok then
			fail(`a request threw: {problem}`)
		end
		check()
	end
	return h
end

local totals = { Orders = 0, Coins = 0 }
local runs: { { Seed: number, Economy: boolean, Years: boolean? } } = {}
for _, seed in SEEDS do
	table.insert(runs, { Seed = seed, Economy = false })
end
for _, seed in YEAR_SEEDS do
	table.insert(runs, { Seed = seed, Economy = true, Years = true })
end
for _, seed in ECONOMY_SEEDS do
	table.insert(runs, { Seed = seed, Economy = true })
end
for _, entry in runs do
	local h = run(entry.Seed, entry.Economy, entry.Years)
	totals.Orders += h.Save().Orders
	totals.Coins += h.Coins()
	for name, count in h.Events do
		events[name] = (events[name] or 0) + count
	end
end
-- Proof it reaches the whole game, not just the first ticket
assert(totals.Orders > 200, `the fuzz should actually play the game, got {totals.Orders} orders`)
for _, name in
	{
		"BoughtStockRack",
		"BoughtWrappingBench",
		"BoughtExpressCounter",
		"BoughtApprentice",
		"RushStarted",
		"Reordered",
		"SupplySale",
		"SeasonOpened",
		"NewSeasonTaken",
	}
do
	assert((events[name] or 0) > 0, `the fuzz never reached {name}`)
end
assert(rejoins >= 10, `the fuzz should rejoin often, got {rejoins}`)
assert(
	(events.TaxPaid or 0) + (events.Bankrupt or 0) >= 2,
	"the year mode should reach Tax Day more than once"
)
print(
	`Fuzz: {#runs} seeds ({#ECONOMY_SEEDS} economy, {#YEAR_SEEDS} economy + year) x {STEPS} steps, {totals.Orders} orders, no throws, invariants and rejoins held`
)
