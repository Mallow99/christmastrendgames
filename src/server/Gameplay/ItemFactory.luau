--!strict
-- Builds physical loot items (coal, firewood, gift crates, golden gifts, ammo, medkits).
-- Every item is one physics root part (attributes: ItemId, Draggable, HeldBy, FuelValue, SellValue) with
-- massless, non-colliding decoration welded on, so dragging, welding and burning only touch the root.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette

local ItemFactory = {}

-- Set by ItemDragService so every spawned item gets its prompts and bookkeeping.
ItemFactory.OnSpawned = nil :: ((RunUtil.Run, BasePart) -> ())?

local GIFT_COLORS = {
	Color3.fromRGB(196, 32, 44),
	Color3.fromRGB(30, 120, 70),
	Color3.fromRGB(40, 90, 190),
	Color3.fromRGB(150, 60, 170),
}

local function decorate(itemId: string, root: BasePart, rng: Random)
	local size = root.Size
	if itemId == "Coal" then
		root.Color = Palette.Coal
		root.Material = Enum.Material.Fabric
		for index = 1, 3 do
			BuildUtil.Child(
				root,
				root,
				"Lump",
				Vector3.new(0.8, 0.8, 0.8),
				CFrame.new((index - 2) * 0.6, size.Y / 2, rng:NextNumber(-0.3, 0.3)),
				Palette.Black,
				Enum.Material.Slate,
				{ Shape = Enum.PartType.Ball, CanCollide = false }
			)
		end
	elseif itemId == "Firewood" then
		root.Transparency = 1
		for index = 1, 3 do
			BuildUtil.Child(
				root,
				root,
				"Log",
				Vector3.new(size.X, 0.6, 0.6),
				CFrame.new(0, (index - 2) * 0.35, (index - 2) * 0.4),
				Palette.Wood,
				Enum.Material.Wood,
				{ Shape = Enum.PartType.Cylinder, CanCollide = false }
			)
		end
	elseif itemId == "GiftCrate" or itemId == "GoldenGift" or itemId == "Present" then
		local golden = itemId == "GoldenGift"
		root.Color = if golden then Palette.Gold else GIFT_COLORS[rng:NextInteger(1, #GIFT_COLORS)]
		root.Material = if golden then Enum.Material.Foil else Enum.Material.SmoothPlastic
		local ribbonColor = if golden then Palette.DeepRed else Palette.Gold
		BuildUtil.Child(
			root,
			root,
			"Ribbon",
			Vector3.new(size.X + 0.05, size.Y + 0.05, 0.3),
			CFrame.new(),
			ribbonColor,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false }
		)
		BuildUtil.Child(
			root,
			root,
			"Ribbon",
			Vector3.new(0.3, size.Y + 0.05, size.Z + 0.05),
			CFrame.new(),
			ribbonColor,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false }
		)
		BuildUtil.Child(
			root,
			root,
			"Bow",
			Vector3.new(0.8, 0.5, 0.8),
			CFrame.new(0, size.Y / 2 + 0.2, 0),
			ribbonColor,
			Enum.Material.SmoothPlastic,
			{ Shape = Enum.PartType.Ball, CanCollide = false }
		)
		if golden then
			BuildUtil.PointLight(root, Palette.Gold, 1.5, 12)
			local sparkles = Instance.new("Sparkles")
			sparkles.SparkleColor = Palette.Gold
			sparkles.Parent = root
		end
	elseif itemId == "AmmoBox" then
		root.Color = Color3.fromRGB(70, 90, 50)
		root.Material = Enum.Material.Metal
		BuildUtil.Child(
			root,
			root,
			"Stripe",
			Vector3.new(size.X + 0.05, 0.3, size.Z + 0.05),
			CFrame.new(0, size.Y * 0.2, 0),
			Palette.Gold,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false }
		)
	elseif itemId == "RepairPlanks" then
		root.Transparency = 1
		for index = 1, 3 do
			BuildUtil.Child(
				root,
				root,
				"Plank",
				Vector3.new(size.X, 0.2, size.Z / 3 - 0.05),
				CFrame.new(0, 0, (index - 2) * size.Z / 3) * CFrame.Angles(0, rng:NextNumber(-0.06, 0.06), 0),
				Palette.Wood,
				Enum.Material.WoodPlanks,
				{ CanCollide = false }
			)
		end
	elseif itemId == "SteelShutter" then
		root.Color = Palette.Steel
		root.Material = Enum.Material.DiamondPlate
		BuildUtil.Child(
			root,
			root,
			"Stripe",
			Vector3.new(size.X + 0.05, 0.35, size.Z + 0.05),
			CFrame.new(0, 0, 0),
			Palette.Gold,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false }
		)
	elseif itemId == "Medkit" then
		root.Color = Palette.White
		root.Material = Enum.Material.SmoothPlastic
		BuildUtil.Child(
			root,
			root,
			"Cross",
			Vector3.new(size.X * 0.6, 0.1, 0.35),
			CFrame.new(0, size.Y / 2 + 0.02, 0),
			Palette.Red,
			Enum.Material.Neon,
			{ CanCollide = false }
		)
		BuildUtil.Child(
			root,
			root,
			"Cross",
			Vector3.new(0.35, 0.1, size.Z * 0.6),
			CFrame.new(0, size.Y / 2 + 0.02, 0),
			Palette.Red,
			Enum.Material.Neon,
			{ CanCollide = false }
		)
	end
end

function ItemFactory.Create(itemId: string, cf: CFrame, rng: Random?): BasePart
	local def = ExpressConfig.Items[itemId]
	assert(def, `[ItemFactory] unknown item {itemId}`)
	local random = rng or Random.new()
	local root = BuildUtil.Part({
		Name = itemId,
		Size = def.Size,
		CFrame = cf,
		Color = Palette.Wood,
		Material = Enum.Material.Wood,
		Anchored = true, -- settles as loot; ItemDragService unanchors on grab
		CanCollide = true,
	})
	root.CustomPhysicalProperties = PhysicalProperties.new(0.35, 0.9, 0.05)
	root:SetAttribute("ItemId", itemId)
	root:SetAttribute("Draggable", true)
	root:SetAttribute("HeldBy", 0)
	root:SetAttribute("FuelValue", def.Fuel)
	root:SetAttribute("SellValue", def.Sell)
	if def.Deliver then
		root:SetAttribute("DeliverValue", def.Deliver)
	end
	root:SetAttribute("Placeholder", true)
	decorate(itemId, root, random)
	BuildUtil.Billboard(root, def.DisplayName, def.Size.Y / 2 + 1.2, Palette.White, 24)
	return root
end

function ItemFactory.Spawn(run: RunUtil.Run, itemId: string, cf: CFrame, rideWith: BasePart?): BasePart?
	if run.ended or not ExpressConfig.Items[itemId] then
		return nil
	end
	local item = ItemFactory.Create(itemId, cf, run.rng)
	item:SetAttribute("RunId", run.id)
	item.Parent = run.itemsFolder
	if rideWith then
		BuildUtil.Weld(rideWith, item, "ItemWeld")
		item:SetAttribute("Welded", true)
	end
	local hook = ItemFactory.OnSpawned
	if hook then
		hook(run, item)
	end
	return item
end

-- Picks `count` items from a weighted loot table.
function ItemFactory.Roll(run: RunUtil.Run, tableName: string, count: number): { string }
	local weights = ExpressConfig.LootTables[tableName]
	local picks = {}
	if not weights then
		return picks
	end
	for _ = 1, count do
		local pick = RunUtil.WeightedPick(run.rng, weights)
		if pick then
			table.insert(picks, pick)
		end
	end
	return picks
end

return ItemFactory
