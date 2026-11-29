--!strict
-- The star rating through the real loop (store economy on): off until the teddy, so the first minute is
-- unchanged; quick, slow and mistaken wraps; customers who walk away from empty shelves; the register's quick
-- sales and customers who give up; helpers; what the rating does for tips and the register's pace; and that
-- rejoining keeps reviews without adding any.

local Harness = require("./support/GiftShopHarness")
local Rating = require("../src/shared/GiftShop/Rating")
local Store = require("../src/shared/Config/Store")
local Tuning = require("../src/shared/Config/Tuning")

local config = Store.Rating

local function rating(h: any): any
	return h.View().Store.Rating
end
local function reviews(h: any): { number }
	return h.Save().Reviews
end
local function setAll(h: any, stars: number)
	local list = h.Save().Reviews
	table.clear(list)
	for _ = 1, config.Window do
		table.insert(list, stars)
	end
end
local function toRotation(h: any)
	for _ = 1, 20 do
		if h.View().Order and h.View().Order.Kind == "Rotation" then
			return
		end
		h.WrapCurrent()
	end
	error("setup: never reached a rotation ticket")
end

-- Before the teddy: a 4-star store, no reviews taken, no register customers
local h = Harness.new({ Flags = { StoreEconomy = true } })
h.Join()
assert(rating(h).Stars == config.OpeningStars and rating(h).Active == false, "opens at 4 stars, rating off")
h.WrapCurrent()
h.WrapCurrent()
h.Run(40)
assert(#reviews(h) == config.OpeningReviews, "the tutorial isn't reviewed")
assert(h.View().Store.SupplyCustomer == nil, "and the register stays closed")
assert(h.Coins() == 40, "the tutorial ledger is untouched")
h.Send("BuyFixture", "StockRack")
h.WrapCurrent() -- the teddy
assert(h.Coins() == 25 and #reviews(h) == config.OpeningReviews, "the teddy isn't reviewed either")
assert(rating(h).Active == true, "the rating switches on after the teddy")

-- A quick, right wrap: 5 stars, plus the happy-customer tip at the current rating
toRotation(h)
local order = h.View().Order
local base = Tuning.RecipeValues[order.Recipe]
local tip = Rating.Tip(base, reviews(h))
local coins = h.Coins()
h.WrapCurrent()
assert(rating(h).Last.Stars == 5 and rating(h).Last.Reason == "Quick", "a quick, right wrap earns 5")
assert(h.View().Payout.RatingTip == tip and h.Coins() == coins + base + tip, "with the rating's tip")

-- Slow: loses stars
h.Advance(config.WrapSlowSeconds + 1)
h.WrapCurrent()
assert(rating(h).Last.Stars == 3 and rating(h).Last.Reason == "Slow", "a very slow wrap earns 3")

-- A mistake first: loses a star
order = h.View().Order
h.Advance(1)
local wrongRecipe = h.Shared.Recipes.ByKey[order.Recipe]
h.Send("Wrap", {
	OrderId = order.Id,
	Paper = if wrongRecipe.Paper == "Cranberry" then "CreamSnow" else "Cranberry",
	Ribbon = wrongRecipe.Ribbon,
})
h.WrapCurrent()
assert(rating(h).Last.Stars == 4 and rating(h).Last.Reason == "Mistake", "a wrong try first costs a star")

-- Running out of a supply counts as a failed try
h.Save().Stock.PaperRoll.Backroom = 0
h.WrapCurrent()
assert(h.View().Feedback.OutOf == "PaperRoll", "setup: out of paper")
h.Profiles[h.Player].Data.Coins += 100
h.Send("Reorder", "PaperRoll")
h.WrapCurrent()
assert(rating(h).Last.Stars == 4, "the customer waited for the paper: 4 stars")

-- Empty shelves: customers walk away and leave 1 star each
for _, key in { "BoxedToy", "OversizedTeddy", "SledKit" } do
	h.Save().Stock[key].Shelf = 0
end
local ones = 0
for _ = 1, 6 do
	local before = #reviews(h)
	h.WrapCurrent()
	if rating(h).Last.Reason == "WalkedAway" then
		ones += 1
		assert(#reviews(h) >= math.min(before + 2, config.Window), "the walk-aways and the sale are reviewed")
	end
	if h.View().Order == nil then
		break
	end
end
assert(ones > 0, "customers who find empty shelves leave 1-star reviews")
local lowest = 5
for _, stars in reviews(h) do
	lowest = math.min(lowest, stars)
end
assert(lowest == config.WalkAwayStars, "the 1-star reviews are in the rating")

-- The register: a quick sale earns 5; a customer left waiting gives up and leaves 2
local r = Harness.new({ Flags = { StoreEconomy = true } })
r.Join()
r.PlayFirstSession()
local customer = nil
for _ = 1, 40 do
	r.Run(1)
	customer = r.View().Store.SupplyCustomer
	if customer then
		break
	end
end
assert(customer, "a supply customer comes after the teddy")
r.Send("RingUp", customer.Seq)
assert(rating(r).Last.Stars == 5 and rating(r).Last.Reason == "Register", "rung up fast: 5 stars")
customer = nil
for _ = 1, 60 do
	r.Run(1)
	customer = r.View().Store.SupplyCustomer
	if customer then
		break
	end
end
assert(customer, "the next supply customer")
r.Run(config.RegisterPatienceSeconds + 2)
assert(rating(r).Last.Reason == "GaveUp" and rating(r).Last.Stars == config.GaveUpStars, "ignored: gives up")
assert(
	r.View().Store.SupplyCustomer == nil or r.View().Store.SupplyCustomer.Seq ~= customer.Seq,
	"and leaves"
)

-- Helpers leave 4-star reviews
toRotation(r)
r.Passes.AutoWrap = true
r.Run(1)
r.Send("SetAutoWrap", true)
r.Run(Tuning.Automation.AutoWrapSeconds + 1)
assert(rating(r).Last.Reason == "Helper" and rating(r).Last.Stars == config.HelperStars, "a helper's sale: 4")
r.Send("SetAutoWrap", false)

-- The rating is the business: 5 stars tips 20% and brings the register customers faster than 1 star
setAll(r, 5)
order = r.View().Order
base = Tuning.RecipeValues[order.Recipe]
r.WrapCurrent()
assert(r.View().Payout.RatingTip == math.floor(base * config.TipShare[5]), "5 stars: the biggest tips")
setAll(r, 1)
r.WrapCurrent()
assert(r.View().Payout.RatingTip == 0, "1 star: no tips")
assert(rating(r).Stars < 1.5, "a 1-star store shows it")

-- The register's pace follows the rating: count customers over two minutes, ringing each up at once
local function registerCustomers(stars: number): number
	local p = Harness.new({ Flags = { StoreEconomy = true } })
	p.Join()
	p.PlayFirstSession()
	setAll(p, stars)
	for _, key in { "GiftBoxes", "PaperRoll", "RibbonSpool" } do
		p.Save().Stock[key].Shelf = 999 -- never run out at the register
	end
	local served = 0
	for _ = 1, 120 do
		p.Run(1)
		local waiting = p.View().Store.SupplyCustomer
		if waiting then
			p.Send("RingUp", waiting.Seq)
			setAll(p, stars) -- hold the rating steady
			served += 1
		end
	end
	return served
end
local busy, quiet = registerCustomers(5), registerCustomers(1)
assert(busy >= quiet * 3, `5 stars fills the register (got {busy}) far more than 1 star (got {quiet})`)

-- Rejoining keeps the reviews and adds none, even when the ticket waiting on rejoin had walk-aways before it
for _, key in { "BoxedToy", "OversizedTeddy", "SledKit" } do
	r.Save().Stock[key].Shelf = 0
end
r.Save().Stock.CookieTin.Shelf = 6
local saved = r.Leave()
local before = table.concat(saved.Loops.GiftShop.Reviews, ",")
r.Join(saved)
assert(r.View().Store.Skipped > 0, "setup: customers walked away before the ticket shown on rejoin")
assert(table.concat(reviews(r), ",") == before, "a rejoin adds no reviews")

-- Off: no rating anywhere
local off = Harness.new()
off.Join()
off.PlayFirstSession()
off.WrapCurrent()
assert(off.View().Store == nil and #off.Save().Reviews == 0 and off.View().Payout.RatingTip == nil, "off")

print(
	"Rating loop: off until the teddy, quick/slow/mistake, walk-aways, register, helpers, tips and pace passed"
)
