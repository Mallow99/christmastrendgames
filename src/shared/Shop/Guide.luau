--!strict
-- The first-sale guide (docs/BIBLE.md pillar 4: "easy for a kid to start"): until the shop's first sale, it
-- says where the player should go next to serve the customer at the first wrap station: the wrapping wall's
-- roll they still need, or the counter once that roll is in hand. Pure: GuideController draws it as a beam.

export type Target = {
	Kind: "Roll" | "Counter",
	RollKind: string?, -- "Paper" or "Ribbon" (Roll targets)
	Material: string?, -- Config/Materials key (Roll targets)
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

-- Where to point, or nil when there's nothing to guide (after the first sale, outside a season, nobody waiting).
function Guide.Target(snapshot: any): Target?
	if type(snapshot) ~= "table" then
		return nil
	end
	if type(snapshot.Served) ~= "number" or snapshot.Served > 0 then
		return nil
	end
	local run = snapshot.Run
	if type(run) ~= "table" or run.Phase ~= "Season" then
		return nil
	end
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

return table.freeze(Guide)
