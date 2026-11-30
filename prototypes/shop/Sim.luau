--!strict
-- Pacing simulator for the walkable shop's run (docs/BIBLE.md: "the first run usually fails around year 2–3").
-- A bot plays the production Shop loop (src/server/Loops/Shop/Loop.luau) through the real Runtime with a fake
-- world: it wraps the customer at the counter (fetching the right roll first), restocks low shelves, carries in
-- deliveries, orders crates and supplies, adds product lines and hires staff, keeping Bucks back for Payment Day
-- once the warning shows. Each action takes the profile's time, standing in for walking around the shop.
--
--   lune run prototypes/shop/Sim            (all profiles)
--   lune run prototypes/shop/Sim quick      (one profile)

local process = require("@lune/process")

local ProfileSchema = require("../../src/server/Data/ProfileSchema")
local Loop = require("../../src/server/Loops/Shop/Loop")
local Runtime = require("../../src/server/Services/LoopService/Runtime")
local Shop = require("../../src/shared/Config/Shop")
local Store = require("../../src/shared/Config/Store")
local Orders = require("../../src/shared/Shop/Orders")

type Profile = {
	Name: string,
	Walk: number,
	Wrap: number,
	RestockAt: number,
	MaxYears: number,
	BigBuys: boolean?, -- buys warehouses and machines in the off-season
}

local PROFILES: { Profile } = {
	{ Name = "quick", Walk = 3, Wrap = 1, RestockAt = 2, MaxYears = 8 },
	{ Name = "average", Walk = 5, Wrap = 2, RestockAt = 1, MaxYears = 8 },
	{ Name = "slow", Walk = 8, Wrap = 4, RestockAt = 0, MaxYears = 8 },
	{ Name = "quick+buys", Walk = 3, Wrap = 1, RestockAt = 2, MaxYears = 8, BigBuys = true },
	{ Name = "average+buys", Walk = 5, Wrap = 2, RestockAt = 1, MaxYears = 8, BigBuys = true },
}

local function simulate(profile: Profile, seed: number)
	local now = 0
	-- A small seeded generator (Lune has no Random), so every run of the sim is the same.
	local state = seed
	local function nextNumber(): number
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
	local player = { Name = "Bot", DisplayName = "Bot", UserId = 1 } :: any
	local profile_: any = nil
	local snapshot: any = nil
	local handler: ((string, any, any) -> ())? = nil
	local counter: any = nil
	local shelves: { [number]: any } = {}
	local backroom: { [string]: number } = {}
	local dock: { any } = {}
	local tools: { [number]: any } = {}
	local carrying: any = nil
	local scheduled: { { At: number, Run: () -> () } } = {}
	local events: { [string]: number } = {}
	-- The first value of each timed analytics event (FirstSaleSeconds, FirstUpgradeSeconds): the Dec 18 phone bar.
	local firsts: { [string]: number } = {}
	local boughtFirstLine = false

	local world: any = setmetatable({
		Mount = function()
			return "Plot1"
		end,
		Bind = function(_, fn)
			handler = fn
		end,
		ShowShelf = function(_, slot, line, units)
			shelves[slot] = { Line = line, Units = units }
		end,
		ShowBackroom = function(_, crates)
			table.clear(backroom)
			for _, crate in crates do
				backroom[crate.Line] = crate.Units
			end
		end,
		ShowDock = function(_, crates)
			dock = crates
		end,
		ShowCarry = function(_, crate)
			carrying = crate
		end,
		GiveRoll = function(_, id, roll)
			tools[id] = table.clone(roll)
		end,
		UpdateRoll = function(_, id, uses)
			if uses < 1 then
				tools[id] = nil
			elseif tools[id] then
				tools[id].Uses = uses
			end
		end,
		ShowCounter = function(_, view)
			counter = view
		end,
	}, {
		__index = function()
			return function() end
		end,
	})

	local data: Runtime.DataService = {
		GetProfile = function()
			return profile_
		end,
		GetData = function()
			return profile_.Data
		end,
		AddCoins = function(_, _, amount)
			profile_.Data.Coins += amount
			return true, nil
		end,
		TrySpendCoins = function(_, _, amount)
			if profile_.Data.Coins < amount then
				return false, "InsufficientCoins"
			end
			profile_.Data.Coins -= amount
			return true, nil
		end,
		Update = function(_, _, edit)
			local draft = assert(ProfileSchema.Copy(profile_.Data)) :: any
			local ok, reason = edit(draft)
			if ok then
				profile_.Data = draft
			end
			return ok, reason
		end,
	}

	local definition = Loop.Create({
		Shared = {
			Floor = require("../../src/shared/Shop/Floor"),
			Stock = require("../../src/shared/GiftShop/Stock"),
			Store = Store,
			Shop = Shop,
			Save = require("../../src/shared/Shop/Save"),
			Recipes = require("../../src/shared/Config/Recipes"),
			Materials = require("../../src/shared/Config/Materials"),
			Customers = require("../../src/shared/Shop/Customers"),
			Rating = require("../../src/shared/GiftShop/Rating"),
			Orders = Orders,
			Staff = require("../../src/shared/Shop/Staff"),
			Run = require("../../src/shared/Shop/Run"),
			Lines = require("../../src/shared/Shop/Lines"),
			Year = require("../../src/shared/GiftShop/Year"),
		},
		World = world,
		Analytics = {
			Event = function(_, _, name, value)
				events[name] = (events[name] or 0) + 1
				if value ~= nil and firsts[name] == nil then
					firsts[name] = value
				end
				return true
			end,
			Step = function()
				events.FunnelStep = (events.FunnelStep or 0) + 1
				return true
			end,
		},
		Now = function()
			return now
		end,
		Holiday = {
			Now = function()
				return now
			end,
			IsOpen = function()
				return false
			end,
			EndsAt = 0,
			PreviewDecor = false,
			StudioPreviewSeconds = 0,
		},
		Schedule = function(seconds, callback)
			table.insert(scheduled, { At = now + seconds, Run = callback })
		end,
		Random = function()
			return nextNumber()
		end,
		IsStudio = function()
			return false
		end,
	})
	local runtime = Runtime.new(definition, data, function(_, snap)
		snapshot = snap
	end, function()
		return now
	end)
	runtime:Start({ DataService = data })
	profile_ = { Data = { Version = 1, Coins = 0, Charges = {}, Receipts = {}, Loops = {} } }
	runtime:RefreshPlayer(player)
	runtime:Receive(player, "StartRun", { Mode = "Solo" })
	assert(snapshot and snapshot.Run.Phase == "Season", "the simulated shop started a season")

	local function step(seconds: number)
		local target = now + seconds
		table.sort(scheduled, function(a, b)
			return a.At < b.At
		end)
		while #scheduled > 0 and scheduled[1].At <= target do
			local item = table.remove(scheduled, 1) :: any
			now = math.max(now, item.At)
			item.Run()
			table.sort(scheduled, function(a, b)
				return a.At < b.At
			end)
		end
		now = target
	end
	local function press(action: string, payload: any?)
		local fn = handler
		if fn then
			fn(action, payload, player)
		end
	end
	local function coins(): number
		return profile_.Data.Coins
	end
	local function shopSave(): any
		return profile_.Data.Loops.Shop
	end
	local function toolWith(kind: string, material: string): number?
		for id, roll in tools do
			if roll.Kind == kind and roll.Material == material and roll.Uses > 0 then
				return id
			end
		end
		return nil
	end

	local busyUntil = 0
	local years: { any } = {}
	local lastPhase = "Season"
	local function act()
		if now < busyUntil or not snapshot then
			return
		end
		local run = snapshot.Run
		if run.Phase == "OffSeason" then
			-- Big buys: with Bucks when there's a buffer left for next year, else on a loan when the
			-- installment is a modest share of next year's payment.
			local upgrade = run.NextUpgrade
			if upgrade and profile.BigBuys then
				if coins() - upgrade.Cost >= run.NextOwed * 0.3 then
					runtime:Receive(player, "BuyUpgrade", { Key = upgrade.Key })
					return
				elseif upgrade.Installment <= run.NextOwed * 0.7 and #(shopSave().Run.Loans or {}) == 0 then
					runtime:Receive(player, "BuyUpgrade", { Key = upgrade.Key, Borrow = true })
					return
				end
			end
			runtime:Receive(player, "OpenSeason")
			return
		end
		-- Stock pays for itself, so it's bought whenever it's needed (unless Payment Day's money is at stake);
		-- upgrades and staff keep half of what's owed in reserve, all of it once the warning shows.
		local stockReserve = if run.Warning then run.Owed else 0
		local reserve = if run.Warning then run.Owed else run.Owed * 0.5
		local function busy(seconds: number)
			busyUntil = now + seconds
		end
		-- The tutorial banner points at the first new line right after the first sale; a first-time player goes
		-- to the computer then, even with a customer waiting.
		local firstLine = snapshot.NextLine
		if
			not boughtFirstLine
			and firstLine
			and (snapshot.Served or 0) > 0
			and coins() - firstLine.Cost >= stockReserve
		then
			boughtFirstLine = true
			runtime:Receive(player, "AddLine", firstLine.Line)
			busy(profile.Walk * 2)
			return
		end
		if counter then
			local kind = if counter.PaperOn then "Ribbon" else "Paper"
			local material = if counter.PaperOn then counter.Ribbon else counter.Paper
			local id = toolWith(kind, material)
			if not id then
				press("GrabRoll", { Kind = kind, Material = material })
				id = toolWith(kind, material)
			end
			if id then
				press("Wrap", id)
				busy(profile.Walk + profile.Wrap)
				return
			end
			-- Out of that supply: fall through to ordering more.
		end
		for slot, shown in shelves do
			if shown.Line and shown.Units <= profile.RestockAt and (backroom[shown.Line] or 0) > 0 then
				press("TakeCrate", shown.Line)
				press("StockShelf", slot)
				if carrying then
					press("ReturnCrate")
				end
				busy(profile.Walk * 2)
				return
			end
		end
		if #dock > 0 then
			press("TakeDock", 1)
			press("ReturnCrate")
			busy(profile.Walk * 2)
			return
		end
		local pendingLines: { [string]: boolean } = {}
		for _, order in snapshot.Pending or {} do
			pendingLines[order.Line] = true
		end
		for _, item in snapshot.Catalog or {} do
			local low = if item.Kind == "Gift"
				then item.InStock < Store.ShelfCapacity + 2
				else item.InStock < 16
			if low and not pendingLines[item.Line] and coins() - item.Cost >= stockReserve then
				runtime:Receive(player, "Order", item.Line)
				busy(profile.Walk)
				return
			end
			-- Short of Bucks for stock the shop needs: the credit line (repaid on Payment Day).
			local credit = run.Credit
			if
				low
				and not pendingLines[item.Line]
				and coins() < item.Cost
				and credit
				and credit.Drawn + credit.Step <= credit.Limit
				and not run.Warning
			then
				runtime:Receive(player, "Borrow")
				return
			end
		end
		-- Like a first-time player following the tutorial banner: a new line only after the first sale.
		local nextLine = snapshot.NextLine
		if nextLine and (snapshot.Served or 0) > 0 and coins() - nextLine.Cost >= reserve then
			runtime:Receive(player, "AddLine", nextLine.Line)
			busy(profile.Walk)
			return
		end
		for _, member in snapshot.Staff or {} do
			if not member.Hired and coins() - member.Cost >= reserve then
				runtime:Receive(player, "Hire", member.Role)
				busy(profile.Walk)
				return
			end
		end
	end

	local limit = Store.Year.SeasonSeconds * (profile.MaxYears + 1)
	local function giftLines(): number
		local count = 0
		for _, line in snapshot.Lines or {} do
			if line.Kind == "Gift" then
				count += 1
			end
		end
		return count
	end
	while now < limit do
		step(Shop.Customers.TickSeconds)
		-- Record Payment Day before the bot opens the next season.
		local run = snapshot and snapshot.Run
		if run and run.Phase ~= lastPhase then
			if (run.Phase == "OffSeason" or run.Phase == "Bankrupt") and run.Summary then
				table.insert(years, {
					Year = run.Summary.Year,
					Owed = run.Summary.Owed,
					Before = run.Summary.Before,
					Paid = run.Summary.Paid,
					Served = shopSave().Served,
					Lines = giftLines(),
					Staff = #(function()
						local hired = {}
						for _, member in snapshot.Staff or {} do
							if member.Hired then
								table.insert(hired, member.Role)
							end
						end
						return hired
					end)(),
					Legacy = run.Summary.Legacy,
				})
			end
			lastPhase = run.Phase
			if run.Phase == "Bankrupt" then
				break
			end
		end
		act()
		if snapshot and snapshot.Run.Phase == "Season" then
			lastPhase = "Season"
		end
	end
	firsts.SimSeconds = now
	return years, events, firsts
end

local wanted = process.args[1]
local SEEDS = { 7, 11, 23, 42, 99 }
local misses: { string } = {}
for _, profile in PROFILES do
	if wanted == nil or wanted == profile.Name then
		local years, events = simulate(profile, SEEDS[1])
		print(`\n{profile.Name} (walk {profile.Walk}s, wrap {profile.Wrap}s), seed {SEEDS[1]}`)
		print("  year  owed   had  paid  served  gifts  staff  legacy")
		for _, y in years do
			print(
				string.format(
					"  %4d %5d %5d  %4s %7d %6d %6d %7d",
					y.Year,
					y.Owed,
					y.Before,
					if y.Paid then "yes" else "NO",
					y.Served,
					y.Lines,
					y.Staff,
					y.Legacy
				)
			)
		end
		print(
			`  walk-outs {events.CustomerWalkedOut or 0}, served by staff {events.CustomerServedByStaff or 0}`
		)
		-- Roblox throttles analytics at about 120 + 20 x CCU calls a minute per server (docs/ANALYTICS.md).
		local calls = 0
		for _, count in events do
			calls += count
		end
		local _, _, timing = simulate(profile, SEEDS[1])
		print(
			string.format(
				"  analytics: %.1f calls a minute per player (a full 6-player server: %.0f of its ~240 budget)",
				calls / (timing.SimSeconds / 60),
				6 * calls / (timing.SimSeconds / 60)
			)
		)
		local ends, sales, products = {}, {}, {}
		for _, seed in SEEDS do
			local runYears, _, firsts = simulate(profile, seed)
			local final = runYears[#runYears]
			table.insert(ends, if final and not final.Paid then `year {final.Year}` else "survived")
			table.insert(sales, if firsts.FirstSaleSeconds then `{firsts.FirstSaleSeconds}s` else "never")
			-- The Dec 18 phone bar (docs/PLAN.md): the bot has no start screen or learning time, so it must
			-- clear the targets with room to spare.
			local saleTarget, productTarget =
				Shop.Funnel.Timed.FirstSale.Target, Shop.Funnel.Timed.FirstProduct.Target
			if (firsts.FirstSaleSeconds or math.huge) > saleTarget / 2 then
				table.insert(
					misses,
					`{profile.Name} seed {seed}: first sale {firsts.FirstSaleSeconds or "never"}`
				)
			end
			if (firsts.FirstUpgradeSeconds or math.huge) > productTarget / 2 then
				table.insert(
					misses,
					`{profile.Name} seed {seed}: first new product {firsts.FirstUpgradeSeconds or "never"}`
				)
			end
			table.insert(
				products,
				if firsts.FirstUpgradeSeconds then `{firsts.FirstUpgradeSeconds}s` else "never"
			)
		end
		print(`  bankrupt in, over {#SEEDS} seeds: {table.concat(ends, ", ")}`)
		-- Seconds from the shop opening (the start screen and loan letter come before, in the real game).
		print(
			`  first sale: {table.concat(sales, ", ")} (target {Shop.Funnel.Timed.FirstSale.Target}s); first new product: {table.concat(
				products,
				", "
			)} (target {Shop.Funnel.Timed.FirstProduct.Target}s)`
		)
	end
end
if #misses > 0 then
	print(`\nFIRST-MINUTE BAR MISSED (needs half the target or better):\n  {table.concat(misses, "\n  ")}`)
	process.exit(1)
end
print("\nFirst-minute bar: every profile and seed under half the 60 s / 90 s targets")
