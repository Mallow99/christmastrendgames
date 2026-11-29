--!strict
-- The walkable shop's server loop (docs/BIBLE.md). Built from injected dependencies so Lune tests drive it with a
-- fake world; init.luau wires the real one. The world raises interactions from walk-up prompts in the player's
-- own shop (the engine checks distance; the world checks ownership), so they arrive as trusted calls rather
-- than client requests.
--
-- Day 1: carry crates from the backroom, stock shelves (an empty shelf takes the crate's line), put crates back,
-- and grab paper rolls and ribbon spools from the wrapping wall as tools with uses.

local Runtime = require("../../Services/LoopService/Runtime")

type Session = Runtime.Session
type Crate = { Line: string, Units: number }
type Roll = { Kind: string, Material: string, Uses: number }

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
	},
	World: World,
	Analytics: { Event: (self: any, player: Player, name: string, value: number?) -> boolean },
}

type State = {
	Plot: string,
	Carrying: Crate?,
	Rolls: { [number]: Roll },
	NextRollId: number,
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
	local world = deps.World

	local function readSave(session: Session): any
		return ShopSave.Ensure(table.clone(session:GetSave() or {}))
	end

	local function nameOf(line: string): string
		local recipe = Recipes.ByKey[line]
		return if recipe then recipe.Name else line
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

	-- Keeps what's in hand in the save, so leaving never loses it (Save.Ensure returns it next time).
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
	end

	local function edit(
		session: Session,
		state: State,
		change: (save: any) -> (boolean, string?)
	): (boolean, string?)
		return session:Update(function(_draft, rawSave)
			local save = ShopSave.Ensure(rawSave)
			local ok, reason = change(save)
			if ok then
				persistHands(save, state)
			end
			return ok, reason
		end)
	end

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
			roll = Floor.GrabRoll(save.Stock, kind, material)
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
		session:Publish()
	end

	local function interact(session: Session, state: State, action: string, payload: any)
		if not session:IsActive() then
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
		elseif action == "Computer" then
			world.Notify(session.Player, "Ordering from the supplier is coming next")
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
		return {
			Plot = state.Plot,
			Lines = lines,
			Shelves = shelves,
			Carrying = state.Carrying,
			Rolls = rolls,
		}
	end

	local definition: Runtime.Definition = {
		Id = LOOP_ID,
		CreateState = function(session: Session)
			local player = session.Player
			local plot = world.Mount(player)
			local state: State = { Plot = plot, Carrying = nil, Rolls = {}, NextRollId = 0 }
			-- Opening store on the first visit; anything left in hand last time goes back to the backroom.
			session:Update(function(_draft, rawSave)
				ShopSave.ReturnHands(ShopSave.Ensure(rawSave))
				return true, nil
			end)
			refreshShelves(session)
			refreshBackroom(session)
			world.Bind(player, function(action, payload)
				interact(session, state, action, payload)
			end)
			return state
		end,
		DestroyState = function(session: Session, _state: State)
			world.Unmount(session.Player)
		end,
		GetSnapshot = snapshot,
		Requests = {},
	}
	return definition
end

return table.freeze(Loop)
