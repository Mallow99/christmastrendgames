--!strict
-- The shop floor's rules (docs/BIBLE.md): which gift line sits on which shelf, carrying a crate from the
-- backroom and stocking a shelf with it, and the paper rolls and ribbon spools a player grabs from the
-- wrapping wall. Pure: the loop owns the saved tables and calls these inside its save transactions.

local Shop = require("../Config/Shop")
local Stock = require("../GiftShop/Stock")
local Store = require("../Config/Store")

export type Shelves = { [number]: string } -- slot -> gift line
export type Crate = { Line: string, Units: number }
export type Roll = { Kind: string, Material: string, Uses: number }

local Floor = {}

local papers: { [string]: boolean } = {}
for _, key in Shop.Papers do
	papers[key] = true
end
local ribbons: { [string]: boolean } = {}
for _, key in Shop.Ribbons do
	ribbons[key] = true
end

-- The opening layout: the first shelves hold the opening gift lines.
function Floor.OpeningShelves(): Shelves
	return table.clone(Shop.OpeningShelves) :: any
end

-- A clean copy from saved data: real slots, gift lines the store carries, each line on one shelf at most.
function Floor.EnsureShelves(raw: any, stock: Stock.Stock): Shelves
	local shelves: Shelves = {}
	local used: { [string]: boolean } = {}
	if type(raw) == "table" then
		for slot = 1, Shop.ShelfSlots do
			local line = raw[slot] or raw[tostring(slot)]
			if type(line) == "string" and Stock.Kind(line) == "Gift" and stock[line] and not used[line] then
				shelves[slot] = line
				used[line] = true
			end
		end
	end
	return shelves
end

function Floor.SlotOf(shelves: Shelves, line: string): number?
	for slot = 1, Shop.ShelfSlots do
		if shelves[slot] == line then
			return slot
		end
	end
	return nil
end

-- Lifts a crate of a line out of the backroom: up to one supplier crate's worth. Nil when there's none.
function Floor.TakeCrate(stock: Stock.Stock, line: string): Crate?
	local entry = stock[line]
	if not entry or entry.Backroom < 1 then
		return nil
	end
	local units = math.min(Store.CrateSize, entry.Backroom)
	entry.Backroom -= units
	return { Line = line, Units = units }
end

-- Puts a carried crate's remaining units back in the backroom.
function Floor.ReturnCrate(stock: Stock.Stock, crate: Crate)
	local entry = stock[crate.Line]
	if entry and crate.Units > 0 then
		entry.Backroom += crate.Units
	end
	crate.Units = 0
end

-- Stocks a shelf from a carried crate. An empty shelf takes the crate's line (if that line isn't already on
-- another shelf); a shelf of another line refuses. Returns the units moved and why nothing moved.
function Floor.StockShelf(stock: Stock.Stock, shelves: Shelves, slot: number, crate: Crate): (number, string?)
	if slot < 1 or slot > Shop.ShelfSlots or slot % 1 ~= 0 then
		return 0, "NoShelf"
	end
	local entry = stock[crate.Line]
	if not entry or crate.Units < 1 then
		return 0, "EmptyCrate"
	end
	local current = shelves[slot]
	if current == nil then
		local elsewhere = Floor.SlotOf(shelves, crate.Line)
		if elsewhere then
			return 0, "OnAnotherShelf"
		end
		shelves[slot] = crate.Line
	elseif current ~= crate.Line then
		return 0, "OtherLine"
	end
	local moved = math.min(Store.ShelfCapacity - entry.Shelf, crate.Units)
	if moved < 1 then
		return 0, "ShelfFull"
	end
	entry.Shelf += moved
	crate.Units -= moved
	return moved, nil
end

-- Grabs a paper roll or ribbon spool from the wrapping wall: it covers Shop.UsesPerRoll wraps, taken from the
-- backroom's supply now. Nil when that supply has run out (or the colour isn't on the wall).
-- `size` is how many wraps a full roll covers (Shop.UsesPerRoll unless an unlock makes rolls longer).
function Floor.GrabRoll(stock: Stock.Stock, kind: string, material: string, size: number?): Roll?
	local valid = (kind == "Paper" and papers[material]) or (kind == "Ribbon" and ribbons[material])
	local supply = (Shop.RollSupply :: { [string]: string })[kind]
	local entry = if supply then stock[supply] else nil
	if not valid or not entry or entry.Backroom < 1 then
		return nil
	end
	local uses = math.min(size or Shop.UsesPerRoll, entry.Backroom)
	entry.Backroom -= uses
	return { Kind = kind, Material = material, Uses = uses }
end

-- Uses one wrap from a roll. False when it's empty.
function Floor.UseRoll(roll: Roll): boolean
	if roll.Uses < 1 then
		return false
	end
	roll.Uses -= 1
	return true
end

return table.freeze(Floor)
