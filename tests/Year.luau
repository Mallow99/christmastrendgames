--!strict
-- The tycoon's in-game year (docs/TYCOON.md, phase 2): calendar, Tax Day warning, quotas, settling or going
-- bankrupt, the off-season buy ladder, production plans and opening the season, bulk deals, damaged saves.

local Stock = require("../src/shared/GiftShop/Stock")
local Store = require("../src/shared/Config/Store")
local Year = require("../src/shared/GiftShop/Year")

local config = Store.Year

-- Calendar: Nov 1 to Dec 24 over the season
local month, day = Year.Date(0)
assert(month == "Nov" and day == 1, "starts Nov 1")
month, day = Year.Date(config.SeasonSeconds * 29.5 / config.SeasonDays)
assert(month == "Nov" and day == 30, "Nov 30")
month, day = Year.Date(config.SeasonSeconds * 30.5 / config.SeasonDays)
assert(month == "Dec" and day == 1, "then Dec 1")
month, day = Year.Date(config.SeasonSeconds)
assert(month == "Dec" and day == 24, "ends Dec 24")
assert(not Year.TaxWarning(0), "no warning early on")
assert(
	Year.TaxWarning(config.SeasonSeconds * (config.SeasonDays - config.TaxWarningDays) / config.SeasonDays),
	"two weeks out"
)

-- Quotas: generous at first, rising, whole tens
assert(Year.Quota(1) == config.QuotaBase, "year one is the base quota")
assert(Year.Quota(2) > Year.Quota(1) and Year.Quota(3) > Year.Quota(2), "quotas rise each year")
for n = 1, 8 do
	assert(Year.Quota(n) % 10 == 0, "rounded to tens")
end

-- A season: the clock runs to Tax Day
local state = Year.New()
assert(state.Number == 1 and state.Phase == "Season", "year one, in season")
assert(not Year.Advance(state, config.SeasonSeconds - 1), "not yet")
assert(
	Year.Advance(state, 5) and state.Elapsed == config.SeasonSeconds,
	"Tax Day reached, clock stops at the end"
)

-- Tax Day paid: keep the rest, off-season, the next season is year two
local paid, after = Year.Settle(state, Year.Quota(1) + 250)
assert(paid and after == 250 and state.Phase == "OffSeason", "quota paid, the rest kept")
assert(state.Summary.Paid and state.Summary.Before == Year.Quota(1) + 250, "the summary records it")
assert(not Year.Advance(state, 100), "the clock doesn't run in the off-season")

-- Off-season buys: only the next one, only in the off-season
local first = Year.NextUpgrade(state)
assert(first.Key == config.Upgrades[1].Key, "the ladder starts at the first warehouse")
assert(not Year.Buy(state, config.Upgrades[2].Key), "can't skip ahead")
assert(Year.Buy(state, first.Key) and not Year.Buy(state, first.Key), "bought once")
assert(Year.NextUpgrade(state).Key == config.Upgrades[2].Key, "then the next one is offered")
assert(#Year.Warehouses(state) == 1, "one warehouse owned")

-- Production: pick a line, or default to the season's best seller
local stock = Stock.Opening()
Year.NoteSale(state, "CookieTin", 400)
Year.NoteSale(state, "BoxedToy", 100)
Year.NoteSale(state, "PaperRoll", 999) -- supplies aren't gift lines
assert(Year.PlannedLine(state, stock, "Warehouse1") == "CookieTin", "defaults to the best-selling gift")
assert(not Year.SetProduction(state, "Warehouse2", "BoxedToy"), "only owned warehouses")
assert(not Year.SetProduction(state, "Warehouse1", "PaperRoll"), "only gift lines")
assert(Year.SetProduction(state, "Warehouse1", "BoxedToy"), "pick a line")
assert(Year.PlannedLine(state, stock, "Warehouse1") == "BoxedToy", "the pick wins")

-- Opening the season: production at own-made cost, as much as the Bucks allow; year two begins
local before = stock.BoxedToy.Backroom
local unitCost = math.floor(20 * config.OwnCostShare)
local spent, made = Year.OpenSeason(state, stock, 1000)
assert(
	made.BoxedToy == config.WarehouseUnits and spent == config.WarehouseUnits * unitCost,
	"a warehouse's worth"
)
assert(stock.BoxedToy.Backroom == before + config.WarehouseUnits, "into the backroom")
assert(state.Phase == "Season" and state.Elapsed == 0 and state.Number == 2, "year two starts")
assert(next(state.Revenue) == nil, "sales start fresh")
local again = Year.OpenSeason(state, stock, 1000)
assert(again == 0, "opening twice makes nothing")

local poor = Year.New()
poor.Phase = "OffSeason"
poor.Owned.Warehouse1 = true
local poorSpent, poorMade = Year.OpenSeason(poor, Stock.Opening(), 3 * unitCost)
assert(poorMade.BoxedToy == 3 or poorMade.CookieTin == 3, "makes only what the Bucks cover")
assert(poorSpent == 3 * unitCost, "and charges only that")

-- Machines: the supply machine makes wrap supplies; the bulk deal cuts crate prices
local machines = Year.New()
machines.Phase = "OffSeason"
machines.Owned.SupplyMachine = true
machines.Owned.BulkDeals = true
local machineStock = Stock.Opening()
local wraps = Stock.WrapsLeft(machineStock)
Year.OpenSeason(machines, machineStock, 0)
assert(
	Stock.WrapsLeft(machineStock) == wraps + config.SupplyMachineUnits,
	"the supply machine refills wrapping"
)
assert(Year.CrateCost(machines, 100) == math.floor(100 * config.BulkDealShare), "bulk deal")
assert(Year.CrateCost(Year.New(), 100) == 100, "no deal, full price")

-- Bankruptcy: off-season, restart at year one, the record kept
local broke = Year.New()
broke.Number = 3
broke.Owned.Warehouse1 = true
local ok, left = Year.Settle(broke, Year.Quota(3) - 1)
assert(not ok and left == 0 and broke.Bankruptcies == 1, "short of the quota: bankrupt")
Year.Restart(broke)
assert(broke.Number == 1 and next(broke.Owned) == nil and broke.Phase == "OffSeason", "starts over")
assert(broke.Summary and broke.Summary.Year == 3 and not broke.Summary.Paid, "the summary says what happened")
Year.OpenSeason(broke, Stock.Opening(), 0)
assert(broke.Number == 1 and broke.Phase == "Season", "and reopens as year one")

-- Damaged saves
local fixed = Year.Ensure({
	Number = -4,
	Phase = "Party",
	Elapsed = 1e12,
	Owned = { Warehouse1 = true, Rocket = true, BulkDeals = "yes" },
	Production = { Warehouse1 = "PaperRoll", Warehouse2 = "CookieTin" },
	Revenue = { CookieTin = 5.7, Nope = 3 },
	Summary = { Year = 2, Quota = 450, Paid = true, Before = 600, After = 150 },
	Bankruptcies = 0 / 0,
})
assert(fixed.Number == 1 and fixed.Phase == "Season" and fixed.Elapsed == config.SeasonSeconds, "clamped")
assert(fixed.Owned.Warehouse1 and not fixed.Owned.Rocket and not fixed.Owned.BulkDeals, "real upgrades only")
assert(fixed.Production.Warehouse1 == nil and fixed.Production.Warehouse2 == "CookieTin", "gift lines only")
assert(fixed.Revenue.CookieTin == 5 and fixed.Revenue.Nope == nil, "revenue cleaned")
assert(fixed.Summary.After == 150 and fixed.Bankruptcies == 0, "summary kept, bad counts zeroed")
assert(Year.Ensure(nil).Number == 1, "nothing saved is a new year one")

print("Year: calendar, warning, quotas, Tax Day, buy ladder, production, machines, bankruptcy, saves passed")
