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
type HolidayView = { Open: boolean, EndsAt: number }
type SoundStamp = { Seq: number, Kind: string? }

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
	Golden: boolean, -- a rare customer who pays triple: drawn glowing
	Holiday: boolean, -- the visitor brought the limited Sleigh Parcel
	Type: string?, -- who they are (Config/Shop.Customers.Types key)
	Stations: number?, -- active wrap stations (1 or 2) so the world maps Spot 2 to CustomerSpot2 vs Queue1
}
-- The gift on the wrap counter.
export type CounterView = { Line: string, Paper: string, Ribbon: string, PaperOn: boolean, RibbonOn: boolean }

export type World = {
	-- Gives the player a plot on the street, builds their shop and spawns them outside it. Returns the plot name.
	Mount: (player: Player) -> string,
	Unmount: (player: Player) -> (),
	-- Interactions in this player's shop: (action, payload, actor) from walk-up prompts.
	Bind: (player: Player, handler: (action: string, payload: any, actor: Player) -> ()) -> (),
	ShowShelf: (player: Player, slot: number, line: string?, units: number) -> (),
	ShowBackroom: (player: Player, crates: { Crate }) -> (),
	ShowCarry: (player: Player, crate: Crate?, actor: Player?) -> (),
	GiveRoll: (player: Player, id: number, roll: Roll, actor: Player?) -> (),
	UpdateRoll: (player: Player, id: number, uses: number, actor: Player?) -> (),
	Notify: (player: Player, text: string) -> (),
	ShowCustomer: (player: Player, customer: CustomerView) -> (),
	RemoveCustomer: (player: Player, id: number) -> (),
	SetPatience: (player: Player, id: number, share: number) -> (),
	ShowCounter: (player: Player, counter: CounterView?, spot: number?) -> (),
	Wrong: (player: Player, id: number) -> (),
	Paid: (player: Player, id: number, amount: number, stars: number) -> (),
	ShowRating: (player: Player, average: number) -> (),
	-- The tutorial line at the top of the screen, until the shop's first sale (nil hides it).
	Hint: (player: Player, text: string?) -> (),
	-- Crates the truck left at the loading door, each with a Carry prompt ("TakeDock", slot).
	ShowDock: (player: Player, crates: { Crate }) -> (),
	-- Opens the computer screen on the player's device (the Shop snapshot's Catalog and Pending fill it).
	OpenComputer: (player: Player) -> (),
	-- Hired staff standing in the shop.
	ShowStaff: (player: Player, hired: { [string]: boolean }) -> (),
	-- In-season shop upgrades (e.g., SecondWrapStation mat on the counter).
	ShowUpgrades: ((player: Player, upgrades: { [string]: boolean }) -> ())?,
	-- Studio only: replays the big-gift (teddy) reveal on an empty wrap station, for recording clips. Returns
	-- whether it started (it notifies the player itself when the counter is busy).
	ReplayReveal: ((player: Player) -> boolean)?,
	ShowWarehouses: ((player: Player, owned: { [string]: boolean }) -> ())?,
	ShowHoliday: (player: Player, shown: boolean) -> (),
	ShowHolidayReward: ((player: Player, earned: boolean) -> ())?,
	SetPartnerDoor: (player: Player, open: boolean) -> (),
	AddPartner: (player: Player, partner: Player) -> (),
	RemovePartner: (player: Player, partner: Player) -> (),
	-- Player attributes the HUD reads (StoreUnlocked, StoreAllowed).
	SetStatus: (player: Player, status: { [string]: any }) -> (),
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
		Lines: any,
		Year: any,
		Streak: any?, -- Shop/Streak (optional: tests' fake worlds may leave it out)
	},
	World: World,
	Analytics: {
		Event: (self: any, player: Player, name: string, value: number?) -> boolean,
		Step: (self: any, player: Player, index: number, name: string) -> boolean,
	},
	Now: () -> number,
	Schedule: (seconds: number, callback: () -> ()) -> (),
	Random: () -> number, -- [0, 1)
	Holiday: {
		Now: () -> number, -- Unix time, independent of the in-game calendar
		IsOpen: (now: number) -> boolean,
		EndsAt: number,
		PreviewDecor: boolean,
		StudioPreviewSeconds: number,
	},
	-- Studio-only shortcuts (the Debug request) are refused everywhere else.
	IsStudio: () -> boolean,
}

-- What one player in the shop is holding (the owner, or a co-op partner).
type Hands = { Carrying: Crate?, Rolls: { [number]: Roll } }

type State = {
	Plot: string,
	Owner: Player,
	Hands: { [Player]: Hands }, -- the owner's, and a partner's while they help
	NextRollId: number, -- roll ids are unique across everyone's hands
	Partner: Player?, -- a co-op partner helping in this shop
	HelpingWith: Player?, -- this player is helping in that player's shop (their own shop is put away)
	Crowd: any,
	Counter: { [number]: string? }, -- what each wrap station shows, to redraw only on change
	Rating: number?,
	Hint: string?,
	Pending: { any }, -- orders on the truck, with Due times on deps.Now's clock
	NextStock: number, -- when the stocker moves next
	Run: any, -- the run (Shop/Run); saved as a copy with every edit
	LastTick: number,
	NextRunSave: number, -- when the season clock is next saved
	Announced: { [string]: number }, -- calendar event -> the year it was last announced
	OpenedAt: number, -- when this visit's shop opened (the release bar's timings run from here)
	Holiday: HolidayView,
	Sound: SoundStamp,
	Stopped: boolean,
}

local LOOP_ID = "Shop"

local Loop = {}

function Loop.Create(deps: Deps): Runtime.Definition
	local shared = deps.Shared
	local Floor = shared.Floor
	local Stock = shared.Stock
	local Store = shared.Store
	local Shop = shared.Shop
	local ShopSave = shared.Save
	local Recipes = shared.Recipes
	local Materials = shared.Materials
	local Customers = shared.Customers
	local Rating = shared.Rating
	local Orders = shared.Orders
	local Staff = shared.Staff
	local Run = shared.Run
	local Lines = shared.Lines
	local Year = shared.Year
	local runConfig = Shop.Run
	local staffConfig = Shop.Staff
	local world = deps.World
	local customerConfig = Shop.Customers
	local holiday = deps.Holiday
	local holidayOverride: HolidayView? = nil

	local function readSave(session: Session): any
		return ShopSave.Ensure(table.clone(session:GetSave() or {}))
	end

	-- PurchaseService (from Start); passes are owner-created, with placeholder ids until then.
	local purchases: any = nil
	local function ownsPass(player: Player, key: string): boolean
		local service = purchases
		return service ~= nil and (service:OwnsPass(player, key)) == true
	end
	-- Bucks for a sale: 2x Cash (Config/Offers "DoubleCash", the BIBLE's "2x Bucks") doubles them.
	local function saleBucks(player: Player, amount: number): number
		return if ownsPass(player, "DoubleCash") then amount * 2 else amount
	end
	-- The HUD's store button appears after the shop's first sale (and only while Config/FeatureFlags allows
	-- purchases, which the HUD itself checks).
	local function refreshStore(session: Session)
		world.SetStatus(session.Player, { StoreUnlocked = readSave(session).Served > 0, StoreAllowed = true })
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

	local function wrapStations(save: any): number
		return if save.Upgrades and save.Upgrades.SecondWrapStation then 2 else 1
	end

	local function refreshStaff(session: Session)
		world.ShowStaff(session.Player, table.clone(readSave(session).Staff))
	end

	local function refreshUpgrades(session: Session)
		if world.ShowUpgrades then
			world.ShowUpgrades(session.Player, table.clone(readSave(session).Upgrades))
		end
	end

	local function refreshWarehouses(session: Session, state: State)
		local show = world.ShowWarehouses
		if show then
			show(session.Player, if state.Run.Phase == "Bankrupt" then {} else state.Run.Season.Owned)
		end
	end

	local function refreshHolidayReward(session: Session)
		local show = world.ShowHolidayReward
		if show then
			show(session.Player, readSave(session).HolidayReward)
		end
	end

	local function clearCounters(player: Player, state: State)
		state.Counter = {}
		world.ShowCounter(player, nil, 1)
		world.ShowCounter(player, nil, 2)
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

	local function handsOf(state: State, actor: Player): Hands
		local hands = state.Hands[actor]
		if not hands then
			hands = { Carrying = nil, Rolls = {} }
			state.Hands[actor] = hands
		end
		return hands
	end

	local function packRolls(rolls: { [number]: Roll }, into: { any })
		for _, roll in rolls do
			if roll.Uses > 0 then
				table.insert(into, { Kind = roll.Kind, Material = roll.Material, Uses = roll.Uses })
			end
		end
	end

	-- Keeps what's in hand in the save, so leaving never loses it (Save.ReturnHands returns it next time). A
	-- partner's hands are saved too: their crates and rolls came from this shop.
	local function persistHands(save: any, state: State)
		local own = handsOf(state, state.Owner)
		local carrying = own.Carrying
		save.Carrying = if carrying and carrying.Units > 0
			then { Line = carrying.Line, Units = carrying.Units }
			else nil
		local rolls = {}
		packRolls(own.Rolls, rolls)
		save.Rolls = rolls
		local helpers = { Crates = {}, Rolls = {} }
		for actor, hands in state.Hands do
			if actor ~= state.Owner then
				local crate = hands.Carrying
				if crate and crate.Units > 0 then
					table.insert(helpers.Crates, { Line = crate.Line, Units = crate.Units })
				end
				packRolls(hands.Rolls, helpers.Rolls)
			end
		end
		save.Helpers = helpers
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

	local endPartnership: (Session, State) -> ()

	-- The onboarding funnel (Config/Shop.Funnel): milestones are saved once per player, timed events fire right
	-- when the milestone occurs, and AnalyticsService funnel steps emit only along the contiguous completed prefix
	-- so Roblox never backfills skipped milestones (for example buying a new product with the loan before sale #1).
	local funnelIndex: { [string]: number } = {}
	for index, key in Shop.Funnel.Steps do
		funnelIndex[key] = index
	end
	local function step(session: Session, state: State, key: string)
		local index = funnelIndex[key]
		if not index or readSave(session).Funnel[key] then
			return
		end
		local emitted: { number } = {}
		local ok = edit(session, state, function(save)
			if save.Funnel[key] then
				return false, "Logged"
			end
			save.Funnel[key] = true
			while
				save.FunnelLogged < #Shop.Funnel.Steps
				and save.Funnel[Shop.Funnel.Steps[save.FunnelLogged + 1]]
			do
				save.FunnelLogged += 1
				table.insert(emitted, save.FunnelLogged)
			end
			return true, nil
		end)
		if not ok then
			return
		end
		local player = session.Player
		for _, stepNumber in emitted do
			deps.Analytics:Step(player, stepNumber, Shop.Funnel.Names[stepNumber])
		end
		local timed = (Shop.Funnel.Timed :: any)[key]
		if timed then
			local seconds = math.floor((deps.Now() - state.OpenedAt) * 10 + 0.5) / 10
			deps.Analytics:Event(player, `{timed.Name}Seconds`, seconds)
			deps.Analytics:Event(player, `{timed.Name}{if seconds <= timed.Target then "OnTime" else "Late"}`)
		end
	end

	-- Co-op (docs/BIBLE.md): every live shop by player, so a partner's requests reach the shop they help in and
	-- both screens update together.
	local active: { [Player]: { Session: Session, State: State } } = {}

	-- Publishes this shop's snapshot to its owner and to a partner helping there.
	local function publish(session: Session, state: State)
		session:Publish()
		local partner = state.Partner
		local theirs = if partner then active[partner] else nil
		if theirs then
			theirs.Session:Publish()
		end
	end

	local function cue(viewer: Player, kind: string)
		local entry = active[viewer]
		if entry then
			entry.State.Sound = { Seq = entry.State.Sound.Seq + 1, Kind = kind }
		end
	end

	local function cueShop(state: State, kind: string)
		cue(state.Owner, kind)
		if state.Partner then
			cue(state.Partner, kind)
		end
	end

	local function holidayView(): HolidayView
		local now = holiday.Now()
		local override = holidayOverride
		if override and (not override.Open or now < override.EndsAt) then
			return override
		end
		return { Open = holiday.IsOpen(now), EndsAt = holiday.EndsAt }
	end

	local function refreshHoliday(session: Session, state: State, mounted: boolean?)
		local view = holidayView()
		local previous = state.Holiday
		local changed = view.Open ~= previous.Open or view.EndsAt ~= previous.EndsAt
		if changed then
			state.Holiday = view
		end
		if mounted or (view.Open ~= previous.Open and not holiday.PreviewDecor) then
			world.ShowHoliday(session.Player, view.Open or holiday.PreviewDecor)
		end
		if changed and not mounted then
			publish(session, state)
		end
	end

	-- A toast for everyone working in this shop.
	local function notifyAll(state: State, text: string)
		world.Notify(state.Owner, text)
		if state.Partner then
			world.Notify(state.Partner, text)
		end
	end

	-- The front door's "Help out" prompt is open while a Partner run has room for one.
	local function refreshPartnerDoor(session: Session, state: State)
		local open = state.Run.Mode == "Partner" and state.Run.Phase ~= "Start" and state.Partner == nil
		world.SetPartnerDoor(session.Player, open)
	end

	-- While a player helps in a partner's shop, their requests (computer, run screens) act on that shop.
	local function route(session: Session, state: State): (Session, State)
		local host = if state.HelpingWith then active[state.HelpingWith] else nil
		if host then
			return host.Session, host.State
		end
		return session, state
	end

	-- Customers ------------------------------------------------------------------------------------------

	local function viewOf(customer: any, now: number, stations: number?): CustomerView
		local activeStations = stations or 1
		local atCounter = customer.Spot ~= nil
			and customer.Spot <= activeStations
			and customer.Stage == "Waiting"
			and customer.ReadyAt ~= nil
		local holidayOrder = customer.Holiday == true
		local hasGift = customer.Holding or (holidayOrder and customer.Outcome == nil)
		local carry = if customer.Outcome == "Paid"
			then "Parcel"
			elseif hasGift and not atCounter then "Gift"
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
			Bubble = hasGift and customer.Outcome == nil,
			Outcome = customer.Outcome,
			Golden = customer.Golden == true,
			Holiday = holidayOrder,
			Type = customer.Type,
			Stations = activeStations,
		}
	end

	-- The gifts on the wrap counter belong to the customers standing at each active station (1, and 2 when unlocked).
	local function refreshCounter(session: Session, state: State, now: number)
		local save = readSave(session)
		local stations = wrapStations(save)
		local firstStationChanged = false
		for spot = 1, 2 do
			local head = if spot <= stations then Customers.AtStation(state.Crowd, spot) else nil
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
			if key ~= state.Counter[spot] then
				state.Counter[spot] = key
				firstStationChanged = firstStationChanged or spot == 1
				world.ShowCounter(session.Player, view, spot)
				if head and view then
					world.ShowCustomer(session.Player, viewOf(head, now, stations))
				end
			end
		end
		-- Before the first sale the client's first-sale guide (Shop/Guide) follows the customer at station 1,
		-- which the tick otherwise doesn't publish: send one snapshot when they reach the counter or change.
		if firstStationChanged and save.Served == 0 then
			publish(session, state)
		end
	end

	local function holding(state: State, kind: string, material: string): boolean
		for _, hands in state.Hands do
			for _, roll in hands.Rolls do
				if roll.Kind == kind and roll.Material == material and roll.Uses > 0 then
					return true
				end
			end
		end
		return false
	end

	-- What the first-time player should do next, following the shop's first customer until the first sale.
	local function hintFor(state: State, save: any, now: number): string?
		local served = save.Served
		if served > 0 then
			-- Then the first upgrade (docs/BIBLE.md §4: within 90 seconds).
			local offer = Lines.Next(save.Stock)
			local first = Shop.Lines[1]
			if
				offer
				and first
				and offer.Line == first.Line
				and served < Shop.Tutorial.UpgradeHintUntilSales
			then
				return `Nice! Use the computer in the back to add {nameOf(first.Line)} ({first.Cost} Bucks)`
			end
			return nil
		end
		local head = Customers.Head(state.Crowd)
		if head and head.ReadyAt and now >= head.ReadyAt then
			local paper, ribbon = wordOf(head.Paper), wordOf(head.Ribbon)
			if not head.PaperOn then
				if holding(state, "Paper", head.Paper) then
					return if Shop.AutoPickRoll
						then `Tap Wrap at the counter to put the {paper} paper on`
						else `Hold the {paper} paper and use it on the gift at the counter`
				end
				return `They want {paper} paper and {ribbon} ribbon: grab them from the wrapping wall`
			end
			if holding(state, "Ribbon", head.Ribbon) then
				return if Shop.AutoPickRoll
					then `Now tap Wrap again for the {ribbon} ribbon`
					else `Now hold the {ribbon} ribbon and use it on the gift`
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
		local text = hintFor(state, readSave(session), now)
		if text ~= state.Hint then
			state.Hint = text
			world.Hint(session.Player, text)
		end
	end

	-- Hired staff: the stocker fills a shelf now and then; the wrapper serves a customer left at the counter
	-- (working faster at Station 2 once the SecondWrapStation upgrade is unlocked).
	local function workStaff(session: Session, state: State, now: number)
		local saveRead = readSave(session)
		local hired = saveRead.Staff
		local stations = wrapStations(saveRead)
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
				publish(session, state)
			end
		end
		-- The wrapper works from station 2 / second in line first while the player works station 1.
		local head: any = nil
		local waitSeconds = if stations >= 2
			then staffConfig.Wrapper.StationSeconds
			else staffConfig.Wrapper.Seconds
		if hired.Wrapper then
			for _, spot in { 2, 1 } do
				for _, customer in state.Crowd.Customers do
					local since = if spot <= stations then customer.ReadyAt else customer.QueuedAt
					if
						not head
						and not customer.Holiday
						and customer.Spot == spot
						and customer.Stage == "Waiting"
						and since
						and now - since >= waitSeconds
					then
						head = customer
					end
				end
			end
		end
		if hired.Wrapper and head then
			local paid = 0
			local ok = edit(session, state, function(save)
				if not Staff.TryWrap(save.Stock, head, now, waitSeconds) then
					return false, "CantWrap"
				end
				local price = Customers.Finish(state.Crowd, head, now)
				Rating.Add(save.Reviews, staffConfig.Wrapper.Stars)
				save.Served += 1
				state.Run.Sales += 1
				Year.NoteSale(state.Run.Season, head.Wants, price)
				paid = price + Rating.Tip(price, save.Reviews)
				return true, nil
			end)
			if ok then
				paid = saleBucks(player, paid)
				if paid > 0 then
					session:AwardCoins(paid)
				end
				refreshStore(session)
				world.ShowCustomer(player, viewOf(head, now, stations))
				world.Paid(player, head.Id, paid, staffConfig.Wrapper.Stars)
				deps.Analytics:Event(player, "CustomerServedByStaff", staffConfig.Wrapper.Stars)
				step(session, state, "FirstSale")
				if readSave(session).Served >= 2 then
					step(session, state, "SecondSale")
				end
				refreshCounter(session, state, now)
				refreshRating(session, state)
				cueShop(state, "StaffSale")
				publish(session, state)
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
		local stations = wrapStations(readSave(session))
		for _, customer in moved do
			world.ShowCustomer(player, viewOf(customer, now, stations))
		end
		refreshCounter(session, state, now)
		refreshShelves(session)
		step(session, state, "FirstPaymentDay")
		if summary.Paid then
			notifyAll(state, `Payment Day! You paid the bank {summary.Owed} and kept {summary.After} Bucks`)
			deps.Analytics:Event(player, "PaymentMade", summary.Year)
		else
			refreshWarehouses(session, state)
			world.Notify(player, `Payment Day: the bank wanted {summary.Owed} Bucks. Bankrupt!`)
			deps.Analytics:Event(player, "Bankrupt", summary.Year)
			-- Both partners earn Legacy for the run.
			local partner = state.Partner
			local theirs = if partner then active[partner] else nil
			if partner and theirs then
				theirs.State.Run.Legacy += summary.Legacy
				edit(theirs.Session, theirs.State, function()
					return true, nil
				end)
				world.Notify(partner, `Bankrupt! You both earned {summary.Legacy} Legacy`)
			end
		end
		publish(session, state)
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
			publish(session, state)
		end
	end

	local function tick(session: Session, state: State)
		if state.Stopped or not session:IsActive() or state.HelpingWith then
			return -- a partner's own shop is put away while they help elsewhere
		end
		refreshHoliday(session, state)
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
				notifyAll(state, `Delivery! {table.concat(names, ", ")} at the loading door`)
				refreshDock(session)
				cueShop(state, if state.Holiday.Open then "HolidayDelivery" else "Delivery")
				publish(session, state)
			end
		end
		local view = readSave(session)
		local stations = wrapStations(view)
		-- Busy days on the calendar (Black Friday, Christmas Eve): more customers, announced once a year.
		local date = Run.View(state.Run)
		local pace = 1
		if state.Run.Phase == "Season" then
			for _, event in customerConfig.Events do
				if date.Month == event.Month and date.Day == event.Day then
					pace = event.Pace
					if state.Announced[event.Key] ~= state.Run.Season.Number then
						state.Announced[event.Key] = state.Run.Season.Number
						notifyAll(state, event.Text)
					end
				end
			end
		end
		local hadHolidayOrder = state.Holiday.Open and Customers.HasHolidayOrder(state.Crowd)
		local changes = Customers.Step(
			state.Crowd,
			now,
			view,
			Rating.Stars(view.Reviews),
			deps.Random,
			state.Run.Phase ~= "Season",
			pace * Run.Draw(state.Run),
			stations,
			state.Holiday.Open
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
			world.ShowCustomer(player, viewOf(customer, now, stations))
		end
		for _, customer in changes.Gone do
			world.RemoveCustomer(player, customer.Id)
		end
		for _, customer in changes.WalkedOut do
			deps.Analytics:Event(player, "CustomerWalkedOut", customerConfig.WalkOutStars)
			if customer.Outcome == "Empty" then
				notifyAll(state, `A customer wanted {nameOf(customer.Wants)}, but the shelf was empty`)
			else
				notifyAll(state, "A customer got tired of waiting and left")
			end
		end
		for _, customer in state.Crowd.Customers do
			if customer.QueuedAt and customer.Outcome == nil then
				world.SetPatience(player, customer.Id, Customers.Patience(customer, now))
			end
		end
		local published = false
		if changes.SaveChanged then
			refreshShelves(session)
			-- While the guide beam still teaches restocking (Shop/Guide), a shelf change is sent at once so an
			-- empty shelf's crates light up as it empties, not at the player's next action.
			local served = readSave(session).Served
			if served > 0 and served < Shop.Tutorial.GuideStockUntilSales then
				publish(session, state)
				published = true
			end
		end
		if #changes.WalkedOut > 0 then
			refreshRating(session, state)
		end
		if
			not published
			and (
				#changes.WalkedOut > 0
				or (state.Holiday.Open and not hadHolidayOrder and Customers.HasHolidayOrder(state.Crowd))
			)
		then
			publish(session, state)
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

	local function wrap(session: Session, state: State, payload: any, actor: Player)
		local owner = session.Player
		local hands = handsOf(state, actor)
		local id: any = payload
		local spot = 1
		if type(payload) == "table" then
			id = payload.RollId
			if type(payload.Spot) == "number" then
				spot = math.floor(payload.Spot)
			end
		end
		local stations = wrapStations(readSave(session))
		if spot < 1 or spot > stations then
			return
		end
		local roll = if type(id) == "number" then hands.Rolls[id] else nil
		-- The counter's prompt (or nothing held out) uses the roll in hand this station's customer needs next,
		-- whatever is equipped; clicking with a roll (a tool) always uses that roll.
		local fromPrompt = type(payload) == "table" and payload.Prompt == true
		if Shop.AutoPickRoll and (id == nil or fromPrompt) then
			local customer = Customers.AtStation(state.Crowd, spot)
			if customer then
				local kind = if customer.PaperOn then "Ribbon" else "Paper"
				local material = if customer.PaperOn then customer.Ribbon else customer.Paper
				local need = if kind == "Paper" then Customers.PaperUses(customer.Wants) else 1
				local best: number? = nil
				for rollId, held in hands.Rolls do
					if
						held.Kind == kind
						and held.Material == material
						and held.Uses >= need
						and (best == nil or rollId < best)
					then
						best = rollId
					end
				end
				if best then
					id = best
					roll = hands.Rolls[best]
				elseif not roll then
					world.Notify(
						actor,
						`They want {wordOf(material)} {string.lower(kind)}: grab it from the wrapping wall`
					)
					return
				end
			end
		end
		if not roll then
			world.Notify(actor, "Hold a paper roll or ribbon spool from your hotbar, then use it on the gift")
			return
		end
		local now = deps.Now()
		local result, customer = Customers.Wrap(state.Crowd, now, roll, spot)
		if result == "WrongPaper" or result == "WrongRibbon" then
			local want = if result == "WrongPaper"
				then `{wordOf(customer.Paper)} paper`
				else `{wordOf(customer.Ribbon)} ribbon`
			world.Wrong(owner, customer.Id)
			world.Notify(actor, `They asked for {want}`)
			cue(actor, "Wrong")
			publish(session, state)
			return
		elseif result == "RollShort" then
			local word = if roll.Kind == "Paper" then "paper" else "ribbon"
			world.Notify(actor, `Not enough {word} left on this one: grab a fresh one`)
			return
		elseif result ~= "Paper" and result ~= "Done" then
			world.Notify(actor, WRAP_NOTICES[result] or "That didn't work")
			return
		end

		local paid, stars = 0, 0
		local holidayOrder = customer.Holiday == true
		if result == "Done" then
			local price, review = Customers.Finish(state.Crowd, customer, now)
			stars = review
			local multiplier = if holidayOrder then saleBucks(owner, 1) else 1
			local sold = edit(session, state, function(save, draft)
				if holidayOrder and save.HolidayReward then
					return false, "AlreadyEarned"
				end
				Rating.Add(save.Reviews, review)
				save.Served += 1
				state.Run.Sales += 1
				Year.NoteSale(state.Run.Season, customer.Wants, price)
				paid = price + Rating.Tip(price, save.Reviews)
				if holidayOrder then
					save.HolidayReward = true
					paid *= multiplier
					draft.Coins += paid
				end
				return true, nil
			end)
			if not sold then
				return
			end
			if holidayOrder then
				refreshHolidayReward(session)
				notifyAll(state, "Sleigh display and Holiday Bell earned!")
			else
				-- Shared Bucks: a co-op shop's sales go to the owner's run (doubled by the owner's 2x Cash).
				paid = saleBucks(owner, paid)
				if paid > 0 then
					session:AwardCoins(paid)
				end
			end
			refreshStore(session)
		else
			edit(session, state, function()
				return true, nil
			end)
		end

		world.UpdateRoll(owner, id, roll.Uses, actor)
		if roll.Uses < 1 then
			hands.Rolls[id] = nil
		end
		world.ShowCustomer(owner, viewOf(customer, now, stations))
		if result == "Done" then
			world.Paid(owner, customer.Id, paid, stars)
			deps.Analytics:Event(actor, "CustomerServed", stars)
			refreshRating(session, state)
			cueShop(state, if holidayOrder then "HolidaySale" else "Sale")
		else
			cue(actor, "Paper")
		end
		step(session, state, "FirstPaper")
		if result == "Done" then
			step(session, state, "FirstSale")
			if readSave(session).Served >= 2 then
				step(session, state, "SecondSale")
			end
		end
		refreshCounter(session, state, now)
		refreshHint(session, state, now)
		publish(session, state)
	end

	-- Stock and supplies ---------------------------------------------------------------------------------

	local function takeCrate(session: Session, state: State, line: string, actor: Player)
		local hands = handsOf(state, actor)
		if hands.Carrying then
			world.Notify(actor, "Your hands are full: stock a shelf or put the crate back first")
			return
		end
		local ok = edit(session, state, function(save)
			local crate = Floor.TakeCrate(save.Stock, line)
			if not crate then
				return false, "NoCrate"
			end
			hands.Carrying = crate
			return true, nil
		end)
		if ok then
			world.ShowCarry(session.Player, hands.Carrying, actor)
			refreshBackroom(session)
			publish(session, state)
		end
	end

	local REASONS = {
		OtherLine = "This shelf holds something else",
		OnAnotherShelf = "That gift already has its own shelf",
		ShelfFull = "This shelf is full",
	}

	local function stockShelf(session: Session, state: State, slot: number, actor: Player)
		local hands = handsOf(state, actor)
		local crate = hands.Carrying
		if not crate then
			world.Notify(actor, "Grab a crate from the backroom first")
			return
		end
		local moved, why = 0, nil
		local ok = edit(session, state, function(save)
			moved, why = Floor.StockShelf(save.Stock, save.Shelves, slot, crate)
			if moved < 1 then
				return false, why
			end
			if crate.Units < 1 then
				hands.Carrying = nil
			end
			return true, nil
		end)
		if not ok then
			world.Notify(actor, REASONS[why or ""] or "That didn't work")
			return
		end
		world.ShowCarry(session.Player, hands.Carrying, actor)
		refreshShelves(session)
		deps.Analytics:Event(actor, "ShelfStocked", moved)
		step(session, state, "FirstStock")
		publish(session, state)
	end

	local function returnCrate(session: Session, state: State, actor: Player)
		local hands = handsOf(state, actor)
		local crate = hands.Carrying
		if not crate then
			return
		end
		local ok = edit(session, state, function(save)
			Floor.ReturnCrate(save.Stock, crate)
			hands.Carrying = nil
			return true, nil
		end)
		if ok then
			world.ShowCarry(session.Player, nil, actor)
			refreshBackroom(session)
			publish(session, state)
		end
	end

	local function grabRoll(session: Session, state: State, kind: string, material: string, actor: Player)
		local hands = handsOf(state, actor)
		local roll: Roll? = nil
		local id = 0
		local ok = edit(session, state, function(save)
			local size = Shop.UsesPerRoll + (if Run.Has(state.Run, "Rolls") then runConfig.RollBonus else 0)
			roll = Floor.GrabRoll(save.Stock, kind, material, size)
			if not roll then
				return false, "OutOfSupply"
			end
			state.NextRollId += 1
			id = state.NextRollId
			hands.Rolls[id] = roll :: Roll
			return true, nil
		end)
		local grabbed = roll
		if not ok or not grabbed then
			local word = if kind == "Paper" then "paper" else "ribbon"
			world.Notify(actor, `Out of {word}! Order more at the computer`)
			return
		end
		world.GiveRoll(session.Player, id, grabbed, actor)
		step(session, state, "FirstRoll")
		refreshHint(session, state, deps.Now())
		publish(session, state)
	end

	local ORDER_NOTICES: { [string]: string } = {
		TooMany = "The truck's full: wait for a delivery first",
		Unknown = "The supplier doesn't sell that",
	}

	local function placeOrder(session: Session, state: State, line: string, actor: Player)
		local player = actor
		local save = readSave(session)
		local base = Orders.Cost(line)
		local cost = if base then Year.CrateCost(state.Run.Season, base) else nil -- the bulk deal, once bought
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
		step(session, state, "FirstOrder")
		world.Notify(player, `Ordered {nameOf(line)}: the truck's on its way`)
		publish(session, state)
	end

	local function paymentGuardBlocks(state: State, balance: number, cost: number): boolean
		local run = state.Run
		if run.Phase ~= "Season" or not Year.TaxWarning(run.Season.Elapsed) then
			return false
		end
		return balance - cost < Run.Owed(run)
	end

	local function hire(session: Session, state: State, role: string, actor: Player)
		local player = actor
		local cost = Staff.Cost(role)
		local entry = (staffConfig :: any)[role]
		if not cost or not entry then
			return
		end
		local why: string? = nil
		local ok = edit(session, state, function(save, draft)
			if save.Staff[role] then
				why = "Hired"
				return false, why
			end
			if draft.Coins < cost then
				why = "Coins"
				return false, why
			end
			if paymentGuardBlocks(state, draft.Coins, cost) then
				why = "SaveForPaymentDay"
				return false, why
			end
			local hired, reason = Staff.Hire(save.Staff, role)
			if not hired then
				why = reason
				return false, reason
			end
			draft.Coins -= cost
			return true, nil
		end)
		if not ok then
			if why == "Hired" then
				world.Notify(player, `You already have a {string.lower(entry.Name)}`)
			elseif why == "Coins" then
				world.Notify(player, `Not enough Bucks: hiring costs {cost}`)
			elseif why == "SaveForPaymentDay" then
				world.Notify(player, `Save {Run.Owed(state.Run)} Bucks for Payment Day first`)
			end
			return
		end
		deps.Analytics:Event(player, "StaffHired", cost)
		refreshStaff(session)
		world.Notify(player, `Hired a {string.lower(entry.Name)}!`)
		publish(session, state)
	end

	-- A new product line from the computer: paid, then stocked on the first empty shelf.
	local function addLine(session: Session, state: State, line: string, actor: Player)
		local offer = Lines.Next(readSave(session).Stock)
		if not offer or offer.Line ~= line then
			world.Notify(actor, "That isn't on offer right now")
			return
		end
		local slot: number? = nil
		local why: string? = nil
		local ok = edit(session, state, function(save, draft)
			local currentOffer = Lines.Next(save.Stock)
			if not currentOffer or currentOffer.Line ~= line then
				why = "NotNext"
				return false, why
			end
			if draft.Coins < currentOffer.Cost then
				why = "Coins"
				return false, why
			end
			if paymentGuardBlocks(state, draft.Coins, currentOffer.Cost) then
				why = "SaveForPaymentDay"
				return false, why
			end
			local added, reason, at = Lines.Add(save.Stock, save.Shelves, line)
			if not added then
				why = reason
				return false, reason
			end
			draft.Coins -= currentOffer.Cost
			slot = at
			return true, nil
		end)
		if not ok then
			if why == "NotNext" then
				world.Notify(actor, "That isn't on offer right now")
			elseif why == "Coins" then
				world.Notify(actor, `Not enough Bucks: {nameOf(line)} costs {offer.Cost}`)
			elseif why == "SaveForPaymentDay" then
				world.Notify(actor, `Save {Run.Owed(state.Run)} Bucks for Payment Day first`)
			elseif why == "NoShelf" then
				world.Notify(actor, "Every shelf is taken")
			else
				world.Notify(actor, "That didn't work")
			end
			return
		end
		refreshShelves(session)
		refreshBackroom(session)
		deps.Analytics:Event(actor, "LineAdded", offer.Cost)
		step(session, state, "FirstProduct")
		notifyAll(state, `{nameOf(line)} are on shelf {slot}! Customers will start asking for them`)
		refreshHint(session, state, deps.Now())
		cueShop(state, "Product")
		publish(session, state)
	end

	-- In-season shop upgrades (such as SecondWrapStation) bought at the computer, guarded by Payment Day warning.
	local function buyShopUpgrade(session: Session, state: State, key: string, actor: Player)
		if state.Run.Phase ~= "Season" then
			world.Notify(actor, "Open a season before buying shop upgrades")
			return
		end
		local entry = (Shop.Upgrades :: any)[key]
		if type(entry) ~= "table" or type(entry.Cost) ~= "number" then
			return
		end
		local cost: number = entry.Cost
		local why: string? = nil
		local ok = edit(session, state, function(save, draft)
			if save.Upgrades[key] then
				why = "Owned"
				return false, why
			end
			if draft.Coins < cost then
				why = "Coins"
				return false, why
			end
			if paymentGuardBlocks(state, draft.Coins, cost) then
				why = "SaveForPaymentDay"
				return false, why
			end
			draft.Coins -= cost
			save.Upgrades[key] = true
			return true, nil
		end)
		if not ok then
			if why == "Owned" then
				world.Notify(actor, `You already have {string.lower(entry.Name)}`)
			elseif why == "Coins" then
				world.Notify(actor, `Not enough Bucks: {entry.Name} costs {cost}`)
			elseif why == "SaveForPaymentDay" then
				world.Notify(actor, `Save {Run.Owed(state.Run)} Bucks for Payment Day first`)
			end
			return
		end
		deps.Analytics:Event(actor, "ShopUpgradeBought", cost)
		refreshUpgrades(session)
		if key == "SecondWrapStation" then
			refreshCounter(session, state, deps.Now())
			notifyAll(state, `{entry.Name} opened! Two customers can wrap side-by-side`)
		else
			notifyAll(state, `{entry.Name} added to your shop`)
		end
		cueShop(state, "Upgrade")
		publish(session, state)
	end

	local function takeDock(session: Session, state: State, slot: number, actor: Player)
		local hands = handsOf(state, actor)
		if hands.Carrying then
			world.Notify(actor, "Your hands are full: stock a shelf or put the crate back first")
			return
		end
		local ok = edit(session, state, function(save)
			local crate = Orders.TakeFromDock(save.Dock, slot)
			if not crate then
				return false, "NoCrate"
			end
			hands.Carrying = crate
			return true, nil
		end)
		if ok then
			world.ShowCarry(session.Player, hands.Carrying, actor)
			refreshDock(session)
			publish(session, state)
		end
	end

	-- The run's requests (the start screen, the off-season and bankruptcy screens).
	local RUN_NOTICES: { [string]: string } = {
		Running = "Your business is already open",
		Mode = "Start Solo or with a Partner",
		Unknown = "That unlock doesn't exist",
		Owned = "You already have that",
		Legacy = "Not enough Legacy yet",
		Limit = "The bank won't lend more this season",
		NotNext = "That isn't on offer right now",
	}

	local function startRun(session: Session, state: State, mode: any, actor: Player)
		local player = session.Player
		if state.Run.Phase == "Bankrupt" and mode == "Solo" and state.Partner ~= nil then
			-- Returning to Solo cleanly sends any co-op partner back to their own shop before resetting stock.
			endPartnership(session, state)
		end
		local loan, fresh, why = 0, false, nil
		local oldHands = state.Hands
		local oldCustomerIds: { number } = {}
		for _, customer in state.Crowd.Customers do
			table.insert(oldCustomerIds, customer.Id)
		end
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
				state.Hands = {}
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
			world.Notify(actor, RUN_NOTICES[why or ""] or "That didn't work")
			return
		end
		if fresh then
			for holder, hands in oldHands do
				world.ShowCarry(player, nil, holder)
				for id in hands.Rolls do
					world.UpdateRoll(player, id, 0, holder)
				end
			end
			for _, id in oldCustomerIds do
				world.RemoveCustomer(player, id)
			end
			table.clear(state.Announced)
			clearCounters(player, state)
			refreshShelves(session)
			refreshBackroom(session)
			refreshDock(session)
			refreshRating(session, state)
			refreshUpgrades(session)
		end
		refreshStaff(session)
		state.Crowd.NextArrival = deps.Now()
		state.LastTick = deps.Now()
		notifyAll(state, `The bank lent you {loan} Bucks. Pay back {Run.Owed(state.Run)} by Payment Day`)
		if Shop.Funnel.TimeFromRunStart then
			state.OpenedAt = deps.Now()
		end
		deps.Analytics:Event(player, "RunStarted", state.Run.Runs)
		step(session, state, "RunStarted")
		refreshPartnerDoor(session, state)
		publish(session, state)
	end

	-- The credit line: the bank lends a step now, repaid with interest on Payment Day.
	local function borrow(session: Session, state: State, actor: Player)
		local lent, why = 0, nil
		local ok = edit(session, state, function(_save, draft)
			local run = Run.Ensure(state.Run)
			local amount, reason = Run.Borrow(run)
			if not amount then
				why = reason
				return false, reason
			end
			draft.Coins += amount
			lent = amount
			state.Run = run
			return true, nil
		end)
		if not ok then
			world.Notify(actor, RUN_NOTICES[why or ""] or "That didn't work")
			return
		end
		deps.Analytics:Event(actor, "CreditDrawn", lent)
		notifyAll(state, `The bank lent {lent} Bucks. Payment Day now owes {Run.Owed(state.Run)}`)
		publish(session, state)
	end

	local function changeRun(
		session: Session,
		state: State,
		change: (run: any) -> (boolean, string?),
		actor: Player?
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
			world.Notify(actor or session.Player, RUN_NOTICES[why] or "That didn't work")
		end
		if ok then
			publish(session, state)
		end
		return ok
	end

	-- The daily streak (Config/Shop.Streak): the first visit of the day pays Legacy, kept with the run.
	local Streak = shared.Streak
	local function claimStreak(session: Session, state: State)
		local config = Shop.Streak
		if not config or not config.Enabled or not Streak then
			return
		end
		local today = Streak.DayOf(holiday.Now(), config.DayOffsetHours)
		local reward, count = 0, 0
		changeRun(session, state, function(run)
			reward = Streak.Claim(run.Streak, today, config.Rewards)
			if reward <= 0 then
				return false, nil
			end
			run.Legacy += reward
			count = run.Streak.Count
			return true, nil
		end)
		if reward > 0 then
			world.Notify(session.Player, `Day {count} streak: +{reward} Legacy for coming back`)
			deps.Analytics:Event(session.Player, "StreakClaimed", count)
		end
	end

	-- The free Christmas present (Config/Shop.ChristmasGift): a visit on the day pays Legacy once a year.
	local function claimChristmasGift(session: Session, state: State)
		local config = Shop.ChristmasGift
		if not config or not config.Enabled or not Streak or not Shop.Streak then
			return
		end
		local month, day, year = Streak.DateOf(holiday.Now(), Shop.Streak.DayOffsetHours)
		if month ~= config.Month or day ~= config.Day then
			return
		end
		local given = false
		changeRun(session, state, function(run)
			if run.GiftYear >= year then
				return false, nil
			end
			run.GiftYear = year
			run.Legacy += config.Legacy
			given = true
			return true, nil
		end)
		if given then
			world.Notify(
				session.Player,
				`Merry Christmas! A present from Holly Lane: +{config.Legacy} Legacy`
			)
			deps.Analytics:Event(session.Player, "ChristmasGift", year)
		end
	end

	-- Co-op ---------------------------------------------------------------------------------------------

	-- Defined below; remount binds prompts to it.
	local interact: (session: Session, state: State, action: string, payload: any, actor: Player) -> ()

	-- Puts whatever this player holds in this shop back: the crate to the backroom, rolls to the wrapping
	-- supply. Returns their tool ids so the world can take the tools away.
	local function putAway(session: Session, state: State, holder: Player)
		local hands = state.Hands[holder]
		if not hands then
			return
		end
		local ok = edit(session, state, function(save)
			if hands.Carrying then
				Floor.ReturnCrate(save.Stock, hands.Carrying)
			end
			for _, roll in hands.Rolls do
				local supply = (Shop.RollSupply :: any)[roll.Kind]
				if supply and save.Stock[supply] then
					save.Stock[supply].Backroom += roll.Uses
				end
			end
			state.Hands[holder] = nil
			return true, nil
		end)
		if ok then
			world.ShowCarry(session.Player, nil, holder)
			for id in hands.Rolls do
				world.UpdateRoll(session.Player, id, 0, holder)
			end
			refreshBackroom(session)
		end
	end

	-- Builds a player's own shop again (after helping elsewhere) and binds its prompts.
	local function remount(session: Session, state: State)
		local player = session.Player
		state.Plot = world.Mount(player)
		refreshHoliday(session, state, true)
		state.Rating = nil
		clearCounters(player, state)
		state.Hint = nil
		refreshShelves(session)
		refreshBackroom(session)
		refreshDock(session)
		refreshRating(session, state)
		refreshStaff(session)
		refreshUpgrades(session)
		refreshWarehouses(session, state)
		refreshHolidayReward(session)
		world.Bind(player, function(action, payload, actor)
			interact(session, state, action, payload, actor or player)
		end)
		state.Crowd.NextArrival = deps.Now()
		state.LastTick = deps.Now()
		refreshPartnerDoor(session, state)
	end

	-- A friend joins this shop as a partner: their own shop is put away while they help.
	local function joinAsPartner(session: Session, state: State, joiner: Player)
		local owner = session.Player
		local theirs = active[joiner]
		if joiner == owner or not theirs then
			return
		end
		if state.Run.Mode ~= "Partner" or state.Partner or state.Run.Phase == "Start" then
			world.Notify(joiner, "This shop isn't looking for a partner")
			return
		end
		if theirs.State.Partner or theirs.State.HelpingWith then
			world.Notify(joiner, "You're already working with someone")
			return
		end
		-- Their own shop closes while they're away: their customers leave and their hands are emptied.
		local ownState = theirs.State
		putAway(theirs.Session, ownState, joiner)
		edit(theirs.Session, ownState, function(save)
			Customers.Close(ownState.Crowd, deps.Now(), save)
			return true, nil
		end)
		ownState.Crowd = Customers.New(deps.Now(), false)
		ownState.HelpingWith = owner
		world.Unmount(joiner)
		state.Partner = joiner
		world.AddPartner(owner, joiner)
		refreshPartnerDoor(session, state)
		notifyAll(state, `{joiner.DisplayName} is helping in {owner.DisplayName}'s shop!`)
		deps.Analytics:Event(owner, "PartnerJoined", state.Run.Season.Number)
		publish(session, state)
	end

	-- The partnership ends (the partner goes back, or either player leaves): the partner's hands go back into
	-- this shop's stock, and the partner gets their own shop back if they're still here.
	function endPartnership(session: Session, state: State)
		local partner = state.Partner
		if not partner then
			return
		end
		if session:IsActive() then
			putAway(session, state, partner)
		end
		state.Hands[partner] = nil
		state.Partner = nil
		world.RemovePartner(session.Player, partner)
		local theirs = active[partner]
		if theirs then
			theirs.State.HelpingWith = nil
			if theirs.Session:IsActive() and not theirs.State.Stopped then
				remount(theirs.Session, theirs.State)
				world.Notify(partner, "You're back in your own shop")
				theirs.Session:Publish()
			end
		end
		if session:IsActive() and not state.Stopped then
			world.Notify(session.Player, `{partner.DisplayName} went back to their own shop`)
			refreshPartnerDoor(session, state)
			session:Publish()
		end
	end

	-- Studio-only test shortcuts.
	local function debugCommand(
		session: Session,
		state: State,
		command: string,
		amount: number?,
		actor: Player
	)
		local seasonSeconds = Store.Year.SeasonSeconds
		if command == "AddBucks" then
			edit(session, state, function(_save, draft)
				draft.Coins += amount or 1000
				return true, nil
			end)
		elseif command == "SkipDays" or command == "PaymentDay" then
			if state.Run.Phase ~= "Season" then
				world.Notify(actor, "Start a season first")
				return
			end
			local days = if command == "PaymentDay" then Store.Year.SeasonDays else amount or 7
			local reached = Run.Advance(state.Run, days * seasonSeconds / Store.Year.SeasonDays)
			if reached then
				paymentDay(session, state, deps.Now())
				return
			end
			edit(session, state, function()
				return true, nil
			end)
		elseif command == "FillStock" then
			edit(session, state, function(save)
				for _, line in Stock.Carried(save.Stock) do
					local entry = save.Stock[line]
					if Stock.Kind(line) == "Gift" then
						entry.Shelf = Store.ShelfCapacity
						entry.Backroom += Store.CrateSize * 2
					else
						entry.Backroom += Shop.Orders.SupplyUnits
					end
				end
				return true, nil
			end)
			refreshShelves(session)
			refreshBackroom(session)
		elseif command == "OpenHoliday" or command == "CloseHoliday" then
			local opening = command == "OpenHoliday"
			holidayOverride = {
				Open = opening,
				EndsAt = if opening then holiday.Now() + holiday.StudioPreviewSeconds else holiday.EndsAt,
			}
			for _, entry in active do
				if not entry.State.HelpingWith and not entry.State.Stopped and entry.Session:IsActive() then
					refreshHoliday(entry.Session, entry.State)
				end
			end
			world.Notify(actor, `Debug: {command} done`)
			return
		elseif command == "ReplayReveal" then
			local replay = world.ReplayReveal
			if replay and replay(session.Player) then
				world.Notify(actor, `Debug: {command} done`)
			end
			return
		elseif command == "ResetShop" then
			-- A brand-new player: an empty save, the start screen, nothing in hand.
			if state.Partner ~= nil then
				endPartnership(session, state)
			end
			for holder, hands in state.Hands do
				world.ShowCarry(session.Player, nil, holder)
				for id in hands.Rolls do
					world.UpdateRoll(session.Player, id, 0, holder)
				end
			end
			state.Hands = {}
			state.Pending = {}
			for _, customer in state.Crowd.Customers do
				world.RemoveCustomer(session.Player, customer.Id)
			end
			table.clear(state.Announced)
			state.Crowd = Customers.New(deps.Now(), true)
			state.Run = Run.New()
			clearCounters(session.Player, state)
			edit(session, state, function(save)
				for key in save do
					save[key] = nil
				end
				ShopSave.Ensure(save)
				return true, nil
			end)
			refreshShelves(session)
			refreshBackroom(session)
			refreshDock(session)
			refreshStaff(session)
			refreshUpgrades(session)
			refreshWarehouses(session, state)
			refreshHolidayReward(session)
			state.Rating = nil
			refreshRating(session, state)
			refreshPartnerDoor(session, state)
		else
			world.Notify(actor, `Unknown debug command {command}`)
			return
		end
		world.Notify(actor, `Debug: {command} done`)
		publish(session, state)
	end

	function interact(session: Session, state: State, action: string, payload: any, actor: Player)
		if not session:IsActive() or state.Stopped then
			return
		end
		local member = actor == session.Player or actor == state.Partner
		if action == "JoinAsPartner" then
			joinAsPartner(session, state, actor)
			return
		elseif not member then
			return
		end
		if action == "TakeCrate" and type(payload) == "string" and Stock.IsLine(payload) then
			takeCrate(session, state, payload, actor)
		elseif action == "StockShelf" and type(payload) == "number" then
			stockShelf(session, state, payload, actor)
		elseif action == "ReturnCrate" then
			returnCrate(session, state, actor)
		elseif action == "GrabRoll" and type(payload) == "table" then
			local kind, material = payload.Kind, payload.Material
			if type(kind) == "string" and type(material) == "string" and Materials.ByKey[material] then
				grabRoll(session, state, kind, material, actor)
			end
		elseif action == "Wrap" then
			wrap(session, state, payload, actor)
		elseif action == "TakeDock" and type(payload) == "number" then
			takeDock(session, state, payload, actor)
		elseif action == "Computer" then
			world.OpenComputer(actor)
		elseif action == "LeavePartner" and actor == state.Partner then
			endPartnership(session, state)
		end
	end

	local function snapshot(session: Session, state: State, viewer: Player): Runtime.Snapshot
		local hands: Hands = state.Hands[viewer] or { Carrying = nil, Rolls = {} }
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
		for id, roll in hands.Rolls do
			table.insert(rolls, { Id = id, Kind = roll.Kind, Material = roll.Material, Uses = roll.Uses })
		end
		table.sort(rolls, function(a, b)
			return a.Id < b.Id
		end)
		local shelves = {}
		for slot = 1, Shop.ShelfSlots do
			shelves[slot] = save.Shelves[slot] or false
		end
		local offer = Lines.Next(save.Stock)
		local nextLine = if offer
			then { Line = offer.Line, Name = nameOf(offer.Line), Cost = offer.Cost }
			else nil
		local staff = {}
		for _, role in staffConfig.Roles do
			local entry = (staffConfig :: any)[role]
			table.insert(
				staff,
				{ Role = role, Name = entry.Name, Cost = entry.Cost, Hired = save.Staff[role] == true }
			)
		end
		local upgrades = {}
		for _, key in Shop.Upgrades.Order do
			local entry = (Shop.Upgrades :: any)[key]
			if type(entry) == "table" then
				table.insert(upgrades, {
					Key = key,
					Name = entry.Name,
					Description = entry.Description,
					Cost = entry.Cost,
					Owned = save.Upgrades[key] == true,
				})
			end
		end
		local stations = wrapStations(save)
		local catalog = {}
		for _, item in Orders.Catalog(save.Stock) do
			local entry = save.Stock[item.Line]
			table.insert(catalog, {
				Line = item.Line,
				Name = nameOf(item.Line),
				Kind = item.Kind,
				Units = item.Units,
				Cost = Year.CrateCost(state.Run.Season, item.Cost),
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
			table.insert(customers, viewOf(customer, now, stations))
		end
		return {
			Plot = state.Plot,
			Lines = lines,
			Shelves = shelves,
			Carrying = hands.Carrying,
			Partner = if state.Partner then state.Partner.DisplayName else nil,
			Rolls = rolls,
			Rating = Rating.Average(save.Reviews),
			Served = save.Served,
			Stations = stations,
			Customers = customers,
			Catalog = catalog,
			Pending = pending,
			Dock = #save.Dock,
			MaxPending = Shop.Orders.MaxPending,
			Staff = staff,
			Upgrades = upgrades,
			Run = Run.View(state.Run),
			NextLine = nextLine,
			Holiday = {
				Open = state.Holiday.Open,
				EndsAt = state.Holiday.EndsAt,
				LimitedName = if state.Holiday.Open and Customers.HasHolidayOrder(state.Crowd)
					then nameOf("SleighParcel")
					else nil,
				Reward = save.HolidayReward,
			},
		}
	end

	local definition: Runtime.Definition = {
		Id = LOOP_ID,
		Start = function(systems)
			purchases = systems.PurchaseService
		end,
		Stop = function()
			purchases = nil
			holidayOverride = nil
		end,
		CreateState = function(session: Session)
			local player = session.Player
			local plot = world.Mount(player)
			-- Opening store on the first visit; anything left in hand last time goes back to the backroom.
			local served = 0
			local pending = {}
			local run: any = nil
			local now = deps.Now()
			local returning = false
			session:Update(function(_draft, rawSave)
				returning = rawSave.Opened == true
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
				Owner = player,
				Hands = {},
				NextRollId = 0,
				Partner = nil,
				HelpingWith = nil,
				Crowd = Customers.New(now, served == 0),
				Counter = {},
				Rating = nil,
				Hint = nil,
				Pending = pending,
				NextStock = now + staffConfig.Stocker.Seconds,
				Run = run or Run.New(),
				LastTick = now,
				NextRunSave = now + runConfig.SaveSeconds,
				Announced = {},
				OpenedAt = now,
				Holiday = holidayView(),
				Sound = { Seq = 0 },
				Stopped = false,
			}
			refreshHoliday(session, state, true)
			refreshShelves(session)
			refreshBackroom(session)
			refreshDock(session)
			refreshRating(session, state)
			refreshStaff(session)
			refreshUpgrades(session)
			refreshWarehouses(session, state)
			refreshHolidayReward(session)
			refreshStore(session)
			world.Bind(player, function(action, payload, actor)
				interact(session, state, action, payload, actor or player)
			end)
			active[player] = { Session = session, State = state }
			refreshPartnerDoor(session, state)
			step(session, state, "ShopOpened")
			claimStreak(session, state)
			claimChristmasGift(session, state)
			if returning then
				deps.Analytics:Event(player, "PlayerRejoined")
			end
			startTicking(session, state)
			return state
		end,
		DestroyState = function(session: Session, state: State)
			local player = session.Player
			-- A partnership ends with either player leaving (the partner's hands return to the shop's stock).
			if state.Partner then
				endPartnership(session, state)
			end
			local host = if state.HelpingWith then active[state.HelpingWith] else nil
			state.Stopped = true
			if host then
				endPartnership(host.Session, host.State)
			end
			active[player] = nil
			world.Unmount(player)
		end,
		-- A partner sees the shop they're helping in (its stock, its run), plus who they're helping.
		GetSnapshot = function(session: Session, state: State): Runtime.Snapshot
			local host = if state.HelpingWith then active[state.HelpingWith] else nil
			local view = if host
				then snapshot(host.Session, host.State, session.Player)
				else snapshot(session, state, session.Player)
			view.Helping = if host then host.Session.Player.DisplayName else nil
			-- This sequence follows the viewer, including when they switch between their shop and a friend's.
			view.Sound = state.Sound
			return view
		end,
		-- The computer screen (ShopController) orders through the loop's request channel.
		Requests = {
			Order = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "string" and Stock.IsLine(payload), payload
				end,
				Handle = function(session: Session, state: State, line: string)
					local shop, shopState = route(session, state)
					if not shopState.Stopped then
						placeOrder(shop, shopState, line, session.Player)
					end
				end,
			},
			Hire = {
				Validate = function(payload: unknown): (boolean, any)
					return Staff.IsRole(payload), payload
				end,
				Handle = function(session: Session, state: State, role: string)
					local shop, shopState = route(session, state)
					if not shopState.Stopped then
						hire(shop, shopState, role, session.Player)
					end
				end,
			},
			BuyShopUpgrade = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "string" and table.find(Shop.Upgrades.Order, payload) ~= nil,
						payload
				end,
				Handle = function(session: Session, state: State, key: string)
					local shop, shopState = route(session, state)
					if not shopState.Stopped then
						buyShopUpgrade(shop, shopState, key, session.Player)
					end
				end,
			},
			Borrow = {
				Validate = function(_payload: unknown): (boolean, any)
					return true, nil
				end,
				Handle = function(session: Session, state: State)
					local shop, shopState = route(session, state)
					if not shopState.Stopped then
						borrow(shop, shopState, session.Player)
					end
				end,
			},
			AddLine = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "string" and Stock.Kind(payload) == "Gift", payload
				end,
				Handle = function(session: Session, state: State, line: string)
					local shop, shopState = route(session, state)
					if not shopState.Stopped then
						addLine(shop, shopState, line, session.Player)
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
					local shop, shopState = route(session, state)
					if not shopState.Stopped then
						startRun(shop, shopState, mode, session.Player)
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
					local shop, shopState = route(session, state)
					if shopState.Stopped then
						return
					end
					-- The season opens: the warehouses make their lines (at their own cost, as far as the
					-- Bucks go) and the supply machine its supplies, then year N+1 begins.
					local made: { [string]: number } = {}
					local spent = 0
					local opened = edit(shop, shopState, function(save)
						local run = Run.Ensure(shopState.Run)
						if run.Phase ~= "OffSeason" then
							return false, "Running"
						end
						-- Made in full and billed on Payment Day (Run.Bill), so the season starts with cash for stock.
						spent, made = Year.OpenSeason(run.Season, save.Stock, math.huge)
						Run.OpenSeason(run)
						run.Bill += spent
						shopState.Run = run
						return true, nil
					end)
					if opened then
						shopState.Crowd.NextArrival = deps.Now()
						shopState.LastTick = deps.Now()
						local goods = {}
						for line, units in made do
							table.insert(goods, `{units} {nameOf(line)}`)
						end
						table.sort(goods)
						if #goods > 0 then
							notifyAll(
								shopState,
								`Made over the year: {table.concat(goods, ", ")} ({spent} on Payment Day's bill)`
							)
						end
						refreshShelves(shop)
						refreshBackroom(shop)
						notifyAll(
							shopState,
							`Year {shopState.Run.Season.Number}: pay the bank {Run.Owed(shopState.Run)} by Payment Day`
						)
						publish(shop, shopState)
					end
				end,
			},
			-- Studio-only shortcuts for testing (docs/PLAYTEST.md): { Command, Amount? }.
			Debug = {
				Validate = function(payload: unknown): (boolean, any)
					local raw = if type(payload) == "table" then payload :: any else nil
					if not raw or type(raw.Command) ~= "string" then
						return false, nil
					end
					local amount = raw.Amount
					if amount ~= nil and (type(amount) ~= "number" or amount < 0 or amount % 1 ~= 0) then
						return false, nil
					end
					return true, { Command = raw.Command, Amount = amount }
				end,
				Handle = function(session: Session, state: State, request: any)
					if not deps.IsStudio() then
						return
					end
					local shop, shopState = route(session, state)
					debugCommand(shop, shopState, request.Command, request.Amount, session.Player)
				end,
			},
			-- { Key, Borrow } in the off-season: a warehouse or machine, paid now or on an expansion loan.
			BuyUpgrade = {
				Validate = function(payload: unknown): (boolean, any)
					local raw = if type(payload) == "table" then payload :: any else nil
					if not raw or type(raw.Key) ~= "string" then
						return false, nil
					end
					return true, { Key = raw.Key, Borrow = raw.Borrow == true }
				end,
				Handle = function(session: Session, state: State, request: any)
					local shop, shopState = route(session, state)
					if shopState.Stopped then
						return
					end
					local name = ""
					local why: string? = nil
					local ok = edit(shop, shopState, function(_save, draft)
						local run = Run.Ensure(shopState.Run)
						local upgrade = Year.NextUpgrade(run.Season)
						name = if upgrade then upgrade.Name else ""
						if upgrade and not request.Borrow and draft.Coins < upgrade.Cost then
							why = "Bucks"
							return false, why
						end
						local charge, reason = Run.BuyUpgrade(run, request.Key, request.Borrow)
						if not charge then
							why = reason
							return false, reason
						end
						draft.Coins -= charge
						shopState.Run = run
						return true, nil
					end)
					if not ok then
						world.Notify(
							session.Player,
							if why == "Bucks"
								then "Not enough Bucks: borrow it from the bank instead?"
								else "That isn't on offer right now"
						)
						return
					end
					deps.Analytics:Event(session.Player, "UpgradeBought", if request.Borrow then 1 else 0)
					refreshWarehouses(shop, shopState)
					notifyAll(
						shopState,
						if request.Borrow then `{name}: bought with a loan` else `{name}: bought!`
					)
					cueShop(shopState, "Upgrade")
					publish(shop, shopState)
				end,
			},
			-- { Warehouse, Line } in the off-season: what a warehouse makes next year.
			SetProduction = {
				Validate = function(payload: unknown): (boolean, any)
					local raw = if type(payload) == "table" then payload :: any else nil
					local valid = raw ~= nil
						and type(raw.Warehouse) == "string"
						and type(raw.Line) == "string"
					return valid, raw
				end,
				Handle = function(session: Session, state: State, request: any)
					local shop, shopState = route(session, state)
					if not shopState.Stopped then
						changeRun(shop, shopState, function(run)
							return Year.SetProduction(run.Season, request.Warehouse, request.Line), "NotNext"
						end, session.Player)
					end
				end,
			},
			BuyUnlock = {
				Validate = function(payload: unknown): (boolean, any)
					return type(payload) == "string", payload
				end,
				Handle = function(session: Session, state: State, key: string)
					local shop, shopState = route(session, state)
					if not shopState.Stopped then
						changeRun(shop, shopState, function(run)
							return Run.Buy(run, key)
						end, session.Player)
					end
				end,
			},
		},
	}
	return definition
end

return table.freeze(Loop)
