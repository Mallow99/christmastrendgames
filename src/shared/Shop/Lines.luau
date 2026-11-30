--!strict
-- New product lines bought at the backroom computer (Config/Shop.Lines), one at a time in order. Pure: the loop
-- takes the Bucks and calls Add inside its save transaction. A new line arrives stocked on the first empty shelf.

local Shop = require("../Config/Shop")
local Stock = require("../GiftShop/Stock")

export type Offer = { Line: string, Cost: number }

local Lines = {}

-- The next line on offer, or nil once the store carries them all.
function Lines.Next(stock: Stock.Stock): Offer?
	for _, offer in Shop.Lines do
		if not stock[offer.Line] then
			return offer
		end
	end
	return nil
end

-- Adds the next line, stocked, on the first empty shelf. Returns false and why ("NotNext", "NoShelf").
function Lines.Add(
	stock: Stock.Stock,
	shelves: { [number]: string },
	line: string
): (boolean, string?, number?)
	local offer = Lines.Next(stock)
	if not offer or offer.Line ~= line then
		return false, "NotNext", nil
	end
	local slot: number? = nil
	for index = 1, Shop.ShelfSlots do
		if not shelves[index] then
			slot = index
			break
		end
	end
	if not slot then
		return false, "NoShelf", nil
	end
	Stock.Carry(stock, line, true)
	shelves[slot] = line
	return true, nil, slot
end

return table.freeze(Lines)
