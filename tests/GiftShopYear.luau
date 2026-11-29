--!strict
-- The in-game year through the real loop (store economy + FeatureFlags.TycoonYear): the clock starts after the
-- teddy; days tick by and the Tax Day warning shows; Tax Day paid closes the counter for the off-season; big
-- buys go in order; production is planned and made when the season opens; bulk deals cut crate prices;
-- bankruptcy restarts the business but keeps the trophies; a Rush finishes before Tax Day; rejoin keeps the
-- clock; New Season steps aside.

local Harness = require("./support/GiftShopHarness")
local Stock = require("../src/shared/GiftShop/Stock")
local Store = require("../src/shared/Config/Store")
local Year = require("../src/shared/GiftShop/Year")

local config = Store.Year
local FLAGS = { StoreEconomy = true, TycoonYear = true, Rush = true, NewSeason = true, Apprentice = true }

local function year(h: any): any
	return h.View().Year
end
local function runTo(h: any, elapsed: number)
	local left = elapsed - h.Save().Year.Elapsed
	if left > 0 then
		h.Run(math.ceil(left))
	end
end

-- Off: no Year block, New Season as before
local plain = Harness.new({ Flags = { StoreEconomy = true, NewSeason = true } })
plain.Join()
assert(
	plain.View().Year == nil and plain.View().NewSeason.Enabled == true,
	"without the flag nothing changes"
)

-- The clock waits for the teddy
local h = Harness.new({ Flags = FLAGS })
h.Join()
h.WrapCurrent()
h.WrapCurrent()
h.Run(20)
assert(h.Save().Year.Elapsed == 0 and year(h).Running == false, "no clock during the first minute")
assert(h.View().NewSeason.Enabled == false, "New Season steps aside for the yearly cycle")
h.Send("BuyFixture", "StockRack")
h.WrapCurrent() -- the teddy
assert(year(h).Running == true and year(h).Month == "Nov" and year(h).Day == 1, "Nov 1: the season begins")
h.Run(60)
assert(h.Save().Year.Elapsed == 60, "a minute of play is a minute on the clock")
assert(year(h).Day == 4, `a minute is about three and a half days (Nov {year(h).Day})`)
assert(year(h).Quota == config.QuotaBase and not year(h).TaxWarning, "year one's quota, no warning yet")
h.Send("PreviewNewSeason")
assert(h.View().SeasonPreview == nil, "no New Season preview")

-- Two weeks out: the warning
runTo(h, config.SeasonSeconds * (config.SeasonDays - config.TaxWarningDays) / config.SeasonDays + 1)
assert(year(h).TaxWarning == true and year(h).Month == "Dec", "Tax Day in three weeks")

-- While the warning shows, an upgrade can't spend the Bucks the quota needs
local nextFixture = h.View().NextFixture
assert(nextFixture, "setup: an upgrade is on offer")
h.Profiles[h.Player].Data.Coins = config.QuotaBase + nextFixture.Cost - 1
h.Send("BuyFixture", nextFixture.Key)
assert(h.View().NextFixture.Key == nextFixture.Key, "save it for Tax Day: not bought")
h.Profiles[h.Player].Data.Coins = config.QuotaBase + nextFixture.Cost
h.Send("BuyFixture", nextFixture.Key)
assert(h.Coins() == config.QuotaBase, "with the quota covered, it's bought")
h.Send("Reorder", "BoxedToy")
assert(h.Coins() < config.QuotaBase, "restocking the store is never blocked")

-- Tax Day, paid: the quota goes, the rest stays, the counter closes
h.Profiles[h.Player].Data.Coins = config.QuotaBase + 500
runTo(h, config.SeasonSeconds)
h.Run(1)
local summary = year(h).Summary
assert(year(h).Phase == "OffSeason" and summary and summary.Paid, "Tax Day: paid")
assert(h.Coins() == 500 and summary.After == 500, "the quota is taken, the rest kept")
assert(h.View().Order == nil and h.View().WaitingFor == "OffSeason", "the counter is closed")
assert(h.Events.TaxPaid == 1, "logged")
local orders = h.Save().Orders
h.Run(30)
h.Send("StartRush")
assert(h.Save().Orders == orders and h.View().Rush == nil, "no orders or Rush in the off-season")
assert(h.View().Store.SupplyCustomer == nil, "and no register customers")
assert(h.Save().Year.Elapsed == config.SeasonSeconds, "the clock waits too")

-- Big buys: in order, with enough Bucks
assert(year(h).NextUpgrade.Key == "Warehouse1", "the first warehouse is next")
h.Send("BuyUpgrade", "Warehouse1")
assert(h.Coins() == 500 and #year(h).Warehouses == 0, "not enough Bucks")
h.Profiles[h.Player].Data.Coins = 2000
h.Send("BuyUpgrade", "BulkDeals")
assert(h.Coins() == 2000, "can't skip ahead")
h.Send("BuyUpgrade", "Warehouse1")
assert(h.Coins() == 500 and year(h).Warehouses[1].Key == "Warehouse1", "bought")
h.Send("BuyUpgrade", "Nope")
h.Send("SetProduction", { Warehouse = "Warehouse1", Line = "CookieTin" })
assert(year(h).Warehouses[1].Line == "CookieTin", "it'll make Cookie Tins")
h.Send("SetProduction", { Warehouse = "Warehouse1", Line = "PaperRoll" })
assert(year(h).Warehouses[1].Line == "CookieTin", "only gifts")

-- Open the season: production happens, year two begins with a higher quota
local cookies = h.Save().Stock.CookieTin.Backroom
local unitCost = math.floor(Stock.Price("CookieTin") * config.OwnCostShare)
h.Send("OpenSeason")
assert(
	h.Save().Stock.CookieTin.Backroom == cookies + config.WarehouseUnits,
	"the warehouse made its Cookie Tins"
)
assert(h.Coins() == 500 - config.WarehouseUnits * unitCost, "paid at own-made cost")
assert(year(h).Phase == "Season" and year(h).Number == 2 and year(h).Quota == Year.Quota(2), "year two")
assert(h.View().Order ~= nil and h.Save().Year.Elapsed == 0, "the counter reopens on Nov 1")
h.Send("OpenSeason")
assert(year(h).Number == 2, "opening twice does nothing")

-- Year two's Tax Day, then the bulk deal cuts crate prices
h.Profiles[h.Player].Data.Coins = Year.Quota(2) + 2000
runTo(h, config.SeasonSeconds)
h.Run(1)
assert(year(h).Phase == "OffSeason" and h.Coins() == 2000, "year two paid")
h.Send("BuyUpgrade", "BulkDeals")
assert(h.Coins() == 2000 - 900 and table.find(year(h).Owned, "BulkDeals"), "the bulk deal")
local coins = h.Coins()
h.Send("Reorder", "BoxedToy")
assert(
	coins - h.Coins() == math.floor(Stock.CrateCost("BoxedToy") * config.BulkDealShare),
	"crates cost less"
)

-- Rejoin keeps the year
local saved = h.Leave()
h.Join(saved)
assert(year(h).Phase == "OffSeason" and year(h).Number == 2, "a rejoin keeps the off-season")

-- Bankruptcy: the business starts over, the trophies stay
local b = Harness.new({ Flags = FLAGS })
b.Join()
b.PlayFirstSession()
b.Run(5)
local mastered = b.Save().Mastery.OversizedTeddy
local cosmetics = Harness.DeepCopy(b.Save().Cosmetics)
local cleared = b.FixturesCleared
b.Profiles[b.Player].Data.Coins = config.QuotaBase - 1
runTo(b, config.SeasonSeconds)
b.Run(1)
local broke = year(b).Summary
assert(year(b).Phase == "OffSeason" and broke and not broke.Paid, "short of the quota: bankrupt")
assert(b.Coins() == 0 and b.Save().Year.Bankruptcies == 1 and b.Events.Bankrupt == 1, "the Bucks are gone")
assert(next(b.Save().Fixtures) == nil and b.FixturesCleared == cleared + 1, "fixtures go")
assert(#Stock.Carried(b.Save().Stock) == #Store.OpeningLines, "the store goes back to its opening stock")
assert(b.Save().Mastery.OversizedTeddy == mastered, "mastery stays")
for key in cosmetics do
	assert(b.Save().Cosmetics[key], `cosmetic {key} stays`)
end
b.Send("OpenSeason")
assert(year(b).Number == 1 and year(b).Phase == "Season", "and it's year one again")
assert(
	b.View().Order and (b.View().Order.Recipe == "BoxedToy" or b.View().Order.Recipe == "CookieTin"),
	"a small shop"
)

-- A Rush in progress finishes before Tax Day
local r = Harness.new({ Flags = FLAGS })
r.Join()
r.PlayFirstSession()
r.Profiles[r.Player].Data.Coins = 5000
runTo(r, config.SeasonSeconds - 3)
r.Send("StartRush")
assert(r.View().Rush, "setup: a Rush near the end of the season")
r.Run(10)
assert(year(r).Phase == "Season" and r.View().Rush, "Tax Day waits for the Rush")
r.Send("EndRush")
r.Run(1)
assert(year(r).Phase == "OffSeason" and year(r).Summary.Paid, "then Tax Day comes")

print(
	"Year loop: clock after the teddy, warning, Tax Day paid and bankrupt, off-season buys, production, Rush, rejoin"
)
