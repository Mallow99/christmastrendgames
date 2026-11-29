--!strict
-- Store stock rules for the tycoon direction (docs/TYCOON.md, phase 1). Pure: the loop will own the saved table
-- and call these inside its save transactions. Shelves sell to customers; the backroom refills shelves; the
-- supplier refills the backroom one crate at a time. A customer wants one of the lines the store carries,
-- weighted by demand; an empty shelf costs that sale and nothing more. Not used by the game yet.

local Store = require("../Config/Store")
local Tuning = require("../Config/Tuning")

export type Line = { Shelf: number, Backroom: number }
export type Stock = { [string]: Line }

local Stock = {}

local byKey: { [string]: Store.Line } = {}
for _, line in Store.Lines do
	byKey[line.Key] = line
end

local function count(value: any): number
	return if type(value) == "number"
			and value >= 0
			and value % 1 == 0
			and value < math.huge
		then value
		else 0
end

function Stock.IsLine(key: string): boolean
	return byKey[key] ~= nil
end

function Stock.Kind(key: string): Store.Kind?
	local line = byKey[key]
	return if line then line.Kind else nil
end

-- What a customer pays for one unit.
function Stock.Price(key: string): number?
	local line = byKey[key]
	if not line then
		return nil
	end
	if line.Kind == "Gift" then
		return (Tuning.RecipeValues :: { [string]: number })[key]
	end
	return line.Price
end

-- What one supplier crate of a line costs.
function Stock.CrateCost(key: string): number?
	local line = byKey[key]
	return if line then line.SupplierCost * Store.CrateSize else nil
end

-- A clean copy from saved data: known lines only, whole non-negative counts.
function Stock.Ensure(raw: any): Stock
	local stock: Stock = {}
	if type(raw) == "table" then
		for key, entry in raw do
			if type(key) == "string" and byKey[key] and type(entry) == "table" then
				stock[key] = { Shelf = count(entry.Shelf), Backroom = count(entry.Backroom) }
			end
		end
	end
	return stock
end

-- The pre-stocked store a new player opens with.
function Stock.Opening(): Stock
	local stock: Stock = {}
	for _, key in Store.OpeningLines do
		stock[key] = { Shelf = Store.ShelfCapacity, Backroom = Store.CrateSize * Store.OpeningCrates }
	end
	return stock
end

-- Lines the store carries, in config order.
function Stock.Carried(stock: Stock): { string }
	local carried = {}
	for _, line in Store.Lines do
		if stock[line.Key] then
			table.insert(carried, line.Key)
		end
	end
	return carried
end

-- Starts carrying a line (an upgrade or a new product); its shelf and backroom start empty.
function Stock.Carry(stock: Stock, key: string): boolean
	if not byKey[key] or stock[key] then
		return false
	end
	stock[key] = { Shelf = 0, Backroom = 0 }
	return true
end

-- Sells one unit off the shelf. False when the shelf is empty or the line isn't carried.
function Stock.Sell(stock: Stock, key: string): boolean
	local line = stock[key]
	if not line or line.Shelf < 1 then
		return false
	end
	line.Shelf -= 1
	return true
end

-- Fills a shelf from the backroom. Returns the units moved (0 when full or the backroom is empty).
function Stock.Restock(stock: Stock, key: string): number
	local line = stock[key]
	if not line then
		return 0
	end
	local moved = math.min(Store.ShelfCapacity - line.Shelf, line.Backroom)
	if moved <= 0 then
		return 0
	end
	line.Shelf += moved
	line.Backroom -= moved
	return moved
end

-- Adds a delivery to a carried line's backroom (a supplier crate or warehouse goods).
function Stock.Receive(stock: Stock, key: string, units: number): boolean
	local line = stock[key]
	if not line or units < 1 or units % 1 ~= 0 then
		return false
	end
	line.Backroom += units
	return true
end

-- Shelves that are empty and can be refilled now: what glows for a restock tap.
function Stock.NeedsRestock(stock: Stock): { string }
	local keys = {}
	for _, key in Stock.Carried(stock) do
		local line = stock[key]
		if line.Shelf == 0 and line.Backroom > 0 then
			table.insert(keys, key)
		end
	end
	return keys
end

-- Lines running low in the backroom: what glows for a reorder tap.
function Stock.NeedsReorder(stock: Stock): { string }
	local keys = {}
	for _, key in Stock.Carried(stock) do
		if stock[key].Backroom < Store.ReorderBelow then
			table.insert(keys, key)
		end
	end
	return keys
end

-- The line the next customer wants, from roll in [0, 1), weighted by demand among carried lines. It may be
-- out of stock; the caller decides what an empty shelf costs. Nil when the store carries nothing.
function Stock.Want(stock: Stock, roll: number): string?
	local carried = Stock.Carried(stock)
	local total = 0
	for _, key in carried do
		total += byKey[key].Demand
	end
	if total <= 0 then
		return nil
	end
	local remaining = math.clamp(roll, 0, 1 - 1e-9) * total
	for _, key in carried do
		remaining -= byKey[key].Demand
		if remaining < 0 then
			return key
		end
	end
	return carried[#carried]
end

return table.freeze(Stock)
