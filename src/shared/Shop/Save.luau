--!strict
-- What the walkable shop saves (Loops.Shop): stock, which line is on which shelf, the star reviews, and anything
-- the player or a customer is holding. Held things are saved as they change, and ReturnHands puts them back in
-- the backroom when the player rejoins, so leaving never loses stock. Pure.

local Floor = require("./Floor")
local Orders = require("./Orders")
local Staff = require("./Staff")
local Rating = require("../GiftShop/Rating")
local Run = require("./Run")
local Shop = require("../Config/Shop")
local Stock = require("../GiftShop/Stock")

export type Save = {
	Opened: boolean, -- the store has been set up (opening stock given once)
	Stock: Stock.Stock,
	Shelves: Floor.Shelves,
	Carrying: Floor.Crate?, -- a crate in hand
	Rolls: { Floor.Roll }, -- paper and ribbon in hand
	-- A co-op partner's hands (their crates and rolls come from this shop's stock).
	Helpers: { Crates: { Floor.Crate }, Rolls: { Floor.Roll } },
	Held: { [string]: number }, -- gifts customers had taken off shelves, by line
	Reviews: Rating.Reviews, -- the latest star reviews (Config/Store.Rating.Window)
	Served: number, -- customers who paid, ever
	Dock: { Floor.Crate }, -- delivered crates waiting at the loading door
	Pending: { Orders.Order }, -- paid-for orders still on the truck (they arrive on the next visit)
	Staff: Staff.Hired, -- who's hired
	Upgrades: { [string]: boolean }, -- in-season shop upgrades (SecondWrapStation)
	HolidayReward: boolean, -- earned sleigh display and bell, kept across businesses
	Run: Run.Run, -- the roguelite run, Legacy and permanent unlocks (survives a new business)
	Funnel: { [string]: boolean }, -- onboarding milestones reached (Config/Shop.Funnel)
	FunnelLogged: number, -- highest contiguous step emitted to AnalyticsService (prevents backfill)
}

local ShopSave = {}

local function count(value: any): number
	return if type(value) == "number"
			and value == value
			and value >= 0
			and value < math.huge
		then math.floor(value)
		else 0
end

local function cleanRoll(roll: any): Floor.Roll?
	if
		type(roll) == "table"
		and (Shop.RollSupply :: { [string]: string })[roll.Kind]
		and type(roll.Material) == "string"
		and count(roll.Uses) > 0
	then
		return { Kind = roll.Kind, Material = roll.Material, Uses = count(roll.Uses) }
	end
	return nil
end

local function cleanHelpers(raw: any, stock: Stock.Stock): { Crates: { Floor.Crate }, Rolls: { Floor.Roll } }
	local helpers = { Crates = {}, Rolls = {} }
	if type(raw) ~= "table" then
		return helpers
	end
	if type(raw.Crates) == "table" then
		for _, crate in ipairs(raw.Crates) do
			if
				type(crate) == "table"
				and type(crate.Line) == "string"
				and stock[crate.Line]
				and count(crate.Units) > 0
			then
				table.insert(helpers.Crates, { Line = crate.Line, Units = count(crate.Units) })
			end
		end
	end
	if type(raw.Rolls) == "table" then
		for _, roll in ipairs(raw.Rolls) do
			local clean = cleanRoll(roll)
			if clean then
				table.insert(helpers.Rolls, clean)
			end
		end
	end
	return helpers
end

-- Fills every field in place and returns the same table typed as a Save. A brand-new save gets the opening
-- store. Held things are cleaned but kept.
function ShopSave.Ensure(raw: { [string]: any }): Save
	if raw.Opened ~= true then
		raw.Opened = true
		raw.Stock = Stock.Opening()
		raw.Shelves = Floor.OpeningShelves()
		raw.Reviews = Rating.Opening()
	end
	raw.Stock = Stock.Ensure(raw.Stock)
	raw.Shelves = Floor.EnsureShelves(raw.Shelves, raw.Stock)
	local carrying = raw.Carrying
	raw.Carrying = if type(carrying) == "table"
			and type(carrying.Line) == "string"
			and raw.Stock[carrying.Line]
			and count(carrying.Units) > 0
		then { Line = carrying.Line, Units = count(carrying.Units) }
		else nil
	local rolls = {}
	if type(raw.Rolls) == "table" then
		for _, roll in raw.Rolls do
			if
				type(roll) == "table"
				and (Shop.RollSupply :: { [string]: string })[roll.Kind]
				and type(roll.Material) == "string"
				and count(roll.Uses) > 0
			then
				table.insert(rolls, { Kind = roll.Kind, Material = roll.Material, Uses = count(roll.Uses) })
			end
		end
	end
	raw.Rolls = rolls
	raw.Helpers = cleanHelpers(raw.Helpers, raw.Stock)
	local held: { [string]: number } = {}
	if type(raw.Held) == "table" then
		for line, units in raw.Held do
			if type(line) == "string" and raw.Stock[line] and count(units) > 0 then
				held[line] = count(units)
			end
		end
	end
	raw.Held = held
	raw.Reviews = if raw.Reviews == nil then Rating.Opening() else Rating.Ensure(raw.Reviews)
	raw.Served = count(raw.Served)
	raw.Pending, raw.Dock = Orders.Ensure(raw.Pending, raw.Dock, raw.Stock, 0)
	raw.Staff = Staff.Ensure(raw.Staff)
	local upgrades: { [string]: boolean } = {}
	if type(raw.Upgrades) == "table" then
		for _, key in Shop.Upgrades.Order do
			if raw.Upgrades[key] == true then
				upgrades[key] = true
			end
		end
	end
	raw.Upgrades = upgrades
	raw.HolidayReward = raw.HolidayReward == true
	raw.Run = Run.Ensure(raw.Run)
	local funnel: { [string]: boolean } = {}
	if type(raw.Funnel) == "table" then
		for _, key in Shop.Funnel.Steps do
			if raw.Funnel[key] == true then
				funnel[key] = true
			end
		end
	end
	raw.Funnel = funnel
	local prefix = 0
	while prefix < #Shop.Funnel.Steps and funnel[Shop.Funnel.Steps[prefix + 1]] do
		prefix += 1
	end
	if raw.FunnelLogged == nil then
		raw.FunnelLogged = prefix
	else
		raw.FunnelLogged = math.min(count(raw.FunnelLogged), #Shop.Funnel.Steps)
	end
	return raw :: any
end

-- A new business after a bankruptcy: the shop goes back to its opening stock and layout with no staff, no
-- deliveries and fresh reviews. The run (Legacy, unlocks, records) and the lifetime served count stay.
function ShopSave.Reset(save: Save)
	save.Stock = Stock.Opening()
	save.Shelves = Floor.OpeningShelves()
	save.Carrying = nil
	save.Rolls = {}
	save.Helpers = { Crates = {}, Rolls = {} }
	save.Held = {}
	save.Reviews = Rating.Opening()
	save.Dock = {}
	save.Pending = {}
	save.Staff = {}
	save.Upgrades = {}
end

-- Readies a save for storing: ProfileStore keeps only dense arrays, so the shelves become a full list of
-- ShelfSlots entries with "" for an empty shelf (Ensure reads that back). Call it last in every edit.
function ShopSave.Pack(save: Save)
	local shelves: { [number]: string } = {}
	for slot = 1, Shop.ShelfSlots do
		shelves[slot] = save.Shelves[slot] or ""
	end
	save.Shelves = shelves
end

-- On joining: a crate, rolls or customers' gifts still in hand from last time go back to the backroom.
function ShopSave.ReturnHands(save: Save)
	local carrying = save.Carrying
	if carrying and save.Stock[carrying.Line] then
		save.Stock[carrying.Line].Backroom += carrying.Units
	end
	save.Carrying = nil
	for _, roll in save.Rolls do
		local supply = (Shop.RollSupply :: { [string]: string })[roll.Kind]
		if supply and save.Stock[supply] then
			save.Stock[supply].Backroom += roll.Uses
		end
	end
	save.Rolls = {}
	for _, crate in save.Helpers.Crates do
		if save.Stock[crate.Line] then
			save.Stock[crate.Line].Backroom += crate.Units
		end
	end
	for _, roll in save.Helpers.Rolls do
		local supply = (Shop.RollSupply :: { [string]: string })[roll.Kind]
		if supply and save.Stock[supply] then
			save.Stock[supply].Backroom += roll.Uses
		end
	end
	save.Helpers = { Crates = {}, Rolls = {} }
	for line, units in save.Held do
		if save.Stock[line] then
			save.Stock[line].Backroom += units
		end
	end
	save.Held = {}
end

return table.freeze(ShopSave)
