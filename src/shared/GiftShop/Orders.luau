--!strict
-- Which gift the next customer brings. Deterministic from the save, so a rejoin shows the same ticket and
-- the server never needs to store the active order. Pure: no Roblox services.

local Progress = require("./Progress")
local Recipes = require("../Config/Recipes")
local Stock = require("./Stock")
local Store = require("../Config/Store")

export type Kind = "Tutorial" | "Showpiece" | "FirstAppearance" | "Rotation"
export type Order = {
	Id: number,
	Recipe: string,
	Kind: Kind,
	-- 1-based tutorial step for cue display.
	TutorialStep: number?,
	-- Store economy: customers who walked away from empty shelves before this one.
	Skipped: number?,
	-- Rotation bookkeeping applied when this order completes.
	Tier: string?,
	RotationIndex: number?,
}
export type Context = {
	HolidayOpen: boolean,
	-- Store economy (FeatureFlags.StoreEconomy): customers want what's on the shelves.
	Economy: boolean?,
}

local TIER_ORDER = { "ExpressCounter", "WrappingBench", "StockRack" }

local Orders = {}

function Orders.IsAvailable(recipeKey: string, save: Progress.Save, context: Context): boolean
	local recipe = Recipes.ByKey[recipeKey]
	if not recipe then
		return false
	end
	local unlock = recipe.Unlock
	if unlock == "Start" then
		return true
	elseif unlock == "Holiday" then
		return context.HolidayOpen and save.Fixtures.StockRack == true
	end
	return save.Fixtures[unlock] == true
end

-- Highest owned fixture that has a rotation, or "Start".
function Orders.Tier(save: Progress.Save): string
	for _, key in TIER_ORDER do
		if save.Fixtures[key] then
			return key
		end
	end
	return "Start"
end

-- "Basic" orders are the ones Auto-wrap and the Apprentice may handle (docs/DESIGN.md).
function Orders.IsBasic(order: Order): boolean
	return order.Kind == "Rotation" and Recipes.ByKey[order.Recipe].Unlock ~= "Holiday"
end

-- With the store economy on, a line only sells while its shelf has stock.
local function onShelf(save: Progress.Save, key: string): boolean
	local line = save.Stock[key]
	return line ~= nil and line.Shelf > 0
end

-- Returns the next order, or nil and what the shop is waiting for (a fixture key, or "Restock" when the store
-- economy is on and every gift shelf is empty).
function Orders.Next(save: Progress.Save, context: Context): (Order?, string?)
	local id = save.Orders + 1
	if save.Tutorial < #Recipes.Tutorial then
		local step = save.Tutorial + 1
		return { Id = id, Recipe = Recipes.Tutorial[step], Kind = "Tutorial", TutorialStep = step }, nil
	end

	local showpiece = Recipes.Showpiece
	if not save.Seen[showpiece] then
		local unlock = Recipes.ByKey[showpiece].Unlock
		if not save.Fixtures[unlock] then
			-- First session only: the teddy must be order 3, so the counter waits for the Stock Rack.
			return nil, unlock
		end
		return { Id = id, Recipe = showpiece, Kind = "Showpiece" }, nil
	end

	for _, recipe in Recipes.List do
		if
			not save.Seen[recipe.Key]
			and Orders.IsAvailable(recipe.Key, save, context)
			and (not context.Economy or onShelf(save, recipe.Key))
		then
			return { Id = id, Recipe = recipe.Key, Kind = "FirstAppearance" }, nil
		end
	end

	if context.Economy then
		-- The customer wants a gift the store carries, by demand. One who finds an empty shelf walks away and
		-- the next comes in; after Store.WantTries, the first stocked gift is served.
		for try = 0, Store.WantTries - 1 do
			local want = Stock.Want(save.Stock, Stock.Roll(id, try), "Gift")
			if want and onShelf(save, want) and Orders.IsAvailable(want, save, context) then
				return { Id = id, Recipe = want, Kind = "Rotation", Skipped = try }, nil
			end
		end
		for _, key in Stock.Carried(save.Stock) do
			if
				Stock.Kind(key) == "Gift"
				and onShelf(save, key)
				and Orders.IsAvailable(key, save, context)
			then
				return { Id = id, Recipe = key, Kind = "Rotation", Skipped = Store.WantTries }, nil
			end
		end
		return nil, "Restock"
	end

	local tier = Orders.Tier(save)
	local rotation = (Recipes.Rotations :: any)[tier] :: { string }
	local index = if save.RotationTier == tier then save.RotationIndex else 0
	-- Skip anything not available (for example a flag turned off) without stalling.
	for offset = 0, #rotation - 1 do
		local recipe = rotation[((index + offset) % #rotation) + 1]
		if Orders.IsAvailable(recipe, save, context) then
			return {
				Id = id,
				Recipe = recipe,
				Kind = "Rotation",
				Tier = tier,
				RotationIndex = index + offset + 1,
			},
				nil
		end
	end
	return { Id = id, Recipe = Recipes.Tutorial[1], Kind = "Rotation", Tier = tier, RotationIndex = index + 1 },
		nil
end

-- Records a completed order in a save draft (with the store economy on, the gift leaves its shelf).
function Orders.Complete(save: Progress.Save, order: Order, economy: boolean?)
	if economy then
		Stock.Sell(save.Stock, order.Recipe)
	end
	save.Orders += 1
	if order.Kind == "Tutorial" then
		save.Tutorial += 1
	end
	save.Seen[order.Recipe] = true
	if order.Kind == "Rotation" and order.Tier and order.RotationIndex then
		save.RotationTier = order.Tier
		save.RotationIndex = order.RotationIndex
	end
end

-- The order that would follow `current` (the Express Counter's next-order preview).
function Orders.Preview(save: Progress.Save, context: Context, current: Order): Order?
	-- Read rebuilds every nested table, so completing on the copy leaves the real save untouched.
	local after = Progress.Read(save)
	Orders.Complete(after, current, context.Economy)
	local nextOrder = Orders.Next(after, context)
	return nextOrder
end

return table.freeze(Orders)
