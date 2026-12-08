--!strict
-- Display-only shop goods (playtest 1: "the shop sells identical gold cubes"). A display is the real item or
-- weapon, built by the same ItemFactory / WeaponFactory dressing the crew picks up, then frozen in place: anchored,
-- non-colliding, with no ItemId / Draggable / Fuel / Sell attributes and no floating name tag, so it can never be
-- grabbed, burned or sold. Name and price belong in the buy prompt (ObjectText / ActionText), not on a label.
-- Goods with no small model (train cars) get a catalogue lectern with the page on its slanted top.
--
-- The returned root part carries the shop's prompt and attribute `ShopDisplay = true`. When the real art arrives it
-- replaces the item dressing; nothing here changes.

local BuildUtil = require(script.Parent.BuildUtil)
local ItemFactory = require(script.Parent.ItemFactory)
local WeaponFactory = require(script.Parent.WeaponFactory)
local ExpressConfig = require(script.Parent.ExpressConfig)

local Palette = BuildUtil.Palette

local ShopDisplay = {}

export type Spec = {
	name: string, -- the root's name (Stand_<key>, Display_<id>)
	kind: string, -- "Item" | "Tool" | "Car"
	key: string, -- the shop key (weapon id for tools)
	itemId: string?, -- the item shown when it differs from `key`
	count: number?, -- show this many (stacked beside the first)
	label: string, -- for the catalogue page
	hang: boolean?, -- tools: centre on `cf` (a wall rack) instead of resting on it
}

-- Attributes that make an item live loot; a display must carry none of them.
local LIVE_ATTRIBUTES = { "ItemId", "Draggable", "HeldBy", "FuelValue", "SellValue", "DeliverValue", "RunId" }

local function freeze(root: BasePart)
	for _, attribute in LIVE_ATTRIBUTES do
		root:SetAttribute(attribute, nil)
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BillboardGui") then
			descendant:Destroy()
		end
	end
	local parts: { Instance } = root:GetDescendants()
	table.insert(parts, root)
	for _, part in parts do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
		end
	end
	root:SetAttribute("ShopDisplay", true)
	root:SetAttribute("Placeholder", true)
end

local function itemDisplay(parent: Instance, spec: Spec, cf: CFrame, rng: Random): BasePart?
	local itemId = spec.itemId or spec.key
	local def = ExpressConfig.Items[itemId]
	if not def then
		return nil
	end
	-- Rest the item on the surface: `cf` is the point on the shelf top under its centre.
	local root = ItemFactory.Create(itemId, cf * CFrame.new(0, def.Size.Y / 2, 0), rng)
	root.Name = spec.name
	local extra = math.max(0, (spec.count or 1) - 1)
	for index = 1, extra do
		-- Spares stack beside and on top of the first, a little turned, so a "x3" reads as three.
		local spare = ItemFactory.Create(
			itemId,
			cf
				* CFrame.new((if index % 2 == 1 then 1 else -1) * def.Size.X * 0.55, 0, 0)
				* CFrame.new(0, def.Size.Y / 2 + (if index > 2 then def.Size.Y else 0), 0)
				* CFrame.Angles(0, index * 0.4, 0),
			rng
		)
		spare.Name = "Spare"
		for _, attribute in LIVE_ATTRIBUTES do
			spare:SetAttribute(attribute, nil)
		end
		spare.Parent = root
	end
	freeze(root)
	root.Parent = parent
	return root
end

local function toolDisplay(parent: Instance, spec: Spec, cf: CFrame): BasePart?
	if not WeaponFactory.Has(spec.key) then
		return nil
	end
	local tool = WeaponFactory.Create(spec.key)
	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		tool:Destroy()
		return nil
	end
	-- Every tool part is built around a Handle at the origin; carry them all to the display frame.
	local parts: { BasePart } = {}
	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
		end
	end
	local lift = 0
	if not spec.hang then
		-- Rest the tool on the surface: lift it until its lowest corner sits on `cf`.
		local lowest = math.huge
		for _, part in parts do
			local placed = cf * part.CFrame
			local half = part.Size / 2
			local reach = math.abs(placed.RightVector.Y) * half.X
				+ math.abs(placed.UpVector.Y) * half.Y
				+ math.abs(placed.LookVector.Y) * half.Z
			lowest = math.min(lowest, placed.Position.Y - reach)
		end
		lift = cf.Position.Y - lowest
	end
	for _, part in parts do
		part.CFrame = CFrame.new(0, lift, 0) * cf * part.CFrame
	end
	handle.Name = spec.name
	handle.Parent = parent
	for _, part in parts do
		if part ~= handle and part.Parent == tool then
			part.Parent = handle
		end
	end
	tool:Destroy()
	freeze(handle)
	return handle
end

-- A small lectern with the catalogue page on its slanted top; `cf` is the floor point, -Z faces the customer.
local function catalogueDisplay(parent: Instance, spec: Spec, cf: CFrame): BasePart
	local post = BuildUtil.Static(
		parent,
		"CataloguePost",
		Vector3.new(0.8, 3, 0.8),
		cf * CFrame.new(0, 1.5, 0),
		Palette.DarkWood,
		Enum.Material.Wood,
		{ CanCollide = false }
	)
	local top = BuildUtil.Static(
		parent,
		spec.name,
		Vector3.new(2.2, 0.25, 1.6),
		cf * CFrame.new(0, 3.2, 0) * CFrame.Angles(math.rad(-25), 0, 0),
		Palette.Wood,
		Enum.Material.WoodPlanks,
		{ CanCollide = false }
	)
	post.Parent = top
	local page = BuildUtil.Static(
		top,
		"CataloguePage",
		Vector3.new(1.8, 0.05, 1.3),
		top.CFrame * CFrame.new(0, 0.15, 0),
		Palette.Snow,
		Enum.Material.SmoothPlastic,
		{ CanCollide = false }
	)
	BuildUtil.Sign(page, `CATALOGUE\n{spec.label}`, Enum.NormalId.Top, Palette.DarkWood, Palette.Snow)
	freeze(top)
	return top
end

-- Builds the display for one shop entry at `cf` (a point on the surface it rests on; tools hang centred on it).
function ShopDisplay.Build(parent: Instance, spec: Spec, cf: CFrame, rng: Random?): BasePart
	local random = rng or Random.new(7)
	local root: BasePart? = nil
	if spec.kind == "Tool" then
		root = toolDisplay(parent, spec, cf)
	elseif spec.kind == "Item" then
		root = itemDisplay(parent, spec, cf, random)
	end
	return root or catalogueDisplay(parent, spec, cf)
end

return table.freeze(ShopDisplay)
