--!strict
-- Showcase mastery and earned cosmetics (W7). Earned items are written into the save the moment their
-- condition first holds, in the same transaction as the action that earned them, so they never repeat and
-- survive a New Season. Pure: no Roblox services.

local CosmeticsConfig = require("../Config/Cosmetics")
local Materials = require("../Config/Materials")
local Recipes = require("../Config/Recipes")
local Tuning = require("../Config/Tuning")

local Cosmetics = {}

function Cosmetics.IsMastered(save: any, recipeKey: string): boolean
	return (save.Mastery[recipeKey] or 0) >= Tuning.Showcase.MasteryDeliveries
end

-- Mastered recipes in recipe order (the shelf's order).
function Cosmetics.Mastered(save: any): { string }
	local mastered = {}
	for _, recipe in Recipes.List do
		if Cosmetics.IsMastered(save, recipe.Key) then
			table.insert(mastered, recipe.Key)
		end
	end
	return mastered
end

-- Conditions for earned items, read from the save. New Season rewards are granted by the prestige itself.
local conditions: { [string]: (save: any) -> boolean } = {
	MintHandle = function(save)
		return save.Orders >= Tuning.Showcase.MintHandleDeliveries
	end,
	BronzeShears = function(save)
		return save.Rush.FirstClear == true
	end,
	PlaidTrim = function(save)
		return save.Fixtures.StockRack == true
	end,
	HolidayBell = function(save)
		return save.Seen.SleighParcel == true
	end,
	CreamApron = function(save)
		return #Cosmetics.Mastered(save) >= Tuning.Showcase.CreamApronMasteries
	end,
	SilverBow = function(save)
		return save.Rush.SilverBow == true
	end,
}

-- Adds every newly earned item to save.Cosmetics; returns their keys.
function Cosmetics.Sync(save: any): { string }
	local unlocked = {}
	for _, item in CosmeticsConfig.Items do
		local condition = conditions[item.Key]
		if condition and not save.Cosmetics[item.Key] and condition(save) then
			save.Cosmetics[item.Key] = true
			table.insert(unlocked, item.Key)
		end
	end
	return unlocked
end

-- Whether the player may equip an item. ownsPass answers for pass items (server-checked ownership).
function Cosmetics.CanEquip(save: any, itemKey: string, ownsPass: (offerKey: string) -> boolean): boolean
	local item = CosmeticsConfig.ByKey[itemKey]
	if not item then
		return false
	elseif item.Source == "Starter" then
		return true
	elseif item.Source == "Pass" then
		return item.Offer ~= nil and ownsPass(item.Offer)
	end
	return save.Cosmetics[itemKey] == true
end

-- The equipped item per slot, falling back to the starter.
function Cosmetics.Equipped(save: any): { [string]: string }
	local equipped: { [string]: string } = {}
	for _, slot in CosmeticsConfig.Slots do
		local key = save.Equipped[slot]
		local item = if type(key) == "string" then CosmeticsConfig.ByKey[key] else nil
		equipped[slot] = if item and item.Slot == slot then key else CosmeticsConfig.Starters[slot]
	end
	return equipped
end

-- A showcase display choice is valid for a mastered recipe with a real paper and ribbon.
function Cosmetics.CanDisplay(save: any, recipeKey: string, paper: string, ribbon: string): boolean
	local paperMaterial = Materials.ByKey[paper]
	local ribbonMaterial = Materials.ByKey[ribbon]
	return Recipes.ByKey[recipeKey] ~= nil
		and Cosmetics.IsMastered(save, recipeKey)
		and paperMaterial ~= nil
		and paperMaterial.Kind == "Paper"
		and ribbonMaterial ~= nil
		and ribbonMaterial.Kind == "Ribbon"
end

return table.freeze(Cosmetics)
