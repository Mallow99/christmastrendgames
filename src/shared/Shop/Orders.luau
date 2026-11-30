--!strict
-- Supplier orders from the backroom computer (docs/BIBLE.md, Dec 2). Pure: the loop keeps the lists in the save
-- and takes the Bucks. A gift order is a crate the truck leaves at the loading door (the Dock), where the
-- player picks it up like any crate; a supply order (paper, ribbon, boxes) goes straight onto the backroom
-- stock. Orders on the way when the player leaves arrive on the next visit ("the truck came while you were
-- out"), so nothing paid for is lost.

local Shop = require("../Config/Shop")
local Stock = require("../GiftShop/Stock")
local Store = require("../Config/Store")

export type Order = { Line: string, Units: number, Due: number }
export type Crate = { Line: string, Units: number }
export type Item = { Line: string, Kind: string, Units: number, Cost: number }

local config = Shop.Orders

local orderableSupplies: { [string]: boolean } = {}
for _, supply in Shop.RollSupply :: { [string]: string } do
	orderableSupplies[supply] = true
end

local Orders = {}

-- Only gifts and supplies the walkable shop actually consumes (paper rolls and ribbon spools) can be ordered.
local function isOrderable(line: string): boolean
	local kind = Stock.Kind(line)
	if kind == "Gift" then
		return true
	elseif kind == "Supply" then
		return orderableSupplies[line] == true
	end
	return false
end

-- Units one order of a line brings.
function Orders.Units(line: string): number?
	if not isOrderable(line) then
		return nil
	end
	local kind = Stock.Kind(line)
	if kind == "Gift" then
		return Store.CrateSize
	elseif kind == "Supply" then
		return config.SupplyUnits
	end
	return nil
end

-- What one order of a line costs: the supplier's unit cost times the units.
function Orders.Cost(line: string): number?
	local crate = Stock.CrateCost(line)
	local units = Orders.Units(line)
	if not crate or not units then
		return nil
	end
	return math.ceil(crate / Store.CrateSize * units)
end

-- What the computer offers: every orderable line the store carries, gifts first.
function Orders.Catalog(stock: Stock.Stock): { Item }
	local items: { Item } = {}
	for _, kind in { "Gift", "Supply" } do
		for _, line in Stock.Carried(stock) do
			local units, cost = Orders.Units(line), Orders.Cost(line)
			if Stock.Kind(line) == kind and units and cost then
				table.insert(items, { Line = line, Kind = kind, Units = units, Cost = cost })
			end
		end
	end
	return items
end

-- Places an order due at now + DeliverySeconds. The caller has already checked the line is carried and taken
-- the Bucks. Returns the order, or nil and why ("Unknown", "TooMany").
function Orders.Place(pending: { Order }, line: string, now: number): (Order?, string?)
	local units = Orders.Units(line)
	if not units then
		return nil, "Unknown"
	end
	if #pending >= config.MaxPending then
		return nil, "TooMany"
	end
	local order = { Line = line, Units = units, Due = now + config.DeliverySeconds }
	table.insert(pending, order)
	return order, nil
end

-- Delivers what's due: supplies onto the backroom stock, gift crates onto the dock while it has room (a full
-- dock holds the rest on the truck). Returns what arrived.
function Orders.Arrive(pending: { Order }, dock: { Crate }, stock: Stock.Stock, now: number): { Order }
	local arrived: { Order } = {}
	local waiting: { Order } = {}
	for _, order in pending do
		local entry = stock[order.Line]
		if order.Due > now or not entry then
			table.insert(waiting, order)
		elseif Stock.Kind(order.Line) == "Gift" then
			if #dock < config.DockSlots then
				table.insert(dock, { Line = order.Line, Units = order.Units })
				table.insert(arrived, order)
			else
				table.insert(waiting, order)
			end
		else
			entry.Backroom += order.Units
			table.insert(arrived, order)
		end
	end
	table.clear(pending)
	for _, order in waiting do
		table.insert(pending, order)
	end
	return arrived
end

-- Picks up the crate at a dock slot (1 = first). Returns it, or nil if the slot is empty.
function Orders.TakeFromDock(dock: { Crate }, index: number): Crate?
	if index < 1 or index > #dock or index % 1 ~= 0 then
		return nil
	end
	return table.remove(dock, index)
end

-- Clean saved lists: known lines, whole positive units. Saved orders have no due time; they're due at `now`.
function Orders.Ensure(rawPending: any, rawDock: any, stock: Stock.Stock, now: number): ({ Order }, { Crate })
	local pending: { Order } = {}
	local dock: { Crate } = {}
	local function units(value: any): number
		return if type(value) == "number"
				and value == value
				and value >= 1
				and value < math.huge
			then math.floor(value)
			else 0
	end
	if type(rawPending) == "table" then
		for _, order in ipairs(rawPending) do
			if
				type(order) == "table"
				and type(order.Line) == "string"
				and stock[order.Line]
				and units(order.Units) > 0
			then
				table.insert(pending, { Line = order.Line, Units = units(order.Units), Due = now })
			end
		end
	end
	if type(rawDock) == "table" then
		for _, crate in ipairs(rawDock) do
			if
				type(crate) == "table"
				and type(crate.Line) == "string"
				and stock[crate.Line]
				and units(crate.Units) > 0
			then
				table.insert(dock, { Line = crate.Line, Units = units(crate.Units) })
			end
		end
	end
	return pending, dock
end

return table.freeze(Orders)
