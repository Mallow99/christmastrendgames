--!strict
-- The walkable shop's server loop (docs/BIBLE.md). Built from injected dependencies so Lune tests drive it with a
-- fake world; init.luau wires the real one. The world raises interactions from walk-up prompts in the player's
-- own shop (the engine checks distance; the world checks ownership), so they arrive as trusted calls rather
-- than client requests.
--
-- Day 1: carry crates from the backroom, stock shelves (an empty shelf takes the crate's line), put crates back,
-- and grab paper rolls and ribbon spools from the wrapping wall as tools with uses.
-- Dec 1: customers walk in, take a gift off its shelf and queue at the wrap counter; the player wraps the one at
-- the counter with the paper and then the ribbon on their bubble, using the rolls in hand; they pay (the gift's
-- price plus a tip that grows with the rating) and leave a star review. Empty shelves and long waits send
-- customers out with 1 star.

local Runtime = require("../../Services/LoopService/Runtime")

type Session = Runtime.Session
type Crate = { Line: string, Units: number }
type Roll = { Kind: string, Material: string, Uses: number }

-- What the world draws for a customer. Seconds is how long the walk to this stage's spot has left.
export type CustomerView = {
	Id: number,
	Stage: string,
	Seconds: number,
	Wants: string,
	Slot: number,
	Spot: number?,
	Paper: string,
	Ribbon: string,
	PaperOn: boolean,
	RibbonOn: boolean,
	Carry: string?, -- "Gift" in hand, "Parcel" wrapped and paid for, nil empty-handed
	Bubble: boolean, -- show what they want wrapped
	Outcome: string?,
}
-- The gift on the wrap counter.
export type CounterView = { Line: string, Paper: string, Ribbon: string, PaperOn: boolean, RibbonOn: boolean }

export type World = {
	-- Gives the player a plot on the street, builds their shop and spawns them outside it. Returns the plot name.
	Mount: (player: Player) -> string,
	Unmount: (player: Player) -> (),
	-- Interactions in this player's shop: (action, payload) from walk-up prompts.
	Bind: (player: Player, handler: (action: string, payload: any) -> ()) -> (),
	ShowShelf: (player: Player, slot: number, line: string?, units: number) -> (),
	ShowBackroom: (player: Player, crates: { Crate }) -> (),
	ShowCarry: (player: Player, crate: Crate?) -> (),
	GiveRoll: (player: Player, id: number, roll: Roll) -> (),
	UpdateRoll: (player: Player, id: number, uses: number) -> (),
	Notify: (player: Player, text: string) -> (),
	ShowCustomer: (player: Player, customer: CustomerView) -> (),
	RemoveCustomer: (player: Player, id: number) -> (),
	SetPatience: (player: Player, id: number, share: number) -> (),
	ShowCounter: (player: Player, counter: CounterView?) -> (),
	Wrong: (player: Player, id: number) -> (),
	Paid: (player: Player, id: number, amount: number, stars: number) -> (),
	ShowRating: (player: Player, average: number) -> (),
	-- The tutorial line at the top of the screen, until the shop's first sale (nil hides it).
	Hint: (player: Player, text: string?) -> (),
	-- Crates the truck left at the loading door, each with a Carry prompt ("TakeDock", slot).
	ShowDock: (player: Player, crates: { Crate }) -> (),
	-- Opens the computer screen on the player's device (the Shop snapshot's Catalog and Pending fill it).
	OpenComputer: (player: Player) -> (),
}

export type Deps = {
	Shared: {
		Floor: any,
		Stock: any,
		Store: any,
		Shop: any,
		Save: any,
		Recipes: any,
		Materials: any,
		Customers: any,
		Rating: any,
		Orders: any,
		Staff: any,
		Run: any,
	},
	World: World,
	Analytics: { Event: (self: any, player: Player, name: string, value: number?) -> boolean },
	Now: () -> number,
	Schedule: (seconds: number, callback: () -> ()) -> (),
	Random: () -> number, -- [0, 1)
}

type State = {
	Plot: string,
	Carrying: Crate?,
	Rolls: { [number]: Roll },
	NextRollId: number,
	Crowd: any,
	Counter: string?, -- what the counter shows, to redraw only on change
	Rating: number?,
	Hint: string?,
	Pending: { any }, -- orders on the truck, with Due times on deps.Now's clock
	NextStock: number, -- when the stocker moves next
	Run: any, -- the run (Shop/Run); saved as a copy with every edit
	LastTick: number,
	NextRunSave: number, -- when the season clock is next saved
	Stopped: boolean,
}

local LOOP_ID = "Shop"

local Loop = {}

function Loop.Create(deps: Deps): Runtime.Definition
	local shared = deps.Shared
	local Floor = shared.Floor
	local Stock = shared.Stock
	local Shop = shared.Shop
	local ShopSave = shared.Save
	local Recipes = shared.Recipes
	local Materials = shared.Materials
	local Customers = shared.Customers
	local Rating = shared.Rating
	local Orders = shared.Orders
	local Staff = shared.Staff
	local Run = shared.Run
	local runConfig = Shop.Run
	local staffConfig = Shop.Staff
	local world = deps.World
	local customerConfig = Shop.Customers

	local function readSave(session: Session): any
		return ShopSave.Ensure(table.clone(session:GetSave() or {}))
	end

	local function nameOf(line: string): string
		local recipe = Recipes.ByKey[line]
		return if recipe then recipe.Name else Shop.Orders.Names[line] or line
	end

	local function wordOf(material: string): string
		local entry = Materials.ByKey[material]
		return if entry then entry.Word else material
	end

	local function refreshShelves(session: Session)
		local save = readSave(session)
		for slot = 1, Shop.ShelfSlots do
			local line = save.Shelves[slot]
			world.ShowShelf(session.Player, slot, line, if line then save.Stock[line].Shelf else 0)
		end
	end

	local function refreshBackroom(session: Session)
		local save = readSave(session)
		local crates = {}
		for _, key in Stock.Carried(save.Stock) do
			if Stock.Kind(key) == "Gift" and save.Stock[key].Backroom > 0 then
				table.insert(crates, { Line = key, Units = save.Stock[key].Backroom })
			end
		end
		world.ShowBackroom(session.Player, crates)
	end

	local function refreshDock(session: Session)
		local crates = {}
		for _, crate in readSave(session).Dock do
			table.insert(crates, { Line = crate.Line, Units = crate.Units })
		end
		world.ShowDock(session.Player, crates)
	end

	local function refreshRating(session: Session, state: State)
		local average = Rating.Average(readSave(session).Reviews)
		if state.Rating ~= average then
			state.Rating = average
			world.ShowRating(session.Player, average)
		end
	end

	-- Keeps what's in hand in the save, so leaving never loses it (Save.ReturnHands returns it next time).
	local function persistHands(save: any, state: State)
		local carrying = state.Carrying
		save.Carrying = if carrying and carrying.Units > 0
			then { Line = carrying.Line, Units = carrying.Units }
			else nil
		local rolls = {}
		for _, roll in state.Rolls do
			if roll.Uses > 0 then
				table.insert(rolls, { Kind = roll.Kind, Material = roll.Material, Uses = roll.Uses })
			end
		end
		save.Rolls = rolls
		save.Held = table.clone(state.Crowd.Held)
		local pending = {}
		for _, order in state.Pending do
			table.insert(pending, { Line = order.Line, Units = order.Units })
		end
		save.Pending = pending
		save.Run = Run.Ensure(state.Run)
	end

	-- One save transaction. `change` gets the shop save and the whole profile draft (for Bucks on Payment Day).
	local function edit(
		session: Session,
		state: State,
		change: (save: any, draft: any) -> (boolean, string?)
	): (boolean, string?)
		return session:Update(function(draft, rawSave)
			local save = ShopSave.Ensure(rawSave)
			local ok, reason = change(save, draft)
			if ok then
				persistHands(save, state)
				ShopSave.Pack(save)
			end
			return ok, reason
		end)
	end

	-- Customers ------------------------------------------------------------------------------------------

	local function viewOf(customer: any, now: number): CustomerView
		local atCounter = customer.Spot == 1 and customer.Stage == "Waiting" and customer.ReadyAt ~= nil
		local carry = if customer.Outcome == "Paid"
			then "Parcel"
			elseif customer.Holding and not atCounter then "Gift"
			else nil
		return {
			Id = customer.Id,
			Stage = customer.Stage,
			Seconds = math.max(0, customer.Since + customer.Seconds - now),
			Wants = customer.Wants,
			Slot = customer.Slot,
			Spot = customer.Spot,
			Paper = customer.Paper,
			Ribbon = customer.Ribbon,
			PaperOn = customer.PaperOn,
			RibbonOn = customer.RibbonOn,
			Carry = carry,
			Bubble = customer.Holding and customer.Outcome == nil,
			Outcome = customer.Outcome,
		}
	end

	-- The gift on the counter belongs to the customer standing there (once they've reached it).
	local function refreshCounter(session: Session, state: State, now: number)
		local head = Customers.Head(state.Crowd)
		local view: CounterView? = nil
		if head and head.ReadyAt and now >= head.ReadyAt then
			view = {
				Line = head.Wants,
				Paper = head.Paper,
				Ribbon = head.Ribbon,
				PaperOn = head.PaperOn,
				RibbonOn = head.RibbonOn,
			}
		end
		local key = if view then `{head and head.Id}:{view.Line}:{view.PaperOn}:{view.RibbonOn}` else nil
		if key ~= state.Counter then
			state.Counter = key
			world.ShowCounter(session.Player, view)
			if head and view then
				world.ShowCustomer(session.Player, viewOf(head, now))
			end
		end
	end

	local function holding(state: State, kind: string, material: string): boolean
		for _, roll in state.Rolls do
			if roll.Kind == kind and roll.Material == material and roll.Uses > 0 then
				return true
			end
		end
		return false
	end

	-- What the first-time player should do next, following the shop's first customer until the first sale.
	local function hintFor(state: State, served: number, now: number): string?
		if served > 0 then
			return nil
		end
		local head = Customers.Head(state.Crowd)
		if head and head.ReadyAt and now >= head.ReadyAt then
			local paper, ribbon = wordOf(head.Paper), wordOf(head.Ribbon)
			if not head.PaperOn then
				if holding(state, "Paper", head.Paper) then
					return `Hold the {paper} paper and use it on the gift at the counter`
				end
				return `They want {paper} paper and {ribbon} ribbon: grab them from the wrapping wall`
			end
			if holding(state, "Ribbon", head.Ribbon) then
				return `Now hold the {ribbon} ribbon and use it on the gift`
			end
			return `Now grab the {ribbon} ribbon from the wrapping wall`
		end
		for _, customer in state.Crowd.Customers do
			if customer.Holding and customer.Outcome == nil then
				return "A customer is bringing a gift to the wrap counter: meet them there"
			end
		end
		if #state.Crowd.Customers > 0 then
			return "A customer is shopping! Meet them at the wrap counter"
		end
		return nil
	end

	local function refreshHint(session: Session, state: State, now: number)
		local text = hintFor(state, readSave(session).Served, now)
		if text ~= state.Hint then
			state.Hint = text
			world.Hint(session.Player, text)
		end
	end

	-- Hired staff: the stocker fills a shelf now and then; the wrapper serves a customer left at the counter.
	local function workStaff(session: Session, state: State, now: number)
		local hired = readSave(session).Staff
		local player = session.Player
		if hired.Stocker and now >= state.NextStock then
			state.NextStock = now + staffConfig.Stocker.Seconds
			local moved = 0
			edit(session, state, function(save)
				local _, units = Staff.Restock(save.Stock, save.Shelves)
				moved = units
				return units > 0, nil
			end)
			if moved > 0 then
				refreshShelves(session)
				refreshBackroom(session)
				session:Publish()
			end
		end
		local head = Customers.Head(state.Crowd)
		if hired.Wrapper and head and head.ReadyAt and now - head.ReadyAt >= staffConfig.Wrapper.Seconds then
			local paid = 0
			local ok = edit(session, state, function(save)
				if not Staff.TryWrap(save.Stock, head, now) then
					return false, "CantWrap"
				end
				local price = Customers.Finish(state.Crowd, head, now)
				Rating.Add(save.Reviews, staffConfig.Wrapper.Stars)
				save.Served += 1
				state.Run.Sales += 1
				paid = price + Rating.Tip(price, save.Reviews)
				return true, nil
			end)
			if ok then
				if paid > 0 then
					session:AwardCoins(paid)
				end
				world.ShowCustomer(player, viewOf(head, now))
				world.Paid(player, head.Id, paid, staffConfig.Wrapper.Stars)
				deps.Analytics:Event(player, "CustomerServedByStaff", staffConfig.Wrapper.Stars)
				refreshCounter(session, state, now)
				refreshRating(session, state)
				session:Publish()
			end
		end
	end

	-- Payment Day: the shop closes (customers head out, gifts go back on shelves) and the year's payment is taken
	-- from the player's Bucks, or the business goes bankrupt and the run ends.
	local function paymentDay(session: Session, state: State, now: number)
		local player = session.Player
		local moved = {}
		local summary: any = nil
		local ok = edit(session, state, function(save, draft)
			local closed = Customers.Close(state.Crowd, now, save)
			moved = closed.Moved
			local run = Run.Ensure(state.Run)
			local _, after = Run.Settle(run, draft.Coins, Rating.Stars(save.Reviews))
			draft.Coins = after
			summary = run.Summary
			state.Run = run
			return true, nil
		end)
		if not ok or not summary then
			return
		end
		for _, customer in moved do
			world.ShowCustomer(player, viewOf(customer, now))
		end
		refreshShelves(session)
		if summary.Paid then
			world.Notify(
				player,
				`Payment Day! You paid the bank {summary.Owed} and kept {summary.After} Bucks`
			)
			deps.Analytics:Event(player, "PaymentMade", summary.Year)
		else
			world.Notify(player, `Payment Day: the bank wanted {summary.Owed} Bucks. Bankrupt!`)
			deps.Analytics:Event(player, "Bankrupt", summary.Year)
		end
		session:Publish()
	end

	-- The season clock runs only in Season. It's saved every few seconds, and the screens redraw each new day.
	local function runClock(session: Session, state: State, now: number)
		local elapsed = math.clamp(now - state.LastTick, 0, customerConfig.TickSeconds * 4)
		state.LastTick = now
		local run = state.Run
		if run.Phase ~= "Season" then
			return
		end
		local dayBefore = Run.View(run).Day
		if Run.Advance(run, elapsed) then
			paymentDay(session, state, now)
			return
		end
		if now >= state.NextRunSave then
			state.NextRunSave = now + runConfig.SaveSeconds
			edit(session, state, function()
				return true, nil
			end)
		end
		if Run.View(run).Day ~= dayBefore then
			session:Publish()
		end
	end

	local function tick(session: Session, state: State)
		if state.Stopped or not session:IsActive() then
			return
		end
		local now = deps.Now()
		runClock(session, state, now)
		local due = false
		for _, order in state.Pending do
			if order.Due <= now then
				due = true
			end
		end
		if due then
			local arrived: { Crate } = {}
			edit(session, state, function(save)
				arrived = Orders.Arrive(state.Pending, save.Dock, save.Stock, now)
				return #arrived > 0, nil
			end)
			if #arrived > 0 then
				local names = {}
				for _, order in arrived do
					table.insert(names, nameOf(order.Line))
				end
				world.Notify(session.Player, `Delivery! {table.concat(names, ", ")} at the loading door`)
				refreshDock(session)
				session:Publish()
			end
		end
		local view = readSave(session)
		local changes = Customers.Step(
			state.Crowd,
			now,
			view,
			Rating.Stars(view.Reviews),
			deps.Random,
			state.Run.Phase ~= "Season"
		)
		if changes.SaveChanged or #changes.WalkedOut > 0 then
			edit(session, state, function(save)
				save.Stock = view.Stock
				for _ = 1, #changes.WalkedOut do
					Rating.Add(save.Reviews, customerConfig.WalkOutStars)
				end
				return true, nil
			end)
		end
		local player = session.Player
		for _, customer in changes.Moved do
			world.ShowCustomer(player, viewOf(customer, now))
		end
		for _, customer in changes.Gone do
			world.RemoveCustomer(player, customer.Id)
		end
		for _, customer in changes.WalkedOut do
			deps.Analytics:Event(player, "CustomerWalkedOut", customerConfig.WalkOutStars)
			if customer.Outcome == "Empty" then
				world.Notify(player, `A customer wanted {nameOf(customer.Wants)}, but the shelf was empty`)
			else
				world.Notify(player, "A customer got tired of waiting and left")
			end
		end
		for _, customer in state.Crowd.Customers do
			if customer.QueuedAt and customer.Outcome == nil then
				world.SetPatience(player, customer.Id, Customers.Patience(customer, now))
			end
		end
		if changes.SaveChanged then
			refreshShelves(session)
		end
		if #changes.WalkedOut > 0 then
			refreshRating(session, state)
			session:Publish()
		end
		refreshCounter(session, state, now)
		refreshHint(session, state, now)
		workStaff(session, state, now)
	end

	local function startTicking(session: Session, state: State)
		local function again()
			if state.Stopped or not session:IsActive() then
				return
			end
			tick(session, state)
			deps.Schedule(customerConfig.TickSeconds, again)
		end
		deps.Schedule(customerConfig.TickSeconds, again)
	end

	local WRAP_NOTICES: { [string]: string } = {
		NoCustomer = "Nobody's at the counter yet",
		NotReady = "They're almost at the counter",
		PaperDone = "The paper's on: now the ribbon",
		PaperFirst = "Paper first, then the ribbon",
	}

	local function wrap(session: Session, state: State, id: any)
		local player = session.Player
		local roll = if type(id) == "number" then state.Rolls[id] else nil
		if not roll then
			world.Notify(
				player,
				"Hold a paper roll or ribbon spool from your hotbar, then use it on the gift"
			)
			return
		end
		local now = deps.Now()
		local result, customer = Customers.Wrap(state.Crowd, now, roll)
		if result == "WrongPaper" or result == "WrongRibbon" then
			local want = if result == "WrongPaper"
				then `{wordOf(customer.Paper)} paper`
				else `{wordOf(customer.Ribbon)} ribbon`
			world.Wrong(player, customer.Id)
			world.Notify(player, `They asked for {want}`)
			return
		elseif result == "RollShort" then
			local word = if roll.Kind == "Paper" then "paper" else "ribbon"
			world.Notify(player, `Not enough {word} left on this one: grab a fresh one`)
			return
		elseif result ~= "Paper" and result ~= "Done" then
			world.Notify(player, WRAP_NOTICES[result] or "That didn't work")
			return
		end

		local paid, stars = 0, 0
		if result == "Done" then
			local price, review = Customers.Finish(state.Crowd, customer, now)
			stars = review
			edit(session, state, function(save)
				Rating.Add(save.Reviews, review)
				save.Served += 1
				state.Run.Sales += 1
				paid = price + Rating.Tip(price, save.Reviews)
				return true, nil
			end)
			if paid > 0 then
				session:AwardCoins(paid)
			end
		else
			edit(session, state, function()
				return true, nil
			end)
		end

		world.UpdateRoll(player, id, roll.Uses)
		if roll.Uses < 1 then
			state.Rolls[id] = nil
		end
		world.ShowCustomer(player, viewOf(customer, now))
		if result == "Done" then
			world.Paid(player, customer.Id, paid, stars)
			deps.Analytics:Event(player, "CustomerServed", stars)
			refreshRating(session, state)
		end
		refreshCounter(session, state, now)
		refreshHint(session, state, now)
		session:Publish()
	end

	-- Stock and supplies ---------------------------------------------------------------------------------

	local function takeCrate(session: Session, state: State, line: string)
		if state.Carrying then
			world.Notify(session.Player, "Your hands are full: stock a shelf or put the crate back first")
			return
		end
		local ok = edit(session, state, function(save)
			local crate = Floor.TakeCrate(save.Stock, line)
			if not crate then
				return false, "NoCrate"
			end
			state.Carrying = crate
			return true, nil
		end)
		if ok then
			world.ShowCarry(session.Player, state.Carrying)
			refreshBackroom(session)
			session:Publish()
		end
	end

	local REASONS = {
		OtherLine = "This shelf holds something else",
		OnAnotherShelf = "That gift already has its own shelf",
		ShelfFull = "This shelf is full",
	}

	local function stockShelf(session: Session, state: State, slot: number)
		local crate = state.Carrying
		if not crate then
			world.Notify(session.Player, "Grab a crate from the backroom first")
			return
		end
		local moved, why = 0, nil
		local ok = edit(session, state, function(save)
			moved, why = Floor.StockShelf(save.Stock, save.Shelves, slot, crate)
			if moved < 1 then
				return false, why
			end
			if crate.Units < 1 then
				state.Carrying = nil
			end
			return true, nil
		end)
		if not ok then
			world.Notify(session.Player, REASONS[why or ""] or "That didn't work")
			return
		end
		world.ShowCarry(session.Player, state.Carrying)
		refreshShelves(session)
		deps.Analytics:Event(session.Player, "ShelfStocked", moved)
		session:Publish()
	end

	local function returnCrate(session: Session, state: State)
		local crate = state.Carrying
		if not crate then
			return
		end
		local ok = edit(session, state, function(save)
			Floor.ReturnCrate(save.Stock, crate)
			state.Carrying = nil
			return true, nil
		end)
		if ok then
			world.ShowCarry(session.Player, nil)
			refreshBackroom(session)
			session:Publish()
		end
	end

	local function grabRoll(session: Session, state: State, kind: string, material: string)
		local roll: Roll? = nil
		local ok = edit(session, state, function(save)
			local size = Shop.UsesPerRoll + (if Run.Has(state.Run, "Rolls") then runConfig.RollBonus else 0)
			roll = Floor.GrabRoll(save.Stock, kind, material, size)
			if not roll then
				return false, "OutOfSupply"
			end
			state.NextRollId += 1
			state.Rolls[state.NextRollId] = roll :: Roll
			return true, nil
		end)
		local grabbed = roll
		if not ok or not grabbed then
			local word = if kind == "Paper" then "paper" else "ribbon"
			world.Notify(session.Player, `Out of {word}! Order more at the computer`)
			return
		end
		world.GiveRoll(session.Player, state.NextRollId, grabbed)
		refreshHint(session, state, deps.Now())
		session:Publish()
	end

	local ORDER_NOTICES: { [string]: string } = {
		TooMany = "The truck's full: wait for a delivery first",
		Unknown = "The supplier doesn't sell that",
	}

	local function placeOrder(session: Session, state: State, line: string)
		local player = session.Player
		local save = readSave(session)
		local cost = Orders.Cost(line)
		if not save.Stock[line] or not cost then
			world.Notify(player, ORDER_NOTICES.Unknown)
			return
		end
		if #state.Pending >= Shop.Orders.MaxPending then
			world.Notify(player, ORDER_NOTICES.TooMany)
			return
		end
		local paid = session:TrySpendCoins(cost)
		if not paid then
			world.Notify(player, `Not enough Bucks: that costs {cost}`)
			return
		end
		local placed, why = Orders.Place(state.Pending, line, deps.Now())
		if not placed then
			session:AwardCoins(cost) -- refund: nothing was ordered
			world.Notify(player, ORDER_NOTICES[why or ""] or "That didn't work")
			return
		end
		edit(session, state, function()
			return true, nil
		end)
		deps.Analytics:Event(player, "SupplyOrdered", cost)
		world.Notify(player, `Ordered {nameOf(line)}: the truck's on its way`)
		session:Publish()
	end

	local function hire(session: Session, state: State, role: string)
		local player = session.Player
		local cost = Staff.Cost(role)
		local entry = (staffConfig :: any)[role]
		if not cost or not entry then
			return
		end
		if readSave(session).Staff[role] then
			world.Notify(player, `You already have a {string.lower(entry.Name)}`)
			return
		end
		if not session:TrySpendCoins(cost) then
			world.Notify(player, `Not enough Bucks: hiring costs {cost}`)
			return
		end
		local ok = edit(session, state, function(save)
			return Staff.Hire(save.Staff, role)
		end)
		if not ok then
			session:AwardCoins(cost)
			return
		end
		deps.Analytics:Event(player, "StaffHired", cost)
		world.Notify(player, `Hired a {string.lower(entry.Name)}!`)
		session:Publish()
	end

	local function takeDock(session: Session, state: State, slot: number)
		if state.Carrying then
			world.Notify(session.Player, "Your hands are full: stock a shelf or put the crate back first")
			return
		end
		local ok = edit(session, state, function(save)
			local crate = Orders.TakeFromDock(save.Dock, slot)
			if not crate then
				return false, "NoCrate"
			end
			state.Carrying = crate
			return true, nil
		end)
		if ok then
			world.ShowCarry(session.Player, state.Carrying)
			refreshDock(session)
			session:Publish()
		end
	end

	-- The run's requests (the start screen, the off-season and bankruptcy screens).
	local RUN_NOTICES: { [string]: string } = {
		Running = "Your business is already open",
		Mode = "Playing with a partner is coming soon",
		Unknown = "That unlock doesn't exist",
		Owned = "You already have that",
		Legacy = "Not enough Legacy yet",
	}

	local function startRun(session: Session, state: State, mode: any)
		local player = session.Player
		local loan, fresh, why = 0, false, nil
		local oldRolls = state.Rolls
		local ok = edit(session, state, function(save, draft)
			local run = Run.Ensure(state.Run)
			local wasBankrupt = run.Phase == "Bankrupt"
			local lent, reason = Run.Start(run, mode)
			if not lent then
				why = reason
				return false, reason
			end
			if wasBankrupt then
				-- A new business: the shop goes back to its opening stock; nothing carries over but Legacy.
				ShopSave.Reset(save)
				draft.Coins = 0
				state.Carrying = nil
				state.Rolls = {}
				state.Pending = {}
				state.Crowd = Customers.New(deps.Now(), false)
				fresh = true
			end
			if Run.Has(run, "Stocker") then
				save.Staff.Stocker = true
			end
			draft.Coins += lent
			loan = lent
			state.Run = run
			return true, nil
		end)
		if not ok then
			world.Notify(player, RUN_NOTICES[why or ""] or "That didn't work")
			return
		end
		if fresh then
			world.ShowCarry(player, nil)
			for id in oldRolls do
				world.UpdateRoll(player, id, 0)
			end
			state.Counter = nil
			world.ShowCounter(player, nil)
			refreshShelves(session)
			refreshBackroom(session)
			refreshDock(session)
			refreshRating(session, state)
		end
		state.Crowd.NextArrival = deps.Now()
		state.LastTick = deps.Now()
		world.Notify(player, `The bank lent you {loan} Bucks. Pay back {Run.Owed(state.Run)} by Payment Day`)
		deps.Analytics:Event(player, "RunStarted", state.Run.Runs)
		session:Publish()
	end

	local function changeRun(
		session: Session,
		state: State,
		change: (run: any) -> (boolean, string?)
	): boolean
		local why = nil
		local ok = edit(session, state, function()
			local run = Run.Ensure(state.Run)
			local done, reason = change(run)
			if not done then
				why = reason
				return false, reason
			end
			state.Run = run
			return true, nil
		end)
		if not ok and why then
			world.Notify(session.Player, RUN_NOTICES[why] or "That didn't work")
		end
		if ok then
			session:Publish()
		end
		return ok
	end

	local function interact(session: Session, state: State, action: string, payload: any)
		if not session:IsActive() or state.Stopped then
			return
		end
		if action == "TakeCrate" and type(payload) == "string" and Stock.IsLine(payload) then
			takeCrate(session, state, payload)
		elseif action == "StockShelf" and type(payload) == "number" then
			stockShelf(session, state, payload)
		elseif action == "ReturnCrate" then
			returnCrate(session, state)
		elseif action == "GrabRoll" and type(payload) == "table" then
			local kind, material = payload.Kind, payload.Material
			if type(kind) == "string" and type(material) == "string" and Materials.ByKey[material] then
				grabRoll(session, state, kind, material)
			end
		elseif action == "Wrap" then
			wrap(session, state, payload)
		elseif action == "TakeDock" and type(payload) == "number" then
			takeDock(session, state, payload)
		elseif action == "Computer" then
			world.OpenComputer(session.Player)
		end
	end

	local function snapshot(session: Session, state: State): Runtime.Snapshot
		local save = readSave(session)
		local lines = {}
		for _, key in Stock.Carried(save.Stock) do
			table.insert(lines, {
				Key = key,
				Name = nameOf(key),
				Kind = Stock.Kind(key),
				Shelf = save.Stock[key].Shelf,
				Backroom = save.Stock[key].Backroom,
			})
		end
		local rolls = {}
		for id, roll in state.Rolls do
			table.insert(rolls, { Id = id, Kind = roll.Kind, Material = roll.Material, Uses = roll.Uses })
		end
		table.sort(rolls, function(a, b)
			return a.Id < b.Id
		end)
		local shelves = {}
		for slot = 1, Shop.ShelfSlots do
			shelves[slot] = save.Shelves[slot] or false
		end
		local staff = {}
		for _, role in staffConfig.Roles do
			local entry = (staffConfig :: any)[role]
			table.insert(
				staff,
				{ Role = role, Name = entry.Name, Cost = entry.Cost, Hired = save.Staff[role] == true }
			)
		end
		local catalog = {}
		for _, item in Orders.Catalog(save.Stock) do
			local entry = save.Stock[item.Line]
			table.insert(catalog, {
				Line = item.Line,
				Name = nameOf(item.Line),
				Kind = item.Kind,
				Units = item.Units,
				Cost = item.Cost,
				InStock = entry.Shelf + entry.Backroom,
			})
		end
		local now = deps.Now()
		local pending = {}
		for _, order in state.Pending do
			table.insert(
				pending,
				{ Line = order.Line, Name = nameOf(order.Line), Seconds = math.max(0, order.Due - now) }
			)
		end
		local customers = {}
		for _, customer in state.Crowd.Customers do
			table.insert(customers, viewOf(customer, now))
		end
		return {
			Plot = state.Plot,
			Lines = lines,
			Shelves = shelves,
			Carrying = state.Carrying,
			Rolls = rolls,
			Rating = Rating.Average(save.Reviews),
			Served = save.Served,
			Customers = customers,
			Catalog = catalog,
			Pending = pending,
			Dock = #save.Dock,
			MaxPending = Shop.Orders.MaxPending,
			Staff = staff,
			Run = Run.View(state.Run),
		}
	end

	local definition: Runtime.Definition = {
		Id = LOOP_ID,
		CreateState = function(session: Session)
			local player = session.Player
			local plot = world.Mount(player)
			-- Opening store on the first visit; anything left in hand last time goes back to the backroom.
			local served = 0
			local pending = {}
			local run: any = nil
			local now = deps.Now()
			session:Update(function(_draft, rawSave)
				local save = ShopSave.Ensure(rawSave)
				ShopSave.ReturnHands(save)
				ShopSave.Pack(save)
				served = save.Served
				run = Run.Ensure(save.Run)
				-- Orders still on the truck from last time arrive on the first tick.
				for _, saved in save.Pending do
					table.insert(pending, { Line = saved.Line, Units = saved.Units, Due = now })
				end
				return true, nil
			end)
			local state: State = {
				Plot = plot,
				Carrying = nil,
				Rolls = {},
				NextRollId = 0,
				Crowd = Customers.New(now, served == 0),
				Counter = nil,
				Rating = nil,
				Hint = nil,
				Pending = pending,
				NextStock = now + staffConfig.Stocker.Seconds,
				Run = run or Run.New(),
				LastTick = now,
				NextRunSave = now + runConfig.SaveSeconds,
				Stopped = false,
			}
			refreshShelves(session)
			refreshBackroom(session)
			refreshDock(session)
			refreshRating(session, state)
			world.Bind(player, function(action, payload)
				interact(session, state, action, payload)
			end)
			startTicking(session, state)
			return state
		end,
		DestroyState = function(session: Session, state: State)
			state.Stopped = true
			world.Unmount(session.Player)
		end,
		GetSnapshot = snapshot,
		-- The computer screen (ShopController) orders through the loop's request channel.
		Requests = {
			Order = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "string" and Stock.IsLine(payload), payload
				end,
				Handle = function(session: Session, state: State, line: string)
					if not state.Stopped then
						placeOrder(session, state, line)
					end
				end,
			},
			Hire = {
				Validate = function(payload: unknown): (boolean, any)
					return Staff.IsRole(payload), payload
				end,
				Handle = function(session: Session, state: State, role: string)
					if not state.Stopped then
						hire(session, state, role)
					end
				end,
			},
			-- { Mode = "Solo" } from the start screen or after a bankruptcy.
			StartRun = {
				Validate = function(payload: unknown): (boolean, any)
					local mode = if type(payload) == "table" then (payload :: any).Mode else nil
					return type(mode) == "string", mode
				end,
				Handle = function(session: Session, state: State, mode: string)
					if not state.Stopped then
						startRun(session, state, mode)
					end
				end,
			},
			SeenIntro = {
				Validate = function(_payload: unknown): (boolean, any)
					return true, nil
				end,
				Handle = function(session: Session, state: State)
					if not state.Stopped and not state.Run.IntroSeen then
						changeRun(session, state, function(run)
							run.IntroSeen = true
							return true, nil
						end)
					end
				end,
			},
			OpenSeason = {
				Validate = function(_payload: unknown): (boolean, any)
					return true, nil
				end,
				Handle = function(session: Session, state: State)
					if state.Stopped then
						return
					end
					local opened = changeRun(session, state, function(run)
						return Run.OpenSeason(run), "Running"
					end)
					if opened then
						state.Crowd.NextArrival = deps.Now()
						state.LastTick = deps.Now()
						world.Notify(
							session.Player,
							`Year {state.Run.Season.Number}: pay the bank {Run.Owed(state.Run)} by Payment Day`
						)
					end
				end,
			},
			BuyUnlock = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "string", payload
				end,
				Handle = function(session: Session, state: State, key: string)
					if not state.Stopped then
						changeRun(session, state, function(run)
							return Run.Buy(run, key)
						end)
					end
				end,
			},
		},
	}
	return definition
end

return table.freeze(Loop)
