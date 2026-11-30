--!strict
-- Customers in the walkable shop (docs/BIBLE.md, Dec 1). Pure: a Crowd is plain data the loop keeps in its
-- state, and nothing here reads a clock or a random number on its own.
--
-- A customer walks in from the street (Arriving), goes to the shelf with the gift they want (ToShelf), looks
-- (Browsing), takes one off the shelf, walks to the wrap counter's queue (ToQueue) and waits (Waiting). The one
-- at the counter (Spot 1) gets wrapped: the paper they asked for, then the ribbon, from rolls the player holds.
-- Then they pay and walk out (Leaving). An empty shelf, or patience running out, sends them out with a 1-star
-- review, and a gift they were holding goes back on its shelf.
--
-- Step moves everyone along and takes gifts off (or puts them back on) the save's shelves it's given. Gifts in
-- customers' hands are counted in Crowd.Held so the loop can save them: leaving never loses stock.

local Decor = require("./Decor")
local Recipes = require("../Config/Recipes")
local Shop = require("../Config/Shop")
local Stock = require("../GiftShop/Stock")
local Store = require("../Config/Store")
local Tuning = require("../Config/Tuning")

export type Stage = "Arriving" | "ToShelf" | "Browsing" | "ToQueue" | "Waiting" | "Leaving"
export type Outcome = "Paid" | "Empty" | "GaveUp" | "Closed"
export type Customer = {
	Id: number,
	Stage: Stage,
	Since: number, -- when this stage began
	Seconds: number, -- how long its walk (or browse) takes; the world paces the walk to match
	Wants: string, -- gift line
	Slot: number, -- the shelf it's on
	Paper: string, -- Config/Materials keys on the bubble
	Ribbon: string,
	Holding: boolean, -- took the gift off the shelf
	Holiday: boolean?, -- brought a Sleigh Parcel from the street, outside shop stock
	Spot: number?, -- place in the queue; 1 is at the counter
	QueuedAt: number?, -- patience runs from here
	ReadyAt: number?, -- reached the counter; wrapping can start
	PaperOn: boolean,
	RibbonOn: boolean,
	Wrong: number, -- wrong rolls tried on this customer
	Penalty: number, -- patience seconds lost to wrong rolls
	PatienceBonus: number?, -- seconds from storefront decor when this customer arrived
	Outcome: Outcome?,
	Golden: boolean, -- pays GoldenPay times the price
	Type: string, -- a Config/Shop.Customers.Types key: who they are decides what they like and how patient
}
export type Crowd = {
	Customers: { Customer },
	NextId: number,
	NextArrival: number,
	Held: { [string]: number }, -- gifts in customers' hands, by line
	Spawned: number,
	FirstWish: boolean, -- the next customer gets Config/Shop.Customers.FirstWish
}
export type Changes = {
	Moved: { Customer }, -- new or changed stage, spot or hands; the world redraws these
	WalkedOut: { Customer }, -- each leaves a WalkOutStars review
	Gone: { Customer }, -- out of the door and off the street; the world removes them
	SaveChanged: boolean, -- a gift left or went back on a shelf
}
export type Roll = { Kind: string, Material: string, Uses: number }
export type WrapResult =
	"NoCustomer"
	| "NotReady"
	| "Paper"
	| "Done"
	| "PaperDone"
	| "PaperFirst"
	| "WrongPaper"
	| "WrongRibbon"
	| "RollShort"

local config = Shop.Customers
local sleigh = Recipes.ByKey.SleighParcel

local Customers = {}

local demand: { [string]: number } = {}
for _, entry in Store.Lines do
	demand[entry.Key] = entry.Demand
end
local typesByKey: { [string]: any } = {}
for _, kind in config.Types do
	typesByKey[kind.Key] = kind
end

local function likes(kind: any, line: string): boolean
	return table.find(kind.Likes, line) ~= nil
end

-- Picks from weighted entries with a roll in [0, 1).
local function weighted<T>(entries: { { Value: T, Weight: number } }, roll: number): T?
	local total = 0
	for _, entry in entries do
		total += entry.Weight
	end
	if total <= 0 then
		return nil
	end
	local remaining = math.clamp(roll, 0, 1 - 1e-9) * total
	for _, entry in entries do
		remaining -= entry.Weight
		if remaining < 0 then
			return entry.Value
		end
	end
	return entries[#entries].Value
end

-- Who walks in: each type is likelier for every line it likes on the shelves ("what you stock decides who
-- comes in").
function Customers.PickType(lines: { [string]: any }, roll: number, upgrades: { [string]: boolean }?): string
	local entries = {}
	for _, kind in config.Types do
		local liked = 0
		for line in lines do
			if likes(kind, line) then
				liked += 1
			end
		end
		local decorWeight = Decor.CustomerBonus(kind.Key, upgrades)
		table.insert(entries, { Value = kind.Key, Weight = kind.Weight * (1 + liked) * decorWeight })
	end
	return weighted(entries, roll) or config.Types[1].Key
end

-- What they ask for: lines on the shelves by demand, the ones their type likes LikeBoost times likelier.
function Customers.PickLine(typeKey: string, lines: { [string]: any }, roll: number): string?
	local kind = typesByKey[typeKey]
	local entries = {}
	for _, entry in Store.Lines do
		local line = entry.Key
		if lines[line] and entry.Kind == "Gift" then
			local boost = if kind and likes(kind, line) then config.LikeBoost else 1
			table.insert(entries, { Value = line, Weight = (demand[line] or 1) * boost })
		end
	end
	return weighted(entries, roll)
end

-- Seconds of patience a customer of this type has.
function Customers.PatienceSeconds(typeKey: string?): number
	local kind = if typeKey then typesByKey[typeKey] else nil
	return config.PatienceSeconds * (if kind then kind.Patience else 1)
end

-- A new crowd for a visit. firstWish: the shop has never served anyone, so the first customer wants the
-- tutorial's gift. The first customer of every visit is already inside.
function Customers.New(now: number, firstWish: boolean): Crowd
	return {
		Customers = {},
		NextId = 0,
		NextArrival = now,
		Held = {},
		Spawned = 0,
		FirstWish = firstWish,
	}
end

-- Seconds between arrivals for a rounded star rating and the number of gift lines on the shelves (more lines,
-- more customers; the opening two are the baseline).
function Customers.Interval(stars: number, lines: number?): number
	local base = config.ArrivalSeconds[math.clamp(math.floor(stars + 0.5), 1, #config.ArrivalSeconds)]
	local extra = math.max(0, (lines or #Shop.OpeningShelves) - #Shop.OpeningShelves)
	return base / (1 + config.LineBoost * extra)
end

-- Wraps' worth of paper a gift line takes.
function Customers.PaperUses(line: string): number
	return config.PaperUses[line] or 1
end

-- Share of patience left, 1 (just queued) to 0 (walking out).
function Customers.Patience(customer: Customer, now: number): number
	local queued = customer.QueuedAt
	if not queued then
		return 1
	end
	local seconds = Customers.PatienceSeconds(customer.Type) + (customer.PatienceBonus or 0)
	return math.clamp(1 - (now - queued + customer.Penalty) / seconds, 0, 1)
end

-- A wrapped gift's review: 5 stars, less one for a slow wrap, one more for a very slow one, one per wrong roll.
function Customers.Review(seconds: number, wrong: number): number
	local stars = 5 - wrong
	if seconds > config.WrapFastSeconds then
		stars -= 1
	end
	if seconds > config.WrapSlowSeconds then
		stars -= 1
	end
	return math.clamp(stars, 1, 5)
end

-- The customer standing at a given wrap station (spot 1 = primary counter, spot 2 = second station), if any.
function Customers.AtStation(crowd: Crowd, spot: number?): Customer?
	local target = spot or 1
	for _, customer in crowd.Customers do
		if customer.Spot == target and customer.Stage == "Waiting" then
			return customer
		end
	end
	return nil
end

-- The customer at the primary counter (spot 1), if any.
function Customers.Head(crowd: Crowd): Customer?
	return Customers.AtStation(crowd, 1)
end

-- Customers inside and not leaving.
function Customers.Active(crowd: Crowd): number
	local active = 0
	for _, customer in crowd.Customers do
		if customer.Stage ~= "Leaving" then
			active += 1
		end
	end
	return active
end

function Customers.HasHolidayOrder(crowd: Crowd): boolean
	for _, customer in crowd.Customers do
		if customer.Holiday and customer.Outcome == nil then
			return true
		end
	end
	return false
end

local function pick(list: { string }, roll: number): string
	return list[math.clamp(math.floor(roll * #list) + 1, 1, #list)]
end

local function hold(crowd: Crowd, line: string, delta: number)
	local held = (crowd.Held[line] or 0) + delta
	if held > 0 then
		crowd.Held[line] = held
	else
		crowd.Held[line] = nil
	end
end

-- A gift a customer put down goes back on its shelf, or to the backroom if the shelf has filled up since.
local function putBack(stock: Stock.Stock, line: string)
	local entry = stock[line]
	if not entry then
		return
	end
	if entry.Shelf < Store.ShelfCapacity then
		entry.Shelf += 1
	else
		entry.Backroom += 1
	end
end

local function spawn(
	crowd: Crowd,
	now: number,
	save: any,
	roll: () -> number,
	holidayOpen: boolean?
): Customer?
	local slots: { [string]: number } = {}
	local onShelves: Stock.Stock = {}
	for slot, line in save.Shelves do
		if save.Stock[line] then
			slots[line] = slot
			onShelves[line] = save.Stock[line]
		end
	end
	if next(onShelves) == nil then
		return nil
	end
	local first = config.FirstWish
	local line: string?, paper: string, ribbon: string
	local typeKey: string
	local holiday = holidayOpen == true
		and crowd.Spawned > 0
		and save.HolidayReward ~= true
		and slots.OversizedTeddy ~= nil
		and not Customers.HasHolidayOrder(crowd)
	if holiday then
		line, paper, ribbon = sleigh.Key, sleigh.Paper, sleigh.Ribbon
		typeKey = "Couple"
	elseif crowd.FirstWish and slots[first.Line] then
		line, paper, ribbon = first.Line, first.Paper, first.Ribbon
		-- The tutorial's customer is whoever likes the tutorial's gift.
		typeKey = config.Types[1].Key
		for _, kind in config.Types do
			if likes(kind, first.Line) then
				typeKey = kind.Key
				break
			end
		end
	else
		typeKey = Customers.PickType(onShelves, roll(), save.Upgrades)
		line = Customers.PickLine(typeKey, onShelves, roll())
		paper = pick(Shop.Papers, roll())
		ribbon = pick(Shop.Ribbons, roll())
	end
	crowd.FirstWish = false
	if not line then
		return nil
	end
	local inside = crowd.Spawned == 0
	local _, patienceBonus = Decor.CustomerBonus(typeKey, save.Upgrades)
	crowd.NextId += 1
	crowd.Spawned += 1
	local customer: Customer = {
		Id = crowd.NextId,
		Stage = if inside then "ToShelf" else "Arriving",
		Since = now,
		Seconds = if inside then config.ToShelfSeconds else config.WalkInSeconds,
		Wants = line,
		Slot = if holiday then 0 else slots[line],
		Paper = paper,
		Ribbon = ribbon,
		Holding = false,
		Holiday = if holiday then true else nil,
		Spot = nil,
		QueuedAt = nil,
		ReadyAt = nil,
		PaperOn = false,
		RibbonOn = false,
		Wrong = 0,
		Penalty = 0,
		PatienceBonus = patienceBonus,
		Outcome = nil,
		Golden = not holiday and not inside and roll() < config.GoldenChance,
		Type = typeKey,
	}
	table.insert(crowd.Customers, customer)
	return customer
end

-- Moves everyone along to `now`. `save` is the shop save (Stock and Shelves are changed in place when gifts
-- leave or return to shelves); `stars` is the rounded rating; `roll` returns numbers in [0, 1); `closed` stops
-- arrivals; `pace` (default 1) scales the time between them (Black Friday is busier); `stations` (default 1)
-- is the number of active wrap counter spots. holidayOpen allows a new limited ticket; active customers keep
-- their orders if the real-time window closes.
function Customers.Step(
	crowd: Crowd,
	now: number,
	save: any,
	stars: number,
	roll: () -> number,
	closed: boolean?,
	pace: number?,
	stations: number?,
	holidayOpen: boolean?
): Changes
	local stationCount = math.max(1, stations or 1)
	local maxQueue = config.QueueSpots + (stationCount - 1)
	local maxInShop = config.MaxInShop + (stationCount - 1)
	local changes: Changes = { Moved = {}, WalkedOut = {}, Gone = {}, SaveChanged = false }
	local marked: { [Customer]: boolean } = {}
	local function mark(customer: Customer)
		if not marked[customer] then
			marked[customer] = true
			table.insert(changes.Moved, customer)
		end
	end
	local function enter(customer: Customer, stage: Stage, seconds: number)
		customer.Stage = stage
		customer.Since = now
		customer.Seconds = seconds
		mark(customer)
	end
	local function leave(customer: Customer, outcome: Outcome)
		if customer.Holding then
			putBack(save.Stock, customer.Wants)
			hold(crowd, customer.Wants, -1)
			customer.Holding = false
			changes.SaveChanged = true
		end
		customer.Outcome = outcome
		customer.Spot = nil
		enter(customer, "Leaving", config.LeaveSeconds)
		table.insert(changes.WalkedOut, customer)
	end

	local queued = 0
	for _, customer in crowd.Customers do
		if customer.Spot then
			queued += 1
		end
	end
	local function joinQueue(customer: Customer)
		if queued < maxQueue then
			queued += 1
			customer.Spot = maxQueue + queued
			customer.QueuedAt = now
			enter(customer, "ToQueue", config.ToQueueSeconds)
		end
	end

	local staying: { Customer } = {}
	for _, customer in crowd.Customers do
		local finished = now >= customer.Since + customer.Seconds
		local stage = customer.Stage
		if stage == "Arriving" and finished then
			if customer.Holiday then
				joinQueue(customer)
			else
				enter(customer, "ToShelf", config.ToShelfSeconds)
			end
		elseif stage == "ToShelf" and finished then
			enter(customer, "Browsing", config.BrowseSeconds)
		elseif stage == "Browsing" and finished then
			if not customer.Holding then
				local entry = save.Stock[customer.Wants]
				if entry and entry.Shelf > 0 then
					entry.Shelf -= 1
					hold(crowd, customer.Wants, 1)
					customer.Holding = true
					changes.SaveChanged = true
					mark(customer)
				else
					leave(customer, "Empty")
				end
			end
			-- With the gift in hand, join the back of the queue once there's room (otherwise wait by the shelf).
			if customer.Holding then
				joinQueue(customer)
			end
		elseif stage == "ToQueue" and finished then
			enter(customer, "Waiting", 0)
			if customer.Spot and customer.Spot <= stationCount then
				customer.ReadyAt = now
			end
		end

		if
			(customer.Stage == "ToQueue" or customer.Stage == "Waiting")
			and Customers.Patience(customer, now) <= 0
		then
			queued -= 1
			leave(customer, "GaveUp")
		end

		if customer.Stage == "Leaving" and now >= customer.Since + customer.Seconds then
			table.insert(changes.Gone, customer)
		else
			table.insert(staying, customer)
		end
	end
	crowd.Customers = staying

	-- Close up the queue: customers already standing at an active wrap station stay put (never shifted mid-wrap),
	-- while waiting line members fill any empty station first and then pack tightly behind the stations.
	local stationTaken: { [number]: boolean } = {}
	local waitingLine: { Customer } = {}
	for _, customer in staying do
		local spot = customer.Spot
		if spot then
			if spot <= stationCount and not stationTaken[spot] then
				stationTaken[spot] = true
				-- If a waiting spot-2 customer just became a station customer (SecondWrapStation bought mid-line),
				-- let them step up to CustomerSpot2 and become wrappable.
				if customer.Stage == "Waiting" and customer.ReadyAt == nil then
					enter(customer, "Waiting", config.QueueStepSeconds)
					customer.ReadyAt = now + config.QueueStepSeconds
				end
			else
				table.insert(waitingLine, customer)
			end
		end
	end
	table.sort(waitingLine, function(a, b)
		return (a.Spot :: number) < (b.Spot :: number)
	end)
	local function assignSpot(customer: Customer, spot: number)
		if customer.Spot ~= spot then
			customer.Spot = spot
			if customer.Stage == "Waiting" then
				enter(customer, "Waiting", config.QueueStepSeconds)
				if spot <= stationCount then
					customer.ReadyAt = now + config.QueueStepSeconds
				end
			else
				mark(customer)
			end
		end
	end
	local cursor = 1
	for spot = 1, stationCount do
		if not stationTaken[spot] and cursor <= #waitingLine then
			assignSpot(waitingLine[cursor], spot)
			stationTaken[spot] = true
			cursor += 1
		end
	end
	local nextQueueSpot = stationCount + 1
	while cursor <= #waitingLine do
		assignSpot(waitingLine[cursor], nextQueueSpot)
		nextQueueSpot += 1
		cursor += 1
	end

	-- Arrivals: the next customer comes in once it's time and there's room (never while the shop is closed).
	if not closed and now >= crowd.NextArrival and Customers.Active(crowd) < maxInShop then
		local lines = 0
		for _, shelved in save.Shelves do
			if save.Stock[shelved] then
				lines += 1
			end
		end
		crowd.NextArrival = now + Customers.Interval(stars, lines) * (pace or 1)
		local customer = spawn(crowd, now, save, roll, holidayOpen)
		if customer then
			mark(customer)
		end
	end
	return changes
end

-- Closing time (Payment Day): everyone still shopping heads out without a review, and gifts they were holding
-- go back on their shelves. Returns the changes, like Step.
function Customers.Close(crowd: Crowd, now: number, save: any): Changes
	local changes: Changes = { Moved = {}, WalkedOut = {}, Gone = {}, SaveChanged = false }
	for _, customer in crowd.Customers do
		if customer.Stage ~= "Leaving" then
			if customer.Holding then
				putBack(save.Stock, customer.Wants)
				hold(crowd, customer.Wants, -1)
				customer.Holding = false
				changes.SaveChanged = true
			end
			customer.Outcome = "Closed"
			customer.Spot = nil
			customer.Stage = "Leaving"
			customer.Since = now
			customer.Seconds = config.LeaveSeconds
			table.insert(changes.Moved, customer)
		end
	end
	return changes
end

-- Uses a held roll on the customer at wrap station `spot` (default 1): their paper first, then their ribbon.
-- A wrong roll costs patience and uses nothing. "Done" means the ribbon is on and the customer can be charged.
function Customers.Wrap(crowd: Crowd, now: number, roll: Roll, spot: number?): (WrapResult, Customer?)
	local customer = Customers.AtStation(crowd, spot or 1)
	if not customer or customer.RibbonOn then
		return "NoCustomer", nil
	end
	local ready = customer.ReadyAt
	if not ready or now < ready then
		return "NotReady", customer
	end
	if roll.Kind == "Paper" then
		if customer.PaperOn then
			return "PaperDone", customer
		end
		if roll.Material ~= customer.Paper then
			customer.Wrong += 1
			customer.Penalty += config.WrongRollSeconds
			return "WrongPaper", customer
		end
		local uses = Customers.PaperUses(customer.Wants)
		if roll.Uses < uses then
			return "RollShort", customer
		end
		roll.Uses -= uses
		customer.PaperOn = true
		return "Paper", customer
	elseif roll.Kind == "Ribbon" then
		if not customer.PaperOn then
			return "PaperFirst", customer
		end
		if roll.Material ~= customer.Ribbon then
			customer.Wrong += 1
			customer.Penalty += config.WrongRollSeconds
			return "WrongRibbon", customer
		end
		if roll.Uses < 1 then
			return "RollShort", customer
		end
		roll.Uses -= 1
		customer.RibbonOn = true
		return "Done", customer
	end
	return "NoCustomer", nil
end

-- A wrapped customer pays and heads out. Returns what they pay for the gift and their review. The gift left the
-- shelf when they took it, so only the hand count changes.
function Customers.Finish(crowd: Crowd, customer: Customer, now: number): (number, number)
	local stars = Customers.Review(now - (customer.ReadyAt or now), customer.Wrong)
	if customer.Golden then
		stars = math.max(stars, config.GoldenMinStars)
	end
	if customer.Holding then
		hold(crowd, customer.Wants, -1)
		customer.Holding = false
	end
	customer.Outcome = "Paid"
	customer.Spot = nil
	customer.Stage = "Leaving"
	customer.Since = now
	customer.Seconds = config.LeaveSeconds
	local price = if customer.Holiday
		then Tuning.RecipeValues.SleighParcel
		else Stock.Price(customer.Wants) or 0
	return if customer.Golden then price * config.GoldenPay else price, stars
end

return table.freeze(Customers)
