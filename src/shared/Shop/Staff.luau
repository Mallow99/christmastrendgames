--!strict
-- Staff hired at the backroom computer (docs/BIBLE.md, Dec 2). Pure: the loop keeps who's hired in the save and
-- calls these from its tick.
--   Stocker: every Staff.Stocker.Seconds, fills the emptiest shelf that has stock in the backroom.
--   Wrapper: wraps in the back: takes a customer who has waited Staff.Wrapper.Seconds (at the counter, or second
--            in line while the player works the counter), using one wrap of the gift's paper (more for big gifts)
--            and one of ribbon from the backroom's supply.

local Customers = require("./Customers")
local Shop = require("../Config/Shop")
local Stock = require("../GiftShop/Stock")
local Store = require("../Config/Store")

export type Hired = { [string]: boolean }

local config = Shop.Staff

local Staff = {}

function Staff.IsRole(role: any): boolean
	return type(role) == "string" and table.find(config.Roles, role) ~= nil
end

function Staff.Cost(role: string): number?
	local entry = (config :: any)[role]
	return if Staff.IsRole(role) and entry then entry.Cost else nil
end

-- A clean copy from saved data: known roles only.
function Staff.Ensure(raw: any): Hired
	local hired: Hired = {}
	if type(raw) == "table" then
		for _, role in config.Roles do
			if raw[role] == true then
				hired[role] = true
			end
		end
	end
	return hired
end

-- Hires a role (the caller takes the Bucks). Returns false and why ("Unknown", "Hired").
function Staff.Hire(hired: Hired, role: string): (boolean, string?)
	if not Staff.IsRole(role) then
		return false, "Unknown"
	end
	if hired[role] then
		return false, "Hired"
	end
	hired[role] = true
	return true, nil
end

-- The stocker's move: the shelf with the fewest units that isn't full and has backroom stock gets filled.
-- Returns the line restocked and the units moved, or nil.
function Staff.Restock(stock: Stock.Stock, shelves: { [number]: string }): (string?, number)
	local best: string? = nil
	local fewest = math.huge
	for slot = 1, Shop.ShelfSlots do
		local line = shelves[slot]
		local entry = if line then stock[line] else nil
		if
			line
			and entry
			and entry.Shelf < Store.ShelfCapacity
			and entry.Backroom > 0
			and entry.Shelf < fewest
		then
			best, fewest = line, entry.Shelf
		end
	end
	if not best then
		return nil, 0
	end
	return best, Stock.Restock(stock, best)
end

-- Whether the backroom has the paper and ribbon to wrap this gift.
function Staff.CanWrap(stock: Stock.Stock, line: string): boolean
	local paper, ribbon = stock[Shop.RollSupply.Paper], stock[Shop.RollSupply.Ribbon]
	return paper ~= nil
		and ribbon ~= nil
		and paper.Backroom >= Customers.PaperUses(line)
		and ribbon.Backroom >= 1
end

-- The wrapper takes this customer if they've waited long enough (at the counter since ReadyAt, or in line since
-- QueuedAt) and the supplies are there. Uses the supplies and marks the gift wrapped; the caller then charges
-- with Customers.Finish.
function Staff.TryWrap(
	stock: Stock.Stock,
	customer: Customers.Customer,
	now: number,
	seconds: number?
): boolean
	local waitSeconds = seconds or config.Wrapper.Seconds
	local ready = customer.ReadyAt or customer.QueuedAt
	if customer.Holiday or not ready or now - ready < waitSeconds or customer.Outcome ~= nil then
		return false
	end
	if not Staff.CanWrap(stock, customer.Wants) then
		return false
	end
	stock[Shop.RollSupply.Paper].Backroom -= Customers.PaperUses(customer.Wants)
	stock[Shop.RollSupply.Ribbon].Backroom -= 1
	customer.PaperOn = true
	customer.RibbonOn = true
	return true
end

return table.freeze(Staff)
