--!strict
-- Fuzz test for the walkable shop (docs/BIBLE.md): "zero crashes, zero lost saves" through the production Runtime
-- with a fake world and three players (an owner, a friend who helps as a co-op partner, and a stranger). Each seed
-- plays thousands of steps mixing purposeful play (stock shelves, grab the right rolls, wrap the customer at the
-- counter, order, hire, borrow, start runs, skip days to Payment Day, off-season buys) with random, stale,
-- out-of-order and malformed prompts and requests, time passing at random, partners joining and leaving, and
-- players quitting and rejoining. After every step it checks:
--   no handler throws; Bucks stay whole and never negative; every stock count is whole and non-negative and no
--   shelf is over capacity; a shelf's line is one the stock carries; lifetime Served never goes backwards; the
--   onboarding funnel only moves forward (each player's logged steps strictly increase, FunnelLogged never drops,
--   so Roblox never backfills a skipped step); the save survives ProfileSchema.Copy (ProfileStore can store it)
--   and Save.Ensure is idempotent on it; and a quit-and-rejoin neither creates nor destroys a single unit of
--   stock (shelves + backroom + hands + partner hands + customers' gifts + dock + truck, by line).
-- It also checks every published snapshot against the fields the client screens use without a guard (the
-- Run panel, the computer, sounds), so a renamed or missing field fails here instead of in Studio.
-- Deterministic per seed, so a failure prints the seed and step to replay.

local Loop = require("../src/server/Loops/Shop/Loop")
local Materials = require("../src/shared/Config/Materials")
local ProfileSchema = require("../src/server/Data/ProfileSchema")
local Runtime = require("../src/server/Services/LoopService/Runtime")
local Save = require("../src/shared/Shop/Save")
local Shop = require("../src/shared/Config/Shop")
local Store = require("../src/shared/Config/Store")
local Year = require("../src/shared/GiftShop/Year")
local Guide = require("../src/shared/Shop/Guide")

local process = require("@lune/process")

-- `lune run tests/ShopFuzz long` plays 40 seeds x 10,000 steps for a deeper overnight hunt; check.sh runs the
-- short set.
local SEEDS = { 3, 17, 29, 43, 61, 79, 90 }
local STEPS = 2500
if process.args[1] == "long" then
	SEEDS = {}
	for seed = 101, 140 do
		table.insert(SEEDS, seed)
	end
	STEPS = 10000
end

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

local function isCount(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value % 1 == 0 and value < math.huge
end

local lineKeys, giftKeys, materialKeys = {}, {}, {}
for _, line in Store.Lines do
	table.insert(lineKeys, line.Key)
	if line.Kind == "Gift" then
		table.insert(giftKeys, line.Key)
	end
end
for key in Materials.ByKey do
	table.insert(materialKeys, key)
end
table.sort(materialKeys)
local unlockKeys = {}
for _, unlock in Shop.Run.Unlocks do
	table.insert(unlockKeys, unlock.Key)
end
local upgradeKeys = {}
for _, upgrade in Store.Year.Upgrades do
	table.insert(upgradeKeys, upgrade.Key)
end

local garbage: { any } = {
	false,
	true,
	0,
	-1,
	1.5,
	0 / 0,
	math.huge,
	-math.huge,
	"",
	"Nope",
	"BoxedToy",
	"GiftBoxes",
	"PaperRoll",
	{},
	{ Kind = "Paper" },
	{ Kind = "Paper", Material = "Nope" },
	{ Kind = "Glue", Material = "Cranberry" },
	{ Mode = 5 },
	{ Mode = "Party" },
	{ Command = "AddBucks", Amount = -5 },
	{ Command = "AddBucks", Amount = 1.5 },
	{ Command = "Nope" },
	{ Key = 4 },
	{ Warehouse = "Nope", Line = "BoxedToy" },
	99,
	7,
}
local actions = { "TakeCrate", "StockShelf", "ReturnCrate", "GrabRoll", "Wrap", "TakeDock", "Computer" }
local requests = {
	"Order",
	"Hire",
	"BuyShopUpgrade",
	"Borrow",
	"AddLine",
	"StartRun",
	"SeenIntro",
	"OpenSeason",
	"Debug",
	"BuyUpgrade",
	"SetProduction",
	"BuyUnlock",
	"NotARequest",
}

-- Every unit of stock a shop save accounts for, by line: on shelves, in the backroom, in anyone's hands, in
-- customers' hands, at the loading door and on the truck.
local function goods(save: any): { [string]: number }
	local total: { [string]: number } = {}
	local function add(line: string, units: number)
		total[line] = (total[line] or 0) + units
	end
	for line, entry in save.Stock do
		add(line, entry.Shelf + entry.Backroom)
	end
	if save.Carrying then
		add(save.Carrying.Line, save.Carrying.Units)
	end
	for _, roll in save.Rolls do
		add((Shop.RollSupply :: any)[roll.Kind], roll.Uses)
	end
	for _, crate in save.Helpers.Crates do
		add(crate.Line, crate.Units)
	end
	for _, roll in save.Helpers.Rolls do
		add((Shop.RollSupply :: any)[roll.Kind], roll.Uses)
	end
	for line, units in save.Held do
		add(line, units)
	end
	for _, crate in save.Dock do
		add(crate.Line, crate.Units)
	end
	for _, order in save.Pending do
		add(order.Line, order.Units)
	end
	return total
end

-- What the client screens dereference without a guard (RunController, ComputerController, SoundController): a
-- missing field here is a Studio-only error ("attempt to perform arithmetic on nil") that no server test sees.
local function checkSnapshot(snap: any): string?
	if type(snap) ~= "table" then
		return "the snapshot isn't a table"
	end
	local function num(value: any, what: string): string?
		return if type(value) == "number" and value == value then nil else `{what} is {tostring(value)}`
	end
	local function str(value: any, what: string): string?
		return if type(value) == "string" then nil else `{what} is {tostring(value)}`
	end
	local function list(value: any, what: string, each: (any, string) -> string?): string?
		if value == nil then
			return nil
		elseif type(value) ~= "table" then
			return `{what} isn't a list`
		end
		for index, item in value do
			local problem = if type(item) ~= "table"
				then `{what}[{index}] isn't a table`
				else each(item, `{what}[{index}]`)
			if problem then
				return problem
			end
		end
		return nil
	end
	local run = snap.Run
	if type(run) ~= "table" then
		return "Run is missing"
	end
	local problem = str(run.Phase, "Run.Phase")
	if problem then
		return problem
	end
	if run.Phase == "Season" then
		problem = num(run.Owed, "Run.Owed")
			or (if run.Month == nil or run.Day == nil then "Run.Month/Day missing" else nil)
		local credit = run.Credit
		if not problem and type(credit) == "table" then
			problem = num(credit.Step, "Credit.Step")
				or num(credit.Repay, "Credit.Repay")
				or num(credit.Drawn, "Credit.Drawn")
				or num(credit.Limit, "Credit.Limit")
		end
	elseif run.Phase == "OffSeason" and type(run.Summary) == "table" then
		problem = num(run.Summary.Owed, "Summary.Owed")
			or num(run.Summary.After, "Summary.After")
			or num(run.Year, "Run.Year")
			or num(run.NextOwed, "Run.NextOwed")
		local upgrade = run.NextUpgrade
		if not problem and type(upgrade) == "table" then
			problem = str(upgrade.Key, "NextUpgrade.Key")
				or str(upgrade.Name, "NextUpgrade.Name")
				or num(upgrade.Cost, "NextUpgrade.Cost")
				or num(upgrade.Installment, "NextUpgrade.Installment")
				or num(upgrade.Years, "NextUpgrade.Years")
		end
		problem = problem
			or list(run.Warehouses, "Run.Warehouses", function(item, what)
				return str(item.Key, `{what}.Key`)
			end)
	elseif run.Phase == "Bankrupt" then
		if type(run.Summary) == "table" then
			problem = num(run.Summary.Owed, "Summary.Owed")
				or num(run.Summary.Year, "Summary.Year")
				or num(run.Summary.Legacy, "Summary.Legacy")
		end
		problem = problem
			or num(run.Legacy, "Run.Legacy")
			or list(run.Unlocks, "Run.Unlocks", function(item, what)
				return str(item.Name, `{what}.Name`)
					or num(item.Cost, `{what}.Cost`)
					or str(item.Key, `{what}.Key`)
			end)
	end
	return problem
		or list(snap.Lines, "Lines", function(item, what)
			return str(item.Key, `{what}.Key`) or str(item.Name, `{what}.Name`)
		end)
		or list(snap.Catalog, "Catalog", function(item, what)
			return str(item.Name, `{what}.Name`)
				or num(item.Units, `{what}.Units`)
				or num(item.InStock, `{what}.InStock`)
				or num(item.Cost, `{what}.Cost`)
				or str(item.Line, `{what}.Line`)
		end)
		or list(snap.Pending, "Pending", function(item, what)
			return str(item.Name, `{what}.Name`) or num(item.Seconds, `{what}.Seconds`)
		end)
		or list(snap.Staff, "Staff", function(item, what)
			return str(item.Name, `{what}.Name`)
				or str(item.Role, `{what}.Role`)
				or num(item.Cost, `{what}.Cost`)
		end)
		or list(snap.Upgrades, "Upgrades", function(item, what)
			return str(item.Name, `{what}.Name`)
				or str(item.Key, `{what}.Key`)
				or num(item.Cost, `{what}.Cost`)
		end)
		or (if type(snap.NextLine) == "table"
			then str(snap.NextLine.Name, "NextLine.Name") or str(snap.NextLine.Line, "NextLine.Line") or num(
				snap.NextLine.Cost,
				"NextLine.Cost"
			)
			else nil)
		or (if type(snap.Sound) == "table" then num(snap.Sound.Seq, "Sound.Seq") else nil)
end

type Stats = {
	Steps: number,
	Sales: number,
	Rejoins: number,
	PartnerJoins: number,
	Events: { [string]: number },
	MaxYear: number,
	Snapshots: number,
}

local function play(seed: number): Stats
	local rngState = seed
	local function random(): number
		rngState = (rngState * 1103515245 + 12345) % 2147483648
		return rngState / 2147483648
	end
	local function pick<T>(list: { T }): T
		return list[math.floor(random() * #list) + 1]
	end

	local owner = { Name = "Owner", DisplayName = "Holly", UserId = 1 } :: any
	local friend = { Name = "Friend", DisplayName = "Ivy", UserId = 2 } :: any
	local stranger = { Name = "Stranger", DisplayName = "Nick", UserId = 3 } :: any
	local players = { owner, friend, stranger }

	local now = 0
	local step = 0
	local holidayOpen = seed % 2 == 1
	local profiles: { [any]: any } = {}
	local online: { [any]: boolean } = {}
	local handlers: { [any]: (string, any, any) -> () } = {}
	local tools: { [any]: { [number]: any } } = {}
	local counters: { [any]: { [number]: any } } = {}
	local dock: { [any]: { any } } = {}
	local partnerOf: { [any]: any } = {} -- owner -> partner the world was told about
	local scheduled: { { At: number, Run: () -> () } } = {}
	local funnelLast: { [any]: number } = {}
	local servedHigh: { [any]: number } = {}
	local loggedHigh: { [any]: number } = {}
	local stats: Stats =
		{ Steps = 0, Sales = 0, Rejoins = 0, PartnerJoins = 0, Events = {}, MaxYear = 0, Snapshots = 0 }

	local function fail(message: string)
		error(`ShopFuzz seed {seed}, step {step}: {message}`, 0)
	end
	local function toolsOf(who: any): { [number]: any }
		tools[who] = tools[who] or {}
		return tools[who]
	end

	local world: Loop.World = {
		Mount = function(who)
			return `Plot{who.UserId}`
		end,
		Unmount = function(who)
			handlers[who] = nil
			counters[who] = nil
			dock[who] = nil
		end,
		Bind = function(who, fn)
			handlers[who] = fn
		end,
		ShowShelf = function() end,
		ShowBackroom = function() end,
		ShowCarry = function() end,
		GiveRoll = function(owningPlayer, id, roll, actor)
			toolsOf(actor or owningPlayer)[id] = table.clone(roll)
		end,
		UpdateRoll = function(owningPlayer, id, uses, actor)
			local held = toolsOf(actor or owningPlayer)
			if uses < 1 then
				held[id] = nil
			elseif held[id] then
				held[id].Uses = uses
			end
		end,
		Notify = function() end,
		ShowCustomer = function() end,
		RemoveCustomer = function() end,
		SetPatience = function() end,
		ShowCounter = function(owningPlayer, view, spot)
			counters[owningPlayer] = counters[owningPlayer] or {}
			counters[owningPlayer][spot or 1] = if view then table.clone(view) else nil
		end,
		Wrong = function() end,
		Paid = function(_who, _id, amount, stars)
			if not isCount(amount) then
				fail(`a sale paid {amount}`)
			end
			if type(stars) ~= "number" or stars < 1 or stars > 5 then
				fail(`a sale left {stars} stars`)
			end
			stats.Sales += 1
		end,
		ShowRating = function() end,
		Hint = function() end,
		ShowDock = function(who, crates)
			dock[who] = {}
			for _, crate in crates do
				table.insert(dock[who], table.clone(crate))
			end
		end,
		OpenComputer = function() end,
		ShowStaff = function() end,
		ShowUpgrades = function() end,
		SetPartnerDoor = function() end,
		AddPartner = function(who, partner)
			partnerOf[who] = partner
			stats.PartnerJoins += 1
		end,
		RemovePartner = function(who)
			partnerOf[who] = nil
		end,
		SetStatus = function() end,
		-- WS10's holiday layer (ignored by builds before it).
		ShowHoliday = function() end,
	}

	local data: Runtime.DataService = {
		GetProfile = function(_, who)
			return profiles[who]
		end,
		GetData = function(_, who)
			local profile = profiles[who]
			return if profile then profile.Data else nil
		end,
		AddCoins = function(_, who, amount)
			profiles[who].Data.Coins += amount
			return true, nil
		end,
		TrySpendCoins = function(_, who, amount)
			local d = profiles[who].Data
			if d.Coins < amount then
				return false, "InsufficientCoins"
			end
			d.Coins -= amount
			return true, nil
		end,
		Update = function(_, who, edit)
			local profile = profiles[who]
			local draft = ProfileSchema.Copy(profile.Data) :: any
			if not draft then
				fail("the profile stopped being saveable (ProfileSchema.Copy refused it)")
			end
			local ok, reason = edit(draft)
			if ok then
				profile.Data = draft
			end
			return ok, reason
		end,
	}

	local definition = Loop.Create({
		Shared = {
			Floor = require("../src/shared/Shop/Floor"),
			Stock = require("../src/shared/GiftShop/Stock"),
			Store = Store,
			Shop = Shop,
			Save = Save,
			Recipes = require("../src/shared/Config/Recipes"),
			Materials = Materials,
			Customers = require("../src/shared/Shop/Customers"),
			Rating = require("../src/shared/GiftShop/Rating"),
			Orders = require("../src/shared/Shop/Orders"),
			Staff = require("../src/shared/Shop/Staff"),
			Run = require("../src/shared/Shop/Run"),
			Lines = require("../src/shared/Shop/Lines"),
			Year = require("../src/shared/GiftShop/Year"),
		},
		World = world,
		Analytics = {
			Event = function(_self, _who, name, _value)
				stats.Events[name] = (stats.Events[name] or 0) + 1
				return true
			end,
			Step = function(_self, who, index, name)
				local last = funnelLast[who] or 0
				if index <= last then
					fail(`{who.Name}'s funnel went from step {last} back to {index} ({name})`)
				end
				if Shop.Funnel.Names[index] ~= name then
					fail(`funnel step {index} logged as {name}, config says {Shop.Funnel.Names[index]}`)
				end
				funnelLast[who] = index
				return true
			end,
		},
		Now = function()
			return now
		end,
		Schedule = function(seconds, callback)
			table.insert(scheduled, { At = now + seconds, Run = callback })
		end,
		Random = random,
		IsStudio = function()
			return true
		end,
		-- WS10's holiday window: open for odd seeds, closed for even ones, and flipped now and then.
		Holiday = {
			Now = function()
				return 1_700_000_000 + now
			end,
			IsOpen = function(_at: number)
				return holidayOpen
			end,
			EndsAt = 1_800_000_000,
			PreviewDecor = false,
			StudioPreviewSeconds = 600,
		},
	} :: any)
	local snapshotsChecked = 0
	local runtime = Runtime.new(definition, data, function(who, snap)
		-- nil clears the client's view when a player leaves.
		local problem = if snap == nil then nil else checkSnapshot(snap)
		-- The first-sale guide (GuideController) reads every snapshot too: it must never throw, and a roll it
		-- points at must be a real material.
		if not problem and snap ~= nil then
			local ok, target = pcall(Guide.Target, snap)
			if not ok then
				problem = `Guide.Target threw: {target}`
			elseif target and target.Kind == "Roll" and not Materials.ByKey[target.Material :: string] then
				problem = `the guide points at an unknown material {target.Material}`
			elseif
				target
				and target.Kind == "Shelf"
				and (type(target.Slot) ~= "number" or target.Slot < 1 or target.Slot > Shop.ShelfSlots)
			then
				problem = `the guide points at shelf {target.Slot}`
			end
		end
		if problem then
			fail(`{who.Name}'s snapshot breaks the client contract: {problem}`)
		end
		snapshotsChecked += 1
	end, function()
		return now
	end)
	runtime:Start({
		DataService = data,
		PurchaseService = {
			-- Every third seed the owner owns 2x Bucks (co-op sales double through the owner's pass), and the
			-- ownership check sometimes fails to answer (Roblox's MarketplaceService can error).
			OwnsPass = function(_self, who, key)
				if random() < 0.02 then
					return false, false
				end
				return seed % 3 == 0 and who == owner and key == "DoubleCash", true
			end,
		},
	})

	local function shopSave(who: any): any?
		local profile = profiles[who]
		return if profile and profile.Data.Loops then profile.Data.Loops.Shop else nil
	end
	local function join(who: any)
		profiles[who] = profiles[who]
			or { Data = { Version = 1, Coins = 0, Charges = {}, Receipts = {}, Loops = {} } }
		online[who] = true
		runtime:RefreshPlayer(who)
	end
	local function leave(who: any)
		runtime:RemovePlayer(who)
		online[who] = nil
		tools[who] = nil
		for host, partner in partnerOf do
			if partner == who then
				partnerOf[host] = nil
			end
		end
	end
	local function advance(seconds: number)
		local target = now + seconds
		while true do
			local soonest: number? = nil
			for index, item in scheduled do
				if item.At <= target and (soonest == nil or item.At < scheduled[soonest].At) then
					soonest = index
				end
			end
			if not soonest then
				break
			end
			local item = table.remove(scheduled, soonest) :: any
			now = math.max(now, item.At)
			item.Run()
		end
		now = target
	end
	-- Where `who` is standing: the shop they help in, else their own.
	local function shopOf(who: any): any
		for host, partner in partnerOf do
			if partner == who then
				return host
			end
		end
		return who
	end
	local function press(who: any, action: string, payload: any)
		local host = shopOf(who)
		local fn = handlers[host]
		if fn then
			fn(action, payload, who)
		end
	end
	local function send(who: any, request: string, payload: any)
		runtime:Receive(who, request, payload)
	end

	-- Purposeful play for one player, so the fuzz reaches sales, Payment Day, bankruptcy and the off-season.
	local function playWell(who: any)
		local host = shopOf(who)
		local save = shopSave(host)
		if not save then
			return
		end
		local roll = random()
		if roll < 0.35 then
			-- Serve whoever is at a wrap station: grab the paper and ribbon they want, then wrap.
			local stations = counters[host] or {}
			local spot = if random() < 0.7 then 1 else 2
			local view = stations[spot] or stations[1]
			if not view then
				press(who, "GrabRoll", { Kind = pick({ "Paper", "Ribbon" }), Material = pick(materialKeys) })
				return
			end
			local want = if view.PaperOn then { "Ribbon", view.Ribbon } else { "Paper", view.Paper }
			local held: number? = nil
			for id, tool in toolsOf(who) do
				if tool.Kind == want[1] and tool.Material == want[2] then
					held = id
				end
			end
			if not held then
				press(who, "GrabRoll", { Kind = want[1], Material = want[2] })
				for id, tool in toolsOf(who) do
					if tool.Kind == want[1] and tool.Material == want[2] then
						held = id
					end
				end
			end
			if held then
				-- Sometimes the counter's prompt with nothing held out (Config/Shop.AutoPickRoll picks from hand).
				local equipped = if random() < 0.5 then held else pick(materialKeys)
				press(
					who,
					"Wrap",
					if random() < 0.3 then { RollId = equipped, Spot = spot, Prompt = true } else held
				)
			end
		elseif roll < 0.6 then
			-- Restock: a crate from the dock or backroom onto its shelf (or an empty one).
			if save.Carrying == nil then
				local docked = dock[host]
				if docked and #docked > 0 and random() < 0.5 then
					press(who, "TakeDock", math.floor(random() * #docked) + 1)
				else
					local line = pick(giftKeys)
					for key, entry in save.Stock do
						if entry.Backroom > 0 and (Store :: any).Lines and random() < 0.5 then
							line = key
						end
					end
					press(who, "TakeCrate", line)
				end
			end
			local slot = math.floor(random() * Shop.ShelfSlots) + 1
			for index = 1, Shop.ShelfSlots do
				local carried = save.Carrying
				if carried and (save.Shelves[index] == carried.Line or save.Shelves[index] == "") then
					slot = index
					break
				end
			end
			press(who, "StockShelf", slot)
			if random() < 0.3 then
				press(who, "ReturnCrate", nil)
			end
		elseif roll < 0.72 then
			send(who, "Order", pick(lineKeys))
		elseif roll < 0.76 then
			send(who, "Hire", pick(Shop.Staff.Roles))
		elseif roll < 0.79 then
			send(who, "Borrow", nil)
		elseif roll < 0.81 then
			send(who, "AddLine", pick(giftKeys))
		elseif roll < 0.83 then
			send(who, "BuyShopUpgrade", pick(Shop.Upgrades.Order))
		elseif roll < 0.87 then
			send(who, "StartRun", { Mode = if random() < 0.5 then "Solo" else "Partner" })
			send(who, "SeenIntro", nil)
		elseif roll < 0.91 then
			-- Studio shortcuts push the calendar along so Payment Days, bankruptcies and off-seasons happen.
			local command = pick({
				"SkipDays",
				"SkipDays",
				"PaymentDay",
				"AddBucks",
				"FillStock",
				"ResetShop",
				"OpenHoliday",
				"CloseHoliday",
				"ReplayReveal",
			})
			if command == "ResetShop" then
				-- The Studio "brand-new player" wipe: lifetime counts and the funnel legitimately start over.
				servedHigh[host], loggedHigh[host], funnelLast[host] = nil, nil, nil
			end
			send(who, "Debug", {
				Command = command,
				Amount = if command == "AddBucks" then pick({ 50, 300, 2000 }) else pick({ 1, 3, 7, 14 }),
			})
		elseif roll < 0.96 then
			-- The off-season: buy or borrow for a big upgrade, choose production, buy unlocks, open the season.
			local which = random()
			local nextUpgrade = if save.Run and save.Run.Season
				then Year.NextUpgrade(save.Run.Season)
				else nil
			if which < 0.3 then
				-- Mostly the next big buy on offer (they come in order); sometimes one that isn't.
				local key = if nextUpgrade and random() < 0.8 then nextUpgrade.Key else pick(upgradeKeys)
				send(who, "BuyUpgrade", { Key = key, Borrow = random() < 0.5 })
			elseif which < 0.45 then
				send(
					who,
					"SetProduction",
					{ Warehouse = pick({ "Warehouse1", "Warehouse2", "Warehouse3" }), Line = pick(giftKeys) }
				)
			elseif which < 0.6 then
				send(who, "BuyUnlock", pick(unlockKeys))
			else
				send(who, "OpenSeason", nil)
			end
		else
			press(who, "Computer", nil)
		end
	end

	-- Anything at all: real or made-up actions and requests with real or garbage payloads.
	local function playBadly(who: any)
		local payload = if random() < 0.5
			then pick(garbage)
			else pick({ pick(lineKeys), math.floor(random() * 9) - 1, pick(materialKeys) })
		if random() < 0.5 then
			press(who, pick(actions), payload)
		else
			send(who, pick(requests), payload)
		end
	end

	local function check()
		for _, who in players do
			local profile = profiles[who]
			if not profile then
				continue
			end
			local d = profile.Data
			if not isCount(d.Coins) then
				fail(`{who.Name} has {d.Coins} Bucks`)
			end
			local save = shopSave(who)
			if not save then
				continue
			end
			for line, entry in save.Stock do
				if not isCount(entry.Shelf) or not isCount(entry.Backroom) then
					fail(`{line} stock is Shelf {entry.Shelf} / Backroom {entry.Backroom}`)
				end
				if entry.Shelf > Store.ShelfCapacity then
					fail(`{line} has {entry.Shelf} on a {Store.ShelfCapacity}-unit shelf`)
				end
			end
			for slot, line in save.Shelves do
				if line ~= "" and not save.Stock[line] then
					fail(`shelf {slot} shows {line}, which the stock doesn't carry`)
				end
			end
			if save.Carrying and not isCount(save.Carrying.Units) then
				fail(`carrying {save.Carrying.Units} units`)
			end
			for line, units in save.Held do
				if not isCount(units) then
					fail(`customers hold {units} {line}`)
				end
			end
			if save.Served < (servedHigh[who] or 0) then
				fail(`{who.Name}'s Served went back from {servedHigh[who]} to {save.Served}`)
			end
			servedHigh[who] = save.Served
			if save.FunnelLogged < (loggedHigh[who] or 0) then
				fail(`{who.Name}'s FunnelLogged went back from {loggedHigh[who]} to {save.FunnelLogged}`)
			end
			loggedHigh[who] = save.FunnelLogged
			local year = save.Run and save.Run.Season and save.Run.Season.Number
			if type(year) == "number" and year > stats.MaxYear then
				stats.MaxYear = year
			end
			-- Normalizing a stored save again changes nothing.
			local once = Save.Ensure(deepCopy(save))
			local twice = Save.Ensure(deepCopy(once))
			if canon(once) ~= canon(twice) then
				fail(`Save.Ensure is not idempotent on {who.Name}'s save`)
			end
		end
	end

	join(owner)
	join(friend)
	join(stranger)
	check()

	for index = 1, STEPS do
		step = index
		stats.Steps += 1
		local ok, problem = pcall(function()
			local who = pick(players)
			local roll = random()
			if not online[who] then
				join(who)
				stats.Rejoins += 1
			elseif roll < 0.55 then
				playWell(who)
			elseif roll < 0.7 then
				playBadly(who)
			elseif roll < 0.73 then
				-- Partnering: the friend (or the stranger, who must be refused) asks to help in the owner's shop.
				local helper = if random() < 0.8 then friend else stranger
				if online[owner] and online[helper] and shopOf(helper) == helper then
					local fn = handlers[owner]
					if fn then
						fn("JoinAsPartner", nil, helper)
					end
				end
			elseif roll < 0.75 then
				local partner = partnerOf[owner]
				if partner then
					press(partner, "LeavePartner", nil)
				end
			elseif roll < 0.78 then
				-- Quit and rejoin: nothing in the shop is created or lost.
				local host = shopOf(who)
				local partner = partnerOf[who]
				local before = if shopSave(host) then canon(goods(shopSave(host))) else nil
				leave(who)
				if partner then
					-- The owner left: their partner is sent home.
					if partnerOf[who] ~= nil then
						fail("the partner is still helping in a shop whose owner left")
					end
				end
				join(who)
				stats.Rejoins += 1
				local after = if shopSave(host) then canon(goods(shopSave(host))) else nil
				if before ~= after then
					fail(`{who.Name} quit and rejoined and {host.Name}'s stock changed:\n{before}\n{after}`)
				end
			elseif roll < 0.8 then
				leave(who)
			else
				if random() < 0.01 then
					holidayOpen = not holidayOpen
				end
				advance(math.floor(random() * 25))
			end
		end)
		if not ok then
			fail(`a step threw: {problem}`)
		end
		check()
	end
	for _, who in players do
		if online[who] then
			leave(who)
		end
	end
	stats.Snapshots = snapshotsChecked
	return stats
end

local totals = { Sales = 0, Rejoins = 0, PartnerJoins = 0, MaxYear = 0, Snapshots = 0 }
local events: { [string]: number } = {}
for _, seed in SEEDS do
	local stats = play(seed)
	totals.Sales += stats.Sales
	totals.Rejoins += stats.Rejoins
	totals.PartnerJoins += stats.PartnerJoins
	totals.MaxYear = math.max(totals.MaxYear, stats.MaxYear)
	totals.Snapshots += stats.Snapshots
	for name, count in stats.Events do
		events[name] = (events[name] or 0) + count
	end
end

-- Proof it reaches the whole game, not just the first customer
assert(totals.Sales > 300, `the fuzz should actually sell, got {totals.Sales} sales`)
assert(totals.Rejoins >= 50, `the fuzz should rejoin often, got {totals.Rejoins}`)
assert(totals.PartnerJoins >= 10, `the fuzz should partner up, got {totals.PartnerJoins}`)
for _, name in
	{
		"RunStarted",
		"ShelfStocked",
		"CustomerServed",
		"CustomerWalkedOut",
		"SupplyOrdered",
		"StaffHired",
		"CreditDrawn",
		"PartnerJoined",
		"PlayerRejoined",
		"PaymentMade",
		"Bankrupt",
		"UpgradeBought",
		"ShopUpgradeBought",
	}
do
	assert((events[name] or 0) > 0, `the fuzz never reached {name}`)
end
assert(totals.MaxYear >= 2, `the fuzz should survive into a second year, got year {totals.MaxYear}`)
print(
	`ShopFuzz: {#SEEDS} seeds x {STEPS} steps, {totals.Sales} sales, {totals.Rejoins} rejoins, {totals.PartnerJoins} partner joins, year {totals.MaxYear}, {totals.Snapshots} snapshots match the client contract; no throws, invariants held`
)
