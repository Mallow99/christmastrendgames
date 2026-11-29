--!strict
-- Store star rating for the tycoon (docs/TYCOON.md), behind FeatureFlags.StoreEconomy. Pure: the loop keeps the
-- saved list of recent reviews and calls these inside its save transactions. Every customer leaves a review
-- from 1 to 5 stars; the rating is the average of the last Store.Rating.Window reviews, and the rounded
-- rating decides the happy-customer tip and how busy the register is.

local Store = require("../Config/Store")

export type Reviews = { number }

local config = Store.Rating

local Rating = {}

local function clampStars(value: number): number
	return math.clamp(math.floor(value + 0.5), 1, 5)
end

-- A clean copy from saved data: whole stars from 1 to 5, the newest Window kept.
function Rating.Ensure(raw: any): Reviews
	local reviews: Reviews = {}
	if type(raw) == "table" then
		for _, value in ipairs(raw) do
			if
				type(value) == "number"
				and value == value
				and value >= 1
				and value <= 5
				and value % 1 == 0
			then
				table.insert(reviews, value)
			end
		end
	end
	while #reviews > config.Window do
		table.remove(reviews, 1)
	end
	return reviews
end

-- The reviews a new store starts with.
function Rating.Opening(): Reviews
	local reviews: Reviews = {}
	for _ = 1, config.OpeningReviews do
		table.insert(reviews, config.OpeningStars)
	end
	return reviews
end

-- Adds a review (rounded and kept between 1 and 5), dropping the oldest beyond the window.
function Rating.Add(reviews: Reviews, stars: number)
	table.insert(reviews, clampStars(stars))
	while #reviews > config.Window do
		table.remove(reviews, 1)
	end
end

-- The average, to one decimal (what the sign shows). A store with no reviews reads as the opening rating.
function Rating.Average(reviews: Reviews): number
	if #reviews == 0 then
		return config.OpeningStars
	end
	local total = 0
	for _, stars in reviews do
		total += stars
	end
	return math.floor(total / #reviews * 10 + 0.5) / 10
end

-- The rating as whole stars, 1 to 5.
function Rating.Stars(reviews: Reviews): number
	return clampStars(Rating.Average(reviews))
end

-- A gift customer's review: 5, less one for a slow wrap, one more for a very slow one, and one per wrong or
-- blocked attempt.
function Rating.ForWrap(seconds: number, failedTries: number): number
	local stars = 5 - failedTries
	if seconds > config.WrapFastSeconds then
		stars -= 1
	end
	if seconds > config.WrapSlowSeconds then
		stars -= 1
	end
	return clampStars(stars)
end

-- A supply customer's review from how long they waited at the register.
function Rating.ForRegister(seconds: number): number
	if seconds <= config.RegisterFastSeconds then
		return 5
	elseif seconds <= config.RegisterSlowSeconds then
		return 4
	end
	return 3
end

-- The happy-customer tip on a gift sale with this rating.
function Rating.Tip(base: number, reviews: Reviews): number
	return math.floor(base * config.TipShare[Rating.Stars(reviews)])
end

-- Seconds until the next supply customer with this rating.
function Rating.SupplyInterval(reviews: Reviews): number
	return Store.SupplyCustomerSeconds * config.SupplyPace[Rating.Stars(reviews)]
end

return table.freeze(Rating)
