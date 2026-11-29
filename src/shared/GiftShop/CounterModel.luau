--!strict
-- Client-side counter rules that don't need Roblox: which tutorial cue to show and what a Wrap tap
-- should do with the current selection. Pure so tests can cover it.

local Materials = require("../Config/Materials")
local Recipes = require("../Config/Recipes")

export type Selection = {
	OrderId: number?,
	Paper: string?,
	Ribbon: string?,
}
export type Order = {
	Id: number,
	Recipe: string,
	Kind: string,
	TutorialStep: number?,
}
export type Cue = "Paper" | "Ribbon" | "Wrap"

local CounterModel = {}

function CounterModel.NewSelection(orderId: number?): Selection
	return { OrderId = orderId, Paper = nil, Ribbon = nil }
end

-- Tutorial tickets guide paper, then ribbon, then Wrap; each cue disappears once done. Other tickets: none.
function CounterModel.Cue(order: Order?, selection: Selection): Cue?
	if not order or order.Kind ~= "Tutorial" then
		return nil
	end
	if selection.Paper == nil then
		return "Paper"
	elseif selection.Ribbon == nil then
		return "Ribbon"
	end
	return "Wrap"
end

-- Text for a cue, naming the swatch the ticket asks for.
function CounterModel.CueText(order: Order, cue: Cue): string
	local recipe = Recipes.ByKey[order.Recipe]
	if cue == "Paper" then
		return `Tap the {Materials.ByKey[recipe.Paper].Word} paper`
	elseif cue == "Ribbon" then
		return `Tap the {Materials.ByKey[recipe.Ribbon].Word} ribbon`
	end
	return "Tap Wrap!"
end

-- What a Wrap tap should do: send the wrap, or point at the missing choice. Matching is the server's call.
function CounterModel.OnWrap(order: Order?, selection: Selection): "Send" | "NoOrder" | "Paper" | "Ribbon"
	if not order or selection.OrderId ~= order.Id then
		return "NoOrder"
	elseif selection.Paper == nil then
		return "Paper"
	elseif selection.Ribbon == nil then
		return "Ribbon"
	end
	return "Send"
end

return table.freeze(CounterModel)
