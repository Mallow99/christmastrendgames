--!strict
-- Customers (src/shared/Shop/Customers.luau): the first customer is already inside with the tutorial wish; the
-- walk → browse → take → queue → wait timeline; wrapping paper then ribbon with held rolls (wrong rolls, a short
-- roll, the teddy's three wraps of paper); paying and the review; walking out at an empty shelf or out of
-- patience (the gift goes back); the queue shuffling forward; arrivals paced by the rating; the shop's limit.

local Customers = require("../src/shared/Shop/Customers")
local Shop = require("../src/shared/Config/Shop")
local Stock = require("../src/shared/GiftShop/Stock")
local Store = require("../src/shared/Config/Store")

local config = Shop.Customers

local function newSave(): any
	return { Stock = Stock.Opening(), Shelves = { "BoxedToy", "CookieTin" } }
end

local function roller(values: { number }): () -> number
	local index = 0
	return function()
		index = index % #values + 1
		return values[index]
	end
end

local function step(crowd: any, now: number, save: any, roll: (() -> number)?): any
	return Customers.Step(crowd, now, save, 4, roll or roller({ 0.1 }))
end

-- Runs Step every tick from `from` to `to`, returning every customer that walked out.
local function run(crowd: any, from: number, to: number, save: any, roll: (() -> number)?): { any }
	local out = {}
	local t = from
	while t <= to + 1e-9 do
		local changes = step(crowd, t, save, roll)
		for _, customer in changes.WalkedOut do
			table.insert(out, customer)
		end
		t += config.TickSeconds
	end
	return out
end

-- Pure helpers
assert(
	Customers.Interval(4) == config.ArrivalSeconds[4] and Customers.Interval(9) == config.ArrivalSeconds[5],
	"pace"
)
assert(Customers.Interval(0) == config.ArrivalSeconds[1], "a terrible shop still gets someone")
assert(Customers.Interval(4, 2) == config.ArrivalSeconds[4], "the opening two lines are the baseline")
assert(
	math.abs(Customers.Interval(4, 4) - config.ArrivalSeconds[4] / (1 + 2 * config.LineBoost)) < 1e-9,
	"two more lines: more customers"
)
assert(
	Customers.PaperUses("OversizedTeddy") == 3 and Customers.PaperUses("BoxedToy") == 1,
	"big gifts, more paper"
)
assert(Customers.Review(1, 0) == 5, "quick and right")
assert(Customers.Review(config.WrapFastSeconds + 1, 0) == 4, "a bit slow")
assert(Customers.Review(config.WrapSlowSeconds + 1, 0) == 3, "slow")
assert(Customers.Review(1, 9) == 1, "never below 1")

-- The first customer: inside at once, with the tutorial's wish
local save = newSave()
local crowd = Customers.New(0, true)
local changes = step(crowd, 0, save)
local first = crowd.Customers[1]
assert(first and #changes.Moved == 1 and changes.Moved[1] == first, "one customer, drawn")
assert(
	first.Stage == "ToShelf" and first.Seconds == config.ToShelfSeconds,
	"already inside, heading to a shelf"
)
assert(first.Wants == "BoxedToy" and first.Slot == 1, "wants the toy on shelf 1")
assert(first.Paper == "Cranberry" and first.Ribbon == "GoldStar", "the tutorial's paper and ribbon")
assert(crowd.NextArrival == Customers.Interval(4), "the next one in a while")

-- Walk, browse, take, queue
run(crowd, config.TickSeconds, config.ToShelfSeconds, save)
assert(first.Stage == "Browsing", "browsing")
local shelfBefore = save.Stock.BoxedToy.Shelf
local browseEnd = config.ToShelfSeconds + config.BrowseSeconds
local taken = step(crowd, browseEnd, save)
assert(taken.SaveChanged and save.Stock.BoxedToy.Shelf == shelfBefore - 1, "took one off the shelf")
assert(first.Holding and crowd.Held.BoxedToy == 1, "in hand, counted")
assert(first.Stage == "ToQueue" and first.Spot == 1 and first.QueuedAt == browseEnd, "first in line")
assert(Customers.Head(crowd) == nil, "not at the counter yet")
local reach = browseEnd + config.ToQueueSeconds
run(crowd, browseEnd + config.TickSeconds, reach, save)
assert(first.Stage == "Waiting" and first.ReadyAt and first.ReadyAt <= reach, "at the counter")
assert(Customers.Head(crowd) == first, "the head of the line")

-- Wrapping: paper first, wrong rolls cost patience, then the ribbon
local cranberry = { Kind = "Paper", Material = "Cranberry", Uses = Shop.UsesPerRoll }
local plaid = { Kind = "Paper", Material = "PinePlaid", Uses = Shop.UsesPerRoll }
local gold = { Kind = "Ribbon", Material = "GoldStar", Uses = Shop.UsesPerRoll }
local red = { Kind = "Ribbon", Material = "RedBow", Uses = Shop.UsesPerRoll }
local now = reach + 1
assert(Customers.Wrap(crowd, now, gold) == "PaperFirst" and gold.Uses == Shop.UsesPerRoll, "paper first")
local patience = Customers.Patience(first, now)
assert(
	Customers.Wrap(crowd, now, plaid) == "WrongPaper" and plaid.Uses == Shop.UsesPerRoll,
	"wrong paper, none used"
)
assert(first.Wrong == 1 and Customers.Patience(first, now) < patience, "and it costs patience")
assert(Customers.Wrap(crowd, now, cranberry) == "Paper" and first.PaperOn, "paper on")
assert(cranberry.Uses == Shop.UsesPerRoll - 1, "one wrap's worth used")
assert(
	Customers.Wrap(crowd, now, cranberry) == "PaperDone" and cranberry.Uses == Shop.UsesPerRoll - 1,
	"once"
)
assert(Customers.Wrap(crowd, now, red) == "WrongRibbon" and first.Wrong == 2, "wrong ribbon")
local result, who = Customers.Wrap(crowd, now, gold)
assert(result == "Done" and who == first and gold.Uses == Shop.UsesPerRoll - 1, "ribbon on: done")
local price, stars = Customers.Finish(crowd, first, now)
assert(price == Stock.Price("BoxedToy") and stars == 3, `pays for the toy, 5 less two wrong rolls ({stars})`)
assert(
	first.Stage == "Leaving" and first.Outcome == "Paid" and crowd.Held.BoxedToy == nil,
	"paid and heading out"
)
assert(save.Stock.BoxedToy.Shelf == shelfBefore - 1, "the sold toy doesn't come back")
assert(Customers.Head(crowd) == nil, "the counter is free")
crowd.NextArrival = math.huge -- hold the next arrival back for a moment
local gone = step(crowd, now + config.LeaveSeconds, save)
assert(#gone.Gone == 1 and gone.Gone[1] == first and #crowd.Customers == 0, "out of the door and gone")
assert(#gone.WalkedOut == 0, "a paying customer isn't a walk-out")

-- The next customer walks in from the street, wanting something on a shelf
local arrival = now + config.LeaveSeconds + 1
crowd.NextArrival = arrival
-- Rolls, in order: who (type), what (line), paper, ribbon, golden.
local next = step(crowd, arrival, save, roller({ 0.9, 0.5, 0.5, 0.0, 0.9 }))
local second = crowd.Customers[1]
assert(
	#next.Moved == 1 and second.Stage == "Arriving" and second.Seconds == config.WalkInSeconds,
	"from the street"
)
assert(second.Type == "Grandparent", "a high roll: a grandparent (cookies are stocked)")
assert(second.Wants == "CookieTin" and second.Slot == 2, "who asks for the cookies they like")
assert(second.Paper == "CreamSnow" and second.Ribbon == "GoldStar", "the rolled paper and ribbon")

-- An empty shelf: they walk out with nothing and the shelf stays empty
save.Stock.CookieTin.Shelf = 0
local out = run(
	crowd,
	arrival + config.TickSeconds,
	arrival + config.WalkInSeconds + config.ToShelfSeconds + config.BrowseSeconds,
	save
)
assert(#out == 1 and out[1] == second and second.Outcome == "Empty", "walked out at the empty shelf")
assert(
	second.Stage == "Leaving" and save.Stock.CookieTin.Shelf == 0 and crowd.Held.CookieTin == nil,
	"took nothing"
)

-- Out of patience: they walk out and the gift goes back on the shelf
local p = newSave()
local waiting = Customers.New(0, true)
run(waiting, 0, config.ToShelfSeconds + config.BrowseSeconds + config.ToQueueSeconds, p)
waiting.NextArrival = math.huge -- just this one customer
local held = waiting.Customers[1]
assert(held.Stage == "Waiting" and p.Stock.BoxedToy.Shelf == Store.ShelfCapacity - 1, "waiting with a toy")
local queuedAt = held.QueuedAt :: number
local quit = run(waiting, queuedAt + 1, queuedAt + config.PatienceSeconds, p)
assert(#quit == 1 and quit[1] == held and held.Outcome == "GaveUp", "gave up")
assert(p.Stock.BoxedToy.Shelf == Store.ShelfCapacity and waiting.Held.BoxedToy == nil, "put the toy back")

-- A shelf that refilled meanwhile: the gift goes to the backroom instead
local r = newSave()
local back = Customers.New(0, true)
run(back, 0, config.ToShelfSeconds + config.BrowseSeconds + config.ToQueueSeconds, r)
back.NextArrival = math.huge
r.Stock.BoxedToy.Shelf = Store.ShelfCapacity
local backroom = r.Stock.BoxedToy.Backroom
run(back, back.Customers[1].QueuedAt + 1, back.Customers[1].QueuedAt + config.PatienceSeconds, r)
assert(
	r.Stock.BoxedToy.Shelf == Store.ShelfCapacity and r.Stock.BoxedToy.Backroom == backroom + 1,
	"to the back"
)

-- A busy shop: the queue fills, the next waits by the shelf, and everyone steps up when the counter frees
local q = newSave()
q.Stock.BoxedToy.Shelf = Store.ShelfCapacity
local busy = Customers.New(0, false)
local t = 0
local function topUp()
	q.Stock.BoxedToy.Shelf = Store.ShelfCapacity
	q.Stock.CookieTin.Shelf = Store.ShelfCapacity
end
while Customers.Active(busy) < config.MaxInShop do
	busy.NextArrival = t -- hurry them in, one per tick
	step(busy, t, q)
	topUp()
	t += config.TickSeconds
end
assert(Customers.Active(busy) == config.MaxInShop, "the shop fills up")
busy.NextArrival = math.huge -- no more arrivals
local settle = t
	+ config.WalkInSeconds
	+ config.ToShelfSeconds
	+ config.BrowseSeconds
	+ config.ToQueueSeconds
	+ 1
while t <= settle do
	step(busy, t, q)
	topUp()
	t += config.TickSeconds
end
local spots, browsing = {}, 0
for _, customer in busy.Customers do
	if customer.Spot then
		spots[customer.Spot] = customer
	elseif customer.Stage == "Browsing" and customer.Holding then
		browsing += 1
	end
end
assert(
	#spots == config.QueueSpots and browsing == config.MaxInShop - config.QueueSpots,
	"a full queue, one waits"
)
assert(Customers.Head(busy) == spots[1], "spot 1 is at the counter")
local headCustomer = spots[1]
local wrapNow = t
local paperRoll = { Kind = "Paper", Material = headCustomer.Paper, Uses = 8 }
local ribbonRoll = { Kind = "Ribbon", Material = headCustomer.Ribbon, Uses = 8 }
assert(Customers.Wrap(busy, wrapNow, paperRoll) == "Paper", "wrap the head")
assert(Customers.Wrap(busy, wrapNow, ribbonRoll) == "Done", "and finish")
Customers.Finish(busy, headCustomer, wrapNow)
local shuffle = step(busy, wrapNow, q)
assert(spots[2].Spot == 1 and spots[3].Spot == 2 and spots[4].Spot == 3, "everyone steps forward")
assert(table.find(shuffle.Moved, spots[2]) and spots[2].Seconds == config.QueueStepSeconds, "walking up")
assert(Customers.Head(busy) == spots[2], "the new head")
assert(Customers.Wrap(busy, wrapNow, paperRoll) == "NotReady", "not until they reach the counter")
local joined = false
for _, customer in busy.Customers do
	if customer.Spot == 4 and customer.Stage == "ToQueue" then
		joined = true
	end
end
assert(joined, "the one by the shelf joins the back of the line")

-- The teddy takes three wraps of paper
local teddy = newSave()
teddy.Stock.OversizedTeddy = { Shelf = 1, Backroom = 0 }
teddy.Shelves = { "OversizedTeddy" }
local bear = Customers.New(0, false)
run(bear, 0, config.ToShelfSeconds + config.BrowseSeconds + config.ToQueueSeconds, teddy)
bear.NextArrival = math.huge
local bearCustomer = bear.Customers[1]
assert(bearCustomer.Wants == "OversizedTeddy" and bearCustomer.Stage == "Waiting", "a teddy at the counter")
local short = { Kind = "Paper", Material = bearCustomer.Paper, Uses = 2 }
local t2 = (bearCustomer.ReadyAt :: number) + 0.5
assert(Customers.Wrap(bear, t2, short) == "RollShort" and short.Uses == 2, "two wraps of paper isn't enough")
local full = { Kind = "Paper", Material = bearCustomer.Paper, Uses = 8 }
assert(Customers.Wrap(bear, t2, full) == "Paper" and full.Uses == 5, "it takes three")

-- Nothing on any shelf: nobody comes
local empty = { Stock = Stock.Opening(), Shelves = {} }
local nobody = Customers.New(0, true)
step(nobody, 0, empty)
assert(#nobody.Customers == 0, "no shelves, no customers")

-- Golden customers: rare, pay GoldenPay times the price, never below GoldenMinStars
local goldSave = newSave()
local goldCrowd = Customers.New(0, true)
step(goldCrowd, 0, goldSave, roller({ 0.0 }))
assert(not goldCrowd.Customers[1].Golden, "the tutorial's first customer is never golden")
goldCrowd.NextArrival = 1
step(goldCrowd, 1, goldSave, roller({ 0.0 }))
local golden = goldCrowd.Customers[2]
assert(golden and golden.Golden, "a low roll: golden")
goldCrowd.NextArrival = 2
step(goldCrowd, 2, goldSave, roller({ 0.9 }))
assert(goldCrowd.Customers[3] and not goldCrowd.Customers[3].Golden, "usually not")
golden.Wrong = 3
golden.ReadyAt = 0
local goldPrice, goldStars = Customers.Finish(goldCrowd, golden, 100)
assert(goldPrice == (Stock.Price(golden.Wants) :: number) * config.GoldenPay, "pays triple")
assert(goldStars == config.GoldenMinStars, "and leaves a glowing review anyway")

-- Black Friday's pace: arrivals come sooner
local pacedSave = newSave()
local paced = Customers.New(0, false)
local blackFriday = config.Events[1]
assert(blackFriday.Key == "BlackFriday", "setup: Black Friday is the first event")
Customers.Step(paced, 0, pacedSave, 4, roller({ 0.5 }), false, blackFriday.Pace)
assert(paced.NextArrival == Customers.Interval(4, 2) * blackFriday.Pace, "busier")

-- Customer types: what you stock decides who comes, what they ask for, and how patient they are
local typeConfig = config.Types
local kid, grandparent, couple = typeConfig[1], typeConfig[2], typeConfig[3]
assert(
	kid.Key == "Kid" and grandparent.Key == "Grandparent" and couple.Key == "Couple",
	"setup: the three types"
)
local opening = { BoxedToy = true, CookieTin = true }
local function share(lines: { [string]: any }, key: string, upgrades: { [string]: boolean }?): number
	local hits = 0
	for index = 0, 999 do
		if Customers.PickType(lines, (index + 0.5) / 1000, upgrades) == key then
			hits += 1
		end
	end
	return hits / 1000
end
local couplesBefore = share(opening, "Couple")
local withTeddies = { BoxedToy = true, CookieTin = true, OversizedTeddy = true, RibbonTower = true }
assert(share(withTeddies, "Couple") > couplesBefore * 2, "teddies and ribbon towers bring couples")
local function asks(typeKey: string, line: string, lines: { [string]: any }): number
	local hits = 0
	for index = 0, 999 do
		if Customers.PickLine(typeKey, lines, (index + 0.5) / 1000) == line then
			hits += 1
		end
	end
	return hits / 1000
end
assert(asks("Grandparent", "CookieTin", opening) > 0.7, "grandparents mostly ask for cookies")
assert(asks("Kid", "BoxedToy", opening) > 0.7, "kids mostly ask for toys")
assert(Customers.PickLine("Kid", { CookieTin = true }, 0.5) == "CookieTin", "but take what's there")
assert(Customers.PickLine("Kid", {}, 0.5) == nil, "nothing on the shelves: nothing to ask for")
assert(
	Customers.PatienceSeconds("Grandparent") > Customers.PatienceSeconds("Kid"),
	"grandparents wait longer"
)
local tutorial = Customers.New(0, true)
step(tutorial, 0, newSave())
assert(tutorial.Customers[1].Type == "Kid", "the tutorial's toy customer is a kid")

assert(
	share(opening, "Grandparent", { Fireplace = true }) > share(opening, "Grandparent"),
	"fireplace attracts grandparents"
)
assert(share(opening, "Kid", { ToyTrain = true }) > share(opening, "Kid"), "the train attracts kids")
assert(share(opening, "Couple", { WindowLights = true }) > couplesBefore, "window lights attract couples")
assert(share(opening, "Couple", { GoldRolls = true }) == couplesBefore, "gold trim is cosmetic")

local decoratedShop = newSave()
decoratedShop.Upgrades = { Fireplace = true }
local decoratedCrowd = Customers.New(0, false)
step(decoratedCrowd, 0, decoratedShop, roller({ 0.5 }))
local visitor = decoratedCrowd.Customers[1]
assert(visitor.Type == "Grandparent", "the fireplace has shifted this arrival toward grandparent")
visitor.QueuedAt = 0
local ordinaryPatience = Customers.PatienceSeconds(visitor.Type)
assert(Customers.Patience(visitor, ordinaryPatience) > 0, "the fireplace gives more time")
assert(
	Customers.Patience(visitor, ordinaryPatience + Shop.Upgrades.Fireplace.PatienceBonus) == 0,
	"the configured patience bonus is the new limit"
)

-- Second wrap station (WS9): two customers stand side-by-side at stations 1 and 2, neither shifts mid-wrap
local dualSave = newSave()
local dual = Customers.New(0, false)
local dt = 0
for _ = 1, 20 do
	dual.NextArrival = dt
	Customers.Step(dual, dt, dualSave, 4, roller({ 0.4 }), false, 1, 2)
	dualSave.Stock.BoxedToy.Shelf = Store.ShelfCapacity
	dualSave.Stock.CookieTin.Shelf = Store.ShelfCapacity
	dt += config.TickSeconds
	if Customers.Active(dual) == config.MaxInShop + 1 then
		break
	end
end
assert(Customers.Active(dual) == config.MaxInShop + 1, "2 stations raise shop capacity by 1")
dual.NextArrival = math.huge
local dualSettle = dt
	+ config.WalkInSeconds
	+ config.ToShelfSeconds
	+ config.BrowseSeconds
	+ config.ToQueueSeconds
	+ 1
while dt <= dualSettle do
	Customers.Step(dual, dt, dualSave, 4, roller({ 0.4 }), false, 1, 2)
	dt += config.TickSeconds
end
local st1 = Customers.AtStation(dual, 1)
local st2 = Customers.AtStation(dual, 2)
local queued3: any = nil
for _, c in dual.Customers do
	if c.Spot == 3 then
		queued3 = c
	end
end
assert(st1 and st2 and queued3, "stations 1 & 2 and queue spot 3 are all occupied")
assert(st1.ReadyAt and st2.ReadyAt, "both station 1 and station 2 customers are ready to wrap")
local p2 = { Kind = "Paper", Material = st2.Paper, Uses = 8 }
assert(Customers.Wrap(dual, dt + 1, p2, 2) == "Paper" and st2.PaperOn, "wrap paper on station 2")
-- Finish station 1 while station 2 is mid-wrap: station 2 must stay put and spot 3 steps into station 1.
local p1 = { Kind = "Paper", Material = st1.Paper, Uses = 8 }
local r1 = { Kind = "Ribbon", Material = st1.Ribbon, Uses = 8 }
assert(Customers.Wrap(dual, dt + 1, p1, 1) == "Paper", "station 1 paper")
assert(Customers.Wrap(dual, dt + 1, r1, 1) == "Done", "station 1 ribbon")
Customers.Finish(dual, st1, dt + 1)
Customers.Step(dual, dt + 1, dualSave, 4, roller({ 0.4 }), false, 1, 2)
assert(st2.Spot == 2 and st2.PaperOn, "station 2 stays put mid-wrap when station 1 finishes")
assert(queued3.Spot == 1, "queue spot 3 steps straight into free station 1")
local r2 = { Kind = "Ribbon", Material = st2.Ribbon, Uses = 8 }
assert(Customers.Wrap(dual, dt + 1, r2, 2) == "Done", "finish station 2 without interruption")

-- Mid-line upgrade from 1 station to 2 promotes waiting spot-2 customer to wrappable
local upgSave = newSave()
local upg = Customers.New(0, false)
local ut = 0
for _ = 1, 4 do
	upg.NextArrival = ut
	Customers.Step(upg, ut, upgSave, 4, roller({ 0.4 }), false, 1, 1)
	upgSave.Stock.BoxedToy.Shelf = Store.ShelfCapacity
	upgSave.Stock.CookieTin.Shelf = Store.ShelfCapacity
	ut += config.TickSeconds
end
upg.NextArrival = math.huge
for _ = 1, 200 do
	Customers.Step(upg, ut, upgSave, 4, roller({ 0.4 }), false, 1, 1)
	ut += config.TickSeconds
	local has2 = false
	for _, c in upg.Customers do
		if c.Spot == 2 and c.Stage == "Waiting" then
			has2 = true
		end
	end
	if has2 then
		break
	end
end
local waitedSpot2: any = nil
for _, c in upg.Customers do
	if c.Spot == 2 and c.Stage == "Waiting" then
		waitedSpot2 = c
	end
end
assert(waitedSpot2 and waitedSpot2.ReadyAt == nil, "spot 2 waits in line under 1 station")
Customers.Step(upg, ut, upgSave, 4, roller({ 0.4 }), false, 1, 2)
assert(
	waitedSpot2.Spot == 2 and waitedSpot2.ReadyAt == ut + config.QueueStepSeconds,
	"buying station 2 steps spot 2 forward and makes them wrappable"
)

print(
	"Customers: first inside, walk/browse/take/queue, wrap paper then ribbon, pay, walk-outs, queue, teddy, 2 stations"
)
