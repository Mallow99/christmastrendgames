--!strict
-- The tycoon's in-game year (docs/TYCOON.md, phase 2, FeatureFlags.TycoonYear). Pure: the loop keeps the saved
-- table and calls these inside its save transactions.
--   Season: the calendar runs Nov 1 to Dec 24 over Store.Year.SeasonSeconds of play.
--   Tax Day: pay the year's quota and keep the rest, or go bankrupt (the loop restarts the business but keeps
--   cosmetics and trophies).
--   Off-season: buy the next big upgrade (warehouses, machines), pick what each warehouse makes, then open
--   for the season, when production happens automatically.

local Stock = require("./Stock")
local Store = require("../Config/Store")

local config = Store.Year

export type Phase = "Season" | "OffSeason"
export type Summary = {
	Year: number,
	Quota: number,
	Paid: boolean,
	Before: number, -- Bucks on hand at Tax Day
	After: number, -- Bucks kept
}
export type State = {
	Number: number,
	Phase: Phase,
	Elapsed: number, -- seconds of this season played
	Owned: { [string]: boolean },
	Production: { [string]: string }, -- warehouse key -> gift line it makes
	Revenue: { [string]: number }, -- gift sales this season, by line (the default production pick)
	Summary: Summary?,
	Bankruptcies: number,
}

local Year = {}

local upgradesByKey: { [string]: any } = {}
for _, upgrade in config.Upgrades do
	upgradesByKey[upgrade.Key] = upgrade
end

local function whole(value: any, default: number): number
	return if type(value) == "number"
			and value == value
			and value >= 0
			and value < math.huge
		then math.floor(value)
		else default
end

function Year.New(): State
	return {
		Number = 1,
		Phase = "Season",
		Elapsed = 0,
		Owned = {},
		Production = {},
		Revenue = {},
		Summary = nil,
		Bankruptcies = 0,
	}
end

-- A clean copy from saved data.
function Year.Ensure(raw: any): State
	local state = Year.New()
	if type(raw) ~= "table" then
		return state
	end
	state.Number = math.max(1, whole(raw.Number, 1))
	state.Phase = if raw.Phase == "OffSeason" then "OffSeason" else "Season"
	state.Elapsed = math.min(whole(raw.Elapsed, 0), config.SeasonSeconds)
	state.Bankruptcies = whole(raw.Bankruptcies, 0)
	if type(raw.Owned) == "table" then
		for key, owned in raw.Owned do
			if type(key) == "string" and upgradesByKey[key] and owned == true then
				state.Owned[key] = true
			end
		end
	end
	if type(raw.Production) == "table" then
		for key, line in raw.Production do
			if type(key) == "string" and type(line) == "string" and Stock.Kind(line) == "Gift" then
				state.Production[key] = line
			end
		end
	end
	if type(raw.Revenue) == "table" then
		for key, amount in raw.Revenue do
			if type(key) == "string" and Stock.Kind(key) == "Gift" then
				state.Revenue[key] = whole(amount, 0)
			end
		end
	end
	local summary = raw.Summary
	if type(summary) == "table" then
		state.Summary = {
			Year = math.max(1, whole(summary.Year, 1)),
			Quota = whole(summary.Quota, 0),
			Paid = summary.Paid == true,
			Before = whole(summary.Before, 0),
			After = whole(summary.After, 0),
		}
	end
	return state
end

-- The in-game date for a season this far along: ("Nov" | "Dec", day of month).
function Year.Date(elapsed: number): (string, number)
	local day =
		math.min(config.SeasonDays - 1, math.floor(elapsed / config.SeasonSeconds * config.SeasonDays))
	if day < 30 then
		return "Nov", day + 1
	end
	return "Dec", day - 29
end

-- Whole in-game days left before Tax Day.
function Year.DaysLeft(elapsed: number): number
	return math.max(0, config.SeasonDays - math.floor(elapsed / config.SeasonSeconds * config.SeasonDays))
end

-- True in the last TaxWarningDays of the season: time to make sure the quota is covered.
function Year.TaxWarning(elapsed: number): boolean
	return Year.DaysLeft(elapsed) <= config.TaxWarningDays
end

-- The quota for a given year, rounded to the nearest 10 Bucks.
function Year.Quota(number: number): number
	return math.floor(config.QuotaBase * config.QuotaGrowth ^ (math.max(1, number) - 1) / 10 + 0.5) * 10
end

-- Adds played seconds to the season. Returns true when that reaches Tax Day.
function Year.Advance(state: State, seconds: number): boolean
	if state.Phase ~= "Season" then
		return false
	end
	state.Elapsed = math.min(config.SeasonSeconds, state.Elapsed + math.max(0, seconds))
	return state.Elapsed >= config.SeasonSeconds
end

-- Tax Day: with enough Bucks the quota is paid and the rest kept; otherwise the business is bankrupt (the
-- caller restarts it). Either way the off-season begins. Returns whether it was paid and the Bucks left.
function Year.Settle(state: State, coins: number): (boolean, number)
	local quota = Year.Quota(state.Number)
	local paid = coins >= quota
	local after = if paid then coins - quota else 0
	state.Summary = { Year = state.Number, Quota = quota, Paid = paid, Before = coins, After = after }
	state.Phase = "OffSeason"
	if not paid then
		state.Bankruptcies += 1
	end
	return paid, after
end

-- After a bankruptcy: the business starts over at year one; only the record of it is kept.
function Year.Restart(state: State)
	local summary, bankruptcies = state.Summary, state.Bankruptcies
	local fresh = Year.New()
	for key, value in fresh :: any do
		(state :: any)[key] = value
	end
	state.Summary = summary
	state.Bankruptcies = bankruptcies
	state.Phase = "OffSeason"
end

-- The next big upgrade on offer (bought in order, so there's always one obvious next step), or nil.
function Year.NextUpgrade(state: State): any
	for _, upgrade in config.Upgrades do
		if not state.Owned[upgrade.Key] then
			return upgrade
		end
	end
	return nil
end

-- Buys the next upgrade. Only in the off-season, only the next one; the caller takes the Bucks.
function Year.Buy(state: State, key: string): boolean
	local nextUpgrade = Year.NextUpgrade(state)
	if state.Phase ~= "OffSeason" or not nextUpgrade or nextUpgrade.Key ~= key then
		return false
	end
	state.Owned[key] = true
	return true
end

-- Owned warehouses, in order.
function Year.Warehouses(state: State): { string }
	local keys = {}
	for _, upgrade in config.Upgrades do
		if upgrade.Kind == "Warehouse" and state.Owned[upgrade.Key] then
			table.insert(keys, upgrade.Key)
		end
	end
	return keys
end

-- Chooses what an owned warehouse makes (any gift line). Off-season only.
function Year.SetProduction(state: State, warehouse: string, line: string): boolean
	if state.Phase ~= "OffSeason" or not state.Owned[warehouse] or Stock.Kind(line) ~= "Gift" then
		return false
	end
	if (upgradesByKey[warehouse] or {}).Kind ~= "Warehouse" then
		return false
	end
	state.Production[warehouse] = line
	return true
end

-- What a warehouse will make: its pick, or this season's best-selling gift the others aren't making.
function Year.PlannedLine(state: State, stock: Stock.Stock, warehouse: string): string?
	local picked = state.Production[warehouse]
	if picked then
		return picked
	end
	local taken: { [string]: boolean } = {}
	for _, key in Year.Warehouses(state) do
		if key == warehouse then
			break
		end
		local line = Year.PlannedLine(state, stock, key)
		if line then
			taken[line] = true
		end
	end
	local best, bestRevenue = nil, -1
	for _, key in Stock.Carried(stock) do
		if Stock.Kind(key) == "Gift" and not taken[key] then
			local revenue = state.Revenue[key] or 0
			if revenue > bestRevenue then
				best, bestRevenue = key, revenue
			end
		end
	end
	return best
end

function Year.NoteSale(state: State, line: string, amount: number)
	if Stock.Kind(line) == "Gift" and amount > 0 then
		state.Revenue[line] = (state.Revenue[line] or 0) + math.floor(amount)
	end
end

-- Supplier crates with the bulk deal.
function Year.CrateCost(state: State, baseCost: number): number
	if state.Owned.BulkDeals then
		return math.floor(baseCost * config.BulkDealShare)
	end
	return baseCost
end

-- Opens the season: each warehouse makes its line (paid at own-made cost, as much as the Bucks allow), the
-- supply machine makes wrap supplies, and the calendar restarts. Returns the Bucks spent and what was made.
function Year.OpenSeason(state: State, stock: Stock.Stock, coins: number): (number, { [string]: number })
	local spent, made = 0, {} :: { [string]: number }
	if state.Phase ~= "OffSeason" then
		return 0, made
	end
	for _, warehouse in Year.Warehouses(state) do
		local line = Year.PlannedLine(state, stock, warehouse)
		local price = if line then Stock.Price(line) else nil
		if line and price then
			local unitCost = math.max(1, math.floor(price * config.OwnCostShare))
			local units = math.min(config.WarehouseUnits, math.floor((coins - spent) / unitCost))
			if units > 0 then
				Stock.Carry(stock, line)
				Stock.Receive(stock, line, units)
				spent += units * unitCost
				made[line] = (made[line] or 0) + units
			end
		end
	end
	if state.Owned.SupplyMachine then
		for _, key in Store.WrapSupplies do
			Stock.Carry(stock, key)
			Stock.Receive(stock, key, config.SupplyMachineUnits)
			made[key] = (made[key] or 0) + config.SupplyMachineUnits
		end
	end
	local summary = state.Summary
	if summary and summary.Paid and state.Number == summary.Year then
		state.Number += 1 -- a paid Tax Day moves on to the next year; a bankruptcy already restarted at one
	end
	state.Phase = "Season"
	state.Elapsed = 0
	state.Revenue = {}
	return spent, made
end

return table.freeze(Year)
