--!strict
-- The Gift Shop loop: tickets, wraps, payouts, fixtures and the onboarding funnel. Built from injected
-- dependencies so tests can run the real loop through the production Runtime without Roblox services.
-- init.luau wires the live dependencies. Presentation (camera, ticket, animation) is the client's job.

local Runtime = require("../../Services/LoopService/Runtime")

type Session = Runtime.Session

export type Order = {
	Id: number,
	Recipe: string,
	Kind: string,
	TutorialStep: number?,
	Tier: string?,
	RotationIndex: number?,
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
	},
	Analytics: Analytics,
	World: World,
	IsHolidayOpen: () -> boolean,
}

type State = {
	Plot: string,
	Order: Order?,
	WaitingFor: string?,
	FeedbackSeq: number,
	Feedback: { [string]: any }?,
	PayoutSeq: number,
	LastPayout: { [string]: any }?,
}

type PurchaseService = {
	OwnsPass: (self: any, player: Player, offerKey: string) -> (boolean, boolean),
	ConsumeCharge: (data: any, chargeKey: string) -> boolean,
}

local LOOP_ID = "GiftShop"
local TIP_CHARGE = "ExtraTips"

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

	local purchases: PurchaseService? = nil

	local function context()
		return { HolidayOpen = deps.IsHolidayOpen() }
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

	-- Logs funnel steps that this transaction newly recorded.
	local function logSteps(player: Player, steps: { number })
		for _, step in steps do
			deps.Analytics:Step(player, step, Funnel.Names[step])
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

	local function refreshOrder(session: Session, state: State)
		local save = readSave(session)
		local order, waitingFor = Orders.Next(save, context())
		state.Order = order
		state.WaitingFor = waitingFor
	end

	local function publishStatus(session: Session)
		local save = readSave(session)
		deps.World.SetStatus(session.Player, {
			StoreUnlocked = save.Fixtures.StockRack == true,
			StoreAllowed = true,
			RushActive = false,
		})
	end

	local function snapshot(session: Session, state: State): Runtime.Snapshot
		local save = readSave(session)
		local order = state.Order
		local nextFixture = Progress.NextFixture(save)
		local preview = nil
		if order and save.Fixtures.ExpressCounter then
			local following = Orders.Preview(save, context(), order)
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
		}
	end

	local function handleWrap(
		session: Session,
		state: State,
		payload: { OrderId: number, Paper: string, Ribbon: string }
	)
		local order = state.Order
		if not order or payload.OrderId ~= order.Id then
			return -- stale or repeated tap: the order already paid or never existed
		end
		local recipe = Recipes.ByKey[order.Recipe]
		local paperOk = payload.Paper == recipe.Paper
		local ribbonOk = payload.Ribbon == recipe.Ribbon
		if not (paperOk and ribbonOk) then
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

		local ok = session:Update(function(draft, rawSave)
			local save = Progress.Ensure(rawSave)
			if save.Orders + 1 ~= order.Id then
				return false, "StaleOrder"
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
			draft.Coins += result.Total

			Orders.Complete(save, order)
			local mastery = save.Mastery[order.Recipe] or 0
			save.Mastery[order.Recipe] = mastery + 1
			if order.Kind == "Showpiece" then
				save.Mastery[order.Recipe] =
					math.max(save.Mastery[order.Recipe], Tuning.Showcase.MasteryDeliveries)
			end
			if save.Fixtures.Apprentice then
				save.BaseSinceApprentice += base
			end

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
				Amount = result.Total,
				Base = result.Base,
				Tip = result.Tip,
			}
			return true, nil
		end)
		if not ok or not paid then
			return
		end

		logSteps(player, newSteps)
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
		local offered = Progress.NextFixture(save)
		if not offered or offered.Key ~= fixtureKey then
			return
		end
		local cost = Tuning.FixtureCosts[fixtureKey]
		local newSteps: { number } = {}
		local ok = session:Update(function(draft, rawSave)
			local current = Progress.Ensure(rawSave)
			local stillNext = Progress.NextFixture(current)
			if not stillNext or stillNext.Key ~= fixtureKey then
				return false, "NotOffered"
			end
			if draft.Coins < cost then
				return false, "InsufficientCoins"
			end
			draft.Coins -= cost
			current.Fixtures[fixtureKey] = true
			if fixtureKey == "StockRack" then
				markSteps(current, { Funnel.StockRack }, newSteps)
			end
			return true, nil
		end)
		if not ok then
			return
		end
		logSteps(session.Player, newSteps)
		deps.Analytics:Event(session.Player, `Bought{fixtureKey}`)
		deps.World.ShowFixture(session.Player, fixtureKey)
		if state.WaitingFor == fixtureKey or state.Order == nil then
			refreshOrder(session, state)
		end
		publishStatus(session)
		session:Publish()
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
			}
			local newSteps: { number } = {}
			session:Update(function(_draft, rawSave)
				local save = Progress.Ensure(rawSave)
				local steps = { Funnel.SpawnReady, Funnel.FirstTicket }
				if save.Visits >= 1 then
					table.insert(steps, Funnel.Rejoined)
				end
				save.Visits += 1
				markSteps(save, steps, newSteps)
				return true, nil
			end)
			logSteps(player, newSteps)

			local save = readSave(session)
			for _, fixture in Fixtures.Ladder do
				if save.Fixtures[fixture.Key] then
					deps.World.ShowFixture(player, fixture.Key)
				end
			end
			refreshOrder(session, state)
			publishStatus(session)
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
	return definition
end

return table.freeze(Loop)
