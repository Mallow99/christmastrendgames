--!strict
-- The run (docs/BIBLE.md, Dec 3): a roguelite business on top of the season calendar in GiftShop/Year. Pure: the
-- loop keeps the table in the shop save and does the Bucks.
--
--   Start     before the first run: the start screen and opening letter (ChatGPT's OpeningController).
--   Season    Nov 1 → Dec 24; customers come. The end of the season is Payment Day.
--   OffSeason the year's payment is made; open the next season when ready.
--   Bankrupt  the payment couldn't be made: the run is over. Legacy is earned; spend it on permanent unlocks
--             and start a new business.
--
-- Year one's payment is the opening loan plus interest; each later year's is bigger (Config/Shop.Run).

local Shop = require("../Config/Shop")
local Year = require("../GiftShop/Year")

export type Phase = "Start" | "Season" | "OffSeason" | "Bankrupt"
export type Summary = {
	Year: number,
	Owed: number,
	Paid: boolean,
	Before: number, -- Bucks on hand on Payment Day
	After: number, -- Bucks kept
	Legacy: number, -- earned, if this ended the run
}
export type Loan = { Left: number, Installment: number }
export type Run = {
	Phase: Phase,
	Season: Year.State, -- the calendar: Number (year of this run), Elapsed, Bankruptcies
	IntroSeen: boolean,
	Runs: number, -- businesses started, ever
	Legacy: number, -- unspent Legacy (kept forever)
	Streak: { Day: number, Count: number }, -- the daily streak (Shop/Streak), kept forever
	GiftYear: number, -- the last year the free Christmas present was given (Config/Shop.ChristmasGift)
	Unlocks: { [string]: boolean }, -- permanent unlocks owned (kept forever)
	Loan: number, -- this run's opening loan
	Sales: number, -- gifts sold this run
	BestYear: number, -- furthest year reached in any run
	Mode: string, -- "Solo", or "Partner" (a friend may join the shop: docs/BIBLE.md, Co-op)
	Drawn: number, -- borrowed on the credit line this season (repaid with interest on Payment Day)
	Loans: { Loan }, -- expansion loans still being repaid
	Bill: number, -- what the warehouses made this season, billed on Payment Day
	Summary: Summary?,
}

local config = Shop.Run

local Run = {}

local unlocksByKey: { [string]: any } = {}
for _, unlock in config.Unlocks do
	unlocksByKey[unlock.Key] = unlock
end

local function whole(value: any, default: number): number
	return if type(value) == "number"
			and value == value
			and value >= 0
			and value < math.huge
		then math.floor(value)
		else default
end

local function roundTen(value: number): number
	return math.floor(value / 10 + 0.5) * 10
end

function Run.New(): Run
	return {
		Phase = "Start",
		Season = Year.New(),
		IntroSeen = false,
		Runs = 0,
		Legacy = 0,
		Streak = { Day = 0, Count = 0 },
		GiftYear = 0,
		Unlocks = {},
		Loan = 0,
		Sales = 0,
		BestYear = 0,
		Mode = "Solo",
		Drawn = 0,
		Loans = {},
		Bill = 0,
		Summary = nil,
	}
end

-- A clean copy from saved data. No saved run means the start screen.
function Run.Ensure(raw: any): Run
	local run = Run.New()
	if type(raw) ~= "table" then
		return run
	end
	local phase = raw.Phase
	run.Phase = if phase == "Season" or phase == "OffSeason" or phase == "Bankrupt" then phase else "Start"
	run.Season = Year.Ensure(raw.Season)
	-- Year's own phase follows the run's: the calendar only runs in Season.
	run.Season.Phase = if run.Phase == "Season" then "Season" else "OffSeason"
	run.IntroSeen = raw.IntroSeen == true
	run.Runs = whole(raw.Runs, 0)
	run.Legacy = whole(raw.Legacy, 0)
	run.GiftYear = whole(raw.GiftYear, 0)
	local streak = raw.Streak
	if type(streak) == "table" then
		run.Streak = { Day = whole(streak.Day, 0), Count = whole(streak.Count, 0) }
	end
	if type(raw.Unlocks) == "table" then
		for key, owned in raw.Unlocks do
			if type(key) == "string" and unlocksByKey[key] and owned == true then
				run.Unlocks[key] = true
			end
		end
	end
	run.Loan = whole(raw.Loan, 0)
	run.Sales = whole(raw.Sales, 0)
	run.BestYear = whole(raw.BestYear, 0)
	run.Mode = if raw.Mode == "Partner" then "Partner" else "Solo"
	run.Drawn = whole(raw.Drawn, 0)
	run.Bill = whole(raw.Bill, 0)
	if type(raw.Loans) == "table" then
		for _, loan in ipairs(raw.Loans) do
			if type(loan) == "table" and whole(loan.Left, 0) > 0 and whole(loan.Installment, 0) > 0 then
				table.insert(
					run.Loans,
					{ Left = whole(loan.Left, 0), Installment = whole(loan.Installment, 0) }
				)
			end
		end
	end
	local summary = raw.Summary
	if type(summary) == "table" then
		run.Summary = {
			Year = math.max(1, whole(summary.Year, 1)),
			Owed = whole(summary.Owed, 0),
			Paid = summary.Paid == true,
			Before = whole(summary.Before, 0),
			After = whole(summary.After, 0),
			Legacy = whole(summary.Legacy, 0),
		}
	end
	return run
end

-- Whether a permanent unlock with this effect is owned.
function Run.Has(run: Run, effect: string): boolean
	for _, unlock in config.Unlocks do
		if unlock.Effect == effect and run.Unlocks[unlock.Key] then
			return true
		end
	end
	return false
end

-- The opening loan a new run gets with these unlocks.
function Run.OpeningLoan(run: Run): number
	return config.OpeningLoan + (if Run.Has(run, "Loan") then config.LoanBonus else 0)
end

-- The year's payment alone: the loan plus interest in year one, then PaymentGrowth times more each year.
function Run.Payment(run: Run, number: number?): number
	local year = math.max(1, number or run.Season.Number)
	local first = roundTen(math.max(run.Loan, config.OpeningLoan) * (1 + config.Interest))
	return roundTen(first * config.PaymentGrowth ^ (year - 1))
end

-- What the credit line drawn this season costs on Payment Day.
function Run.CreditOwed(run: Run): number
	return math.ceil(run.Drawn * (1 + config.Credit.Interest))
end

-- This Payment Day's installments on expansion loans.
function Run.Installments(run: Run): number
	local total = 0
	for _, loan in run.Loans do
		total += math.min(loan.Installment, loan.Left)
	end
	return total
end

-- Everything owed on a year's Payment Day: the year's payment, plus this season's credit line with interest and
-- the expansion-loan installments (a later year's figure is just its payment).
function Run.Owed(run: Run, number: number?): number
	local year = number or run.Season.Number
	if year ~= run.Season.Number then
		return Run.Payment(run, year)
	end
	return Run.Payment(run, year) + Run.CreditOwed(run) + Run.Installments(run) + run.Bill
end

-- How much busier the shop is for its warehouses (multiplies the time between customers).
function Run.Draw(run: Run): number
	return 1 / (1 + config.WarehouseDraw * #Year.Warehouses(run.Season))
end

-- What borrowing for a big buy costs: the total repaid and each year's installment.
function Run.ExpansionTerms(cost: number): (number, number)
	local total = math.ceil(cost * (1 + config.Expansion.Interest))
	return total, math.ceil(total / config.Expansion.Years)
end

-- Buys the next big upgrade (off-season only, in order: Store.Year.Upgrades). With `borrow`, the bank pays and
-- it's repaid in installments; otherwise the caller charges the returned cost. Returns the Bucks to charge, or
-- nil and why ("Running", "NotNext").
function Run.BuyUpgrade(run: Run, key: string, borrow: boolean): (number?, string?)
	if run.Phase ~= "OffSeason" then
		return nil, "Running"
	end
	local upgrade = Year.NextUpgrade(run.Season)
	if not upgrade or upgrade.Key ~= key or not Year.Buy(run.Season, key) then
		return nil, "NotNext"
	end
	if borrow then
		local total, installment = Run.ExpansionTerms(upgrade.Cost)
		table.insert(run.Loans, { Left = total, Installment = installment })
		return 0, nil
	end
	return upgrade.Cost, nil
end

-- How much the credit line can hold: more each year the payments were made.
function Run.CreditLimit(run: Run): number
	return config.Credit.Limit + config.Credit.LimitPerYear * math.max(0, run.Season.Number - 1)
end

-- Borrows one Credit.Step during a season. Returns the Bucks lent, or nil and why ("Running" outside a
-- season, "Limit" when the line is full).
function Run.Borrow(run: Run): (number?, string?)
	if run.Phase ~= "Season" then
		return nil, "Running"
	end
	local step = config.Credit.Step
	if run.Drawn + step > Run.CreditLimit(run) then
		return nil, "Limit"
	end
	run.Drawn += step
	return step, nil
end

-- Starts a business from the start screen or after a bankruptcy, Solo or with a Partner. Returns the loan to
-- lend, or nil and why ("Running" while a run is on, "Mode" for an unknown mode).
function Run.Start(run: Run, mode: any): (number?, string?)
	if run.Phase ~= "Start" and run.Phase ~= "Bankrupt" then
		return nil, "Running"
	end
	if mode ~= "Solo" and mode ~= "Partner" then
		return nil, "Mode"
	end
	run.Mode = mode
	local bankruptcies = run.Season.Bankruptcies
	run.Season = Year.New()
	run.Season.Bankruptcies = bankruptcies
	run.Phase = "Season"
	run.Runs += 1
	run.Loan = Run.OpeningLoan(run)
	run.Drawn = 0
	run.Loans = {}
	run.Bill = 0
	run.Sales = 0
	run.Summary = nil
	run.BestYear = math.max(run.BestYear, 1)
	return run.Loan, nil
end

-- Plays the calendar forward. Returns true when that reaches Payment Day.
function Run.Advance(run: Run, seconds: number): boolean
	if run.Phase ~= "Season" then
		return false
	end
	return Year.Advance(run.Season, seconds)
end

-- Legacy a run earns for how far it got: years paid off, gifts sold, and the rating's stars.
function Run.LegacyFor(run: Run, stars: number): number
	local years = math.max(0, run.Season.Number - 1)
	return math.floor(
		years * config.LegacyPerYear
			+ run.Sales * config.LegacyPerSale
			+ math.clamp(stars, 0, 5) * config.LegacyPerStar
	)
end

-- Payment Day with `bucks` on hand: pay and keep the rest (OffSeason), or go bankrupt and earn Legacy.
-- Returns whether it was paid and the Bucks left.
function Run.Settle(run: Run, bucks: number, stars: number): (boolean, number)
	local owed = Run.Owed(run)
	local paid = bucks >= owed
	local after = if paid then bucks - owed else 0
	local legacy = 0
	if paid then
		run.Phase = "OffSeason"
		run.BestYear = math.max(run.BestYear, run.Season.Number + 1)
		-- This year's installments are paid: the loans shrink, and paid-off ones go.
		local left = {}
		for _, loan in run.Loans do
			loan.Left -= math.min(loan.Installment, loan.Left)
			if loan.Left > 0 then
				table.insert(left, loan)
			end
		end
		run.Loans = left
	else
		legacy = Run.LegacyFor(run, stars)
		run.Legacy += legacy
		run.Phase = "Bankrupt"
		run.Season.Bankruptcies += 1
		run.Loans = {} -- the business is gone, and its debts with it
	end
	run.Season.Phase = "OffSeason"
	run.Drawn = 0 -- repaid with the year's payment (or lost with the business)
	run.Bill = 0
	run.Summary = {
		Year = run.Season.Number,
		Owed = owed,
		Paid = paid,
		Before = bucks,
		After = after,
		Legacy = legacy,
	}
	return paid, after
end

-- From the off-season, the next year's season begins.
function Run.OpenSeason(run: Run): boolean
	if run.Phase ~= "OffSeason" then
		return false
	end
	run.Season.Number += 1
	run.Season.Elapsed = 0
	run.Season.Phase = "Season"
	run.Phase = "Season"
	run.Summary = nil
	return true
end

-- Buys a permanent unlock with Legacy (between runs only). Returns false and why ("Unknown", "Owned",
-- "Legacy", "Running").
function Run.Buy(run: Run, key: string): (boolean, string?)
	local unlock = unlocksByKey[key]
	if not unlock then
		return false, "Unknown"
	end
	if run.Unlocks[key] then
		return false, "Owned"
	end
	if run.Phase ~= "Bankrupt" and run.Phase ~= "Start" then
		return false, "Running"
	end
	if run.Legacy < unlock.Cost then
		return false, "Legacy"
	end
	run.Legacy -= unlock.Cost
	run.Unlocks[key] = true
	return true, nil
end

-- What the screens show.
function Run.View(run: Run): { [string]: any }
	local month, day = Year.Date(run.Season.Elapsed)
	local upgrade = Year.NextUpgrade(run.Season)
	local nextUpgrade = nil
	if upgrade then
		local total, installment = Run.ExpansionTerms(upgrade.Cost)
		nextUpgrade = {
			Key = upgrade.Key,
			Name = upgrade.Name,
			Kind = upgrade.Kind,
			Cost = upgrade.Cost,
			LoanTotal = total,
			Installment = installment,
			Years = config.Expansion.Years,
		}
	end
	local warehouses = {}
	for _, key in Year.Warehouses(run.Season) do
		table.insert(warehouses, { Key = key, Line = run.Season.Production[key] })
	end
	local unlocks = {}
	for _, unlock in config.Unlocks do
		table.insert(unlocks, {
			Key = unlock.Key,
			Name = unlock.Name,
			Cost = unlock.Cost,
			Owned = run.Unlocks[unlock.Key] == true,
		})
	end
	return {
		Phase = run.Phase,
		Year = run.Season.Number,
		Month = month,
		Day = day,
		DaysLeft = Year.DaysLeft(run.Season.Elapsed),
		Owed = Run.Owed(run),
		NextOwed = Run.Owed(run, run.Season.Number + 1),
		Warning = run.Phase == "Season" and Year.TaxWarning(run.Season.Elapsed),
		IntroSeen = run.IntroSeen,
		Summary = run.Summary,
		Legacy = run.Legacy,
		Streak = run.Streak.Count,
		Unlocks = unlocks,
		Runs = run.Runs,
		BestYear = run.BestYear,
		Loan = run.Loan,
		Mode = run.Mode,
		NextUpgrade = nextUpgrade,
		Warehouses = warehouses,
		Installments = Run.Installments(run),
		Bill = run.Bill,
		Credit = {
			Drawn = run.Drawn,
			Limit = Run.CreditLimit(run),
			Step = config.Credit.Step,
			Repay = math.ceil(config.Credit.Step * (1 + config.Credit.Interest)),
		},
	}
end

return table.freeze(Run)
