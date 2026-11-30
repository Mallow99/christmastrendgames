--!strict
-- The run (src/shared/Shop/Run.luau): the start screen phase, starting Solo (Partner refused until co-op), the
-- opening loan and growing payments, the calendar to Payment Day, paying and the off-season, bankruptcy and
-- Legacy, permanent unlocks (bought only between runs) and their effect on the next loan, and saves.

local Run = require("../src/shared/Shop/Run")
local Shop = require("../src/shared/Config/Shop")
local Store = require("../src/shared/Config/Store")

local config = Shop.Run
local season = Store.Year.SeasonSeconds

local function roundTen(value: number): number
	return math.floor(value / 10 + 0.5) * 10
end

-- A new player sees the start screen
local run = Run.New()
assert(run.Phase == "Start" and not run.IntroSeen and run.Runs == 0, "the start screen")
assert(not Run.Advance(run, 60) and run.Season.Elapsed == 0, "no clock before the run starts")
assert(select(2, Run.Start(run, "Party")) == "Mode", "Solo or Partner only")
local loan = Run.Start(run, "Solo")
assert(loan == config.OpeningLoan and run.Loan == loan, "the bank lends the opening loan")
assert(run.Phase == "Season" and run.Runs == 1 and run.Season.Number == 1, "year one")
assert(run.Mode == "Solo" and Run.View(run).Mode == "Solo", "solo")
assert(select(2, Run.Start(run, "Solo")) == "Running", "one run at a time")

-- Payments: the loan plus interest, then growing
local first = roundTen(config.OpeningLoan * (1 + config.Interest))
assert(Run.Owed(run) == first, `year one owes the loan plus interest ({Run.Owed(run)})`)
assert(Run.Owed(run, 2) == roundTen(first * config.PaymentGrowth), "year two owes more")
assert(Run.Owed(run, 3) > Run.Owed(run, 2), "and more")

-- The calendar runs to Payment Day
local view = Run.View(run)
assert(view.Month == "Nov" and view.Day == 1 and not view.Warning and view.Owed == first, "Nov 1")
assert(view.NextOwed == Run.Owed(run, 2), "and what next year will owe")
assert(not Run.Advance(run, season * 0.6), "most of November gone")
assert(Run.View(run).Month == "Dec", "into December")
assert(Run.Advance(run, season), "Payment Day")
assert(Run.View(run).Warning, "the warning showed before it")

-- Paid: keep the rest, off-season, then year two
run.Sales = 30
local paid, after = Run.Settle(run, first + 120, 4)
assert(paid and after == 120 and run.Phase == "OffSeason", "paid, 120 kept")
assert(run.Summary and run.Summary.Paid and run.Summary.Owed == first and run.Summary.Legacy == 0, "summary")
assert(not Run.Advance(run, 10) and run.Season.Elapsed == season, "the clock waits in the off-season")
assert(select(2, Run.Buy(run, "HeadStart")) == "Running", "unlocks are bought between runs")
assert(Run.OpenSeason(run) and run.Season.Number == 2 and run.Season.Elapsed == 0, "year two")
assert(run.Phase == "Season" and run.Summary == nil and not Run.OpenSeason(run), "once")
assert(run.BestYear == 2, "best year reached")

-- Bankrupt: the run ends and Legacy is earned
run.Sales = 70
Run.Advance(run, season)
local owedTwo = Run.Owed(run)
local paidTwo, left = Run.Settle(run, owedTwo - 1, 4)
local earned = math.floor(1 * config.LegacyPerYear + 70 * config.LegacyPerSale + 4 * config.LegacyPerStar)
assert(not paidTwo and left == 0 and run.Phase == "Bankrupt", "short by one Buck: bankrupt")
assert(run.Summary and run.Summary.Legacy == earned and run.Legacy == earned, `Legacy {earned}`)
assert(run.Season.Bankruptcies == 1, "counted")

-- Unlocks with Legacy, then a new business with them
assert(select(2, Run.Buy(run, "Nope")) == "Unknown", "real unlocks only")
run.Legacy = 45
assert(Run.Buy(run, "HeadStart") and run.Legacy == 20 and Run.Has(run, "Stocker"), "a stocker from day one")
assert(select(2, Run.Buy(run, "HeadStart")) == "Owned", "once")
assert(select(2, Run.Buy(run, "DeepRolls")) == "Legacy", "not enough Legacy")
assert(Run.Buy(run, "BigLoan") and run.Legacy == 0 and Run.Has(run, "Loan"), "a bigger loan")
local secondLoan = Run.Start(run, "Solo")
assert(secondLoan == config.OpeningLoan + config.LoanBonus, "the next loan is bigger")
assert(run.Mode == "Solo", "the mode is chosen at each start")
assert(
	run.Season.Number == 1 and run.Runs == 2 and run.Sales == 0 and run.Season.Bankruptcies == 1,
	"a fresh run"
)
assert(Run.Owed(run) == roundTen(secondLoan * (1 + config.Interest)), "its payment follows the loan")
assert(run.BestYear == 2, "the record stays")

-- Saves
local saved = Run.Ensure({
	Phase = "Season",
	Season = { Number = 3, Elapsed = 100 },
	IntroSeen = true,
	Runs = 4,
	Legacy = 12.7,
	Unlocks = { HeadStart = true, Bogus = true },
	Loan = 750,
	Sales = -5,
	Summary = { Year = 2, Owed = 900, Paid = true, Before = 1000, After = 100, Legacy = 0 },
})
assert(saved.Phase == "Season" and saved.Season.Number == 3 and saved.Season.Elapsed == 100, "season")
assert(saved.IntroSeen and saved.Runs == 4 and saved.Legacy == 12 and saved.Sales == 0, "counts cleaned")
assert(saved.Unlocks.HeadStart and saved.Unlocks.Bogus == nil, "known unlocks")
assert(saved.Summary and saved.Summary.Owed == 900, "summary kept")
assert(
	Run.Ensure(nil).Phase == "Start" and Run.Ensure({ Phase = "Weird" }).Phase == "Start",
	"unknown: start"
)
local off = Run.Ensure({ Phase = "OffSeason", Season = { Number = 2, Phase = "Season" } })
assert(off.Season.Phase == "OffSeason" and not Run.Advance(off, 10), "the calendar follows the run's phase")

-- With a partner
local together = Run.New()
assert(Run.Start(together, "Partner") and together.Mode == "Partner", "a run with a partner")
assert(Run.Ensure({ Phase = "Season", Mode = "Partner" }).Mode == "Partner", "saved")
assert(Run.Ensure({ Mode = "Gang" }).Mode == "Solo", "unknown modes are solo")

-- The credit line: borrow in steps up to the limit, repaid with interest on Payment Day
local credit = config.Credit
local borrower = Run.New()
assert(select(2, Run.Borrow(borrower)) == "Running", "no credit before the run starts")
Run.Start(borrower, "Solo")
local payment = Run.Payment(borrower)
assert(Run.Owed(borrower) == payment and Run.CreditLimit(borrower) == credit.Limit, "nothing drawn yet")
for _ = 1, credit.Limit // credit.Step do
	assert(Run.Borrow(borrower) == credit.Step, "lent")
end
assert(select(2, Run.Borrow(borrower)) == "Limit" and borrower.Drawn == credit.Limit, "up to the limit")
local withInterest = math.ceil(credit.Limit * (1 + credit.Interest))
assert(Run.Owed(borrower) == payment + withInterest, "owed back with interest on Payment Day")
assert(Run.Owed(borrower, 2) == Run.Payment(borrower, 2), "next year's figure has no credit in it")
assert(Run.View(borrower).Credit.Drawn == credit.Limit, "shown")
Run.Advance(borrower, season)
assert(select(2, Run.Settle(borrower, payment + withInterest + 5, 4)) == 5, "repaid with the payment")
assert(
	borrower.Drawn == 0 and select(2, Run.Borrow(borrower)) == "Running",
	"cleared; none in the off-season"
)
Run.OpenSeason(borrower)
assert(Run.CreditLimit(borrower) == credit.Limit + credit.LimitPerYear, "the limit grows after a year paid")
assert(Run.Ensure({ Drawn = 200 }).Drawn == 200, "saved")

-- Off-season big buys: pay, or borrow and repay in installments over the next Payment Days
local expansion = config.Expansion
local upgrades = Store.Year.Upgrades
local builder = Run.New()
Run.Start(builder, "Solo")
assert(select(2, Run.BuyUpgrade(builder, upgrades[1].Key, false)) == "Running", "only in the off-season")
Run.Advance(builder, season)
Run.Settle(builder, Run.Owed(builder) + 10000, 4)
assert(select(2, Run.BuyUpgrade(builder, upgrades[2].Key, false)) == "NotNext", "in order")
assert(Run.View(builder).NextUpgrade.Key == upgrades[1].Key, "the next one is on offer")
assert(
	Run.BuyUpgrade(builder, upgrades[1].Key, false) == upgrades[1].Cost,
	"bought with Bucks: charge the cost"
)
assert(builder.Season.Owned[upgrades[1].Key] and #Run.View(builder).Warehouses == 1, "a warehouse")
assert(Run.BuyUpgrade(builder, upgrades[2].Key, true) == 0, "borrowed: nothing to pay now")
local total, installment = Run.ExpansionTerms(upgrades[2].Cost)
assert(total == math.ceil(upgrades[2].Cost * (1 + expansion.Interest)), "the cost plus interest")
assert(installment == math.ceil(total / expansion.Years) and #builder.Loans == 1, "in equal installments")
Run.OpenSeason(builder)
assert(Run.Owed(builder) == Run.Payment(builder) + installment, "this year's bill includes the installment")
assert(math.abs(Run.Draw(builder) - 1 / (1 + config.WarehouseDraw)) < 1e-9, "a warehouse draws customers")
for year = 1, expansion.Years do
	Run.Advance(builder, season)
	local paidOff = Run.Settle(builder, Run.Owed(builder) + 10000, 4)
	assert(paidOff, `year {year} paid`)
	Run.OpenSeason(builder)
end
assert(#builder.Loans == 0 and Run.Installments(builder) == 0, "paid off after the installments")
builder.Bill = 160
assert(Run.Owed(builder) == Run.Payment(builder) + 160, "the warehouse bill is owed on Payment Day")
Run.Advance(builder, season)
Run.Settle(builder, Run.Owed(builder), 4)
assert(builder.Bill == 0, "and cleared once paid")
local kept = Run.Ensure({
	Loans = { { Left = 100, Installment = 40 }, { Left = 0, Installment = 5 }, "x" },
	Bill = 50,
})
assert(#kept.Loans == 1 and kept.Loans[1].Left == 100 and kept.Bill == 50, "saved")
local broke = Run.New()
Run.Start(broke, "Solo")
Run.Advance(broke, season)
Run.Settle(broke, Run.Owed(broke) + 10000, 4)
Run.BuyUpgrade(broke, upgrades[1].Key, true)
Run.OpenSeason(broke)
Run.Advance(broke, season)
Run.Settle(broke, 0, 4)
assert(broke.Phase == "Bankrupt" and #broke.Loans == 0, "a bankruptcy takes the debts with it")
Run.Start(broke, "Solo")
assert(next(broke.Season.Owned) == nil, "and a new business starts without the warehouse")

print(
	"Run: start screen, Solo start, loan and payments, Payment Day, off-season, bankruptcy, Legacy, unlocks, saves"
)
