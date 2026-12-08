--!strict
-- Builds physical loot items (coal, firewood, gift crates, golden gifts, ammo, medkits).
-- Every item is one physics root part (attributes: ItemId, Draggable, HeldBy, FuelValue, SellValue) with
-- massless, non-colliding decoration welded on, so dragging, welding and burning only touch the root.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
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

-- A Frozen Fish from an Ice-Fishing Camp halt: silver body, darker back, tail and a frosty eye.
function DRESS.FrozenFish(root, size, _rng)
	root.Color = Color3.fromRGB(150, 172, 186)
	root.Material = Enum.Material.SmoothPlastic
	bit(
		root,
		"Back",
		Vector3.new(size.X * 0.8, 0.12, size.Z * 0.5),
		CFrame.new(-0.05, size.Y / 2 + 0.04, 0),
		Color3.fromRGB(70, 96, 120),
		Enum.Material.SmoothPlastic
	)
	bit(
		root,
		"Tail",
		Vector3.new(0.5, size.Y * 0.9, size.Z * 1.1),
		CFrame.new(-size.X / 2 - 0.2, 0, 0) * CFrame.Angles(0, 0, math.rad(45)),
		Color3.fromRGB(110, 140, 160),
		Enum.Material.SmoothPlastic
	)
	for _, side in { -1, 1 } do
		bit(
			root,
			"Eye",
			Vector3.new(0.14, 0.14, 0.06),
			CFrame.new(size.X / 2 - 0.25, 0.08, side * (size.Z / 2 + 0.02)),
			Palette.Black,
			Enum.Material.SmoothPlastic
		)
	end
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

-- Dec 3 trail supplies (ChatGPT's ids) and defences (Gemini's ids). No rng draws, so loot rolls are unchanged.

-- A Candy Bond: a cream certificate with a striped red/green border and a gold wax seal.
function DRESS.CandyBond(root, size, _rng)
	root.Color = Color3.fromRGB(246, 236, 210)
	root.Material = Enum.Material.SmoothPlastic
	for _, side in { -1, 1 } do
		bit(
			root,
			"BondEdge",
			Vector3.new(size.X + 0.04, size.Y + 0.02, 0.12),
			CFrame.new(0, 0, side * (size.Z / 2 - 0.05)),
			Palette.Red
		)
		bit(
			root,
			"BondEdge",
			Vector3.new(0.12, size.Y + 0.02, size.Z + 0.04),
			CFrame.new(side * (size.X / 2 - 0.05), 0, 0),
			Palette.Green
		)
	end
	bit(
		root,
		"BondSeal",
		Vector3.new(0.38, 0.06, 0.38),
		CFrame.new(size.X * 0.25, size.Y / 2 + 0.02, size.Z * 0.15),
		Palette.Gold,
		Enum.Material.Foil
	)
	bit(
		root,
		"BondText",
		Vector3.new(size.X * 0.45, 0.02, 0.1),
		CFrame.new(-size.X * 0.1, size.Y / 2 + 0.01, -size.Z * 0.15),
		Palette.DarkWood
	)
	BuildUtil.PointLight(root, Palette.Gold, 0.8, 8)
	local sparkles = Instance.new("Sparkles")
	sparkles.SparkleColor = Palette.Gold
	sparkles.Parent = root
end

-- Knit Helmet: a striped beanie dome with a folded rim and a pom-pom.
function DRESS.KnitHelmet(root, size, _rng)
	root.Transparency = 1
	bit(
		root,
		"Beanie",
		Vector3.new(size.X * 0.95, size.Y * 0.75, size.Z * 0.95),
		CFrame.new(0, size.Y * 0.05, 0),
		Palette.Red,
		Enum.Material.Fabric
	)
	bit(
		root,
		"BeanieStripe",
		Vector3.new(size.X * 0.97, 0.18, size.Z * 0.97),
		CFrame.new(0, size.Y * 0.18, 0),
		Palette.White,
		Enum.Material.Fabric
	)
	bit(
		root,
		"BeanieRim",
		Vector3.new(size.X, 0.25, size.Z),
		CFrame.new(0, -size.Y * 0.32, 0),
		Palette.DeepRed,
		Enum.Material.Fabric
	)
	bit(
		root,
		"PomPom",
		Vector3.one * 0.45,
		CFrame.new(0, size.Y * 0.5, 0),
		Palette.White,
		Enum.Material.Fabric,
		BALL
	)
end

-- Padded Coat: a folded quilted coat with stitched rows, toggles and a fur collar.
function DRESS.PaddedCoat(root, size, _rng)
	root.Color = Color3.fromRGB(46, 84, 140)
	root.Material = Enum.Material.Fabric
	for row = -1, 1 do
		bit(
			root,
			"Quilt",
			Vector3.new(size.X + 0.03, 0.06, 0.06),
			CFrame.new(0, size.Y / 2 + 0.01, row * size.Z * 0.28),
			Color3.fromRGB(30, 60, 104)
		)
	end
	bit(
		root,
		"Collar",
		Vector3.new(size.X * 0.7, 0.3, 0.4),
		CFrame.new(0, size.Y / 2 + 0.1, size.Z / 2 - 0.2),
		Color3.fromRGB(235, 228, 214),
		Enum.Material.Fabric
	)
	for i = -1, 1 do
		bit(
			root,
			"Toggle",
			Vector3.new(0.12, 0.08, 0.3),
			CFrame.new(size.X * 0.15, size.Y / 2 + 0.03, i * 0.35),
			Palette.Gold,
			Enum.Material.Metal
		)
	end
end

-- Bandage roll: white wound cylinder, a red cross band and a loose tail.
function DRESS.Bandage(root, size, _rng)
	root.Transparency = 1
	bit(
		root,
		"Roll",
		Vector3.new(size.X * 0.8, size.Y * 0.95, size.Y * 0.95),
		CFrame.new(),
		Palette.White,
		Enum.Material.Fabric,
		CYL
	)
	bit(
		root,
		"RollBand",
		Vector3.new(0.18, size.Y, size.Y),
		CFrame.new(),
		Palette.Red,
		Enum.Material.SmoothPlastic,
		CYL
	)
	bit(
		root,
		"RollTail",
		Vector3.new(size.X * 0.5, 0.05, 0.4),
		CFrame.new(size.X * 0.2, -size.Y * 0.47, size.Z * 0.35),
		Palette.White,
		Enum.Material.Fabric
	)
end

-- Hot Cocoa: a red mug with a handle, cocoa, marshmallows and a wisp of steam.
function DRESS.HotCocoa(root, size, _rng)
	root.Transparency = 1
	bit(
		root,
		"Mug",
		Vector3.new(size.Y * 0.85, size.X * 0.8, size.Z * 0.8),
		CFrame.new(0, -size.Y * 0.05, 0) * UPRIGHT,
		Palette.Red,
		Enum.Material.SmoothPlastic,
		CYL
	)
	bit(
		root,
		"MugHandle",
		Vector3.new(0.2, 0.5, 0.35),
		CFrame.new(size.X * 0.48, 0, 0),
		Palette.Red,
		Enum.Material.SmoothPlastic
	)
	bit(
		root,
		"Cocoa",
		Vector3.new(0.06, size.X * 0.68, size.Z * 0.68),
		CFrame.new(0, size.Y * 0.36, 0) * UPRIGHT,
		Palette.DarkWood,
		Enum.Material.SmoothPlastic,
		CYL
	)
	for i = -1, 1 do
		bit(
			root,
			"Marshmallow",
			Vector3.new(0.2, 0.15, 0.2),
			CFrame.new(i * 0.18, size.Y * 0.42, i * 0.1),
			Palette.White
		)
	end
	local steam = Instance.new("ParticleEmitter")
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(Color3.new(1, 1, 1))
	steam.Transparency = NumberSequence.new(0.6, 1)
	steam.Size = NumberSequence.new(0.2, 0.6)
	steam.Lifetime = NumberRange.new(1, 1.6)
	steam.Speed = NumberRange.new(1, 2)
	steam.Rate = 3
	steam.EmissionDirection = Enum.NormalId.Top
	steam.Parent = root
end

-- Dropped bandit rifle: a candy-cane rifle lying on its side.
function DRESS.BanditRifle(root, size, _rng)
	root.Color = Palette.White
	root.Material = Enum.Material.SmoothPlastic
	for i = -2, 2 do
		bit(
			root,
			"RifleStripe",
			Vector3.new(0.24, size.Y + 0.04, size.Z + 0.04),
			CFrame.new(i * size.X * 0.18, 0, 0),
			Palette.Red
		)
	end
	bit(
		root,
		"RifleStock",
		Vector3.new(0.8, size.Y + 0.1, size.Z + 0.25),
		CFrame.new(size.X / 2 - 0.3, 0, 0.1),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	bit(
		root,
		"RifleMuzzle",
		Vector3.new(0.2, size.Y * 0.6, size.Z * 0.6),
		CFrame.new(-size.X / 2 - 0.05, 0, 0),
		Palette.Iron,
		Enum.Material.Metal
	)
end

-- The caught Aurora Reindeer (World/AuroraReindeer): lying down with its legs tucked, tied with red rope,
-- neon antlers and mane still glowing. Head toward -Z.
function DRESS.AuroraReindeer(root, size, _rng)
	root.Transparency = 1
	local coat = Color3.fromRGB(232, 244, 255)
	local belly = Color3.fromRGB(206, 226, 250)
	local antler = Color3.fromRGB(110, 255, 220)
	local mane = Color3.fromRGB(170, 120, 255)
	local deco = { CanQuery = false }
	bit(
		root,
		"Body",
		Vector3.new(size.X * 0.72, size.Y * 0.6, size.Z * 0.7),
		CFrame.new(0, -size.Y * 0.12, size.Z * 0.08),
		coat,
		Enum.Material.SmoothPlastic
	)
	bit(
		root,
		"Belly",
		Vector3.new(size.X * 0.62, size.Y * 0.2, size.Z * 0.6),
		CFrame.new(0, -size.Y * 0.38, size.Z * 0.08),
		belly,
		Enum.Material.SmoothPlastic,
		nil,
		deco
	)
	bit(
		root,
		"Neck",
		Vector3.new(0.7, 0.9, 0.9),
		CFrame.new(0, size.Y * 0.08, -size.Z * 0.3),
		coat,
		Enum.Material.SmoothPlastic,
		nil,
		deco
	)
	bit(
		root,
		"Head",
		Vector3.new(0.9, 0.85, 1.2),
		CFrame.new(0, size.Y * 0.12, -size.Z * 0.4),
		coat,
		Enum.Material.SmoothPlastic,
		nil,
		deco
	)
	bit(
		root,
		"Snout",
		Vector3.new(0.6, 0.5, 0.5),
		CFrame.new(0, size.Y * 0.06, -size.Z * 0.49),
		belly,
		Enum.Material.SmoothPlastic,
		nil,
		deco
	)
	for _, side in { -1, 1 } do
		-- Tucked legs: a folded block under each flank.
		for _, z in { -0.22, 0.3 } do
			bit(
				root,
				"TuckedLeg",
				Vector3.new(0.5, 0.4, 1.1),
				CFrame.new(side * size.X * 0.36, -size.Y * 0.4, size.Z * z),
				coat,
				Enum.Material.SmoothPlastic,
				nil,
				deco
			)
		end
		bit(
			root,
			"Antler",
			Vector3.new(0.18, 1.3, 0.18),
			CFrame.new(side * 0.3, size.Y * 0.12 + 1, -size.Z * 0.37)
				* CFrame.Angles(0, 0, math.rad(side * -20)),
			antler,
			Enum.Material.Neon,
			nil,
			deco
		)
		bit(
			root,
			"AntlerTine",
			Vector3.new(0.14, 0.6, 0.14),
			CFrame.new(side * 0.55, size.Y * 0.12 + 1.2, -size.Z * 0.42)
				* CFrame.Angles(math.rad(-30), 0, math.rad(side * -45)),
			antler,
			Enum.Material.Neon,
			nil,
			deco
		)
	end
	for index = 0, 2 do
		bit(
			root,
			"AuroraMane",
			Vector3.new(0.25, 0.2, 0.9),
			CFrame.new(0, size.Y * 0.2 - index * 0.05, -size.Z * 0.22 + index * 0.85),
			if index % 2 == 0 then mane else antler,
			Enum.Material.Neon,
			nil,
			deco
		)
	end
	for _, z in { -0.12, 0.25 } do
		bit(
			root,
			"Rope",
			Vector3.new(size.X * 0.76, size.Y * 0.62, 0.22),
			CFrame.new(0, -size.Y * 0.12, size.Z * z),
			Palette.Red,
			Enum.Material.Fabric,
			nil,
			deco
		)
	end
	BuildUtil.PointLight(root, antler, 1.6, 16)
end

-- Lightning rod (Gemini's storm defence): a copper spike on a weighted base with a glass insulator.
function DRESS.LightningRod(root, size, _rng)
	root.Transparency = 1
	root:SetAttribute("LightningRod", true)
	bit(
		root,
		"RodBase",
		Vector3.new(size.X * 0.9, 0.4, size.Z * 0.9),
		CFrame.new(0, -size.Y / 2 + 0.2, 0),
		Palette.Iron,
		Enum.Material.Metal
	)
	bit(
		root,
		"RodShaft",
		Vector3.new(0.18, size.Y * 0.95, 0.18),
		CFrame.new(0, 0.1, 0),
		Color3.fromRGB(190, 110, 60),
		Enum.Material.Metal
	)
	bit(
		root,
		"RodInsulator",
		Vector3.new(0.45, 0.35, 0.45),
		CFrame.new(0, -size.Y * 0.2, 0),
		Palette.Ice,
		Enum.Material.Glass
	)
	bit(
		root,
		"RodTip",
		Vector3.new(0.3, 0.3, 0.3),
		CFrame.new(0, size.Y / 2 + 0.05, 0),
		Color3.fromRGB(255, 220, 120),
		Enum.Material.Neon,
		BALL
	)
end

-- Barbed wire coil (Gemini's barricade): a row of steel loops with spiky barbs on two posts.
function DRESS.BarbedWire(root, size, _rng)
	root.Transparency = 1
	local loops = math.max(3, math.floor(size.X / 0.7))
	for i = 0, loops - 1 do
		local x = -size.X / 2 + (i + 0.5) * size.X / loops
		bit(
			root,
			"WireLoop",
			Vector3.new(0.08, size.Y * 0.85, size.Y * 0.85),
			CFrame.new(x, 0, 0),
			Palette.Steel,
			Enum.Material.Metal,
			CYL,
			{ Transparency = 0.1 }
		)
		bit(
			root,
			"Barb",
			Vector3.new(0.1, 0.35, 0.1),
			CFrame.new(x, size.Y * 0.4, 0) * CFrame.Angles(0, 0, math.rad(45)),
			Palette.Iron,
			Enum.Material.Metal
		)
	end
	for _, side in { -1, 1 } do
		bit(
			root,
			"WirePost",
			Vector3.new(0.25, size.Y, 0.25),
			CFrame.new(side * size.X / 2, 0, 0),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
end

-- The compact Frozen Remains (the ragdoll's fallback, Gameplay/RagdollRemains): a block of ice with a frozen elf
-- curled inside, a hat and a boot poking out.
function DRESS.FrozenRemains(root, size, rng)
	root.Color = Color3.fromRGB(196, 228, 248)
	root.Material = Enum.Material.Ice
	root.Transparency = 0.25
	bit(
		root,
		"Body",
		Vector3.new(size.X * 0.6, size.Y * 0.55, size.Z * 0.55),
		CFrame.new(0, -0.05, 0) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0),
		Color3.fromRGB(70, 96, 108),
		Enum.Material.SmoothPlastic
	)
	bit(
		root,
		"Boot",
		Vector3.new(0.5, 0.45, 0.4),
		CFrame.new(size.X / 2 + 0.15, -size.Y / 2 + 0.25, 0.2),
		Palette.Black,
		Enum.Material.SmoothPlastic
	)
	bit(
		root,
		"Hat",
		Vector3.new(0.7, 0.35, 0.7),
		CFrame.new(-size.X / 2 + 0.25, size.Y / 2 + 0.1, -0.2) * CFrame.Angles(0, 0, math.rad(20)),
		Color3.fromRGB(150, 60, 70),
		Enum.Material.Fabric
	)
	for index = 1, 2 do
		bit(
			root,
			"Frost",
			Vector3.new(0.5, 0.3, 0.5),
			CFrame.new((index - 1.5) * size.X * 0.5, size.Y / 2 + 0.05, (index - 1.5) * 0.4),
			Palette.Snow,
			Enum.Material.Snow
		)
	end
end

-- An AI-generated model for this item (Contracts/AssetIds.ItemMeshes), shown with a SpecialMesh on the physics part:
-- scaled uniformly to fit inside the item's size and seated on its bottom face. Returns false if there is none.
local function dressWithMesh(itemId: string, root: BasePart, rng: Random): boolean
	local variants = (AssetIds :: any).ItemMeshes and (AssetIds :: any).ItemMeshes[itemId]
	if type(variants) ~= "table" or #variants == 0 then
		return false
	end
	local entry = variants[rng:NextInteger(1, #variants)]
	local native: Vector3 = entry.size
	local size = root.Size
	local fit = math.min(size.X / native.X, size.Y / native.Y, size.Z / native.Z)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "ItemMesh"
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = `rbxassetid://{entry.mesh}`
	mesh.TextureId = `rbxassetid://{entry.texture}`
	mesh.Scale = Vector3.new(fit, fit, fit)
	mesh.Offset = Vector3.new(0, -(size.Y - native.Y * fit) / 2, 0)
	mesh.Parent = root
	root.Color = Color3.new(1, 1, 1)
	root.Material = Enum.Material.SmoothPlastic
	root:SetAttribute("Placeholder", nil)
	root:SetAttribute("ItemMesh", entry.mesh)
	return true
end

local function decorate(itemId: string, root: BasePart, rng: Random)
	if dressWithMesh(itemId, root, rng) then
		return
	end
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
	-- Plain presents go unlabelled: six of them stack on the depot dock (and later in the cars), and their name
	-- tags piled into an unreadable smear. Lost and Golden presents keep theirs, since those are worth spotting.
	if itemId ~= "Present" then
		local labelRange = if def.Deliver then 10 else 12 -- names show only up close; the prompt names it too
		BuildUtil.Billboard(root, def.DisplayName, def.Size.Y / 2 + 1.2, Palette.White, labelRange)
	end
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
