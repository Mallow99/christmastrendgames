--!strict
-- Star rating rules (docs/TYCOON.md): opening reviews, the rolling window, averages and whole stars, what a
-- wrap or a register sale earns, and what the rating does for business. Damaged saves are cleaned.

local Rating = require("../src/shared/GiftShop/Rating")
local Store = require("../src/shared/Config/Store")

local config = Store.Rating

-- A new store starts at the opening rating
local reviews = Rating.Opening()
assert(#reviews == config.OpeningReviews and Rating.Average(reviews) == config.OpeningStars, "opening rating")
assert(Rating.Average({}) == config.OpeningStars, "no reviews reads as the opening rating")

-- The window keeps the newest reviews; stars are clamped and rounded
for _ = 1, config.Window do
	Rating.Add(reviews, 5)
end
assert(#reviews == config.Window and Rating.Average(reviews) == 5, "old reviews roll off")
Rating.Add(reviews, 9)
Rating.Add(reviews, -3)
Rating.Add(reviews, 2.6)
assert(
	reviews[#reviews] == 3 and reviews[#reviews - 1] == 1 and reviews[#reviews - 2] == 5,
	"clamped and rounded"
)

-- Averages to one decimal; whole stars round
assert(Rating.Average({ 5, 4, 4 }) == 4.3 and Rating.Stars({ 5, 4, 4 }) == 4, "4.3 shows as 4 stars")
assert(Rating.Average({ 5, 5, 4, 4 }) == 4.5 and Rating.Stars({ 5, 5, 4, 4 }) == 5, "4.5 rounds up")
assert(Rating.Stars({ 1, 1, 2 }) == 1, "1.3 is 1 star")

-- A gift wrap: quick and right is 5; slow and very slow lose stars; each failed try loses one
assert(Rating.ForWrap(config.WrapFastSeconds, 0) == 5, "quick enough")
assert(Rating.ForWrap(config.WrapFastSeconds + 0.1, 0) == 4, "a bit slow")
assert(Rating.ForWrap(config.WrapSlowSeconds + 0.1, 0) == 3, "very slow")
assert(Rating.ForWrap(2, 1) == 4 and Rating.ForWrap(2, 2) == 3, "mistakes cost a star each")
assert(Rating.ForWrap(60, 9) == 1, "never below 1")

-- The register: the quicker the customer is rung up, the better
assert(Rating.ForRegister(config.RegisterFastSeconds) == 5, "rung up fast")
assert(Rating.ForRegister(config.RegisterSlowSeconds) == 4, "a short wait")
assert(Rating.ForRegister(config.RegisterSlowSeconds + 1) == 3, "a long wait")

-- Business: a better rating tips more and brings supply customers more often
local function all(stars: number): { number }
	local list = {}
	for _ = 1, config.Window do
		table.insert(list, stars)
	end
	return list
end
assert(Rating.Tip(20, all(5)) == math.floor(20 * config.TipShare[5]), "5 stars tips the most")
assert(Rating.Tip(20, all(1)) == 0 and Rating.Tip(20, all(2)) == 0, "a bad rating tips nothing")
for stars = 1, 4 do
	assert(Rating.Tip(30, all(stars)) <= Rating.Tip(30, all(stars + 1)), "tips never shrink as stars rise")
	assert(
		Rating.SupplyInterval(all(stars)) > Rating.SupplyInterval(all(stars + 1)),
		"a better rating brings supply customers more often"
	)
end
assert(Rating.SupplyInterval(all(3)) == Store.SupplyCustomerSeconds, "3 stars is the normal pace")

-- Damaged saves: only whole stars 1 to 5 survive, newest Window kept
local cleaned = Rating.Ensure({ 5, 0, 6, 3.5, "4", 0 / 0, 2, 4 })
assert(#cleaned == 3 and cleaned[1] == 5 and cleaned[2] == 2 and cleaned[3] == 4, "bad entries dropped")
local long = {}
for index = 1, config.Window + 7 do
	table.insert(long, if index <= 7 then 1 else 5)
end
assert(Rating.Average(Rating.Ensure(long)) == 5, "only the newest Window reviews are kept")
assert(#Rating.Ensure(nil) == 0 and #Rating.Ensure({ x = 5 }) == 0, "nothing saved, no reviews")

print("Rating: opening, window, averages, wrap and register reviews, tips and register pace, saves passed")
