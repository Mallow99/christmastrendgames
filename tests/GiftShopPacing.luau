--!strict
-- Pacing simulator: plays the real Gift Shop loop (through the test harness and the production Runtime)
-- with simulated players and reports when each milestone lands. The player model is deterministic, so a
-- change in Tuning, recipes or rotations shows up as a change in these times.
--
--   lune run tests/GiftShopPacing            asserts the first-minute targets for a typical player
--   lune run tests/GiftShopPacing --report   also prints the full milestone table (docs/PACING.md)
--
-- Time 0 is the first ticket on screen. Each ticket costs the profile's decision time (longer on tutorial
-- tickets, a little longer on the teddy), plus the wrap animation; a wrong wrap costs a retry. Fixtures are
-- bought as soon as affordable after a reaction delay. The player stays active, so the Apprentice idles.

local process = require("@lune/process")
local Harness = require("./support/GiftShopHarness")
local Recipes = require("../src/shared/Config/Recipes")
local Tuning = require("../src/shared/Config/Tuning")

type Profile = {
	Name: string,
	Decide: number, -- seconds to read a normal ticket and tap paper, ribbon and Wrap
	Tutorial: number, -- seconds on each tutorial ticket
	Teddy: number, -- extra seconds on the teddy (the reveal)
	Wrong: number, -- share of tickets wrapped wrong first
	Retry: number, -- seconds to fix a wrong wrap
	React: number, -- seconds to notice and buy an affordable fixture
	Rush: boolean, -- plays one Rush right after the teddy
	Passes: { [string]: boolean }?, -- owned from the start
	Tips: number?, -- Extra Tips charges owned from the start
	Economy: boolean?, -- plays with the tycoon store economy on (restocks, reorders, rings up)
	Years: boolean?, -- and the in-game year (Tax Days, off-seasons); each Tax Day is logged in TaxDays
}

local profiles: { Profile } = {
	{
		Name = "Fast",
		Decide = 2.5,
		Tutorial = 4,
		Teddy = 1,
		Wrong = 0.05,
		Retry = 1.5,
		React = 1.5,
		Rush = false,
	},
	{
		Name = "Typical",
		Decide = 4,
		Tutorial = 6,
		Teddy = 2,
		Wrong = 0.1,
		Retry = 2.5,
		React = 3,
		Rush = false,
	},
	{ Name = "Slow", Decide = 7, Tutorial = 10, Teddy = 3, Wrong = 0.2, Retry = 4, React = 6, Rush = false },
}
local withRush: { Profile } = {}
for _, profile in profiles do
	local copy = table.clone(profile)
	copy.Name ..= " + Rush"
	copy.Rush = true
	table.insert(withRush, copy)
end
for _, profile in withRush do
	table.insert(profiles, profile)
end

-- What each purchase does to progression, on a typical player.
local typicalBase = profiles[2]
local passProfiles: { Profile } = {}
for _, variant in
	{
		{ "Typical + 2x Cash", { DoubleCash = true }, 0 },
		{ "Typical + Master Wrapper", { MasterWrapper = true }, 0 },
		{ "Typical + Extra Tips 20", {}, Tuning.Commerce.TipCharges },
		{ "Typical + Auto-wrap", { AutoWrap = true }, 0 },
		{ "Typical + 2x Cash + Auto-wrap", { DoubleCash = true, AutoWrap = true }, 0 },
		{
			"Typical + every pass + Tips",
			{ DoubleCash = true, MasterWrapper = true, AutoWrap = true },
			Tuning.Commerce.TipCharges,
		},
	} :: { any }
do
	local copy = table.clone(typicalBase)
	copy.Name = variant[1]
	copy.Passes = variant[2]
	copy.Tips = variant[3]
	table.insert(passProfiles, copy)
end

type Result = { [string]: number }

local MILESTONES =
	{ "FirstPayout", "StockRack", "Teddy", "WrappingBench", "ExpressCounter", "Apprentice", "NewSeason" }
local LIMIT_SECONDS = 60 * 60

local TaxDays: { { Profile: string, At: number, Year: number, Before: number, Quota: number, Paid: boolean } } =
	{}

local function simulate(profile: Profile): (Result, number)
	local h = Harness.new({
		Flags = {
			Rush = true,
			Apprentice = true,
			NewSeason = true,
			StoreEconomy = profile.Economy == true,
			TycoonYear = profile.Years == true,
		},
	})
	h.Join()
	for key, owned in profile.Passes or {} do
		h.Passes[key] = owned
	end
	h.Profiles[h.Player].Data.Charges.ExtraTips = profile.Tips or 0
	local autoWrap = profile.Passes ~= nil and profile.Passes.AutoWrap == true
	if autoWrap then
		h.Runtime:Receive(h.Player, "SetAutoWrap", true)
	end
	local start = h.Now
	local result: Result = {}
	local seed = 12345
	local function random(): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local function wait(seconds: number)
		local whole = math.floor(seconds)
		for _ = 1, whole do
			h.Advance(1)
		end
		h.Advance(seconds - whole)
	end
	local function send(action: string, payload: unknown?)
		h.Runtime:Receive(h.Player, action, payload)
	end
	local function mark(name: string)
		if result[name] == nil then
			result[name] = h.Now - start
		end
	end
	-- Store economy: refill empty shelves, reorder low lines it can afford (keeping enough for the next
	-- fixture once it's close), and ring up a waiting supply customer. Each tap costs a reaction.
	local function tendStore()
		local store = h.View().Store
		if not store then
			return
		end
		for _, key in store.NeedsRestock do
			wait(profile.React * 0.5)
			send("Restock", key)
		end
		for _, key in h.View().Store.NeedsReorder do
			for _, line in h.View().Store.Lines do
				if line.Key == key and h.Coins() >= line.CrateCost then
					wait(profile.React * 0.5)
					send("Reorder", key)
				end
			end
		end
		local customer = h.View().Store.SupplyCustomer
		if customer then
			wait(profile.React * 0.5)
			send("RingUp", customer.Seq)
		end
	end

	local function buyIfAffordable()
		local nextFixture = h.View().NextFixture
		while nextFixture and h.Coins() >= nextFixture.Cost do
			wait(profile.React)
			send("BuyFixture", nextFixture.Key)
			mark(nextFixture.Key)
			nextFixture = h.View().NextFixture
		end
	end

	local orders = 0
	local stuck = 0
	while h.Now - start < LIMIT_SECONDS do
		local view = h.View()
		local season = view.NewSeason
		if season.Enabled and season.ShowProgress and season.Earned >= season.Required then
			wait(profile.React)
			send("PreviewNewSeason")
			wait(profile.React)
			send("ConfirmNewSeason")
			mark("NewSeason")
			break
		end
		local order = view.Order
		if not order and view.WaitingFor == "OffSeason" then
			-- Tax Day happened: log it, buy the next big upgrade if it leaves next year's quota covered, reopen
			local yearView = view.Year
			table.insert(TaxDays, {
				Profile = profile.Name,
				At = h.Now - start,
				Year = yearView.Summary.Year,
				Before = yearView.Summary.Before,
				Quota = yearView.Summary.Quota,
				Paid = yearView.Summary.Paid,
			})
			local nextUpgrade = yearView.NextUpgrade
			if nextUpgrade and h.Coins() - nextUpgrade.Cost >= yearView.Quota then
				wait(profile.React)
				send("BuyUpgrade", nextUpgrade.Key)
			end
			wait(profile.React)
			send("OpenSeason")
			continue
		end
		if not order then
			buyIfAffordable()
			tendStore()
			if not h.View().Order then
				if profile.Economy then
					wait(1) -- waiting on stock it can't afford yet; supply sales and time may fix it
					stuck += 1
					if stuck > 600 then
						error(`{profile.Name}: stuck without an order for 10 minutes`)
					end
					continue
				end
				error(`{profile.Name}: stuck without an order`)
			end
			continue
		end
		stuck = 0

		-- With Auto-wrap on, basic tickets complete themselves; the player waits and keeps shopping.
		if autoWrap and order.Kind == "Rotation" then
			while h.View().Order and h.View().Order.Id == order.Id and h.Now - start < LIMIT_SECONDS do
				wait(1)
			end
			orders += 1
			buyIfAffordable()
			tendStore()
			continue
		end

		local recipe = Recipes.ByKey[order.Recipe]
		local think = if order.Kind == "Tutorial" then profile.Tutorial else profile.Decide
		if order.Kind == "Showpiece" then
			think += profile.Teddy
		end
		wait(think)
		send("Active")
		if random() < profile.Wrong then
			local wrongPaper = if recipe.Paper == "Cranberry" then "CreamSnow" else "Cranberry"
			send("Wrap", { OrderId = order.Id, Paper = wrongPaper, Ribbon = recipe.Ribbon })
			wait(profile.Retry)
		end
		send("Wrap", { OrderId = order.Id, Paper = recipe.Paper, Ribbon = recipe.Ribbon })
		local feedback = h.View().Feedback
		if feedback and feedback.OutOf then
			tendStore() -- out of a supply: reorder it, then wrap again
			send("Wrap", { OrderId = order.Id, Paper = recipe.Paper, Ribbon = recipe.Ribbon })
		end
		orders += 1
		mark("FirstPayout")
		if order.Kind == "Showpiece" then
			mark("Teddy")
		end
		wait(h.View().WrapSeconds)

		if profile.Rush and result.Teddy and not result.Rush then
			result.Rush = h.Now - start
			send("StartRush")
			while h.View().Rush do
				local rush = h.View().Rush
				local rushRecipe = Recipes.ByKey[rush.Recipe]
				wait(profile.Decide * 0.8)
				send(
					"RushWrap",
					{ Ticket = rush.Ticket, Paper = rushRecipe.Paper, Ribbon = rushRecipe.Ribbon }
				)
				wait(h.View().RushWrapSeconds)
			end
		end
		buyIfAffordable()
		tendStore()
	end
	return result, orders
end

-- One Rush right after the teddy, at the profile's pace (a little faster than normal tickets) with its
-- wrong-wrap rate. Returns the result card.
local function simulateRush(profile: Profile): { [string]: any }
	local h = Harness.new({ Flags = { Rush = true }, Studio = true })
	h.Join()
	h.Runtime:Receive(h.Player, "Debug", { Command = "SkipTutorial" })
	h.WrapCurrent()
	local seed = 777
	local function random(): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local function wait(seconds: number)
		local whole = math.floor(seconds)
		for _ = 1, whole do
			h.Advance(1)
		end
		h.Advance(seconds - whole)
	end
	h.Runtime:Receive(h.Player, "StartRush")
	local guard = 0
	while h.View().Rush and guard < 200 do
		guard += 1
		local rush = h.View().Rush
		local recipe = Recipes.ByKey[rush.Recipe]
		wait(profile.Decide * 0.8)
		if random() < profile.Wrong then
			local wrongPaper = if recipe.Paper == "Cranberry" then "CreamSnow" else "Cranberry"
			h.Runtime:Receive(
				h.Player,
				"RushWrap",
				{ Ticket = rush.Ticket, Paper = wrongPaper, Ribbon = recipe.Ribbon }
			)
			wait(profile.Retry)
		end
		if not h.View().Rush then
			break
		end
		h.Runtime:Receive(
			h.Player,
			"RushWrap",
			{ Ticket = rush.Ticket, Paper = recipe.Paper, Ribbon = recipe.Ribbon }
		)
		wait(h.View().RushWrapSeconds)
	end
	return h.View().RushResult
end

local function clock(seconds: number?): string
	if seconds == nil then
		return "—"
	end
	local whole = math.floor(seconds + 0.5)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local report = table.find(process.args, "--report") ~= nil
local rows = {}
local typical: Result? = nil
for _, profile in profiles do
	local result, orders = simulate(profile)
	if profile.Name == "Typical" then
		typical = result
	end
	local cells = { profile.Name }
	for _, milestone in MILESTONES do
		table.insert(cells, clock(result[milestone]))
	end
	table.insert(cells, tostring(orders))
	table.insert(rows, "| " .. table.concat(cells, " | ") .. " |")
end

if report then
	print(
		"| Player | First payout | Stock Rack | Teddy done | Bench | Express | Apprentice | New Season | Orders |"
	)
	print("|---|---:|---:|---:|---:|---:|---:|---:|---:|")
	for _, row in rows do
		print(row)
	end
	print("")
	print("| Player, first Rush | Correct | Time to last correct | First clear | Silver Bow |")
	print("|---|---:|---:|---|---|")
	for index = 1, 3 do
		local profile = profiles[index]
		local result = simulateRush(profile)
		print(
			`| {profile.Name} | {result.Correct} of {result.Total} | {string.format("%.1f", result.Seconds)} s | `
				.. `{if result.FirstClearCoins > 0 then "yes" else "no"} | {if result.SilverBow
					then "yes"
					else "no"} |`
		)
	end
	print("")
	print(
		"| Store economy (tycoon phase 1) | First payout | Stock Rack | Bench | Express | Apprentice | New Season | Orders |"
	)
	print("|---|---:|---:|---:|---:|---:|---:|---:|")
	for index = 1, 3 do
		local copy = table.clone(profiles[index])
		copy.Name ..= " + economy"
		copy.Economy = true
		local result, orders = simulate(copy)
		print(
			`| {copy.Name} | {clock(result.FirstPayout)} | {clock(result.StockRack)} | {clock(
				result.WrappingBench
			)} | `
				.. `{clock(result.ExpressCounter)} | {clock(result.Apprentice)} | {clock(result.NewSeason)} | {orders} |`
		)
	end
	print("")
	print(
		"| In-game year (tycoon phase 2), Tax Days in the first hour | Year | At | Bucks on hand | Quota | Result |"
	)
	print("|---|---:|---:|---:|---:|---|")
	for index = 1, 3 do
		local copy = table.clone(profiles[index])
		copy.Name ..= " + year"
		copy.Economy = true
		copy.Years = true
		simulate(copy)
	end
	for _, day in TaxDays do
		print(
			`| {day.Profile} | {day.Year} | {clock(day.At)} | {day.Before} | {day.Quota} | `
				.. `{if day.Paid then "paid" else "bankrupt"} |`
		)
	end
	print("")
	print("| Typical player owning | Bench | Express | Apprentice | New Season | Orders |")
	print("|---|---:|---:|---:|---:|---:|")
	for _, profile in passProfiles do
		local result, orders = simulate(profile)
		print(
			`| {profile.Name} | {clock(result.WrappingBench)} | {clock(result.ExpressCounter)} | `
				.. `{clock(result.Apprentice)} | {clock(result.NewSeason)} | {orders} |`
		)
	end
end

-- The first-minute targets (DESIGN.md) must hold for a typical player
local t = assert(typical, "typical profile ran")
local targets = Tuning.Targets
assert(
	t.FirstPayout <= targets.FirstPayoutSeconds,
	`typical first payout {clock(t.FirstPayout)} misses the target`
)
assert(t.StockRack <= targets.RackSeconds, `typical Stock Rack {clock(t.StockRack)} misses the target`)
assert(t.Teddy <= targets.TeddySeconds, `typical teddy {clock(t.Teddy)} misses the target`)
assert(t.NewSeason ~= nil, "a typical player reaches New Season within an hour")
print(
	`Pacing: typical first payout {clock(t.FirstPayout)}, Rack {clock(t.StockRack)}, teddy {clock(t.Teddy)}, `
		.. `New Season {clock(t.NewSeason)} (target about {targets.NewSeasonMinutes} min)`
)
