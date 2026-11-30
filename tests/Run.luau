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

print(
	"Run: start screen, Solo start, loan and payments, Payment Day, off-season, bankruptcy, Legacy, unlocks, saves"
)
