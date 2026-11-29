--!strict
-- The walkable shop's loop (docs/BIBLE.md, day 1) through the production Runtime with a fake world:
-- the shop opens pre-stocked and draws its shelves and backroom crates; carrying a crate and stocking a shelf;
-- the walk-up refusals (hands full, wrong shelf, full shelf, no crate); claiming an empty shelf; putting a
-- crate back; grabbing rolls as tools with uses; and leaving with things in hand loses nothing.

local Loop = require("../src/server/Loops/Shop/Loop")
local Runtime = require("../src/server/Services/LoopService/Runtime")
local Store = require("../src/shared/Config/Store")
local Shop = require("../src/shared/Config/Shop")

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, entry in value do
		copy[key] = deepCopy(entry)
	end
	return copy
end

local player = { Name = "Tester", UserId = 9 } :: any
local profiles: { [any]: any } = {}
local now = 0
local shelvesShown: { [number]: { Line: string?, Units: number } } = {}
local backroomShown: { [string]: number } = {}
local carrying: any = nil
local tools: { [number]: any } = {}
local notices: { string } = {}
local handler: ((string, any) -> ())? = nil
local mounts, unmounts = 0, 0

local world: Loop.World = {
	Mount = function()
		mounts += 1
		return "Plot3"
	end,
	Unmount = function()
		unmounts += 1
		handler = nil
		table.clear(tools)
		carrying = nil
	end,
	Bind = function(_player, fn)
		handler = fn
	end,
	ShowShelf = function(_player, slot, line, units)
		shelvesShown[slot] = { Line = line, Units = units }
	end,
	ShowBackroom = function(_player, crates)
		table.clear(backroomShown)
		for _, crate in crates do
			backroomShown[crate.Line] = crate.Units
		end
	end,
	ShowCarry = function(_player, crate)
		carrying = if crate then table.clone(crate) else nil
	end,
	GiveRoll = function(_player, id, roll)
		tools[id] = table.clone(roll)
	end,
	UpdateRoll = function(_player, id, uses)
		if uses < 1 then
			tools[id] = nil
		else
			tools[id].Uses = uses
		end
	end,
	Notify = function(_player, text)
		table.insert(notices, text)
	end,
}

local data: Runtime.DataService = {
	GetProfile = function(_, who)
		return profiles[who]
	end,
	GetData = function(_, who)
		local profile = profiles[who]
		return if profile then profile.Data else nil
	end,
	AddCoins = function(_, who, amount)
		profiles[who].Data.Coins += amount
		return true, nil
	end,
	TrySpendCoins = function(_, who, amount)
		local d = profiles[who].Data
		if d.Coins < amount then
			return false, "InsufficientCoins"
		end
		d.Coins -= amount
		return true, nil
	end,
	Update = function(_, who, edit)
		local profile = profiles[who]
		local draft = deepCopy(profile.Data)
		local ok, reason = edit(draft)
		if ok then
			profile.Data = draft
		end
		return ok, reason
	end,
}

local definition = Loop.Create({
	Shared = {
		Floor = require("../src/shared/Shop/Floor"),
		Stock = require("../src/shared/GiftShop/Stock"),
		Store = Store,
		Shop = Shop,
		Save = require("../src/shared/Shop/Save"),
		Recipes = require("../src/shared/Config/Recipes"),
		Materials = require("../src/shared/Config/Materials"),
	},
	World = world,
	Analytics = {
		Event = function()
			return true
		end,
	},
})
local snapshots: { [any]: any } = {}
local runtime = Runtime.new(definition, data, function(who, snap)
	snapshots[who] = snap
end, function()
	return now
end)
runtime:Start({ DataService = data })

local function join(saved: any?)
	profiles[player] = { Data = saved or { Version = 1, Coins = 0, Charges = {}, Receipts = {}, Loops = {} } }
	runtime:RefreshPlayer(player)
end
local function leave(): any
	local saved = deepCopy(profiles[player].Data)
	runtime:RemovePlayer(player)
	return saved
end
local function press(action: string, payload: any?)
	local fn = assert(handler, "the world was bound")
	fn(action, payload)
end
local function save(): any
	return profiles[player].Data.Loops.Shop
end

-- Opening: the shop is mounted, pre-stocked and drawn
join()
assert(mounts == 1 and snapshots[player].Plot == "Plot3", "the shop is on a plot")
assert(
	shelvesShown[1].Line == "BoxedToy" and shelvesShown[1].Units == Store.ShelfCapacity,
	"a full toy shelf"
)
assert(shelvesShown[2].Line == "CookieTin" and shelvesShown[3].Line == nil, "cookies, then empty shelves")
assert(
	backroomShown.BoxedToy == Store.CrateSize and backroomShown.CookieTin == Store.CrateSize,
	"crates in back"
)
assert(backroomShown.PaperRoll == nil, "supplies aren't crates on the floor")

-- Nothing in hand: stocking asks for a crate
press("StockShelf", 1)
assert(notices[#notices]:find("crate"), "grab a crate first")

-- Sell a few (as customers will), then carry a crate and restock
save().Stock.BoxedToy.Shelf = 2
press("TakeCrate", "BoxedToy")
assert(carrying and carrying.Line == "BoxedToy" and carrying.Units == Store.CrateSize, "a crate in hand")
assert(
	backroomShown.BoxedToy == nil and save().Carrying.Units == Store.CrateSize,
	"the backroom is empty; saved in hand"
)
press("TakeCrate", "CookieTin")
assert(notices[#notices]:find("hands are full"), "one crate at a time")
press("StockShelf", 2)
assert(notices[#notices]:find("something else"), "toys don't go on the cookie shelf")
press("StockShelf", 1)
assert(shelvesShown[1].Units == Store.ShelfCapacity, "restocked")
assert(carrying and carrying.Units == Store.CrateSize - (Store.ShelfCapacity - 2), "the rest stays in hand")
press("StockShelf", 1)
assert(notices[#notices]:find("full"), "a full shelf says so")
press("ReturnCrate")
assert(carrying == nil and backroomShown.BoxedToy == Store.CrateSize - (Store.ShelfCapacity - 2), "put back")

-- An empty shelf takes a new line
press("TakeCrate", "CookieTin")
press("StockShelf", 4)
assert(notices[#notices]:find("own shelf"), "cookies already have a shelf")
press("ReturnCrate")

-- Wrapping rolls: tools with uses, from the backroom's supply
local paper = save().Stock.PaperRoll.Backroom
press("GrabRoll", { Kind = "Paper", Material = "Cranberry" })
press("GrabRoll", { Kind = "Ribbon", Material = "GoldStar" })
assert(
	tools[1] and tools[1].Material == "Cranberry" and tools[1].Uses == Shop.UsesPerRoll,
	"a cranberry roll"
)
assert(tools[2] and tools[2].Kind == "Ribbon", "a gold ribbon spool")
assert(
	save().Stock.PaperRoll.Backroom == paper - Shop.UsesPerRoll and #save().Rolls == 2,
	"taken from stock, saved"
)
press("GrabRoll", { Kind = "Paper", Material = "Glitter" })
assert(tools[3] == nil, "only real colours")
save().Stock.RibbonSpool.Backroom = 0
press("GrabRoll", { Kind = "Ribbon", Material = "RedBow" })
assert(notices[#notices]:find("Out of ribbon"), "out of ribbon says so")
press("Computer")
assert(notices[#notices]:find("supplier"), "the computer is a placeholder today")
press("Nonsense", { 1, 2 })

-- Leave holding a crate and two rolls: nothing is lost
press("TakeCrate", "CookieTin")
local cookies = save().Stock.CookieTin.Backroom + save().Carrying.Units
local paperNow = save().Stock.PaperRoll.Backroom
local saved = leave()
assert(unmounts == 1, "the shop is taken down")
join(saved)
assert(save().Stock.CookieTin.Backroom == cookies and save().Carrying == nil, "the crate went back")
assert(save().Stock.PaperRoll.Backroom == paperNow + Shop.UsesPerRoll and #save().Rolls == 0, "and the paper")
assert(carrying == nil and next(tools) == nil, "empty hands after rejoining")
local again = leave()
join(again)
assert(save().Stock.CookieTin.Backroom == cookies, "rejoining twice doesn't duplicate anything")

print(
	"Shop loop: opens stocked, carry and stock, refusals, claim a shelf, put back, rolls, leave loses nothing"
)
