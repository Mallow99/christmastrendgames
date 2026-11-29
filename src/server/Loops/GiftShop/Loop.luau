--!strict
-- The Gift Shop loop: tickets, wraps, payouts, fixtures and the onboarding funnel. Built from injected
-- dependencies so tests can run the real loop through the production Runtime without Roblox services.
-- init.luau wires the live dependencies. Presentation (camera, ticket, animation) is the client's job.

local Prestige = require("../../Progression/Prestige")
local Runtime = require("../../Services/LoopService/Runtime")

type Session = Runtime.Session

export type Order = {
	Id: number,
	Recipe: string,
	Kind: string,
	TutorialStep: number?,
	Tier: string?,
	RotationIndex: number?,
	Skipped: number?,
}

export type Analytics = {
	Step: (self: any, player: Player, index: number, name: string) -> boolean,
	Event: (self: any, player: Player, name: string, value: number?) -> boolean,
}

export type World = {
	-- Places the player's shop on a free plot and holds their character at the counter. Returns the plot name.
	Mount: (player: Player) -> string,
	Unmount: (player: Player) -> (),
	-- Shows an owned fixture's model in the player's shop.
	ShowFixture: (player: Player, fixtureKey: string) -> (),
	-- Removes every fixture model (New Season reset).
	ClearFixtures: (player: Player) -> (),
	-- Adds or removes a decor layer (a key of Config/Decor, such as "Holiday") in the player's shop.
	SetDecor: (player: Player, layer: string, shown: boolean) -> (),
	-- Player attributes read by the HUD (StoreUnlocked, StoreAllowed, RushActive).
	SetStatus: (player: Player, status: { [string]: any }) -> (),
}

export type Deps = {
	Shared: {
		Orders: any,
		Payout: any,
		Progress: any,
		Recipes: any,
		Materials: any,
		Fixtures: any,
		Funnel: any,
		Tuning: any,
		Rush: any,
		FeatureFlags: any,
		Cosmetics: any,
		CosmeticsConfig: any,
		Offers: any,
		Stock: any,
		Store: any,
		Rating: any,
		Year: any,
	},
	Analytics: Analytics,
	World: World,
	IsHolidayOpen: () -> boolean,
	-- Server clock in seconds (Rush deadlines) and a delayed callback (the Rush cutoff).
	Now: () -> number,
	Schedule: (seconds: number, callback: () -> ()) -> (),
	-- True only in Studio; gates the Debug request so it can never run in a live server.
	IsStudio: () -> boolean,
}

type State = {
	Plot: string,
	Order: Order?,
	WaitingFor: string?,
	FeedbackSeq: number,
	Feedback: { [string]: any }?,
	PayoutSeq: number,
	LastPayout: { [string]: any }?,
	-- The active Rush run, its awards so far, and the last finished run's result card.
	Rush: any?,
	RushAwards: { FirstClearCoins: number, SilverBow: boolean, NewBest: boolean },
	RushSeq: number,
	RushResult: { [string]: any }?,
	-- New Season: the server-held prestige preview (raw fields stay here) and what the player sees.
	SeasonPreview: any?,
	SeasonView: { [string]: any }?,
	-- Bumped for every new preview; Confirm and Cancel must name the revision the player saw.
	SeasonRevision: number,
	-- Last PurchasePromptShown log time per offer (analytics throttle).
	PromptLogged: { [string]: number },
	-- Cosmetics unlocked by the latest transactions, for a toast.
	UnlockSeq: number,
	Unlocked: { string },
	-- Automation (W8 Apprentice, C1 Auto-wrap): last player request, the toggle and the next due times.
	LastActive: number,
	-- False while the player is in a menu or the store (SetAtCounter): Auto-wrap pauses and the Apprentice
	-- covers basic tickets at its own cadence.
	AtCounter: boolean,
	AutoWrap: boolean,
	NextAutoAt: number,
	NextApprenticeAt: number,
	-- Pass ownership as last published, so a purchase or a late ownership check republishes the snapshot.
	PassSignature: string,
	-- When the last hand wrap was accepted; another needs most of the wrap animation in between.
	LastWrapAt: number,
	-- The holiday window as last seen by the tick, and whether the holiday dressing is in the shop.
	HolidayOpen: boolean,
	-- Studio playtests only (Debug OpenHoliday / CloseHoliday): forces the window for this session.
	HolidayOverride: boolean?,
	DecorShown: boolean,
	-- When this session's shop opened, for the release-bar timings.
	OpenedAt: number,
	-- Store economy: the customer waiting at the register for supplies, and the last register sale.
	SupplyCustomer: { Seq: number, Line: string, Since: number }?,
	SupplySeq: number,
	NextSupplyAt: number,
	SaleSeq: number,
	LastSale: { Seq: number, Line: string, Amount: number }?,
	-- Star rating: when the current ticket appeared and how many wraps on it failed, and the last review.
	ShownOrderId: number?,
	OrderShownAt: number,
	FailedTries: number,
	ReviewSeq: number,
	LastReview: { Seq: number, Stars: number, Reason: string }?,
}

type PurchaseService = {
	OwnsPass: (self: any, player: Player, offerKey: string) -> (boolean, boolean),
	ConsumeCharge: (data: any, chargeKey: string) -> boolean,
}

local LOOP_ID = "GiftShop"
local TIP_CHARGE = "ExtraTips"
local AUTO_WRAP_PASS = "AutoWrap"
local PROMPT_LOG_SECONDS = 10
local DEBUG_MAX_COINS = 100000
local TICK_SECONDS = 1
-- Share of the wrap animation that must pass between accepted hand wraps. The client locks input for the
-- whole animation, so players never hit this; it caps scripted wrap spam. Below 1 to absorb network jitter.
local MIN_WRAP_SHARE = 0.75

local Loop = {}

function Loop.Create(deps: Deps): Runtime.Definition
	local shared = deps.Shared
	local Orders = shared.Orders
	local Payout = shared.Payout
	local Progress = shared.Progress
	local Recipes = shared.Recipes
	local Materials = shared.Materials
	local Fixtures = shared.Fixtures
	local Funnel = shared.Funnel
	local Tuning = shared.Tuning
	local Rush = shared.Rush
	local FeatureFlags = shared.FeatureFlags
	local Cosmetics = shared.Cosmetics
	local CosmeticsConfig = shared.CosmeticsConfig
	local Offers = shared.Offers
	local Stock = shared.Stock
	local Store = shared.Store
	local Rating = shared.Rating
	local Year = shared.Year
	-- Tycoon phase 1 (docs/TYCOON.md): customers buy what's on the shelves and wrapping uses supplies.
	local economy = FeatureFlags.StoreEconomy == true
	-- Tycoon phase 2: the in-game year (season calendar, Tax Day, off-season). Needs the store economy.
	local tycoonYear = economy and FeatureFlags.TycoonYear == true
	-- The one-time New Season steps aside when the yearly cycle is on.
	local newSeasonOn = FeatureFlags.NewSeason == true and not tycoonYear

	local function validRevision(payload: unknown): (boolean, any)
		if type(payload) ~= "table" then
			return false, nil
		end
		local revision = (payload :: { [any]: any }).Revision
		if type(revision) ~= "number" or revision < 1 or revision % 1 ~= 0 then
			return false, nil
		end
		return true, { Revision = revision }
	end

	local purchases: PurchaseService? = nil

	-- One-time New Season (W9) as a B6 prestige: gate, exact preview, then a confirm that must match it.
	local seasonRewards = { "ManualBonus", "FounderPlaque", "Starlight" }
	local seasonConfig: Prestige.Config<any> = {
		CompletionPath = { "Loops", LOOP_ID, "NewSeason" },
		Gate = function(data)
			local save = data.Loops[LOOP_ID]
			local required = Tuning.NewSeason.BaseCoinsRequired
			local earned = save.BaseSinceApprentice or 0
			local progress: Prestige.Progress = { Earned = math.min(earned, required), Required = required }
			return {
				Eligible = newSeasonOn and save.Fixtures.Apprentice == true and earned >= required,
				Progress = progress,
			}
		end,
		Reset = {
			{ Path = { "Coins" }, Value = 0 },
			{ Path = { "Loops", LOOP_ID, "Fixtures" }, Value = {} },
			{ Path = { "Loops", LOOP_ID, "BaseSinceApprentice" }, Value = 0 },
			{ Path = { "Loops", LOOP_ID, "RotationTier" }, Value = "Start" },
			{ Path = { "Loops", LOOP_ID, "RotationIndex" }, Value = 0 },
		},
		Keep = {
			{ "Charges" },
			{ "Loops", LOOP_ID, "Mastery" },
			{ "Loops", LOOP_ID, "Rush" },
			{ "Loops", LOOP_ID, "Cosmetics" },
			{ "Loops", LOOP_ID, "Seen" },
			{ "Loops", LOOP_ID, "Tutorial" },
		},
		Rewards = {
			{ Path = { "Loops", LOOP_ID, "Cosmetics", "FounderPlaque" }, Value = true },
			{ Path = { "Loops", LOOP_ID, "Cosmetics", "Starlight" }, Value = true },
		},
	}

	-- The holiday window for this session: the live window, unless a Studio playtest forced it.
	local function holidayOpen(state: State): boolean
		local forced = state.HolidayOverride
		if forced ~= nil then
			return forced
		end
		return deps.IsHolidayOpen()
	end

	local function context(state: State)
		return { HolidayOpen = holidayOpen(state), Economy = economy }
	end

	-- Store economy: gift lines a fixture unlocks arrive stocked when it's bought.
	local function stockUnlocks(save: any, fixtureKey: string)
		for _, line in Store.Lines do
			local recipe = Recipes.ByKey[line.Key]
			if line.Kind == "Gift" and recipe and recipe.Unlock == fixtureKey then
				Stock.Carry(save.Stock, line.Key, true)
			end
		end
	end

	-- Store economy: a shop with no stock yet opens pre-stocked, with every line its fixtures already unlock.
	local function openStore(save: any)
		if economy and #save.Reviews == 0 then
			save.Reviews = Rating.Opening()
		end
		if not economy or next(save.Stock) ~= nil then
			return
		end
		save.Stock = Stock.Opening()
		for key, owned in save.Fixtures do
			if owned then
				stockUnlocks(save, key)
			end
		end
	end

	-- The rating (and the register) switch on once the teddy is done, so the first minute stays as it is.
	local function ratingActive(save: any): boolean
		return economy and save.Seen[Recipes.Showpiece] == true
	end

	local function noteReview(state: State, stars: number, reason: string)
		state.ReviewSeq += 1
		state.LastReview = { Seq = state.ReviewSeq, Stars = stars, Reason = reason }
	end

	local function readSave(session: Session)
		return Progress.Read(session:GetSave())
	end

	local function ownsPass(player: Player, key: string): boolean
		local service = purchases
		if not service then
			return false
		end
		local owns = service:OwnsPass(player, key)
		return owns
	end

	-- The Dec 18 release bar (docs/PLAN.md): paid within Targets.PhoneTestPayoutSeconds of joining and the
	-- Rack within Targets.PhoneTestRackSeconds. Each logs once per player, when the funnel step is first
	-- recorded: the seconds since this session's shop opened (average = sum / count) and an on-time or late
	-- count, so the dashboard shows the share that meets the bar.
	local TIMED_STEPS: { [number]: { Name: string, Target: number } } = {
		[Funnel.FirstPayout] = { Name = "FirstPayout", Target = Tuning.Targets.PhoneTestPayoutSeconds },
		[Funnel.StockRack] = { Name = "StockRack", Target = Tuning.Targets.PhoneTestRackSeconds },
	}

	-- Logs funnel steps that this transaction newly recorded, with release-bar timings when state is given.
	local function logSteps(player: Player, steps: { number }, state: State?)
		for _, step in steps do
			deps.Analytics:Step(player, step, Funnel.Names[step])
			local timed = TIMED_STEPS[step]
			if timed and state then
				local seconds = math.floor((deps.Now() - state.OpenedAt) * 10 + 0.5) / 10
				deps.Analytics:Event(player, `{timed.Name}Seconds`, seconds)
				local verdict = if seconds <= timed.Target then "OnTime" else "Late"
				deps.Analytics:Event(player, `{timed.Name}{verdict}`)
			end
		end
	end

	-- Records funnel steps in the save draft; returns the ones that were new.
	local function markSteps(save: any, steps: { number }, into: { number })
		for _, step in steps do
			local key = tostring(step)
			if not save.Funnel[key] then
				save.Funnel[key] = true
				table.insert(into, step)
			end
		end
	end

	local function noteUnlocks(state: State, keys: { string })
		if #keys > 0 then
			state.UnlockSeq += 1
			state.Unlocked = keys
		end
	end

	local function refreshOrder(session: Session, state: State)
		local save = readSave(session)
		if tycoonYear and save.Year.Phase == "OffSeason" then
			state.Order = nil
			state.WaitingFor = "OffSeason" -- the counter is closed until the player opens the season
			return
		end
		local order, waitingFor = Orders.Next(save, context(state))
		state.Order = order
		state.WaitingFor = waitingFor
		if order and order.Id ~= state.ShownOrderId then
			-- A new ticket: its clock starts now. Customers who found empty shelves before it leave 1 star each
			-- (not on the first ticket of a session, so rejoining never adds reviews).
			local firstThisSession = state.ShownOrderId == nil
			state.ShownOrderId = order.Id
			state.OrderShownAt = deps.Now()
			state.FailedTries = 0
			local walkedAway = order.Skipped or 0
			if walkedAway > 0 and not firstThisSession and ratingActive(save) then
				local added = session:Update(function(_draft, rawSave)
					local current = Progress.Ensure(rawSave)
					for _ = 1, walkedAway do
						Rating.Add(current.Reviews, Store.Rating.WalkAwayStars)
					end
					return true, nil
				end)
				if added then
					noteReview(state, Store.Rating.WalkAwayStars, "WalkedAway")
				end
			end
		end
	end

	local function publishStatus(session: Session, state: State)
		local save = readSave(session)
		local inRush = state.Rush ~= nil
		deps.World.SetStatus(session.Player, {
			StoreUnlocked = save.Fixtures.StockRack == true or save.NewSeason,
			StoreAllowed = not inRush,
			RushActive = inRush,
		})
	end

	local function snapshot(session: Session, state: State): Runtime.Snapshot
		local save = readSave(session)
		local order = state.Order
		local nextFixture = Progress.NextFixture(save, FeatureFlags)
		local preview = nil
		if order and save.Fixtures.ExpressCounter then
			local following = Orders.Preview(save, context(state), order)
			preview = if following then following.Recipe else nil
		end
		local mastery = table.clone(save.Mastery)
		return {
			Plot = state.Plot,
			Order = if order
				then {
					Id = order.Id,
					Recipe = order.Recipe,
					Kind = order.Kind,
					TutorialStep = order.TutorialStep,
				}
				else nil,
			WaitingFor = state.WaitingFor,
			Preview = preview,
			Fixtures = table.clone(save.Fixtures),
			NextFixture = if nextFixture
				then { Key = nextFixture.Key, Cost = Tuning.FixtureCosts[nextFixture.Key] }
				else nil,
			WrapSeconds = if save.Fixtures.WrappingBench
				then Tuning.Counter.BenchWrapSeconds
				else Tuning.Counter.WrapSeconds,
			Mastery = mastery,
			Feedback = state.Feedback,
			Payout = state.LastPayout,
			RushUnlocked = FeatureFlags.Rush == true and Rush.IsUnlocked(save),
			-- For the holiday countdown on limited content (H3): EndsAt is a Unix time.
			Holiday = { Open = holidayOpen(state), EndsAt = Tuning.EVENT_END },
			Rush = if state.Rush
				then {
					SetId = state.Rush.SetId,
					Ticket = state.Rush.Index,
					Recipe = Rush.Recipe(state.Rush),
					Total = #Rush.Tickets(),
					Correct = state.Rush.Correct,
					SecondsLeft = math.max(0, state.Rush.EndsAt - deps.Now()),
				}
				else nil,
			RushWrapSeconds = Tuning.Counter.WrapSeconds,
			RushBest = save.Rush.Best[Tuning.Rush.SetId],
			RushResult = state.RushResult,
			NewSeason = {
				Enabled = newSeasonOn,
				Done = save.NewSeason,
				-- The bar counts base Coins only after the Apprentice, so show it from then on.
				ShowProgress = save.Fixtures.Apprentice == true and not save.NewSeason,
				Earned = math.min(save.BaseSinceApprentice, Tuning.NewSeason.BaseCoinsRequired),
				Required = Tuning.NewSeason.BaseCoinsRequired,
			},
			SeasonPreview = state.SeasonView,
			Cosmetics = table.clone(save.Cosmetics),
			Equipped = Cosmetics.Equipped(save),
			Owned = (function()
				local owned = {}
				for _, item in CosmeticsConfig.Items do
					if
						Cosmetics.CanEquip(save, item.Key, function(offer)
							return ownsPass(session.Player, offer)
						end)
					then
						table.insert(owned, item.Key)
					end
				end
				return owned
			end)(),
			Mastered = Cosmetics.Mastered(save),
			Showcase = table.clone(save.Showcase),
			Unlocked = if state.UnlockSeq > 0 then { Seq = state.UnlockSeq, Keys = state.Unlocked } else nil,
			AutoWrap = { Owned = ownsPass(session.Player, AUTO_WRAP_PASS), On = state.AutoWrap },
			AtCounter = state.AtCounter,
			-- Tycoon phase 2 (FeatureFlags.TycoonYear); nil while it's off.
			Year = if tycoonYear
				then (function()
					local year = save.Year
					local month, day = Year.Date(year.Elapsed)
					local nextUpgrade = Year.NextUpgrade(year)
					local warehouses = {}
					for _, key in Year.Warehouses(year) do
						table.insert(
							warehouses,
							{ Key = key, Line = Year.PlannedLine(year, save.Stock, key) }
						)
					end
					local owned = {}
					for key in year.Owned do
						table.insert(owned, key)
					end
					table.sort(owned)
					return {
						Number = year.Number,
						Phase = year.Phase,
						Running = year.Phase == "Season" and ratingActive(save),
						Month = month,
						Day = day,
						DaysLeft = Year.DaysLeft(year.Elapsed),
						Quota = Year.Quota(year.Number),
						TaxWarning = year.Phase == "Season" and Year.TaxWarning(year.Elapsed),
						Summary = year.Summary,
						NextUpgrade = if nextUpgrade
							then {
								Key = nextUpgrade.Key,
								Name = nextUpgrade.Name,
								Cost = nextUpgrade.Cost,
								Kind = nextUpgrade.Kind,
							}
							else nil,
						Owned = owned,
						Warehouses = warehouses,
						Bankruptcies = year.Bankruptcies,
					}
				end)()
				else nil,
			-- Store economy (FeatureFlags.StoreEconomy); nil while it's off.
			Store = if economy
				then (function()
					local stock = save.Stock
					local lines = {}
					for _, key in Stock.Carried(stock) do
						table.insert(lines, {
							Key = key,
							Kind = Stock.Kind(key),
							Shelf = stock[key].Shelf,
							Backroom = stock[key].Backroom,
							Price = Stock.Price(key),
							CrateCost = Stock.CrateCost(key),
						})
					end
					return {
						Lines = lines,
						ShelfCapacity = Store.ShelfCapacity,
						CrateSize = Store.CrateSize,
						NeedsRestock = Stock.NeedsRestock(stock),
						NeedsReorder = Stock.NeedsReorder(stock),
						WrapsLeft = Stock.WrapsLeft(stock),
						SupplyCustomer = state.SupplyCustomer,
						Sale = state.LastSale,
						Skipped = if order and order.Skipped then order.Skipped else 0,
						Rating = {
							Stars = Rating.Average(save.Reviews),
							Active = ratingActive(save),
							Count = #save.Reviews,
							Last = state.LastReview,
						},
					}
				end)()
				else nil,
			Apprentice = {
				Owned = save.Fixtures.Apprentice == true and FeatureFlags.Apprentice == true,
				Seconds = Tuning.Automation.ApprenticeSeconds,
			},
		}
	end

	local function handleWrap(
		session: Session,
		state: State,
		payload: { OrderId: number, Paper: string, Ribbon: string }
	)
		local order = state.Order
		if state.Rush or not order or payload.OrderId ~= order.Id then
			return -- normal orders pause during Rush; stale or repeated taps never pay
		end
		local saveNow = readSave(session)
		local animation = if saveNow.Fixtures.WrappingBench
			then Tuning.Counter.BenchWrapSeconds
			else Tuning.Counter.WrapSeconds
		if deps.Now() - state.LastWrapAt < animation * MIN_WRAP_SHARE then
			return -- faster than the wrap animation allows: not a real tap
		end
		local recipe = Recipes.ByKey[order.Recipe]
		local paperOk = payload.Paper == recipe.Paper
		local ribbonOk = payload.Ribbon == recipe.Ribbon
		if not (paperOk and ribbonOk) then
			state.FailedTries += 1
			state.FeedbackSeq += 1
			state.Feedback =
				{ Seq = state.FeedbackSeq, OrderId = order.Id, Paper = paperOk, Ribbon = ribbonOk }
			session:Publish()
			return
		end

		local player = session.Player
		local base = Tuning.RecipeValues[order.Recipe]
		local doubleCash = ownsPass(player, "DoubleCash")
		local master = ownsPass(player, "MasterWrapper")
		local newSteps: { number } = {}
		local paid: { [string]: any }? = nil
		local unlockedKeys: { string } = {}
		local outOf: string? = nil
		local review: number? = nil

		local ok, failure = session:Update(function(draft, rawSave)
			local save = Progress.Ensure(rawSave)
			if save.Orders + 1 ~= order.Id then
				return false, "StaleOrder"
			end
			if economy then
				local used, missing = Stock.UseWrapSupplies(save.Stock)
				if not used then
					outOf = missing
					return false, "OutOfSupplies"
				end
			end
			-- Star rating: the customer reviews the service, and a good rating brings a happy-customer tip.
			local ratingTip = 0
			if ratingActive(save) then
				local stars = Rating.ForWrap(deps.Now() - state.OrderShownAt, state.FailedTries)
				review = stars
				ratingTip = Rating.Tip(base, save.Reviews)
				Rating.Add(save.Reviews, stars)
			end
			local hasTip = (draft.Charges[TIP_CHARGE] or 0) > 0
			local result = Payout.Compute(base, "Manual", {
				DoubleCash = doubleCash,
				MasterWrapper = master,
				NewSeason = save.NewSeason,
				Tip = hasTip,
			})
			if result.UsesTip then
				local consume = if purchases then purchases.ConsumeCharge else nil
				local consumed = if consume
					then consume(draft, TIP_CHARGE)
					else (function()
						draft.Charges[TIP_CHARGE] -= 1
						return true
					end)()
				if not consumed then
					return false, "ChargeUnavailable"
				end
			end
			draft.Coins += result.Total + ratingTip
			if tycoonYear then
				Year.NoteSale(save.Year, order.Recipe, base)
			end

			Orders.Complete(save, order, economy)
			local mastery = save.Mastery[order.Recipe] or 0
			save.Mastery[order.Recipe] = mastery + 1
			-- The first teddy and the holiday Sleigh Parcel go on the shelf after one delivery (DESIGN.md).
			if order.Kind == "Showpiece" or Recipes.ByKey[order.Recipe].Unlock == "Holiday" then
				save.Mastery[order.Recipe] =
					math.max(save.Mastery[order.Recipe], Tuning.Showcase.MasteryDeliveries)
			end
			if save.Fixtures.Apprentice then
				save.BaseSinceApprentice += base
			end
			unlockedKeys = Cosmetics.Sync(save)

			local steps = { Funnel.FirstWrap, Funnel.FirstPayout }
			if save.Orders >= 2 then
				table.insert(steps, Funnel.SecondPayout)
			end
			if order.Kind == "Showpiece" then
				table.insert(steps, Funnel.Teddy)
			elseif save.Seen[Recipes.Showpiece] and save.Funnel[tostring(Funnel.Teddy)] then
				table.insert(steps, Funnel.AfterTeddy)
			end
			markSteps(save, steps, newSteps)

			paid = {
				OrderId = order.Id,
				Recipe = order.Recipe,
				Amount = result.Total + ratingTip,
				Base = result.Base,
				Tip = result.Tip,
				RatingTip = if economy then ratingTip else nil,
			}
			return true, nil
		end)
		if failure == "OutOfSupplies" then
			-- Right wrap, but a box, paper or ribbon ran out: nothing is paid and the ticket stays.
			state.FailedTries += 1
			state.FeedbackSeq += 1
			state.Feedback =
				{ Seq = state.FeedbackSeq, OrderId = order.Id, Paper = true, Ribbon = true, OutOf = outOf }
			session:Publish()
			return
		end
		if not ok or not paid then
			if failure ~= "StaleOrder" then
				deps.Analytics:Event(player, "OrderError")
			end
			return
		end

		logSteps(player, newSteps, state)
		noteUnlocks(state, unlockedKeys)
		local stars = review
		if stars then
			local reason = if state.FailedTries > 0 then "Mistake" elseif stars < 5 then "Slow" else "Quick"
			noteReview(state, stars, reason)
		end
		state.LastWrapAt = deps.Now()
		state.PayoutSeq += 1
		local payout = paid :: { [string]: any }
		payout.Seq = state.PayoutSeq
		state.LastPayout = payout
		state.Feedback = nil
		refreshOrder(session, state)
		session:Publish()
	end

	local function handleBuy(session: Session, state: State, fixtureKey: string)
		local save = readSave(session)
		local offered = Progress.NextFixture(save, FeatureFlags)
		if state.Rush or not offered or offered.Key ~= fixtureKey then
			return
		end
		local cost = Tuning.FixtureCosts[fixtureKey]
		local newSteps: { number } = {}
		local buyUnlocks: { string } = {}
		local ok = session:Update(function(draft, rawSave)
			local current = Progress.Ensure(rawSave)
			local stillNext = Progress.NextFixture(current, FeatureFlags)
			if not stillNext or stillNext.Key ~= fixtureKey then
				return false, "NotOffered"
			end
			if draft.Coins < cost then
				return false, "InsufficientCoins"
			end
			-- In the last weeks before Tax Day, an upgrade can't spend the Bucks the quota needs.
			if tycoonYear and current.Year.Phase == "Season" and Year.TaxWarning(current.Year.Elapsed) then
				if draft.Coins - cost < Year.Quota(current.Year.Number) then
					return false, "SaveForTaxDay"
				end
			end
			draft.Coins -= cost
			current.Fixtures[fixtureKey] = true
			if economy then
				stockUnlocks(current, fixtureKey)
			end
			buyUnlocks = Cosmetics.Sync(current)
			if fixtureKey == "StockRack" then
				markSteps(current, { Funnel.StockRack }, newSteps)
			end
			return true, nil
		end)
		if not ok then
			return
		end
		logSteps(session.Player, newSteps, state)
		noteUnlocks(state, buyUnlocks)
		deps.Analytics:Event(session.Player, `Bought{fixtureKey}`)
		deps.World.ShowFixture(session.Player, fixtureKey)
		if state.WaitingFor == fixtureKey or state.Order == nil then
			refreshOrder(session, state)
		end
		publishStatus(session, state)
		session:Publish()
	end

	-- Ends the active run (ticket six, the server deadline, or the player leaving it) and shows the result.
	local function finishRush(session: Session, state: State)
		local run = state.Rush
		if not run then
			return
		end
		state.Rush = nil
		state.RushSeq += 1
		local save = readSave(session)
		state.RushResult = {
			Seq = state.RushSeq,
			SetId = run.SetId,
			Correct = run.Correct,
			Total = #Rush.Tickets(),
			Seconds = run.Seconds,
			Best = save.Rush.Best[run.SetId],
			FirstClearCoins = state.RushAwards.FirstClearCoins,
			SilverBow = state.RushAwards.SilverBow,
			NewBest = state.RushAwards.NewBest,
		}
		state.Feedback = nil
		publishStatus(session, state)
		session:Publish()
	end

	-- Builds the prestige preview from a throwaway draft (nothing is committed) and the display copy.
	local function previewSeason(session: Session, state: State)
		local preview: any = nil
		session:Update(function(draft, rawSave)
			Progress.Ensure(rawSave)
			preview = Prestige.Preview(draft, seasonConfig)
			return false, "PreviewOnly"
		end)
		if not preview then
			return
		end
		local function field(list: { any }, last: string): any
			for _, entry in list do
				if entry.Path[#entry.Path] == last then
					return entry.Before
				end
			end
			return nil
		end
		local lost: { string } = {}
		for key in field(preview.Reset, "Fixtures") or {} do
			table.insert(lost, key)
		end
		table.sort(lost)
		local charges = field(preview.Keep, "Charges") or {}
		state.SeasonRevision += 1
		state.SeasonPreview = preview
		state.SeasonView = {
			Revision = state.SeasonRevision,
			Eligible = preview.Eligible,
			Completed = preview.Completed,
			Earned = if preview.Progress then preview.Progress.Earned else 0,
			Required = if preview.Progress
				then preview.Progress.Required
				else Tuning.NewSeason.BaseCoinsRequired,
			CoinsBefore = field(preview.Reset, "Coins") or 0,
			FixturesLost = lost,
			TipCharges = charges[TIP_CHARGE] or 0,
			Rewards = table.clone(seasonRewards),
			ManualBonus = Tuning.NewSeason.ManualBonus,
		}
	end

	local function handlePreviewSeason(session: Session, state: State)
		if not newSeasonOn or state.Rush then
			return
		end
		previewSeason(session, state)
		session:Publish()
	end

	local function handleConfirmSeason(session: Session, state: State, revision: number)
		local expected = state.SeasonPreview
		if
			not newSeasonOn
			or state.Rush
			or not expected
			or not expected.Eligible
			or revision ~= state.SeasonRevision
		then
			return -- a late tap on an older confirmation never acts on a newer preview
		end
		local ok, reason = session:Update(function(draft, rawSave)
			Progress.Ensure(rawSave)
			return Prestige.Confirm(draft, seasonConfig, expected)
		end)
		if not ok then
			if reason == "PreviewChanged" then
				previewSeason(session, state) -- show the up-to-date numbers and ask again
				session:Publish()
			end
			return
		end
		state.SeasonPreview = nil
		state.SeasonView = nil
		deps.World.ClearFixtures(session.Player)
		deps.Analytics:Event(session.Player, "NewSeasonTaken")
		refreshOrder(session, state)
		publishStatus(session, state)
		session:Publish()
	end

	-- Completes the current basic order without the player: base plus 2x Cash only, no Tips charge, no
	-- mastery, no funnel steps. `source` is "AutoWrap" or "Apprentice".
	local function completeAutomatically(session: Session, state: State, source: string)
		local order = state.Order
		if not order or not Orders.IsBasic(order) then
			return
		end
		local base = Tuning.RecipeValues[order.Recipe]
		local result = Payout.Compute(base, "Auto", {
			DoubleCash = ownsPass(session.Player, "DoubleCash"),
			MasterWrapper = false,
			NewSeason = false,
			Tip = false,
		})
		local unlocked: { string } = {}
		local helperReviewed = false
		local ok = session:Update(function(draft, rawSave)
			local save = Progress.Ensure(rawSave)
			if save.Orders + 1 ~= order.Id then
				return false, "StaleOrder"
			end
			if economy and not Stock.UseWrapSupplies(save.Stock) then
				return false, "OutOfSupplies" -- helpers stop until supplies are reordered
			end
			if ratingActive(save) then
				Rating.Add(save.Reviews, Store.Rating.HelperStars)
				helperReviewed = true
			end
			draft.Coins += result.Total
			Orders.Complete(save, order, economy)
			if save.Fixtures.Apprentice then
				save.BaseSinceApprentice += base
			end
			unlocked = Cosmetics.Sync(save)
			return true, nil
		end)
		if not ok then
			return
		end
		noteUnlocks(state, unlocked)
		if helperReviewed then
			noteReview(state, Store.Rating.HelperStars, "Helper")
		end
		state.PayoutSeq += 1
		state.LastPayout = {
			Seq = state.PayoutSeq,
			OrderId = order.Id,
			Recipe = order.Recipe,
			Amount = result.Total,
			Base = base,
			Tip = 0,
			Auto = source,
		}
		state.Feedback = nil
		refreshOrder(session, state)
		session:Publish()
	end

	-- Runs every second while the session lives. Auto-wrap (owned and on) handles basic orders at the
	-- manual pace; otherwise the Apprentice handles them slowly once the player has been idle. Neither
	-- works during Rush or on scripted, first-appearance or holiday tickets.
	local function passSignature(player: Player): string
		local parts = {}
		for _, offer in Offers do
			if offer.Kind == "Pass" then
				table.insert(parts, if ownsPass(player, offer.Key) then "1" else "0")
			end
		end
		return table.concat(parts)
	end

	-- The holiday dressing shows while the holiday window is open, or early with FeatureFlags.HolidayDecor.
	local function syncDecor(session: Session, state: State)
		local wanted = FeatureFlags.HolidayDecor == true or state.HolidayOpen
		if wanted ~= state.DecorShown then
			state.DecorShown = wanted
			deps.World.SetDecor(session.Player, "Holiday", wanted)
		end
	end

	-- A supply customer comes to the register every so often while there's something on a supply shelf.
	-- The register opens with the rating (after the teddy). A waiting customer who's ignored too long gives up
	-- and leaves a poor review; otherwise the next one comes as often as the rating earns.
	local function spawnSupplyCustomer(session: Session, state: State, now: number)
		if not economy or state.Rush or state.SeasonPreview then
			return
		end
		local waiting = state.SupplyCustomer
		if waiting then
			if now - waiting.Since <= Store.Rating.RegisterPatienceSeconds then
				return
			end
			state.SupplyCustomer = nil
			local interval = Store.SupplyCustomerSeconds
			local gaveUp = session:Update(function(_draft, rawSave)
				local save = Progress.Ensure(rawSave)
				Rating.Add(save.Reviews, Store.Rating.GaveUpStars)
				interval = Rating.SupplyInterval(save.Reviews)
				return true, nil
			end)
			state.NextSupplyAt = now + interval
			if gaveUp then
				noteReview(state, Store.Rating.GaveUpStars, "GaveUp")
			end
			session:Publish()
			return
		end
		if now < state.NextSupplyAt then
			return
		end
		local save = readSave(session)
		if not ratingActive(save) or (tycoonYear and save.Year.Phase ~= "Season") then
			return
		end
		state.NextSupplyAt = now + Rating.SupplyInterval(save.Reviews)
		state.SupplySeq += 1
		local stock = save.Stock
		local want = Stock.Want(stock, Stock.Roll(state.SupplySeq, 7), "Supply")
		local line = if want then stock[want] else nil
		if want and line and line.Shelf > 0 then
			state.SupplyCustomer = { Seq = state.SupplySeq, Line = want, Since = now }
			session:Publish()
		end
	end

	-- Tax Day: pay the quota and keep the rest, or go bankrupt. Bankruptcy restarts the business (Bucks, fixtures,
	-- stock, warehouses, machines, rating) but keeps cosmetics, mastery, the showcase, Rush bests, passes and
	-- charges. Either way the off-season begins and the counter closes.
	local function taxDay(session: Session, state: State)
		local outcome: { Paid: boolean, Quota: number }? = nil
		local ok = session:Update(function(draft, rawSave)
			local save = Progress.Ensure(rawSave)
			if save.Year.Phase ~= "Season" then
				return false, "NotInSeason"
			end
			local quota = Year.Quota(save.Year.Number)
			local paid, after = Year.Settle(save.Year, draft.Coins)
			draft.Coins = after
			if not paid then
				Year.Restart(save.Year)
				save.Fixtures = {}
				save.Stock = Stock.Opening()
				save.Reviews = Rating.Opening()
				save.RotationTier = "Start"
				save.RotationIndex = 0
				save.BaseSinceApprentice = 0
			end
			outcome = { Paid = paid, Quota = quota }
			return true, nil
		end)
		local result = outcome
		if not ok or not result then
			return
		end
		state.SupplyCustomer = nil
		if result.Paid then
			deps.Analytics:Event(session.Player, "TaxPaid", result.Quota)
		else
			deps.World.ClearFixtures(session.Player)
			deps.Analytics:Event(session.Player, "Bankrupt", result.Quota)
		end
		refreshOrder(session, state)
		publishStatus(session, state)
		session:Publish()
	end

	-- The season's calendar runs while the player is in the game, from the teddy on. A new day republishes the
	-- snapshot; reaching Dec 24 brings Tax Day (after any Rush in progress ends).
	local function runCalendar(session: Session, state: State)
		local save = readSave(session)
		if save.Year.Phase ~= "Season" or not ratingActive(save) then
			return
		end
		local daysBefore = Year.DaysLeft(save.Year.Elapsed)
		local reached = false
		session:Update(function(_draft, rawSave)
			reached = Year.Advance(Progress.Ensure(rawSave).Year, TICK_SECONDS)
			return true, nil
		end)
		if reached then
			if state.Rush == nil then
				taxDay(session, state)
			end
			return
		end
		if Year.DaysLeft(readSave(session).Year.Elapsed) ~= daysBefore then
			session:Publish()
		end
	end

	-- Off-season requests: buy the next big upgrade, choose what a warehouse makes, open the season.
	local function handleBuyUpgrade(session: Session, _state: State, key: string)
		if not tycoonYear then
			return
		end
		local ok = session:Update(function(draft, rawSave)
			local save = Progress.Ensure(rawSave)
			local upgrade = Year.NextUpgrade(save.Year)
			if save.Year.Phase ~= "OffSeason" or not upgrade or upgrade.Key ~= key then
				return false, "NotOffered"
			end
			if draft.Coins < upgrade.Cost then
				return false, "InsufficientCoins"
			end
			draft.Coins -= upgrade.Cost
			Year.Buy(save.Year, key)
			return true, nil
		end)
		if ok then
			deps.Analytics:Event(session.Player, `Bought{key}`)
			session:Publish()
		end
	end

	local function handleSetProduction(
		session: Session,
		_state: State,
		payload: { Warehouse: string, Line: string }
	)
		if not tycoonYear then
			return
		end
		local ok = session:Update(function(_draft, rawSave)
			local save = Progress.Ensure(rawSave)
			return Year.SetProduction(save.Year, payload.Warehouse, payload.Line), nil
		end)
		if ok then
			session:Publish()
		end
	end

	local function handleOpenSeason(session: Session, state: State)
		if not tycoonYear then
			return
		end
		local ok = session:Update(function(draft, rawSave)
			local save = Progress.Ensure(rawSave)
			if save.Year.Phase ~= "OffSeason" then
				return false, "NotOffSeason"
			end
			local spent = Year.OpenSeason(save.Year, save.Stock, draft.Coins)
			draft.Coins -= spent
			return true, nil
		end)
		if not ok then
			return
		end
		local save = readSave(session)
		state.NextSupplyAt = deps.Now() + Rating.SupplyInterval(save.Reviews)
		deps.Analytics:Event(session.Player, "SeasonOpened", save.Year.Number)
		refreshOrder(session, state)
		publishStatus(session, state)
		session:Publish()
	end

	local function tick(session: Session, state: State)
		if not session:IsActive() then
			return
		end
		local now = deps.Now()
		local signature = passSignature(session.Player)
		if signature ~= state.PassSignature then
			state.PassSignature = signature
			session:Publish() -- the toggle, owned cosmetics and payouts shown depend on passes
		end
		local open = holidayOpen(state)
		if open ~= state.HolidayOpen then
			state.HolidayOpen = open
			session:Publish() -- the snapshot's Holiday block drives the client countdown
		end
		syncDecor(session, state)
		spawnSupplyCustomer(session, state, now)
		if tycoonYear then
			runCalendar(session, state)
		end
		local order = state.Order
		local basic = order ~= nil
			and Orders.IsBasic(order)
			and state.Rush == nil
			and state.SeasonPreview == nil
		local autoOn = state.AutoWrap and state.AtCounter and ownsPass(session.Player, AUTO_WRAP_PASS)
		if not basic then
			state.NextAutoAt = now + Tuning.Automation.AutoWrapSeconds
		elseif autoOn then
			if now >= state.NextAutoAt then
				state.NextAutoAt = now + Tuning.Automation.AutoWrapSeconds
				completeAutomatically(session, state, "AutoWrap")
			end
		elseif FeatureFlags.Apprentice == true and readSave(session).Fixtures.Apprentice then
			local idle = not state.AtCounter or now - state.LastActive >= Tuning.Automation.IdleSeconds
			if idle and now >= state.NextApprenticeAt then
				state.NextApprenticeAt = now + Tuning.Automation.ApprenticeSeconds
				completeAutomatically(session, state, "Apprentice")
			end
		end
		deps.Schedule(TICK_SECONDS, function()
			tick(session, state)
		end)
	end

	-- The client reports when the player leaves the counter (menu, store) and comes back. Only a change does
	-- anything: a repeated report keeps every timer and never pays. Coming back counts as activity and gives
	-- Auto-wrap a fresh interval, so nothing completes the instant the player returns.
	local function markActive(state: State)
		state.LastActive = deps.Now()
		state.NextApprenticeAt =
			math.max(state.NextApprenticeAt, state.LastActive + Tuning.Automation.IdleSeconds)
	end

	local function handleSetAtCounter(session: Session, state: State, atCounter: boolean)
		if state.AtCounter == atCounter then
			return
		end
		state.AtCounter = atCounter
		if atCounter then
			markActive(state)
			state.NextAutoAt = deps.Now() + Tuning.Automation.AutoWrapSeconds
		end
		session:Publish()
	end

	-- Store economy requests. Restock moves backroom stock onto a shelf (free); Reorder buys a supplier crate
	-- into the backroom; RingUp sells the waiting supply customer their item. All pause during Rush.
	local function handleRestock(session: Session, state: State, line: string)
		if not economy or state.Rush then
			return
		end
		local ok = session:Update(function(_draft, rawSave)
			local save = Progress.Ensure(rawSave)
			if Stock.Restock(save.Stock, line) < 1 then
				return false, "NothingToMove"
			end
			return true, nil
		end)
		if not ok then
			return
		end
		if state.Order == nil then
			refreshOrder(session, state) -- a restocked shelf brings the next customer
		end
		session:Publish()
	end

	local function handleReorder(session: Session, state: State, line: string)
		if not economy or state.Rush then
			return
		end
		local cost = Stock.CrateCost(line)
		if tycoonYear then
			cost = Year.CrateCost(readSave(session).Year, cost)
		end
		local ok = session:Update(function(draft, rawSave)
			local save = Progress.Ensure(rawSave)
			if not save.Stock[line] then
				return false, "NotCarried"
			end
			if draft.Coins < cost then
				return false, "InsufficientCoins"
			end
			draft.Coins -= cost
			Stock.Receive(save.Stock, line, Store.CrateSize)
			return true, nil
		end)
		if not ok then
			return
		end
		deps.Analytics:Event(session.Player, "Reordered", cost)
		session:Publish()
	end

	local function handleRingUp(session: Session, state: State, seq: number)
		local customer = state.SupplyCustomer
		if not economy or state.Rush or not customer or customer.Seq ~= seq then
			return -- a stale or repeated tap never sells twice
		end
		local price = Stock.Price(customer.Line)
		local review = Rating.ForRegister(deps.Now() - customer.Since)
		local interval = Store.SupplyCustomerSeconds
		local ok = session:Update(function(draft, rawSave)
			local save = Progress.Ensure(rawSave)
			if not Stock.Sell(save.Stock, customer.Line) then
				return false, "Empty"
			end
			draft.Coins += price
			Rating.Add(save.Reviews, review)
			interval = Rating.SupplyInterval(save.Reviews)
			return true, nil
		end)
		state.SupplyCustomer = nil
		state.NextSupplyAt = deps.Now() + interval
		if ok then
			noteReview(state, review, "Register")
			state.SaleSeq += 1
			state.LastSale = { Seq = state.SaleSeq, Line = customer.Line, Amount = price }
			deps.Analytics:Event(session.Player, "SupplySale", price)
		end
		session:Publish()
	end

	local function handleSetAutoWrap(session: Session, state: State, on: boolean)
		if on and not ownsPass(session.Player, AUTO_WRAP_PASS) then
			return
		end
		if state.AutoWrap ~= on then
			state.AutoWrap = on
			state.NextAutoAt = deps.Now() + Tuning.Automation.AutoWrapSeconds
			deps.Analytics:Event(session.Player, "AutoWrapToggled", if on then 1 else 0)
		end
		session:Publish()
	end

	local function handleStartRush(session: Session, state: State)
		if FeatureFlags.Rush ~= true or state.Rush then
			return
		end
		local save = readSave(session)
		if not Rush.IsUnlocked(save) or (tycoonYear and save.Year.Phase ~= "Season") then
			return
		end
		local run = Rush.Start(deps.Now())
		state.Rush = run
		state.RushAwards = { FirstClearCoins = 0, SilverBow = false, NewBest = false }
		state.RushResult = nil
		state.Feedback = nil

		local newSteps: { number } = {}
		session:Update(function(_draft, rawSave)
			markSteps(Progress.Ensure(rawSave), { Funnel.AfterTeddy }, newSteps)
			return #newSteps > 0, nil
		end)
		logSteps(session.Player, newSteps)
		deps.Analytics:Event(session.Player, "RushStarted")
		publishStatus(session, state)
		session:Publish()

		local startedAt = run.StartedAt
		deps.Schedule(Tuning.Rush.DurationSeconds, function()
			local current = state.Rush
			if current and current.StartedAt == startedAt and session:IsActive() then
				finishRush(session, state)
			end
		end)
	end

	local function handleRushWrap(
		session: Session,
		state: State,
		payload: { Ticket: number, Paper: string, Ribbon: string }
	)
		local run = state.Rush
		if not run or payload.Ticket ~= run.Index then
			return
		end
		local now = deps.Now()
		if not Rush.Accepts(run, now) then
			finishRush(session, state) -- past the cutoff: nothing more pays
			return
		end
		if now - state.LastWrapAt < Tuning.Counter.WrapSeconds * MIN_WRAP_SHARE then
			return -- faster than the Rush wrap animation allows
		end
		local recipeKey = Rush.Recipe(run) :: string
		local recipe = Recipes.ByKey[recipeKey]
		local paperOk = payload.Paper == recipe.Paper
		local ribbonOk = payload.Ribbon == recipe.Ribbon
		if not (paperOk and ribbonOk) then
			state.FeedbackSeq += 1
			state.Feedback = {
				Seq = state.FeedbackSeq,
				Rush = true,
				Ticket = run.Index,
				Paper = paperOk,
				Ribbon = ribbonOk,
			}
			session:Publish()
			return
		end

		-- Rush pays base only: no pass, charge or New Season bonus, and no mastery progress.
		local base = Tuning.RecipeValues[recipeKey]
		local result = Payout.Compute(base, "Rush", {
			DoubleCash = false,
			MasterWrapper = false,
			NewSeason = false,
			Tip = false,
		})
		local nextRun: any = nil
		local awards: any = nil
		local rushUnlocks: { string } = {}
		local ok = session:Update(function(draft, rawSave)
			local save = Progress.Ensure(rawSave)
			nextRun, awards = Rush.RecordCorrect(run, save.Rush, now)
			draft.Coins += result.Total + awards.FirstClearCoins
			rushUnlocks = Cosmetics.Sync(save)
			return true, nil
		end)
		if not ok or not nextRun or not awards or state.Rush ~= run then
			return
		end
		state.Rush = nextRun
		state.LastWrapAt = now
		noteUnlocks(state, rushUnlocks)
		local runAwards = state.RushAwards
		runAwards.FirstClearCoins += awards.FirstClearCoins
		runAwards.SilverBow = runAwards.SilverBow or awards.SilverBow
		runAwards.NewBest = runAwards.NewBest or awards.NewBest
		if awards.FirstClearCoins > 0 then
			deps.Analytics:Event(session.Player, "RushCleared")
		end
		state.PayoutSeq += 1
		state.LastPayout = {
			Seq = state.PayoutSeq,
			Rush = true,
			Ticket = run.Index,
			Recipe = recipeKey,
			Amount = result.Total,
			Base = base,
			Tip = 0,
			Bonus = awards.FirstClearCoins,
		}
		state.Feedback = nil
		if nextRun.Index > #Rush.Tickets() then
			finishRush(session, state)
		else
			session:Publish()
		end
	end

	-- One-time funnel pings from the client (first selection, store opened).
	local function handleSignal(session: Session, state: State, step: number)
		local newSteps: { number } = {}
		session:Update(function(_draft, rawSave)
			local save = Progress.Ensure(rawSave)
			local steps = { step }
			if step == Funnel.FirstSelection then
				-- Choosing materials on any order after the teddy counts as starting another order.
				if
					save.Funnel[tostring(Funnel.Teddy)]
					and state.Order
					and state.Order.Kind ~= "Showpiece"
				then
					table.insert(steps, Funnel.AfterTeddy)
				end
			end
			markSteps(save, steps, newSteps)
			return #newSteps > 0, nil
		end)
		logSteps(session.Player, newSteps)
	end

	local definition: Runtime.Definition = {
		Id = LOOP_ID,
		Start = function(systems)
			purchases = systems.PurchaseService
		end,
		Stop = function()
			purchases = nil
		end,
		CreateState = function(session: Session)
			local player = session.Player
			local plot = deps.World.Mount(player)
			local state: State = {
				Plot = plot,
				Order = nil,
				WaitingFor = nil,
				FeedbackSeq = 0,
				Feedback = nil,
				PayoutSeq = 0,
				LastPayout = nil,
				Rush = nil,
				RushAwards = { FirstClearCoins = 0, SilverBow = false, NewBest = false },
				RushSeq = 0,
				RushResult = nil,
				SeasonPreview = nil,
				SeasonView = nil,
				SeasonRevision = 0,
				PromptLogged = {},
				UnlockSeq = 0,
				Unlocked = {},
				LastActive = deps.Now(),
				AtCounter = true,
				AutoWrap = false,
				NextAutoAt = deps.Now() + Tuning.Automation.AutoWrapSeconds,
				NextApprenticeAt = deps.Now() + Tuning.Automation.ApprenticeSeconds,
				PassSignature = "",
				LastWrapAt = -math.huge,
				HolidayOpen = deps.IsHolidayOpen(),
				HolidayOverride = nil,
				DecorShown = false,
				OpenedAt = deps.Now(),
				SupplyCustomer = nil,
				SupplySeq = 0,
				NextSupplyAt = deps.Now() + Store.SupplyCustomerSeconds,
				SaleSeq = 0,
				LastSale = nil,
				ShownOrderId = nil,
				OrderShownAt = deps.Now(),
				FailedTries = 0,
				ReviewSeq = 0,
				LastReview = nil,
			}
			local newSteps: { number } = {}
			session:Update(function(_draft, rawSave)
				local save = Progress.Ensure(rawSave)
				local steps = { Funnel.SpawnReady, Funnel.FirstTicket }
				if save.Visits >= 1 then
					table.insert(steps, Funnel.Rejoined)
				end
				save.Visits += 1
				openStore(save)
				markSteps(save, steps, newSteps)
				Cosmetics.Sync(save) -- earn anything an older save already qualifies for
				return true, nil
			end)
			logSteps(player, newSteps)

			local save = readSave(session)
			for _, fixture in Fixtures.Ladder do
				if save.Fixtures[fixture.Key] then
					deps.World.ShowFixture(player, fixture.Key)
				end
			end
			syncDecor(session, state)
			refreshOrder(session, state)
			publishStatus(session, state)
			state.PassSignature = passSignature(player)
			deps.Schedule(TICK_SECONDS, function()
				tick(session, state)
			end)
			return state
		end,
		DestroyState = function(session: Session, _state: State)
			deps.World.Unmount(session.Player)
		end,
		GetSnapshot = snapshot,
		Requests = {
			Wrap = {
				Validate = function(payload: unknown): (boolean, any)
					if type(payload) ~= "table" then
						return false, nil
					end
					local raw = payload :: { [any]: any }
					local orderId, paper, ribbon = raw.OrderId, raw.Paper, raw.Ribbon
					local valid = type(orderId) == "number"
						and orderId >= 1
						and orderId % 1 == 0
						and type(paper) == "string"
						and type(ribbon) == "string"
						and Materials.ByKey[paper] ~= nil
						and Materials.ByKey[paper].Kind == "Paper"
						and Materials.ByKey[ribbon] ~= nil
						and Materials.ByKey[ribbon].Kind == "Ribbon"
					if not valid then
						return false, nil
					end
					return true, { OrderId = orderId, Paper = paper, Ribbon = ribbon }
				end,
				Handle = handleWrap,
			},
			BuyFixture = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "string" and Fixtures.ByKey[payload] ~= nil, payload
				end,
				Handle = handleBuy,
			},
			Selected = {
				Validate = function(payload: unknown): (boolean, any)
					return payload == nil, nil
				end,
				Handle = function(session: Session, state: State)
					handleSignal(session, state, Funnel.FirstSelection)
				end,
			},
			StartRush = {
				Validate = function(payload: unknown): (boolean, any)
					return payload == nil, nil
				end,
				Handle = function(session: Session, state: State)
					handleStartRush(session, state)
				end,
			},
			RushWrap = {
				Validate = function(payload: unknown): (boolean, any)
					if type(payload) ~= "table" then
						return false, nil
					end
					local raw = payload :: { [any]: any }
					local ticket, paper, ribbon = raw.Ticket, raw.Paper, raw.Ribbon
					local paperMaterial = if type(paper) == "string" then Materials.ByKey[paper] else nil
					local ribbonMaterial = if type(ribbon) == "string" then Materials.ByKey[ribbon] else nil
					local valid = type(ticket) == "number"
						and ticket >= 1
						and ticket % 1 == 0
						and paperMaterial ~= nil
						and paperMaterial.Kind == "Paper"
						and ribbonMaterial ~= nil
						and ribbonMaterial.Kind == "Ribbon"
					if not valid then
						return false, nil
					end
					return true, { Ticket = ticket, Paper = paper, Ribbon = ribbon }
				end,
				Handle = handleRushWrap,
			},
			EndRush = {
				Validate = function(payload: unknown): (boolean, any)
					return payload == nil, nil
				end,
				Handle = function(session: Session, state: State)
					finishRush(session, state)
				end,
			},
			PreviewNewSeason = {
				Validate = function(payload: unknown): (boolean, any)
					return payload == nil, nil
				end,
				Handle = function(session: Session, state: State)
					handlePreviewSeason(session, state)
				end,
			},
			ConfirmNewSeason = {
				Validate = validRevision,
				Handle = function(session: Session, state: State, payload: { Revision: number })
					handleConfirmSeason(session, state, payload.Revision)
				end,
			},
			CancelNewSeason = {
				Validate = validRevision,
				Handle = function(session: Session, state: State, payload: { Revision: number })
					if state.SeasonPreview and payload.Revision == state.SeasonRevision then
						state.SeasonPreview = nil
						state.SeasonView = nil
						session:Publish()
					end
				end,
			},
			-- Analytics only (C3): the client showed a purchase prompt for a known offer.
			PurchasePromptShown = {
				Validate = function(payload: unknown): (boolean, any)
					if type(payload) ~= "string" then
						return false, nil
					end
					for index, offer in Offers do
						if offer.Key == payload then
							return true, { Key = payload, Index = index }
						end
					end
					return false, nil
				end,
				Handle = function(session: Session, state: State, payload: { Key: string, Index: number })
					local save = readSave(session)
					local storeOpen = save.Fixtures.StockRack == true or save.NewSeason
					if FeatureFlags.StorePurchases ~= true or not storeOpen or state.Rush then
						return
					end
					local now = deps.Now()
					local last = state.PromptLogged[payload.Key]
					if last and now - last < PROMPT_LOG_SECONDS then
						return
					end
					state.PromptLogged[payload.Key] = now
					deps.Analytics:Event(session.Player, "PurchasePromptShown", payload.Index)
				end,
			},
			-- Marks the player as active (swatch taps) so the Apprentice doesn't take a ticket they're on.
			Active = {
				Validate = function(payload: unknown): (boolean, any)
					return payload == nil, nil
				end,
				Handle = function() end,
			},
			SetAutoWrap = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "boolean", payload
				end,
				Handle = handleSetAutoWrap,
			},
			SetAtCounter = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "boolean", payload
				end,
				Handle = handleSetAtCounter,
			},
			Restock = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "string" and Stock.IsLine(payload), payload
				end,
				Handle = handleRestock,
			},
			Reorder = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "string" and Stock.IsLine(payload), payload
				end,
				Handle = handleReorder,
			},
			BuyUpgrade = {
				Validate = function(payload: unknown): (boolean, any)
					if type(payload) ~= "string" then
						return false, nil
					end
					for _, upgrade in Store.Year.Upgrades do
						if upgrade.Key == payload then
							return true, payload
						end
					end
					return false, nil
				end,
				Handle = handleBuyUpgrade,
			},
			SetProduction = {
				Validate = function(payload: unknown): (boolean, any)
					if type(payload) ~= "table" then
						return false, nil
					end
					local raw = payload :: { [any]: any }
					local warehouse, line = raw.Warehouse, raw.Line
					local valid = type(warehouse) == "string"
						and type(line) == "string"
						and Stock.IsLine(line)
					return valid, if valid then { Warehouse = warehouse, Line = line } else nil
				end,
				Handle = handleSetProduction,
			},
			OpenSeason = {
				Validate = function(payload: unknown): (boolean, any)
					return payload == nil, nil
				end,
				Handle = handleOpenSeason,
			},
			RingUp = {
				Validate = function(payload: unknown): (boolean, any)
					local valid = type(payload) == "number" and payload >= 1 and payload % 1 == 0
					return valid, payload
				end,
				Handle = handleRingUp,
			},
			Equip = {
				Validate = function(payload: unknown): (boolean, any)
					if type(payload) ~= "table" then
						return false, nil
					end
					local raw = payload :: { [any]: any }
					local item = if type(raw.Key) == "string" then CosmeticsConfig.ByKey[raw.Key] else nil
					if not item or raw.Slot ~= item.Slot then
						return false, nil
					end
					return true, { Slot = item.Slot, Key = item.Key }
				end,
				Handle = function(session: Session, _state: State, payload: { Slot: string, Key: string })
					local player = session.Player
					local ok = session:Update(function(_draft, rawSave)
						local save = Progress.Ensure(rawSave)
						local allowed = Cosmetics.CanEquip(save, payload.Key, function(offer)
							return ownsPass(player, offer)
						end)
						if not allowed then
							return false, "NotOwned"
						end
						save.Equipped[payload.Slot] = payload.Key
						return true, nil
					end)
					if ok then
						session:Publish()
					end
				end,
			},
			SetDisplay = {
				Validate = function(payload: unknown): (boolean, any)
					if type(payload) ~= "table" then
						return false, nil
					end
					local raw = payload :: { [any]: any }
					local recipe, paper, ribbon = raw.Recipe, raw.Paper, raw.Ribbon
					if type(recipe) ~= "string" or type(paper) ~= "string" or type(ribbon) ~= "string" then
						return false, nil
					end
					return true, { Recipe = recipe, Paper = paper, Ribbon = ribbon }
				end,
				Handle = function(
					session: Session,
					_state: State,
					payload: { Recipe: string, Paper: string, Ribbon: string }
				)
					if FeatureFlags.ShowcasePicker ~= true then
						return
					end
					local ok = session:Update(function(_draft, rawSave)
						local save = Progress.Ensure(rawSave)
						if not Cosmetics.CanDisplay(save, payload.Recipe, payload.Paper, payload.Ribbon) then
							return false, "NotMastered"
						end
						save.Showcase[payload.Recipe] = { Paper = payload.Paper, Ribbon = payload.Ribbon }
						return true, nil
					end)
					if ok then
						session:Publish()
					end
				end,
			},
			-- Studio-only shortcuts for playtests (docs/LOOPS.md, "Testing in Studio"). Ignored in live servers.
			Debug = {
				Validate = function(payload: unknown): (boolean, any)
					if type(payload) ~= "table" then
						return false, nil
					end
					local raw = payload :: { [any]: any }
					local command, amount = raw.Command, raw.Amount
					if type(command) ~= "string" then
						return false, nil
					end
					if amount ~= nil and (type(amount) ~= "number" or amount < 0 or amount % 1 ~= 0) then
						return false, nil
					end
					return true, { Command = command, Amount = amount }
				end,
				Handle = function(
					session: Session,
					state: State,
					payload: { Command: string, Amount: number? }
				)
					if not deps.IsStudio() then
						return
					end
					local command = payload.Command
					local ok = session:Update(function(draft, rawSave)
						local save = Progress.Ensure(rawSave)
						if command == "AddCoins" then
							draft.Coins += math.min(payload.Amount or 1000, DEBUG_MAX_COINS)
						elseif command == "SkipTutorial" then
							-- Lands on the teddy: tutorial done, Stock Rack owned.
							save.Tutorial = #Recipes.Tutorial
							save.Orders = math.max(save.Orders, #Recipes.Tutorial)
							save.Seen[Recipes.Tutorial[1]] = true
							save.Seen[Recipes.Tutorial[2]] = true
							save.Fixtures.StockRack = true
						elseif command == "FillSeasonBar" then
							save.Fixtures.StockRack = true
							save.Fixtures.WrappingBench = true
							save.Fixtures.ExpressCounter = true
							save.Fixtures.Apprentice = true
							save.BaseSinceApprentice = Tuning.NewSeason.BaseCoinsRequired
						elseif command == "OpenHoliday" or command == "CloseHoliday" then
							-- Session only: forces the holiday window below; nothing is saved.
							return true, nil
						elseif command == "ResetShop" then
							table.clear(rawSave)
							openStore(Progress.Ensure(rawSave))
							draft.Coins = 0
						else
							return false, "UnknownCommand"
						end
						return true, nil
					end)
					if not ok then
						return
					end
					if command == "OpenHoliday" or command == "CloseHoliday" then
						state.HolidayOverride = command == "OpenHoliday"
						state.HolidayOpen = holidayOpen(state)
						syncDecor(session, state)
					end
					state.Rush = nil
					state.SeasonPreview = nil
					state.SeasonView = nil
					state.Feedback = nil
					deps.World.ClearFixtures(session.Player)
					for _, fixture in Fixtures.Ladder do
						if readSave(session).Fixtures[fixture.Key] then
							deps.World.ShowFixture(session.Player, fixture.Key)
						end
					end
					refreshOrder(session, state)
					publishStatus(session, state)
					session:Publish()
				end,
			},
			StoreOpened = {
				Validate = function(payload: unknown): (boolean, any)
					return payload == nil, nil
				end,
				Handle = function(session: Session, state: State)
					handleSignal(session, state, Funnel.StoreOpened)
				end,
			},
		},
	}
	-- A request made at the counter counts as activity (the Apprentice waits for idle players). Requests made
	-- away from it (store, menus) don't, so the Apprentice keeps covering while the player shops. The presence
	-- report marks activity itself, and only when the player actually comes back.
	for action, request in definition.Requests :: { [string]: Runtime.Request } do
		if action ~= "SetAtCounter" then
			local handle = request.Handle
			request.Handle = function(session: Session, state: State, payload: any)
				if state.AtCounter then
					markActive(state)
				end
				handle(session, state, payload)
			end
		end
	end
	return definition
end

return table.freeze(Loop)
