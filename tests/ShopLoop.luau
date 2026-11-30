--!strict
-- The walkable shop's loop (docs/BIBLE.md, day 1) through the production Runtime with a fake world:
-- the shop opens pre-stocked and draws its shelves and backroom crates; carrying a crate and stocking a shelf;
-- the walk-up refusals (hands full, wrong shelf, full shelf, no crate); claiming an empty shelf; putting a
-- crate back; grabbing rolls as tools with uses; and leaving with things in hand loses nothing.
-- Customers (Dec 1): the first one is already inside, takes a toy and comes to the counter; wrapping with the
-- rolls in hand (paper first, wrong rolls, nothing in hand); paying the price plus tip and a review; the queue
-- and the counter drawn; an empty shelf sends a customer out with 1 star; leaving mid-visit loses nothing.

local Loop = require("../src/server/Loops/Shop/Loop")
local ProfileSchema = require("../src/server/Data/ProfileSchema")
local Runtime = require("../src/server/Services/LoopService/Runtime")
local Store = require("../src/shared/Config/Store")
local Shop = require("../src/shared/Config/Shop")
local Tuning = require("../src/shared/Config/Tuning")
local EventWindow = require("../src/shared/Utils/EventWindow")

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

local player = { Name = "Tester", UserId = 9 } :: any
local profiles: { [any]: any } = {}
local now = 0
local unixNow = Tuning.EVENT_START - 1
local holidayShown: { boolean } = {}
local holidayRewardShown = false
local shelvesShown: { [number]: { Line: string?, Units: number } } = {}
local backroomShown: { [string]: number } = {}
local carrying: any = nil
local tools: { [number]: any } = {}
local notices: { string } = {}
local handler: ((string, any) -> ())? = nil
local mounts, unmounts = 0, 0
local shownCustomers: { [number]: any } = {}
local removed: { number } = {}
local counter: any = nil
local counters: { [number]: any } = {}
local wrongs: { number } = {}
local paidShown: { { Id: number, Amount: number, Stars: number } } = {}
local ratingShown: number? = nil
local hint: string? = nil
local dockShown: { any } = {}
local computerOpened = 0
local partnerDoor: { [any]: boolean } = {}
local partners: { [any]: any } = {}
local staffShown: { [string]: boolean } = {}
local upgradesShown: { [string]: boolean } = {}
local warehousesShown: { [string]: boolean } = {}
local statusShown: { [string]: any } = {}
local passes: { [string]: boolean } = {}
local inStudio = true
local events: { [string]: number } = {}
local eventValues: { [string]: number? } = {}
local funnel: { { Index: number, Name: string } } = {}
local scheduled: { { At: number, Run: () -> () } } = {}

local world: Loop.World = {
	Mount = function()
		mounts += 1
		return "Plot3"
	end,
	Unmount = function()
		unmounts += 1
		handler = nil
		table.clear(tools)
		carrying = nil
	end,
	Bind = function(_player, fn)
		handler = fn
	end,
	ShowShelf = function(_player, slot, line, units)
		shelvesShown[slot] = { Line = line, Units = units }
	end,
	ShowBackroom = function(_player, crates)
		table.clear(backroomShown)
		for _, crate in crates do
			backroomShown[crate.Line] = crate.Units
		end
	end,
	ShowCarry = function(_player, crate)
		carrying = if crate then table.clone(crate) else nil
	end,
	GiveRoll = function(_player, id, roll)
		tools[id] = table.clone(roll)
	end,
	UpdateRoll = function(_player, id, uses)
		if uses < 1 then
			tools[id] = nil
		else
			tools[id].Uses = uses
		end
	end,
	Notify = function(_player, text)
		table.insert(notices, text)
	end,
	ShowCustomer = function(_player, view)
		shownCustomers[view.Id] = table.clone(view)
	end,
	RemoveCustomer = function(_player, id)
		shownCustomers[id] = nil
		table.insert(removed, id)
	end,
	SetPatience = function(_player, id, share)
		if shownCustomers[id] then
			shownCustomers[id].Patience = share
		end
	end,
	ShowCounter = function(_player, view, spot)
		local slot = spot or 1
		counters[slot] = if view then table.clone(view) else nil
		if slot == 1 then
			counter = counters[1]
		end
	end,
	Wrong = function(_player, id)
		table.insert(wrongs, id)
	end,
	Paid = function(_player, id, amount, stars)
		table.insert(paidShown, { Id = id, Amount = amount, Stars = stars })
	end,
	ShowRating = function(_player, average)
		ratingShown = average
	end,
	Hint = function(_player, text)
		hint = text
	end,
	ShowDock = function(_player, crates)
		dockShown = {}
		for _, crate in crates do
			table.insert(dockShown, table.clone(crate))
		end
	end,
	OpenComputer = function()
		computerOpened += 1
	end,
	SetPartnerDoor = function(owner, open)
		partnerDoor[owner] = open
	end,
	AddPartner = function(owner, partner)
		partners[owner] = partner
	end,
	RemovePartner = function(owner, _partner)
		partners[owner] = nil
	end,
	ShowStaff = function(_player, hired)
		staffShown = table.clone(hired)
	end,
	ShowUpgrades = function(_player, upgrades)
		upgradesShown = table.clone(upgrades)
	end,
	ShowWarehouses = function(_player, owned)
		warehousesShown = table.clone(owned)
	end,
	ShowHoliday = function(_player, shown)
		table.insert(holidayShown, shown)
	end,
	ShowHolidayReward = function(_player, earned)
		holidayRewardShown = earned
	end,
	SetStatus = function(_player, status)
		for key, value in status do
			statusShown[key] = value
		end
	end,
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
		-- The real profile copy: it refuses anything ProfileStore can't save (sparse arrays, mixed tables).
		local draft = assert(ProfileSchema.Copy(profile.Data), "the profile must stay saveable") :: any
		local ok, reason = edit(draft)
		if ok then
			profile.Data = draft
		end
		return ok, reason
	end,
}

local holiday = {
	Now = function()
		return unixNow
	end,
	IsOpen = function(at: number)
		return EventWindow.IsOpen(true, Tuning.EVENT_START, Tuning.EVENT_END, at)
	end,
	EndsAt = Tuning.EVENT_END,
	PreviewDecor = false,
	StudioPreviewSeconds = Tuning.HolidayPreviewSeconds,
}

local definition = Loop.Create({
	Shared = {
		Floor = require("../src/shared/Shop/Floor"),
		Stock = require("../src/shared/GiftShop/Stock"),
		Store = Store,
		Shop = Shop,
		Save = require("../src/shared/Shop/Save"),
		Recipes = require("../src/shared/Config/Recipes"),
		Materials = require("../src/shared/Config/Materials"),
		Customers = require("../src/shared/Shop/Customers"),
		Rating = require("../src/shared/GiftShop/Rating"),
		Orders = require("../src/shared/Shop/Orders"),
		Staff = require("../src/shared/Shop/Staff"),
		Run = require("../src/shared/Shop/Run"),
		Lines = require("../src/shared/Shop/Lines"),
		Year = require("../src/shared/GiftShop/Year"),
	},
	World = world,
	Holiday = holiday,
	Analytics = {
		Event = function(_self, _player, name, value)
			events[name] = (events[name] or 0) + 1
			eventValues[name] = value
			return true
		end,
		Step = function(_self, _player, index, name)
			table.insert(funnel, { Index = index, Name = name })
			return true
		end,
	},
	Now = function()
		return now
	end,
	Schedule = function(seconds, callback)
		table.insert(scheduled, { At = now + seconds, Run = callback })
	end,
	Random = function()
		return 0.1
	end,
	IsStudio = function()
		return inStudio
	end,
})
local snapshots: { [any]: any } = {}
local runtime = Runtime.new(definition, data, function(who, snap)
	snapshots[who] = snap
end, function()
	return now
end)
runtime:Start({
	DataService = data,
	PurchaseService = {
		OwnsPass = function(_self, _who, key)
			return passes[key] == true, true
		end,
	},
})

local function join(saved: any?)
	profiles[player] = { Data = saved or { Version = 1, Coins = 0, Charges = {}, Receipts = {}, Loops = {} } }
	runtime:RefreshPlayer(player)
end
local function leave(): any
	local saved = deepCopy(profiles[player].Data)
	runtime:RemovePlayer(player)
	return saved
end
local function press(action: string, payload: any?)
	local fn = assert(handler, "the world was bound")
	fn(action, payload)
end
local function save(): any
	return profiles[player].Data.Loops.Shop
end
-- Advances the clock, firing scheduled callbacks (the customer tick) as they come due.
local function run(seconds: number)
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
local function coins(): number
	return profiles[player].Data.Coins
end

-- Opening: the shop is mounted, pre-stocked and drawn
join()
assert(mounts == 1 and snapshots[player].Plot == "Plot3", "the shop is on a plot")
assert(snapshots[player].Sound.Seq == 0 and not snapshots[player].Sound.Kind, "no cue stored on join")
assert(holidayShown[1] == false and not snapshots[player].Holiday.Open, "outside the holiday window")
assert(next(warehousesShown) == nil, "new shops start with all warehouse lots for sale")
assert(
	shelvesShown[1].Line == "BoxedToy" and shelvesShown[1].Units == Store.ShelfCapacity,
	"a full toy shelf"
)
assert(shelvesShown[2].Line == "CookieTin" and shelvesShown[3].Line == nil, "cookies, then empty shelves")
assert(
	backroomShown.BoxedToy == Store.CrateSize and backroomShown.CookieTin == Store.CrateSize,
	"crates in back"
)
assert(backroomShown.PaperRoll == nil, "supplies aren't crates on the floor")

-- Nothing in hand: stocking asks for a crate
press("StockShelf", 1)
assert(notices[#notices]:find("crate"), "grab a crate first")

-- Sell a few (as customers will), then carry a crate and restock
save().Stock.BoxedToy.Shelf = 2
press("TakeCrate", "BoxedToy")
assert(carrying and carrying.Line == "BoxedToy" and carrying.Units == Store.CrateSize, "a crate in hand")
assert(
	backroomShown.BoxedToy == nil and save().Carrying.Units == Store.CrateSize,
	"the backroom is empty; saved in hand"
)
press("TakeCrate", "CookieTin")
assert(notices[#notices]:find("hands are full"), "one crate at a time")
press("StockShelf", 2)
assert(notices[#notices]:find("something else"), "toys don't go on the cookie shelf")
press("StockShelf", 1)
assert(shelvesShown[1].Units == Store.ShelfCapacity, "restocked")
assert(carrying and carrying.Units == Store.CrateSize - (Store.ShelfCapacity - 2), "the rest stays in hand")
press("StockShelf", 1)
assert(notices[#notices]:find("full"), "a full shelf says so")
press("ReturnCrate")
assert(carrying == nil and backroomShown.BoxedToy == Store.CrateSize - (Store.ShelfCapacity - 2), "put back")

-- An empty shelf takes a new line
press("TakeCrate", "CookieTin")
press("StockShelf", 4)
assert(notices[#notices]:find("own shelf"), "cookies already have a shelf")
press("ReturnCrate")

-- A new line on a shelf past an empty one (slot 4 with 3 empty) still saves (ProfileStore needs dense arrays)
save().Stock.SledKit = { Shelf = 0, Backroom = Store.CrateSize }
press("TakeCrate", "SledKit")
press("StockShelf", 4)
assert(shelvesShown[4].Line == "SledKit" and shelvesShown[3].Line == nil, "the sled kit takes shelf 4")
assert(
	save().Shelves[3] == "" and save().Shelves[4] == "SledKit" and #save().Shelves == Shop.ShelfSlots,
	"dense"
)
press("ReturnCrate")
assert(ProfileSchema.Copy(profiles[player].Data), "and it saves")

-- Wrapping rolls: tools with uses, from the backroom's supply
local paper = save().Stock.PaperRoll.Backroom
press("GrabRoll", { Kind = "Paper", Material = "Cranberry" })
press("GrabRoll", { Kind = "Ribbon", Material = "GoldStar" })
assert(
	tools[1] and tools[1].Material == "Cranberry" and tools[1].Uses == Shop.UsesPerRoll,
	"a cranberry roll"
)
assert(tools[2] and tools[2].Kind == "Ribbon", "a gold ribbon spool")
assert(
	save().Stock.PaperRoll.Backroom == paper - Shop.UsesPerRoll and #save().Rolls == 2,
	"taken from stock, saved"
)
press("GrabRoll", { Kind = "Paper", Material = "Glitter" })
assert(tools[3] == nil, "only real colours")
save().Stock.RibbonSpool.Backroom = 0
press("GrabRoll", { Kind = "Ribbon", Material = "RedBow" })
assert(notices[#notices]:find("Out of ribbon"), "out of ribbon says so")
press("Computer")
assert(computerOpened == 1, "the computer opens its screen")
press("Nonsense", { 1, 2 })

-- Leave holding a crate and two rolls: nothing is lost
press("TakeCrate", "CookieTin")
local cookies = save().Stock.CookieTin.Backroom + save().Carrying.Units
local paperNow = save().Stock.PaperRoll.Backroom
local saved = leave()
assert(unmounts == 1, "the shop is taken down")
join(saved)
assert(save().Stock.CookieTin.Backroom == cookies and save().Carrying == nil, "the crate went back")
assert(save().Stock.PaperRoll.Backroom == paperNow + Shop.UsesPerRoll and #save().Rolls == 0, "and the paper")
assert(carrying == nil and next(tools) == nil, "empty hands after rejoining")
local again = leave()
join(again)
assert(save().Stock.CookieTin.Backroom == cookies, "rejoining twice doesn't duplicate anything")

-- Customers ------------------------------------------------------------------------------------------------
local Customers = require("../src/shared/Shop/Customers")
local Rating = require("../src/shared/GiftShop/Rating")
local Stock = require("../src/shared/GiftShop/Stock")
local customerConfig = Shop.Customers

local function runUntil(check: () -> boolean, limit: number, what: string)
	local waited = 0
	while not check() do
		assert(waited < limit, `timed out waiting: {what}`)
		run(customerConfig.TickSeconds)
		waited += customerConfig.TickSeconds
	end
end
local function rollId(material: string): number
	for id, tool in tools do
		if tool.Material == material then
			return id
		end
	end
	error(`no {material} roll in hand`)
end

leave()
table.clear(scheduled)
table.clear(notices)
join()
assert(ratingShown == Rating.Average(Rating.Opening()), "the sign shows the opening rating")
-- The start screen: no customers and no clock until the run starts
assert(snapshots[player].Run.Phase == "Start", "a new player starts at the start screen")
run(5)
assert(next(shownCustomers) == nil and save().Run.Season.Elapsed == 0, "the shop waits")
runtime:Receive(player, "StartRun", { Mode = "Party" })
assert(snapshots[player].Run.Phase == "Start" and notices[#notices]:find("Solo"), "Solo or Partner only")
local coinsAtStart = coins()
runtime:Receive(player, "StartRun", { Mode = "Solo" })
assert(snapshots[player].Run.Phase == "Season", "the run is on")
assert(coins() == coinsAtStart + Shop.Run.OpeningLoan, "the bank lent the opening loan")
assert(notices[#notices]:find("Pay back"), "and says what's owed")
runtime:Receive(player, "SeenIntro")
assert(save().Run.IntroSeen and snapshots[player].Run.IntroSeen, "the letter shows once")
run(customerConfig.TickSeconds)
local firstId = next(shownCustomers)
local first = firstId and shownCustomers[firstId]
assert(first and first.Stage == "ToShelf", "a customer is already inside")
assert(
	first.Wants == "BoxedToy" and first.Paper == "Cranberry" and first.Ribbon == "GoldStar",
	"the tutorial wish"
)
assert(hint and hint:find("shopping"), "the first hint")

runUntil(function()
	return save().Held.BoxedToy == 1
end, 20, "the customer takes a toy")
assert(save().Stock.BoxedToy.Shelf == Store.ShelfCapacity - 1, "one toy off the shelf, saved")
assert(shelvesShown[1].Units == Store.ShelfCapacity - 1, "the shelf shows it")
assert(shownCustomers[firstId].Carry == "Gift" and shownCustomers[firstId].Bubble, "in hand, bubble up")

runUntil(function()
	return counter ~= nil
end, 20, "the toy reaches the counter")
assert(counter.Line == "BoxedToy" and not counter.PaperOn, "the toy is on the counter")
assert(shownCustomers[firstId].Carry == nil and shownCustomers[firstId].Spot == 1, "set down at the counter")
-- The first-sale guide (Shop/Guide) reads the snapshot, so reaching the counter publishes one (ChatGPT, Nov 30).
local Guide = require("../src/shared/Shop/Guide")
local guided = Guide.Target(snapshots[player])
assert(
	guided and guided.Kind == "Roll" and guided.RollKind == "Paper" and guided.Material == counter.Paper,
	"the snapshot shows the counter customer, so the guide points at their paper"
)
run(1)
assert(shownCustomers[firstId].Patience < 1, "patience is running")

-- Wrapping with what's in hand
assert(hint and hint:find("Cranberry paper and Gold ribbon"), `what to grab ({hint})`)
press("Wrap", nil)
assert(notices[#notices]:find("They want Cranberry paper"), "nothing in hand: what to grab")
press("GrabRoll", { Kind = "Paper", Material = "Cranberry" })
press("GrabRoll", { Kind = "Ribbon", Material = "GoldStar" })
press("GrabRoll", { Kind = "Paper", Material = "PinePlaid" })
local paperId, ribbonId, plaidId = rollId("Cranberry"), rollId("GoldStar"), rollId("PinePlaid")
assert(hint and hint:find("Tap Wrap") and hint:find("Cranberry paper"), "then how to use it")
press("Wrap", ribbonId)
assert(notices[#notices]:find("Paper first"), "paper first")
assert(snapshots[player].Sound.Seq == 0, "refusing an out-of-order wrap stays quiet")
press("Wrap", plaidId)
assert(snapshots[player].Sound.Seq == 1 and snapshots[player].Sound.Kind == "Wrong", "one wrong-paper cue")
assert(
	wrongs[#wrongs] == firstId and notices[#notices]:find("Cranberry paper"),
	"wrong paper: the bubble shakes"
)
assert(tools[plaidId].Uses == Shop.UsesPerRoll, "and nothing is used")
press("Wrap", paperId)
assert(snapshots[player].Sound.Seq == 2 and snapshots[player].Sound.Kind == "Paper", "one paper cue")
assert(counter.PaperOn and not counter.RibbonOn, "the paper's on")
assert(hint and hint:find("Gold ribbon"), "now the ribbon")
assert(tools[paperId].Uses == Shop.UsesPerRoll - 1, "one wrap of paper used")
assert(
	save().Rolls[1].Uses + save().Rolls[2].Uses + save().Rolls[3].Uses == 3 * Shop.UsesPerRoll - 1,
	"saved"
)
local before = coins()
-- The counter's Wrap prompt with nothing held out (Config/Shop.AutoPickRoll) uses the ribbon they want from hand
assert(hint and hint:find("tap Wrap again"), "the ribbon hint says to tap Wrap")
-- The prompt prefers the right roll from hand even with the wrong one equipped (here the plaid paper)
press("Wrap", { RollId = plaidId, Spot = 1, Prompt = true })
assert(snapshots[player].Sound.Seq == 3 and snapshots[player].Sound.Kind == "Sale", "one manual sale cue")
local price = Stock.Price("BoxedToy") :: number
local expectedStars = Customers.Review(0, 1)
local reviews = Rating.Opening()
Rating.Add(reviews, expectedStars)
local expectedPay = price + Rating.Tip(price, reviews)
assert(coins() - before == expectedPay, `paid {coins() - before}, expected {expectedPay}`)
local pop = paidShown[#paidShown]
assert(
	pop.Id == firstId and pop.Amount == expectedPay and pop.Stars == expectedStars,
	"+Bucks and stars shown"
)
assert(save().Served == 1 and save().Reviews[#save().Reviews] == expectedStars, "served and reviewed, saved")
assert(save().Held.BoxedToy == nil and counter == nil, "the counter is clear")
assert(
	shownCustomers[firstId].Stage == "Leaving" and shownCustomers[firstId].Carry == "Parcel",
	"out with the parcel"
)
assert(tools[ribbonId].Uses == Shop.UsesPerRoll - 1, "one wrap of ribbon used")
assert(events.CustomerServed == 1, "logged")
assert(statusShown.StoreUnlocked == true and statusShown.StoreAllowed == true, "the store button unlocks")
assert(hint and hint:find("computer"), "after the first sale: the first upgrade")

-- The first upgrade: a new product line from the computer
local firstLine = Shop.Lines[1]
assert(snapshots[player].NextLine.Line == firstLine.Line, "on offer at the computer")
local toComputer = Guide.Target(snapshots[player])
assert(toComputer and toComputer.Kind == "Computer", "the guide points at the computer after the first sale")
local bucks = coins()
runtime:Receive(player, "AddLine", Shop.Lines[2].Line)
assert(coins() == bucks and notices[#notices]:find("isn't on offer"), "only the next line")
runtime:Receive(player, "AddLine", firstLine.Line)
assert(coins() == bucks - firstLine.Cost, "paid")
assert(save().Shelves[3] == firstLine.Line and shelvesShown[3].Line == firstLine.Line, "on shelf 3")
assert(save().Stock[firstLine.Line].Shelf == Store.ShelfCapacity, "stocked")
assert(hint == nil, "the tutorial is done")
assert(snapshots[player].NextLine.Line == Shop.Lines[2].Line, "the next line is on offer")
assert(
	Guide.Target(snapshots[player]) == nil,
	"the guide stops pointing at the computer once the line is bought"
)

-- The onboarding funnel so far (this player's shop was reset to new before the customer section)
local logged: { [string]: boolean } = {}
for _, entry in funnel do
	logged[entry.Name] = true
end
for _, key in { "ShopOpened", "RunStarted", "FirstRoll", "FirstPaper", "FirstSale", "FirstProduct" } do
	local index = table.find(Shop.Funnel.Steps, key) :: number
	assert(logged[Shop.Funnel.Names[index]], `funnel step {key}`)
end
assert(
	events.FirstSaleSeconds == 1 and (events.FirstSaleOnTime or 0) + (events.FirstSaleLate or 0) == 1,
	"timed"
)
assert(events.FirstUpgradeSeconds == 1 and eventValues.FirstUpgradeSeconds, "the first upgrade is timed too")
runUntil(function()
	return table.find(removed, firstId) ~= nil
end, 20, "the customer leaves")

-- An empty shelf: the next customer walks out with 1 star
save().Stock.BoxedToy.Shelf = 0
save().Stock.CookieTin.Shelf = 0
local served = save().Served
runUntil(function()
	return (events.CustomerWalkedOut or 0) >= 1
end, 60, "a customer finds the shelf empty")
assert(save().Reviews[#save().Reviews] == customerConfig.WalkOutStars, "a 1-star review")
assert(notices[#notices]:find("shelf was empty"), "and the player hears about it")
assert(save().Served == served, "nobody was served")
-- The guide beam (Shop/Guide) now points at the crates for the empty shelves, from the published snapshot
assert(save().Stock.BoxedToy.Backroom > 0 or save().Stock.CookieTin.Backroom > 0, "crates in back")
local restock = Guide.Target(snapshots[player])
assert(restock and restock.Kind == "Crates", "the guide points at the crates for an empty shelf")

-- Leaving while a customer holds a gift loses nothing
save().Stock.BoxedToy.Shelf = Store.ShelfCapacity
save().Stock.CookieTin.Shelf = Store.ShelfCapacity
runUntil(function()
	local held = save().Held
	return (held.BoxedToy or 0) + (held.CookieTin or 0) > 0
end, 60, "another customer takes a gift")
local heldLine = if save().Held.BoxedToy then "BoxedToy" else "CookieTin"
local total = save().Stock[heldLine].Shelf + save().Stock[heldLine].Backroom + save().Held[heldLine]
local midVisit = leave()
join(midVisit)
assert(next(save().Held) == nil, "the customer's gift is back")
assert(save().Stock[heldLine].Shelf + save().Stock[heldLine].Backroom == total, "in the backroom, none lost")

-- Ordering at the computer: pay, the truck comes, the crate waits at the loading door
local Orders = require("../src/shared/Shop/Orders")
local orderConfig = Shop.Orders
local toyCost = Orders.Cost("BoxedToy") :: number
profiles[player].Data.Coins = toyCost - 1
runtime:Receive(player, "Order", "BoxedToy")
assert(notices[#notices]:find("Not enough Bucks") and coins() == toyCost - 1, "can't afford it")
profiles[player].Data.Coins = toyCost * 10
runtime:Receive(player, "Order", "Nope")
assert(coins() == toyCost * 10, "junk orders are refused before paying")
runtime:Receive(player, "Order", "BoxedToy")
assert(coins() == toyCost * 9 and #save().Pending == 1, "paid, on the truck, saved")
assert(snapshots[player].Pending[1].Line == "BoxedToy", "the screen shows it coming")
local paperBefore = save().Stock.PaperRoll.Backroom
runtime:Receive(player, "Order", "PaperRoll")
run(orderConfig.DeliverySeconds + customerConfig.TickSeconds)
assert(
	#dockShown == 1 and dockShown[1].Line == "BoxedToy" and #save().Dock == 1,
	"a crate at the loading door"
)
assert(save().Stock.PaperRoll.Backroom == paperBefore + orderConfig.SupplyUnits, "paper straight to the back")
assert(#save().Pending == 0 and notices[#notices]:find("Delivery"), "delivered, and the player hears")
assert(snapshots[player].Sound.Kind == "Delivery", "the loading dock arrival has a cue")
if carrying then
	press("ReturnCrate")
end
press("TakeDock", 1)
assert(carrying and carrying.Line == "BoxedToy" and carrying.Units == Store.CrateSize, "carrying it in")
assert(#dockShown == 0 and #save().Dock == 0, "the dock is clear")
local backroomToys = save().Stock.BoxedToy.Backroom
press("ReturnCrate")
assert(save().Stock.BoxedToy.Backroom == backroomToys + Store.CrateSize, "stored in the backroom")

-- An order still on the truck when the player leaves arrives on the next visit
runtime:Receive(player, "Order", "CookieTin")
local away = leave()
assert(#away.Loops.Shop.Pending == 1, "saved on the way")
join(away)
run(customerConfig.TickSeconds)
assert(#save().Dock >= 1 and save().Dock[#save().Dock].Line == "CookieTin", "it came while they were out")

-- Staff: hiring at the computer, the stocker refilling, the wrapper serving a customer left at the counter
local staffConfig = Shop.Staff
profiles[player].Data.Coins = staffConfig.Stocker.Cost - 1
runtime:Receive(player, "Hire", "Stocker")
assert(notices[#notices]:find("Not enough Bucks") and not save().Staff.Stocker, "can't afford a stocker")
profiles[player].Data.Coins = staffConfig.Stocker.Cost + staffConfig.Wrapper.Cost
runtime:Receive(player, "Hire", "Stocker")
assert(save().Staff.Stocker and coins() == staffConfig.Wrapper.Cost, "stocker hired")
assert(staffShown.Stocker and not staffShown.Wrapper, "the stocker stands in the shop")
runtime:Receive(player, "Hire", "Stocker")
assert(coins() == staffConfig.Wrapper.Cost and notices[#notices]:find("already"), "only once")
save().Stock.CookieTin.Shelf = 1
save().Stock.CookieTin.Backroom = Store.CrateSize
run(staffConfig.Stocker.Seconds + customerConfig.TickSeconds)
assert(save().Stock.CookieTin.Shelf > 1, "the stocker refilled the cookie shelf")
runtime:Receive(player, "Hire", "Wrapper")
assert(save().Staff.Wrapper and coins() == 0, "wrapper hired")
local staffRow = snapshots[player].Staff
assert(
	staffRow[1].Role == "Stocker" and staffRow[1].Hired and staffRow[2].Hired,
	"the screen shows who's hired"
)
save().Stock.BoxedToy.Shelf = Store.ShelfCapacity
save().Stock.CookieTin.Shelf = Store.ShelfCapacity
local servedBefore = save().Served
runUntil(function()
	return save().Served > servedBefore
end, 120, "the wrapper serves a customer")
assert(save().Reviews[#save().Reviews] == staffConfig.Wrapper.Stars, "the wrapper's review")
assert(events.CustomerServedByStaff == 1, "logged as served by staff")
assert(snapshots[player].Sound.Kind == "StaffSale", "the staff sale has its own cue")
local plainSale = paidShown[#paidShown]
local plainWant = shownCustomers[plainSale.Id] and shownCustomers[plainSale.Id].Wants
assert(plainWant and plainSale.Amount < 2 * (Stock.Price(plainWant) :: number), "a normal sale")

-- 2x Cash (a pass, placeholder id): sales pay double
passes.DoubleCash = true
local servedSoFar = save().Served
runUntil(function()
	return save().Served > servedSoFar
end, 120, "another sale with 2x Cash")
local doubled = paidShown[#paidShown]
local doubledWant = shownCustomers[doubled.Id] and shownCustomers[doubled.Id].Wants
assert(doubledWant and doubled.Amount >= 2 * (Stock.Price(doubledWant) :: number), "2x Cash doubles it")
passes.DoubleCash = nil
assert(coins() > 0 and events.CustomerServedByStaff == 2, "paid, logged")

-- The credit line: borrow at the computer, owed back with interest on Payment Day
local creditConfig = Shop.Run.Credit
local beforeBorrow = coins()
local owedBefore = snapshots[player].Run.Owed
runtime:Receive(player, "Borrow")
assert(coins() == beforeBorrow + creditConfig.Step, "the bank lent a step")
assert(
	snapshots[player].Run.Owed == owedBefore + math.ceil(creditConfig.Step * (1 + creditConfig.Interest)),
	"owed back"
)
assert(save().Run.Drawn == creditConfig.Step, "saved")
for _ = 2, creditConfig.Limit // creditConfig.Step + 1 do
	runtime:Receive(player, "Borrow")
end
assert(save().Run.Drawn == creditConfig.Limit and notices[#notices]:find("won't lend"), "up to the limit")

-- Payment Day, the off-season, bankruptcy, Legacy and a new business
local RunModule = require("../src/shared/Shop/Run")
local seasonSeconds = Store.Year.SeasonSeconds
local function runView(): any
	return snapshots[player].Run
end
local year = runView().Year
local owed = runView().Owed
local elapsed = save().Run.Season.Elapsed
assert(elapsed > 0 and runView().Phase == "Season", "the calendar has been running and is saved")
run(seasonSeconds - elapsed - 2)
local announced = {}
for _, text in notices do
	if text:find("Black Friday") then
		announced.BlackFriday = true
	elseif text:find("Christmas Eve") then
		announced.ChristmasEve = true
	end
end
assert(
	announced.BlackFriday and announced.ChristmasEve,
	"Black Friday and the Christmas Eve rush were announced"
)
profiles[player].Data.Coins = owed + 100
run(4)
assert(runView().Phase == "OffSeason" and runView().Summary.Paid, "Payment Day: paid")
assert(coins() == 100 and runView().Summary.After == 100, "the payment taken, the rest kept")
assert(notices[#notices]:find("Payment Day"), "the player hears")
run(10)
local shoppers = 0
for _, view in shownCustomers do
	if view.Stage ~= "Leaving" then
		shoppers += 1
	end
end
assert(shoppers == 0 and next(save().Held) == nil, "the shop closed: everyone left, gifts back on shelves")
runtime:Receive(player, "BuyUnlock", "HeadStart")
assert(notices[#notices]:find("already open") or notices[#notices]:find("Legacy"), "no unlocks mid-run")
-- Off-season big buys: a warehouse with Bucks, then the bulk deal on an expansion loan
local yearConfig = Store.Year
local warehouse = yearConfig.Upgrades[1]
assert(runView().NextUpgrade.Key == warehouse.Key, "the first warehouse is on offer")
profiles[player].Data.Coins = warehouse.Cost - 1
runtime:Receive(player, "BuyUpgrade", { Key = warehouse.Key })
assert(notices[#notices]:find("borrow it"), "not enough Bucks: the bank can lend it")
assert(not warehousesShown[warehouse.Key], "a refused purchase leaves the lot for sale")
profiles[player].Data.Coins = warehouse.Cost + 1000
runtime:Receive(player, "BuyUpgrade", { Key = warehouse.Key })
assert(coins() == 1000 and #runView().Warehouses == 1, "a warehouse, paid for")
assert(warehousesShown[warehouse.Key], "a paid warehouse appears")
local withWarehouse = leave()
join(withWarehouse)
assert(warehousesShown[warehouse.Key], "the saved warehouse appears on rejoin")
runtime:Receive(player, "SetProduction", { Warehouse = warehouse.Key, Line = "CookieTin" })
assert(runView().Warehouses[1].Line == "CookieTin", "it'll make cookies")
local deal = yearConfig.Upgrades[2]
runtime:Receive(player, "BuyUpgrade", { Key = deal.Key, Borrow = true })
assert(coins() == 1000 and #save().Run.Loans == 1, "the bulk deal on a loan: nothing paid now")
local cookiesBefore = save().Stock.CookieTin.Backroom
runtime:Receive(player, "OpenSeason")
assert(runView().Phase == "Season" and runView().Year == year + 1, "the next year")
local unitCost = math.floor((Stock.Price("CookieTin") :: number) * yearConfig.OwnCostShare)
assert(
	save().Stock.CookieTin.Backroom == cookiesBefore + yearConfig.WarehouseUnits,
	"the warehouse made its cookies"
)
assert(coins() == 1000, "nothing paid up front")
assert(save().Run.Bill == yearConfig.WarehouseUnits * unitCost, "billed on Payment Day at its own cost")
assert(runView().Owed >= RunModule.Payment(save().Run) + save().Run.Bill, "on this year's bill")
assert(notices[#notices - 1]:find("Made over the year"), "the player hears what was made")
local Orders2 = require("../src/shared/Shop/Orders")
local crate = snapshots[player].Catalog[1]
assert(
	crate.Cost == math.floor((Orders2.Cost(crate.Line) :: number) * yearConfig.BulkDealShare),
	"crates cost less"
)
assert(runView().Installments > 0, "the loan's installment is on this year's bill")
assert(runView().Owed > RunModule.Payment(save().Run, year), "this year's payment is bigger")

-- Year two: short of the payment, bankrupt
local save2 = save()
save2.Run.Sales = save2.Run.Sales -- (sales counted since the run began)
run(seasonSeconds - 1)
profiles[player].Data.Coins = runView().Owed - 1
run(2)
assert(runView().Phase == "Bankrupt" and not runView().Summary.Paid, "bankrupt")
assert(next(warehousesShown) == nil, "warehouse lots go back on sale at bankruptcy")
assert(
	coins() == 0 and runView().Legacy > 0 and runView().Summary.Legacy == runView().Legacy,
	"Legacy earned"
)
assert(notices[#notices]:find("Bankrupt"), "the player hears")

-- Spend Legacy, then a new business with the unlock
local legacy = runView().Legacy
local headStart = Shop.Run.Unlocks[1]
assert(headStart.Key == "HeadStart", "setup: the first unlock is the day-one stocker")
save().Run.Legacy = math.max(legacy, headStart.Cost)
local restored = deepCopy(profiles[player].Data)
leave()
join(restored)
assert(runView().Phase == "Bankrupt", "a rejoin keeps the bankruptcy screen")
runtime:Receive(player, "BuyUnlock", headStart.Key)
assert(save().Run.Unlocks.HeadStart and runView().Unlocks[1].Owned, "unlocked")
save().Stock.BoxedToy.Shelf = 0
save().Staff.Wrapper = true
runtime:Receive(player, "StartRun", { Mode = "Solo" })
assert(runView().Phase == "Season" and runView().Year == 1, "a new business, year one")
assert(coins() == RunModule.OpeningLoan(save().Run), "a fresh loan, nothing else carried over")
assert(
	save().Stock.BoxedToy.Shelf == Store.ShelfCapacity and save().Shelves[1] == "BoxedToy",
	"opening stock"
)
assert(save().Staff.Stocker and not save().Staff.Wrapper, "the unlock's stocker; other staff gone")
assert(staffShown.Stocker and not staffShown.Wrapper, "and the shop shows them")
assert(save().Run.Runs == 2 and save().Run.Unlocks.HeadStart, "Legacy and unlocks kept")

-- Studio shortcuts (docs/PLAYTEST.md): refused outside Studio
local debugBucks = coins()
inStudio = false
runtime:Receive(player, "Debug", { Command = "AddBucks", Amount = 500 })
assert(coins() == debugBucks, "not outside Studio")
inStudio = true
runtime:Receive(player, "Debug", { Command = "AddBucks", Amount = 500 })
assert(coins() == debugBucks + 500, "AddBucks")
local dayBefore = snapshots[player].Run.Day
runtime:Receive(player, "Debug", { Command = "SkipDays", Amount = 7 })
assert(snapshots[player].Run.Day == dayBefore + 7, "SkipDays")
save().Stock.BoxedToy.Shelf = 0
runtime:Receive(player, "Debug", { Command = "FillStock" })
assert(
	save().Stock.BoxedToy.Shelf == Store.ShelfCapacity and shelvesShown[1].Units == Store.ShelfCapacity,
	"FillStock"
)
profiles[player].Data.Coins = 100000
runtime:Receive(player, "Debug", { Command = "PaymentDay" })
assert(snapshots[player].Run.Phase == "OffSeason" and snapshots[player].Run.Summary.Paid, "PaymentDay")
runtime:Receive(player, "Debug", { Command = "ResetShop" })
assert(
	snapshots[player].Run.Phase == "Start" and save().Served == 0 and save().Run.Runs == 0,
	"ResetShop: a new player"
)
assert(
	save().Stock.BoxedToy.Shelf == Store.ShelfCapacity and next(save().Staff) == nil,
	"with the opening shop"
)
runtime:Receive(player, "Debug", { Command = "Nope" })
assert(notices[#notices]:find("Unknown debug command"), "unknown commands say so")
assert(ProfileSchema.Copy(profiles[player].Data), "still saveable")

-- Funnel monotonicity & standalone PlayerRejoined (Dot's backfill check):
-- After ResetShop above, the save's Funnel was wiped. Rejoining before any sale logs PlayerRejoined as a
-- standalone custom event and emits ONLY step 1 (ShopOpened) on the first rejoin and ZERO steps on the next
-- (never backfilling FirstSale or FirstPaymentDay).
local funnelBeforeRejoin = #funnel
local rejoinedBefore = events.PlayerRejoined or 0
local firstRejoin = leave()
join(firstRejoin)
assert(events.PlayerRejoined == rejoinedBefore + 1, "PlayerRejoined logs as a standalone custom event")
assert(
	#funnel == funnelBeforeRejoin + 1 and funnel[#funnel].Index == 1,
	"after ResetShop only step 1 (ShopOpened) fires, never backfilling later steps"
)
local secondRejoin = leave()
join(secondRejoin)
assert(events.PlayerRejoined == rejoinedBefore + 2, "each return visit logs PlayerRejoined")
assert(#funnel == funnelBeforeRejoin + 1, "rejoining before FirstSale emits zero funnel steps (no backfill)")

-- Buying OversizedTeddy with the 500-Buck loan before completing FirstSale must NOT emit step 6 yet, so
-- Roblox never backfills FirstSale. Once FirstRoll -> FirstPaper -> FirstSale complete, steps 3..6 emit in order.
local startCount = #funnel
runtime:Receive(player, "StartRun", { Mode = "Solo" })
assert(#funnel == startCount + 1 and funnel[#funnel].Index == 2, "step 2: RunStarted")
local upgradesBefore = events.FirstUpgradeSeconds or 0
runtime:Receive(player, "AddLine", Shop.Lines[1].Line)
assert(events.FirstUpgradeSeconds == upgradesBefore + 1, "timed FirstUpgrade fires immediately")
assert(#funnel == startCount + 1, "step 6 does NOT emit before FirstSale (zero backfill)")
runUntil(function()
	return counter ~= nil
end, 30, "first customer reaches the counter")
press("GrabRoll", { Kind = "Paper", Material = counter.Paper })
press("GrabRoll", { Kind = "Ribbon", Material = counter.Ribbon })
local pId, rId: number? = nil, nil
for id, roll in tools do
	if roll.Kind == "Paper" and roll.Material == counter.Paper then
		pId = id
	elseif roll.Kind == "Ribbon" and roll.Material == counter.Ribbon then
		rId = id
	end
end
press("Wrap", assert(pId, "paper roll id"))
press("Wrap", assert(rId, "ribbon spool id"))
assert(
	#funnel == startCount + 5
		and funnel[startCount + 2].Index == 3
		and funnel[startCount + 3].Index == 4
		and funnel[startCount + 4].Index == 5
		and funnel[startCount + 5].Index == 6,
	"steps 3..6 flush in exact sequential order once FirstSale completes"
)

-- Payment Day 3-week warning spend guard (BIBLE.md §5): Hire and AddLine cannot dip below Run.Owed during Warning,
-- while supplier restock Orders remain open so the shop can earn toward Payment Day.
local warnDays = Store.Year.SeasonDays - Store.Year.TaxWarningDays + 1
runtime:Receive(player, "Debug", { Command = "SkipDays", Amount = warnDays })
assert(snapshots[player].Run.Warning == true, "in the 3-week Payment Day warning window")
local owedNow = snapshots[player].Run.Owed
local nextLineOffer = snapshots[player].NextLine
assert(nextLineOffer ~= nil, "SledKit is next line")
profiles[player].Data.Coins = owedNow + nextLineOffer.Cost - 1
runtime:Receive(player, "AddLine", nextLineOffer.Line)
assert(
	coins() == owedNow + nextLineOffer.Cost - 1 and notices[#notices]:find("Payment Day"),
	"AddLine refused when it would dip below Payment Day owed"
)
profiles[player].Data.Coins = owedNow + Shop.Staff.Stocker.Cost - 1
runtime:Receive(player, "Hire", "Stocker")
assert(
	coins() == owedNow + Shop.Staff.Stocker.Cost - 1
		and not save().Staff.Stocker
		and notices[#notices]:find("Payment Day"),
	"Hire refused when it would dip below Payment Day owed"
)
-- Supplier orders still work during the warning so the player can restock to earn Bucks.
local orderCost = Orders.Cost("BoxedToy") :: number
profiles[player].Data.Coins = owedNow
runtime:Receive(player, "Order", "BoxedToy")
assert(coins() == owedNow - orderCost, "supplier restock Order still allowed during warning")
-- With enough Bucks above Owed, Hire succeeds during the warning.
profiles[player].Data.Coins = owedNow + Shop.Staff.Stocker.Cost
runtime:Receive(player, "Hire", "Stocker")
assert(save().Staff.Stocker and coins() == owedNow, "Hire allowed when Owed remains covered")

-- Bankruptcy restart removes any remaining Leaving customer models so none leak or collide on Customer1.
runUntil(function()
	return next(shownCustomers) ~= nil
end, 30, "a customer is in the shop before Payment Day")
profiles[player].Data.Coins = 0
runtime:Receive(player, "Debug", { Command = "PaymentDay" })
assert(snapshots[player].Run.Phase == "Bankrupt", "bankrupt with a Leaving walker still on screen")
assert(next(shownCustomers) ~= nil, "customer is still walking out")
runtime:Receive(player, "StartRun", { Mode = "Solo" })
assert(next(shownCustomers) == nil, "starting a new business removes all remaining Leaving customers")

-- Second Wrap Station upgrade (WS9): buy at computer, Payment Day guard, Station 2 wrap, faster Wrapper, reset
local stationCost = Shop.Upgrades.SecondWrapStation.Cost
assert(snapshots[player].Stations == 1, "starts with 1 wrap station")
assert(
	#snapshots[player].Upgrades >= 1
		and snapshots[player].Upgrades[1].Key == "SecondWrapStation"
		and not snapshots[player].Upgrades[1].Owned,
	"SecondWrapStation listed on computer"
)
profiles[player].Data.Coins = stationCost - 1
runtime:Receive(player, "BuyShopUpgrade", "SecondWrapStation")
assert(
	not save().Upgrades.SecondWrapStation and notices[#notices]:find("Not enough Bucks"),
	"cannot buy SecondWrapStation when short on Bucks"
)
-- Payment Day warning blocks BuyShopUpgrade if it would dip below Owed
runtime:Receive(player, "Debug", { Command = "SkipDays", Amount = warnDays })
assert(snapshots[player].Run.Warning == true, "in warning window for upgrade guard test")
local owedForUpgrade = snapshots[player].Run.Owed
profiles[player].Data.Coins = owedForUpgrade + stationCost - 1
runtime:Receive(player, "BuyShopUpgrade", "SecondWrapStation")
assert(
	not save().Upgrades.SecondWrapStation and notices[#notices]:find("Payment Day"),
	"BuyShopUpgrade blocked when it would dip below Payment Day owed"
)
-- With Owed covered, BuyShopUpgrade succeeds and opens Station 2
profiles[player].Data.Coins = owedForUpgrade + stationCost
runtime:Receive(player, "BuyShopUpgrade", "SecondWrapStation")
assert(
	save().Upgrades.SecondWrapStation
		and coins() == owedForUpgrade
		and snapshots[player].Stations == 2
		and upgradesShown.SecondWrapStation == true,
	"SecondWrapStation purchased and mounted"
)
assert(snapshots[player].Upgrades[1].Owned == true, "snapshot marks upgrade owned")
local upgradeSound = snapshots[player].Sound
assert(upgradeSound.Kind == "Upgrade", "the completed second-station purchase has a cue")
runtime:Receive(player, "BuyShopUpgrade", "SecondWrapStation")
assert(notices[#notices]:find("already have"), "duplicate upgrade buy refused")
assert(snapshots[player].Sound.Seq == upgradeSound.Seq, "a refused purchase is silent")

-- Two customers fill Station 1 and Station 2 side-by-side; wrapping Station 2 works without disturbing Station 1
runtime:Receive(player, "Debug", { Command = "FillStock" })
runUntil(function()
	return counters[1] ~= nil and counters[2] ~= nil
end, 60, "two customers stand at Station 1 and Station 2")
local st2View = counters[2]
press("GrabRoll", { Kind = "Paper", Material = st2View.Paper })
press("GrabRoll", { Kind = "Ribbon", Material = st2View.Ribbon })
local p2Id, r2Id: number? = nil, nil
for id, roll in tools do
	if roll.Kind == "Paper" and roll.Material == st2View.Paper then
		p2Id = id
	elseif roll.Kind == "Ribbon" and roll.Material == st2View.Ribbon then
		r2Id = id
	end
end
local servedBeforeSt2 = save().Served
press("Wrap", { RollId = assert(p2Id, "station 2 paper roll"), Spot = 2 })
assert(counters[2] and counters[2].PaperOn == true, "paper applied on Station 2")
assert(counters[1] and counters[1].PaperOn == false, "Station 1 untouched while wrapping Station 2")
press("Wrap", { RollId = assert(r2Id, "station 2 ribbon spool"), Spot = 2 })
assert(save().Served == servedBeforeSt2 + 1, "Station 2 sale recorded")

-- Hired Wrapper serves Station 2 at the faster StationSeconds cadence (12 s < 20 s)
runUntil(function()
	return counters[1] ~= nil and counters[2] ~= nil
end, 60, "two customers stand at stations 1 and 2 for the Wrapper")
profiles[player].Data.Coins = owedForUpgrade + Shop.Staff.Wrapper.Cost + 100
runtime:Receive(player, "Hire", "Wrapper")
assert(save().Staff.Wrapper, "Wrapper hired")
local servedBeforeWrapper = save().Served
run(Shop.Staff.Wrapper.StationSeconds + 2)
assert(
	save().Served >= servedBeforeWrapper + 1,
	"Wrapper finishes Station 2 within the faster StationSeconds cadence"
)

-- Bankruptcy + restart resets SecondWrapStation back to 1 station
profiles[player].Data.Coins = 0
runtime:Receive(player, "Debug", { Command = "PaymentDay" })
assert(snapshots[player].Run.Phase == "Bankrupt", "bankrupt with SecondWrapStation owned")
runtime:Receive(player, "StartRun", { Mode = "Solo" })
assert(
	not save().Upgrades.SecondWrapStation
		and snapshots[player].Stations == 1
		and not upgradesShown.SecondWrapStation,
	"new business resets SecondWrapStation back to 1 station"
)

-- Real-time holiday changes reach an existing shop. One event start and end, independent of the season clock.
local changesBefore = #holidayShown
unixNow = Tuning.EVENT_START
run(customerConfig.TickSeconds)
assert(
	snapshots[player].Holiday.Open and snapshots[player].Holiday.EndsAt == Tuning.EVENT_END,
	"opens at start"
)
assert(#holidayShown == changesBefore + 1 and holidayShown[#holidayShown], "dressing appears once")
runtime:Receive(player, "Order", "BoxedToy")
run(orderConfig.DeliverySeconds + customerConfig.TickSeconds)
assert(snapshots[player].Sound.Kind == "HolidayDelivery", "trucks arriving during the event have a sting")
assert(#holidayShown == changesBefore + 1, "ticks do not remount the layer")
unixNow = Tuning.EVENT_END
run(customerConfig.TickSeconds)
assert(not snapshots[player].Holiday.Open, "closes at the configured end")
assert(#holidayShown == changesBefore + 2 and not holidayShown[#holidayShown], "dressing comes down")

inStudio = false
runtime:Receive(player, "Debug", { Command = "OpenHoliday" })
assert(not snapshots[player].Holiday.Open, "live servers refuse the preview")
inStudio = true
runtime:Receive(player, "Debug", { Command = "OpenHoliday" })
assert(snapshots[player].Holiday.Open and holidayShown[#holidayShown], "Studio previews the event off-season")
assert(snapshots[player].Holiday.EndsAt == unixNow + Tuning.HolidayPreviewSeconds, "usable preview countdown")
unixNow += Tuning.HolidayPreviewSeconds
run(customerConfig.TickSeconds)
assert(not snapshots[player].Holiday.Open and not holidayShown[#holidayShown], "Studio preview expires")
runtime:Receive(player, "Debug", { Command = "OpenHoliday" })
runtime:Receive(player, "Debug", { Command = "CloseHoliday" })
assert(not snapshots[player].Holiday.Open and not holidayShown[#holidayShown], "Studio preview closes early")

holiday.PreviewDecor = true
local holidaySave = leave()
join(holidaySave)
assert(holidayShown[#holidayShown] and not snapshots[player].Holiday.Open, "early dressing without countdown")

-- Decor is bought through the normal computer action and uses the same season and warning guards.
local decorCost = Shop.Upgrades.Fireplace.Cost
profiles[player].Data.Coins = decorCost - 1
runtime:Receive(player, "BuyShopUpgrade", "Fireplace")
assert(not upgradesShown.Fireplace and coins() == decorCost - 1, "can't afford a fireplace")
runtime:Receive(player, "Debug", { Command = "SkipDays", Amount = warnDays })
local decorOwed = runView().Owed
profiles[player].Data.Coins = decorOwed + decorCost - 1
runtime:Receive(player, "BuyShopUpgrade", "Fireplace")
assert(not upgradesShown.Fireplace and notices[#notices]:find("Payment Day"), "protects the bank payment")
profiles[player].Data.Coins = decorOwed + decorCost
runtime:Receive(player, "BuyShopUpgrade", "Fireplace")
assert(
	upgradesShown.Fireplace and save().Upgrades.Fireplace and coins() == decorOwed,
	"install and save decor"
)
assert(notices[#notices]:find("Cozy fireplace"), "the upgrade message describes what was bought")
runtime:Receive(player, "BuyShopUpgrade", "Fireplace")
assert(coins() == decorOwed, "repeat purchase leaves the balance alone")
local withFireplace = leave()
join(withFireplace)
assert(upgradesShown.Fireplace, "the fireplace is redrawn on rejoin")

runtime:Receive(player, "Debug", { Command = "PaymentDay" })
assert(runView().Phase == "OffSeason", "paid while keeping the fireplace")
runtime:Receive(player, "BuyShopUpgrade", "ToyTrain")
assert(not upgradesShown.ToyTrain and notices[#notices]:find("Open a season"), "decor requires a season")
runtime:Receive(player, "BuyUpgrade", { Key = warehouse.Key, Borrow = true })
assert(
	warehousesShown[warehouse.Key] and coins() == 0,
	"financed warehouses appear without an upfront charge"
)
runtime:Receive(player, "OpenSeason")
runtime:Receive(player, "Debug", { Command = "PaymentDay" })
runtime:Receive(player, "StartRun", { Mode = "Solo" })
assert(not upgradesShown.Fireplace and not save().Upgrades.Fireplace, "a new business clears decor")
assert(next(warehousesShown) == nil, "the new business starts with empty lots")

-- A limited visitor brings their own parcel after the first product is on display.
runtime:Receive(player, "Debug", { Command = "OpenHoliday" })
run(30)
assert(
	not snapshots[player].Holiday.LimitedName and not holidayRewardShown,
	"the first product gates the order"
)
runtime:Receive(player, "AddLine", "OversizedTeddy")
profiles[player].Data.Coins = Shop.Upgrades.SecondWrapStation.Cost + Shop.Staff.Wrapper.Cost
runtime:Receive(player, "BuyShopUpgrade", "SecondWrapStation")
runtime:Receive(player, "Hire", "Wrapper")
runtime:Receive(player, "Debug", { Command = "FillStock" })
press("GrabRoll", { Kind = "Paper", Material = "Cranberry" })
press("GrabRoll", { Kind = "Ribbon", Material = "GoldStar" })
local holidayStation = 0
runUntil(function()
	for spot, view in counters do
		if view.Line == "SleighParcel" then
			holidayStation = spot
		end
	end
	return holidayStation > 0
end, 120, "the limited visitor reaches a wrap station")
assert(snapshots[player].Holiday.LimitedName == "Sleigh Parcel", "countdown names the limited parcel")
assert(
	save().Stock.SleighParcel == nil and save().Held.SleighParcel == nil,
	"the visitor uses their own gift"
)
run(Shop.Staff.Wrapper.StationSeconds + 1)
assert(
	counters[holidayStation].Line == "SleighParcel" and not save().HolidayReward,
	"staff do not wrap the holiday parcel"
)

runtime:Receive(player, "Debug", { Command = "CloseHoliday" })
assert(not snapshots[player].Holiday.Open and not snapshots[player].Holiday.LimitedName, "the timer ends")
assert(counters[holidayStation].Line == "SleighParcel", "an assigned order survives the cutoff")
local holidayPaper = { RollId = rollId("Cranberry"), Spot = holidayStation }
local holidayRibbon = { RollId = rollId("GoldStar"), Spot = holidayStation }
local awardBefore = coins()
press("Wrap", holidayRibbon)
assert(not save().HolidayReward and coins() == awardBefore, "ribbon first does not earn anything")
press("Wrap", holidayPaper)
press("Wrap", holidayRibbon)
local basePrice = Tuning.RecipeValues.SleighParcel
assert(coins() - awardBefore == basePrice + Rating.Tip(basePrice, save().Reviews), "holiday payout plus tip")
assert(
	save().HolidayReward and holidayRewardShown and snapshots[player].Holiday.Reward,
	"reward saved and drawn"
)
assert(snapshots[player].Sound.Kind == "HolidaySale", "holiday delivery cue")
local awardAfter = coins()
press("Wrap", holidayRibbon)
assert(coins() == awardAfter, "a second press cannot duplicate the award")
assert(save().Stock.SleighParcel == nil and save().Held.SleighParcel == nil, "no special stock after sale")

local holidayEarned = leave()
join(holidayEarned)
assert(not snapshots[player].Holiday.Open and holidayRewardShown, "closed-event rejoin redraws the reward")
profiles[player].Data.Coins = 0
runtime:Receive(player, "Debug", { Command = "PaymentDay" })
runtime:Receive(player, "StartRun", { Mode = "Solo" })
assert(save().HolidayReward and holidayRewardShown, "new businesses keep the display and bell")
runtime:Receive(player, "AddLine", "OversizedTeddy")
runtime:Receive(player, "Debug", { Command = "OpenHoliday" })
run(45)
assert(
	not snapshots[player].Holiday.LimitedName,
	"a shop that earned the reward does not get a second special"
)

print(
	"Shop loop: stock, wrapping, payouts, decor, warehouses, holiday order, one-time reward and rejoin passed"
)
