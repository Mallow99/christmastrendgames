--!strict
-- The Gift Shop's saved progress (profile.Loops.GiftShop) and the fixture ladder rules. Pure: no Roblox
-- services, so tests can run it in Lune.

local FeatureFlags = require("../Config/FeatureFlags")
local Fixtures = require("../Config/Fixtures")
local Rush = require("./Rush")
local Stock = require("./Stock")
local Rating = require("./Rating")
local Year = require("./Year")

export type Save = {
	Version: number,
	-- Normal orders completed; the next order's ID is Orders + 1.
	Orders: number,
	-- Tutorial orders completed (0 to #Recipes.Tutorial).
	Tutorial: number,
	Fixtures: { [string]: boolean },
	-- Recipes that have had their scripted first appearance.
	Seen: { [string]: boolean },
	RotationTier: string,
	RotationIndex: number,
	-- Correct manual normal deliveries per recipe (mastery, W7).
	Mastery: { [string]: number },
	-- Base Coins earned since the Apprentice was bought (New Season gate, W9).
	BaseSinceApprentice: number,
	NewSeason: boolean,
	-- Onboarding funnel steps already logged, keyed by the step number as a string.
	Funnel: { [string]: boolean },
	-- Sessions started with this save, for the Rejoined funnel step.
	Visits: number,
	-- Rush personal bests per set, the one-time first clear and the Silver Bow.
	Rush: Rush.Record,
	-- Earned cosmetics by key (Founder Plaque, Starlight, ...); kept through a New Season.
	Cosmetics: { [string]: boolean },
	-- Equipped cosmetic key per slot (missing means the starter).
	Equipped: { [string]: string },
	-- Showcase display choice per mastered recipe.
	Showcase: { [string]: { Paper: string, Ribbon: string } },
	-- Store economy (FeatureFlags.StoreEconomy): shelf and backroom per carried line. Empty until it's on.
	Stock: Stock.Stock,
	-- Store economy: the most recent customer reviews (1 to 5 stars), newest last.
	Reviews: Rating.Reviews,
	-- Tycoon phase 2 (FeatureFlags.TycoonYear): the in-game year.
	Year: Year.State,
}

local VERSION = 1

local Progress = {}

local function count(value: any): number
	return if type(value) == "number" and value >= 0 and value % 1 == 0 then value else 0
end

local function readFlags(value: any): { [string]: boolean }
	local out: { [string]: boolean } = {}
	if type(value) == "table" then
		for key, entry in value do
			if type(key) == "string" and entry == true then
				out[key] = true
			end
		end
	end
	return out
end

local function counts(value: any): { [string]: number }
	local out: { [string]: number } = {}
	if type(value) == "table" then
		for key, entry in value do
			if type(key) == "string" then
				out[key] = count(entry)
			end
		end
	end
	return out
end

-- Fills every field in place with a valid value and returns the same table typed as a Save.
function Progress.Ensure(save: { [string]: any }): Save
	save.Version = VERSION
	save.Orders = count(save.Orders)
	save.Tutorial = count(save.Tutorial)
	save.Fixtures = readFlags(save.Fixtures)
	save.Seen = readFlags(save.Seen)
	save.RotationTier = if type(save.RotationTier) == "string" then save.RotationTier else "Start"
	save.RotationIndex = count(save.RotationIndex)
	save.Mastery = counts(save.Mastery)
	save.BaseSinceApprentice = count(save.BaseSinceApprentice)
	save.NewSeason = save.NewSeason == true
	save.Funnel = readFlags(save.Funnel)
	save.Visits = count(save.Visits)
	save.Rush = Rush.EnsureRecord(if type(save.Rush) == "table" then table.clone(save.Rush) else nil)
	save.Cosmetics = readFlags(save.Cosmetics)
	local equipped: { [string]: string } = {}
	if type(save.Equipped) == "table" then
		for slot, key in save.Equipped do
			if type(slot) == "string" and type(key) == "string" then
				equipped[slot] = key
			end
		end
	end
	save.Equipped = equipped
	local showcase: { [string]: { Paper: string, Ribbon: string } } = {}
	if type(save.Showcase) == "table" then
		for recipe, choice in save.Showcase do
			if type(recipe) == "string" and type(choice) == "table" then
				local paper, ribbon = choice.Paper, choice.Ribbon
				if type(paper) == "string" and type(ribbon) == "string" then
					showcase[recipe] = { Paper = paper, Ribbon = ribbon }
				end
			end
		end
	end
	save.Showcase = showcase
	save.Stock = Stock.Ensure(save.Stock)
	save.Reviews = Rating.Ensure(save.Reviews)
	save.Year = Year.Ensure(save.Year)
	return save :: any
end

-- A normalized copy for read-only decisions; nil or damaged saves read as a fresh shop.
function Progress.Read(raw: any): Save
	local copy: { [string]: any } = if type(raw) == "table" then table.clone(raw) else {}
	return Progress.Ensure(copy)
end

-- `featureFlags` defaults to the shipping FeatureFlags; the loop passes the set it was built with.
function Progress.IsFixtureOffered(key: string, featureFlags: { [string]: boolean }?): boolean
	local fixture = Fixtures.ByKey[key]
	if not fixture then
		return false
	end
	local flag = fixture.Flag
	local current: any = featureFlags or FeatureFlags
	return flag == nil or current[flag] == true
end

-- The next fixture on the ladder, or nil when everything offered is owned.
function Progress.NextFixture(save: Save, featureFlags: { [string]: boolean }?): Fixtures.Fixture?
	for _, fixture in Fixtures.Ladder do
		if not save.Fixtures[fixture.Key] then
			return if Progress.IsFixtureOffered(fixture.Key, featureFlags) then fixture else nil
		end
	end
	return nil
end

return table.freeze(Progress)
