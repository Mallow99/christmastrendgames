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

local BALL, CYL = Enum.PartType.Ball, Enum.PartType.Cylinder
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local function bit(
	root: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	extra: { [string]: any }?
): BasePart
	local options: { [string]: any } = { Shape = shape, CanCollide = false }
	if extra then
		for key, value in extra do
			options[key] = value
		end
	end
	return BuildUtil.Child(root, root, name, size, offset, color, material, options)
end

-- Items whose look is more than a tinted box. The root stays the physics body (size from ExpressConfig).
local DRESS: { [string]: (BasePart, Vector3, Random) -> () } = {}

function DRESS.Coal(root, size, rng)
	root.Transparency = 1
	local burlap = Color3.fromRGB(150, 112, 72)
	bit(
		root,
		"Sack",
		Vector3.new(size.X * 0.9, size.Y * 0.8, size.Z * 0.85),
		CFrame.new(0, -size.Y * 0.08, 0),
		burlap,
		Enum.Material.Fabric
	)
	bit(
		root,
		"Bulge",
		Vector3.one * size.Y * 0.95,
		CFrame.new(-size.X * 0.15, 0, 0),
		burlap,
		Enum.Material.Fabric,
		BALL
	)
	bit(
		root,
		"Tie",
		Vector3.new(0.35, 0.6, 0.6),
		CFrame.new(size.X * 0.42, size.Y * 0.2, 0) * CFrame.Angles(0, 0, math.rad(-30)),
		Palette.Red,
		Enum.Material.Fabric,
		CYL
	)
	for index = 1, 4 do
		bit(
			root,
			"Lump",
			Vector3.one * rng:NextNumber(0.45, 0.7),
			CFrame.new((index - 2.5) * 0.45, size.Y * 0.38, rng:NextNumber(-0.4, 0.4))
				* CFrame.Angles(index * 0.4, index * 0.7, 0),
			Palette.Coal,
			Enum.Material.Slate
		)
	end
end

function DRESS.CoalCrate(root, size, rng)
	root.Color = Color3.fromRGB(120, 82, 52)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			bit(
				root,
				"Post",
				Vector3.new(0.3, size.Y + 0.05, 0.3),
				CFrame.new(x * (size.X / 2 - 0.1), 0, z * (size.Z / 2 - 0.1)),
				Palette.DarkWood,
				Enum.Material.Wood
			)
		end
	end
	for _, y in { -0.5, 0.15 } do
		for _, side in { -1, 1 } do
			bit(
				root,
				"Slat",
				Vector3.new(size.X + 0.04, 0.32, 0.08),
				CFrame.new(0, y * size.Y / 1.2, side * (size.Z / 2 + 0.02)),
				Palette.Wood,
				Enum.Material.Wood
			)
			bit(
				root,
				"Slat",
				Vector3.new(0.08, 0.32, size.Z + 0.04),
				CFrame.new(side * (size.X / 2 + 0.02), y * size.Y / 1.2, 0),
				Palette.Wood,
				Enum.Material.Wood
			)
		end
	end
	for index = 1, 7 do
		-- Voxel coal: tumbled cubes rather than balls.
		bit(
			root,
			"Lump",
			Vector3.one * rng:NextNumber(0.6, 0.95),
			CFrame.new(rng:NextNumber(-1, 1), size.Y / 2 + 0.1, rng:NextNumber(-1, 1))
				* CFrame.Angles(index * 0.35, index * 0.9, 0),
			Palette.Coal,
			Enum.Material.Slate
		)
	end
end

function DRESS.StarlightCoal(root, size, rng)
	root.Transparency = 1
	for index = 1, 5 do
		bit(
			root,
			"Lump",
			Vector3.one * rng:NextNumber(0.8, 1.1),
			CFrame.new((index - 3) * 0.38, -size.Y * 0.2, rng:NextNumber(-0.4, 0.4))
				* CFrame.Angles(index * 0.3, index * 0.8, 0),
			Color3.fromRGB(28, 24, 40),
			Enum.Material.Slate
		)
	end
	for index = 1, 3 do
		bit(
			root,
			"Crystal",
			Vector3.new(0.3, rng:NextNumber(0.7, 1.1), 0.3),
			CFrame.new((index - 2) * 0.5, size.Y * 0.15, rng:NextNumber(-0.3, 0.3))
				* CFrame.Angles(rng:NextNumber(-0.4, 0.4), 0, rng:NextNumber(-0.5, 0.5)),
			Color3.fromRGB(140, 120, 255),
			Enum.Material.Neon
		)
	end
	BuildUtil.PointLight(root, Color3.fromRGB(150, 130, 255), 1.5, 10)
end

function DRESS.FragileParcel(root, size, _rng)
	root.Color = Color3.fromRGB(196, 160, 112)
	root.Material = Enum.Material.Cardboard
	bit(
		root,
		"Tape",
		Vector3.new(size.X + 0.02, 0.06, 0.4),
		CFrame.new(0, size.Y / 2, 0),
		Color3.fromRGB(220, 200, 150)
	)
	bit(
		root,
		"Tape",
		Vector3.new(0.4, 0.06, size.Z + 0.02),
		CFrame.new(0, size.Y / 2, 0),
		Color3.fromRGB(220, 200, 150)
	)
	for _, side in { -1, 1 } do
		bit(
			root,
			"Label",
			Vector3.new(size.X * 0.6, 0.4, 0.04),
			CFrame.new(0, 0.1, side * (size.Z / 2 + 0.02)),
			Palette.Red
		)
		bit(
			root,
			"Glass",
			Vector3.new(0.18, 0.3, 0.05),
			CFrame.new(size.X * 0.36, -0.35, side * (size.Z / 2 + 0.03)),
			Palette.Red
		)
	end
	bit(
		root,
		"String",
		Vector3.new(size.X + 0.04, 0.05, 0.05),
		CFrame.new(0, 0, size.Z / 2 + 0.03),
		Palette.White
	)
end

function DRESS.StarShard(root, size, _rng)
	root.Transparency = 1
	local gold = Color3.fromRGB(255, 215, 90)
	bit(root, "Core", Vector3.one * size.X * 0.45, CFrame.new(), gold, Enum.Material.Neon, BALL)
	for index = 0, 4 do
		local a = index * math.pi * 2 / 5
		bit(
			root,
			"Point",
			Vector3.new(0.32, size.X * 0.55, 0.2),
			CFrame.Angles(0, 0, a) * CFrame.new(0, size.X * 0.35, 0),
			gold,
			Enum.Material.Neon
		)
	end
	BuildUtil.PointLight(root, gold, 2, 14)
	local sparkles = Instance.new("Sparkles")
	sparkles.SparkleColor = gold
	sparkles.Parent = root
end

function DRESS.MailSack(root, size, _rng)
	root.Transparency = 1
	local canvas = Color3.fromRGB(226, 214, 186)
	bit(
		root,
		"Sack",
		Vector3.new(size.X * 0.9, size.Y * 0.85, size.Z * 0.9),
		CFrame.new(0, -size.Y * 0.06, 0),
		canvas,
		Enum.Material.Fabric
	)
	bit(
		root,
		"Stripe",
		Vector3.new(size.X * 0.92, 0.25, size.Z * 0.92),
		CFrame.new(0, -size.Y * 0.15, 0),
		Palette.Red,
		Enum.Material.Fabric
	)
	bit(
		root,
		"Neck",
		Vector3.new(0.5, size.Z * 0.55, size.Z * 0.55),
		CFrame.new(0, size.Y * 0.42, 0) * UPRIGHT,
		canvas,
		Enum.Material.Fabric,
		CYL
	)
	for index = -1, 1 do
		bit(
			root,
			"Letter",
			Vector3.new(0.6, 0.45, 0.04),
			CFrame.new(index * 0.2, size.Y * 0.6, index * 0.1) * CFrame.Angles(0, index * 0.5, index * 0.25),
			Palette.White
		)
	end
	bit(root, "Stamp", Vector3.new(0.12, 0.14, 0.05), CFrame.new(0.15, size.Y * 0.65, 0.05), Palette.Red)
end

local function decorate(itemId: string, root: BasePart, rng: Random)
	local size = root.Size
	local dress = DRESS[itemId]
	if dress then
		dress(root, size, rng)
		return
	end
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
		-- Voxel gift: a darker lid band, ribbons that run over the lid, and a blocky bow (knot + two loops).
		bit(
			root,
			"Lid",
			Vector3.new(size.X + 0.12, 0.3, size.Z + 0.12),
			CFrame.new(0, size.Y / 2 - 0.1, 0),
			root.Color:Lerp(Color3.new(0, 0, 0), 0.25),
			root.Material
		)
		bit(
			root,
			"Ribbon",
			Vector3.new(size.X + 0.16, size.Y + 0.12, 0.3),
			CFrame.new(0, 0.04, 0),
			ribbonColor,
			Enum.Material.SmoothPlastic
		)
		bit(
			root,
			"Ribbon",
			Vector3.new(0.3, size.Y + 0.11, size.Z + 0.17),
			CFrame.new(0, 0.04, 0),
			ribbonColor,
			Enum.Material.SmoothPlastic
		)
		bit(
			root,
			"Bow",
			Vector3.new(0.42, 0.42, 0.42),
			CFrame.new(0, size.Y / 2 + 0.3, 0),
			ribbonColor,
			Enum.Material.SmoothPlastic
		)
		for _, side in { -1, 1 } do
			bit(
				root,
				"BowLoop",
				Vector3.new(0.6, 0.36, 0.26),
				CFrame.new(side * 0.42, size.Y / 2 + 0.36, 0) * CFrame.Angles(0, 0, side * math.rad(25)),
				ribbonColor,
				Enum.Material.SmoothPlastic
			)
		end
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
		-- Military ammo can: stepped lid, carry handle on top, a brass latch and a row of cartridge tips.
		bit(
			root,
			"Lid",
			Vector3.new(size.X + 0.1, 0.22, size.Z + 0.1),
			CFrame.new(0, size.Y / 2 - 0.06, 0),
			Color3.fromRGB(52, 68, 38),
			Enum.Material.Metal
		)
		bit(
			root,
			"Handle",
			Vector3.new(size.X * 0.5, 0.18, 0.22),
			CFrame.new(0, size.Y / 2 + 0.14, 0),
			Palette.Black,
			Enum.Material.Metal
		)
		bit(
			root,
			"Latch",
			Vector3.new(0.3, 0.4, 0.1),
			CFrame.new(0, size.Y / 2 - 0.3, -size.Z / 2 - 0.07),
			Palette.Brass,
			Enum.Material.Metal
		)
		for index = -1, 1 do
			bit(
				root,
				"Cartridge",
				Vector3.new(0.18, 0.3, 0.18),
				CFrame.new(index * 0.3, size.Y / 2 + 0.2, size.Z / 2 - 0.25),
				Palette.Brass,
				Enum.Material.Metal
			)
		end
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
		-- First-aid case: red trim band, a carry handle and a red cross on the front face too.
		bit(
			root,
			"Trim",
			Vector3.new(size.X + 0.06, 0.18, size.Z + 0.06),
			CFrame.new(0, -size.Y / 2 + 0.2, 0),
			Palette.Red,
			Enum.Material.SmoothPlastic
		)
		for _, side in { -1, 1 } do
			bit(
				root,
				"Clasp",
				Vector3.new(0.24, 0.3, 0.08),
				CFrame.new(side * size.X * 0.32, size.Y / 2 - 0.2, -size.Z / 2 - 0.04),
				Palette.Iron,
				Enum.Material.Metal
			)
		end
		bit(
			root,
			"FrontCross",
			Vector3.new(size.X * 0.4, 0.22, 0.06),
			CFrame.new(0, 0.05, -size.Z / 2 - 0.03),
			Palette.Red,
			Enum.Material.Neon
		)
		bit(
			root,
			"FrontCross",
			Vector3.new(0.22, size.Y * 0.5, 0.06),
			CFrame.new(0, 0.05, -size.Z / 2 - 0.03),
			Palette.Red,
			Enum.Material.Neon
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
