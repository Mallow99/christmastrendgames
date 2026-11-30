--!strict
-- The tutorial guide (docs/BIBLE.md §7: "big glowing prompts, one new idea at a time: wrap, stock, order at the
-- computer"). From the shop snapshot it says where the player should go next, and GuideController draws a beam:
--   before the first sale: the wrapping-wall roll the customer at station 1 still needs, then the counter once
--     that roll is in hand;
--   after it, while the tutorial banner points there: the backroom computer, to add the first new product line;
--   for the first few sales: an empty shelf's crates in the backroom, then that shelf once the crate is in hand.
-- Pure.

local Shop = require("../Config/Shop")
local Store = require("../Config/Store")

export type Target = {
	Kind: "Roll" | "Counter" | "Computer" | "Crates" | "Shelf",
	RollKind: string?, -- "Paper" or "Ribbon" (Roll targets)
	Material: string?, -- Config/Materials key (Roll targets)
	Slot: number?, -- shelf slot (Shelf targets)
}

local Guide = {}

-- The customer standing at wrap station 1, waiting to be wrapped.
local function atCounter(customers: any): any?
	if type(customers) ~= "table" then
		return nil
	end
	for _, customer in customers do
		if
			type(customer) == "table"
			and customer.Stage == "Waiting"
			and customer.Spot == 1
			and customer.Bubble == true
			and customer.RibbonOn ~= true
		then
			return customer
		end
	end
	return nil
end

local function holds(rolls: any, kind: string, material: string): boolean
	if type(rolls) ~= "table" then
		return false
	end
	for _, roll in rolls do
		if
			type(roll) == "table"
			and roll.Kind == kind
			and roll.Material == material
			and type(roll.Uses) == "number"
			and roll.Uses > 0
		then
			return true
		end
	end
	return false
end

local function wrapTarget(snapshot: any): Target?
	local customer = atCounter(snapshot.Customers)
	if not customer then
		return nil
	end
	local kind = if customer.PaperOn == true then "Ribbon" else "Paper"
	local material = if kind == "Paper" then customer.Paper else customer.Ribbon
	if type(material) ~= "string" then
		return nil
	end
	if holds(snapshot.Rolls, kind, material) then
		return { Kind = "Counter" }
	end
	return { Kind = "Roll", RollKind = kind, Material = material }
end

-- The first new product line, while the tutorial banner points at the computer (Loop's hintFor).
local function computerTarget(snapshot: any, served: number): Target?
	local first = Shop.Lines[1]
	local offer = snapshot.NextLine
	if
		first
		and type(offer) == "table"
		and offer.Line == first.Line
		and served < Shop.Tutorial.UpgradeHintUntilSales
	then
		return { Kind = "Computer" }
	end
	return nil
end

-- Restocking: the shelf for the crate in hand, else the crates for an empty shelf with stock in the backroom.
local function stockTarget(snapshot: any, served: number): Target?
	if served >= Shop.Tutorial.GuideStockUntilSales then
		return nil
	end
	local shelves = snapshot.Shelves
	local lines = snapshot.Lines
	if type(shelves) ~= "table" or type(lines) ~= "table" then
		return nil
	end
	local byKey: { [string]: any } = {}
	for _, line in lines do
		if type(line) == "table" and type(line.Key) == "string" then
			byKey[line.Key] = line
		end
	end
	local carrying = snapshot.Carrying
	if type(carrying) == "table" and type(carrying.Line) == "string" then
		local line = byKey[carrying.Line]
		for slot = 1, Shop.ShelfSlots do
			if shelves[slot] == carrying.Line then
				if line and type(line.Shelf) == "number" and line.Shelf < Store.ShelfCapacity then
					return { Kind = "Shelf", Slot = slot }
				end
				return nil -- its shelf is full: nothing to point at
			end
		end
		return nil
	end
	for slot = 1, Shop.ShelfSlots do
		local key = shelves[slot]
		local line = if type(key) == "string" then byKey[key] else nil
		if line and line.Shelf == 0 and type(line.Backroom) == "number" and line.Backroom > 0 then
			return { Kind = "Crates" }
		end
	end
	return nil
end

-- Where to point, or nil when there's nothing to guide.
function Guide.Target(snapshot: any): Target?
	if type(snapshot) ~= "table" or type(snapshot.Served) ~= "number" then
		return nil
	end
	local run = snapshot.Run
	if type(run) ~= "table" or run.Phase ~= "Season" then
		return nil
	end
	local served = snapshot.Served
	if served == 0 then
		return wrapTarget(snapshot)
	end
	return computerTarget(snapshot, served) or stockTarget(snapshot, served)
end

return table.freeze(Guide)
