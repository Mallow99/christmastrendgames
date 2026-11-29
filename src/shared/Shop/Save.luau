--!strict
-- What the walkable shop saves (Loops.Shop): stock, which line is on which shelf, and anything the player is
-- holding. Held things are saved as they change, and ReturnHands puts them back in the backroom when the
-- player rejoins, so leaving never loses stock. Pure.

local Floor = require("./Floor")
local Shop = require("../Config/Shop")
local Stock = require("../GiftShop/Stock")

export type Save = {
	Opened: boolean, -- the store has been set up (opening stock given once)
	Stock: Stock.Stock,
	Shelves: Floor.Shelves,
	Carrying: Floor.Crate?, -- a crate in hand
	Rolls: { Floor.Roll }, -- paper and ribbon in hand
}

local ShopSave = {}

local function count(value: any): number
	return if type(value) == "number"
			and value == value
			and value >= 0
			and value < math.huge
		then math.floor(value)
		else 0
end

-- Fills every field in place and returns the same table typed as a Save. A brand-new save gets the opening
-- store. Held things are cleaned but kept.
function ShopSave.Ensure(raw: { [string]: any }): Save
	if raw.Opened ~= true then
		raw.Opened = true
		raw.Stock = Stock.Opening()
		raw.Shelves = Floor.OpeningShelves()
	end
	raw.Stock = Stock.Ensure(raw.Stock)
	raw.Shelves = Floor.EnsureShelves(raw.Shelves, raw.Stock)
	local carrying = raw.Carrying
	raw.Carrying = if type(carrying) == "table"
			and type(carrying.Line) == "string"
			and raw.Stock[carrying.Line]
			and count(carrying.Units) > 0
		then { Line = carrying.Line, Units = count(carrying.Units) }
		else nil
	local rolls = {}
	if type(raw.Rolls) == "table" then
		for _, roll in raw.Rolls do
			if
				type(roll) == "table"
				and (Shop.RollSupply :: { [string]: string })[roll.Kind]
				and type(roll.Material) == "string"
				and count(roll.Uses) > 0
			then
				table.insert(rolls, { Kind = roll.Kind, Material = roll.Material, Uses = count(roll.Uses) })
			end
		end
	end
	raw.Rolls = rolls
	return raw :: any
end

-- On joining: a crate or rolls still in hand from last time go back to the backroom.
function ShopSave.ReturnHands(save: Save)
	local carrying = save.Carrying
	if carrying and save.Stock[carrying.Line] then
		save.Stock[carrying.Line].Backroom += carrying.Units
	end
	save.Carrying = nil
	for _, roll in save.Rolls do
		local supply = (Shop.RollSupply :: { [string]: string })[roll.Kind]
		if supply and save.Stock[supply] then
			save.Stock[supply].Backroom += roll.Uses
		end
	end
	save.Rolls = {}
end

return table.freeze(ShopSave)
