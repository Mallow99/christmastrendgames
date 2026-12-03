--!strict
-- Builds placeholder weapon Tools. Every tool is a plain Roblox Tool whose `Handle` points its business end
-- along local -Z, with a `Muzzle` attachment for tracers. Gameplay state lives in tool attributes:
--   WeaponId, Kind, Cooldown, Range, Damage, Ammo, Magazine, Reserve, Uses, Reloading, ExpressWeapon
-- The server reads `ExpressConfig.Weapons` for authority; attributes are mirrored for the client presentation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Arsenal = require(ReplicatedStorage.Contracts.ArsenalConfig)
local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)

local Palette = BuildUtil.Palette

local WeaponFactory = {}

local function handlePart(tool: Tool, size: Vector3, color: Color3, material: Enum.Material): Part
	local handle = BuildUtil.Part({
		Name = "Handle",
		Size = size,
		CFrame = CFrame.new(),
		Color = color,
		Material = material,
		Anchored = false,
		CanCollide = false,
		Massless = true,
		Parent = tool,
	})
	return handle :: Part
end

local function decor(
	tool: Tool,
	handle: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
)
	local part = BuildUtil.Part({
		Name = name,
		Size = size,
		CFrame = handle.CFrame * offset,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Anchored = false,
		CanCollide = false,
		Massless = true,
		Shape = shape,
		Parent = tool,
	})
	BuildUtil.Weld(handle, part, "ToolWeld")
	return part
end

local function muzzle(handle: BasePart, offset: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Name = "Muzzle"
	attachment.Position = offset
	attachment.Parent = handle
end

local builders: { [string]: (Tool) -> () } = {}

builders.Sack = function(tool)
	tool.ToolTip = "Store up to 10 items (F to store / LMB to drop)"
	tool:SetAttribute("SackCount", 0)
	tool:SetAttribute("SackCapacity", 10)
	local burlap = Color3.fromRGB(154, 118, 76)
	local handle = handlePart(tool, Vector3.new(1.3, 1.5, 1.1), burlap, Enum.Material.Fabric)
	-- Stepped voxel sack: a wide belly block, a narrower base, a darker patch and a fringe at the open neck.
	decor(
		tool,
		handle,
		"SackBelly",
		Vector3.new(1.5, 1.1, 1.3),
		CFrame.new(0, -0.25, 0),
		burlap,
		Enum.Material.Fabric
	)
	decor(
		tool,
		handle,
		"SackBase",
		Vector3.new(1.2, 0.3, 1.0),
		CFrame.new(0, -0.9, 0),
		burlap:Lerp(Color3.new(0, 0, 0), 0.15),
		Enum.Material.Fabric
	)
	decor(
		tool,
		handle,
		"SackPatch",
		Vector3.new(0.5, 0.45, 0.06),
		CFrame.new(0.3, -0.3, -0.68),
		Color3.fromRGB(112, 84, 52),
		Enum.Material.Fabric
	)
	decor(
		tool,
		handle,
		"SackFringe",
		Vector3.new(0.95, 0.2, 0.95),
		CFrame.new(0, 1.04, 0),
		burlap:Lerp(Color3.new(1, 1, 1), 0.1),
		Enum.Material.Fabric
	)
	decor(
		tool,
		handle,
		"SackNeck",
		Vector3.new(0.75, 0.45, 0.75),
		CFrame.new(0, 0.72, 0),
		burlap,
		Enum.Material.Fabric
	)
	decor(
		tool,
		handle,
		"SackTie",
		Vector3.new(0.84, 0.16, 0.84),
		CFrame.new(0, 0.56, 0),
		Palette.Red,
		Enum.Material.Fabric
	)
	tool.Grip = CFrame.new(0, 0.25, -0.5)
end

builders.SnowShovel = function(tool)
	local handle = handlePart(tool, Vector3.new(0.28, 0.28, 3.8), Palette.Wood, Enum.Material.Wood)
	-- D-grip at the back, a steel collar, and a scooped blade with a raised rim.
	decor(
		tool,
		handle,
		"GripBar",
		Vector3.new(0.9, 0.22, 0.22),
		CFrame.new(0, 0, 2.25),
		Palette.Red,
		Enum.Material.SmoothPlastic
	)
	for _, x in { -0.4, 0.4 } do
		decor(
			tool,
			handle,
			"GripSide",
			Vector3.new(0.16, 0.16, 0.55),
			CFrame.new(x, 0, 1.98) * CFrame.Angles(0, x * 0.6, 0),
			Palette.Red,
			Enum.Material.SmoothPlastic
		)
	end
	decor(
		tool,
		handle,
		"Collar",
		Vector3.new(0.42, 0.42, 0.5),
		CFrame.new(0, 0, -1.95),
		Palette.Steel,
		Enum.Material.Metal
	)
	decor(
		tool,
		handle,
		"BladeRib",
		Vector3.new(0.14, 0.08, 1.2),
		CFrame.new(0, -0.01, -2.7) * CFrame.Angles(math.rad(-8), 0, 0),
		Color3.fromRGB(150, 156, 166),
		Enum.Material.Metal
	)
	decor(
		tool,
		handle,
		"Blade",
		Vector3.new(1.7, 0.1, 1.4),
		CFrame.new(0, -0.08, -2.75) * CFrame.Angles(math.rad(-8), 0, 0),
		Palette.Steel,
		Enum.Material.Metal
	)
	decor(
		tool,
		handle,
		"Lip",
		Vector3.new(1.7, 0.12, 0.2),
		CFrame.new(0, -0.17, -3.42) * CFrame.Angles(math.rad(-25), 0, 0),
		Color3.fromRGB(170, 176, 186),
		Enum.Material.Metal
	)
	for _, x in { -0.86, 0.86 } do
		decor(
			tool,
			handle,
			"Rim",
			Vector3.new(0.1, 0.3, 1.4),
			CFrame.new(x, 0.03, -2.75) * CFrame.Angles(math.rad(-8), 0, 0),
			Palette.Red,
			Enum.Material.Metal
		)
	end
	decor(
		tool,
		handle,
		"Snow",
		Vector3.new(1.2, 0.2, 0.8),
		CFrame.new(0, 0.06, -2.85),
		Palette.Snow,
		Enum.Material.Snow
	)
	muzzle(handle, Vector3.new(0, 0, -3.2))
	tool.Grip = CFrame.new(0, 0, 0.9)
end

builders.CandyCaneRifle = function(tool)
	local handle = handlePart(tool, Vector3.new(0.45, 0.55, 3.4), Palette.White, Enum.Material.SmoothPlastic)
	for index = -3, 3 do
		decor(
			tool,
			handle,
			"Stripe",
			Vector3.new(0.5, 0.6, 0.22),
			CFrame.new(0, 0, index * 0.45),
			Palette.Red,
			Enum.Material.SmoothPlastic
		)
	end
	-- Voxel rifle furniture: muzzle cap, scope mounts and lens, trigger guard.
	decor(
		tool,
		handle,
		"MuzzleCap",
		Vector3.new(0.55, 0.65, 0.2),
		CFrame.new(0, 0, -1.75),
		Palette.Red,
		Enum.Material.SmoothPlastic
	)
	for _, z in { -0.55, 0.15 } do
		decor(
			tool,
			handle,
			"ScopeMount",
			Vector3.new(0.14, 0.18, 0.14),
			CFrame.new(0, 0.33, z),
			Palette.Black,
			Enum.Material.Metal
		)
	end
	decor(
		tool,
		handle,
		"ScopeLens",
		Vector3.new(0.18, 0.18, 0.05),
		CFrame.new(0, 0.42, -0.725),
		Color3.fromRGB(120, 200, 255),
		Enum.Material.Neon
	)
	decor(
		tool,
		handle,
		"TriggerGuard",
		Vector3.new(0.12, 0.3, 0.45),
		CFrame.new(0, -0.42, 0.55),
		Palette.Black,
		Enum.Material.Metal
	)
	decor(
		tool,
		handle,
		"Hook",
		Vector3.new(0.45, 1.1, 0.45),
		CFrame.new(0, -0.35, 1.8),
		Palette.Red,
		Enum.Material.SmoothPlastic
	)
	decor(
		tool,
		handle,
		"Scope",
		Vector3.new(0.25, 0.25, 1),
		CFrame.new(0, 0.42, -0.2),
		Palette.Green,
		Enum.Material.Metal
	)
	muzzle(handle, Vector3.new(0, 0.05, -1.8))
	tool.Grip = CFrame.new(0, -0.1, 0.6)
end

builders.IcicleShotgun = function(tool)
	local handle =
		handlePart(tool, Vector3.new(0.45, 0.55, 2.2), Color3.fromRGB(120, 150, 190), Enum.Material.Metal) -- receiver
	decor(
		tool,
		handle,
		"Stock",
		Vector3.new(0.42, 0.7, 1.3),
		CFrame.new(0, -0.15, 1.6) * CFrame.Angles(math.rad(-8), 0, 0),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	decor(
		tool,
		handle,
		"Butt",
		Vector3.new(0.44, 0.85, 0.14),
		CFrame.new(0, -0.25, 2.25),
		Palette.Black,
		Enum.Material.SmoothPlastic
	)
	decor(
		tool,
		handle,
		"Grip",
		Vector3.new(0.3, 0.55, 0.3),
		CFrame.new(0, -0.45, 0.7) * CFrame.Angles(math.rad(-15), 0, 0),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	decor(
		tool,
		handle,
		"Pump",
		Vector3.new(0.42, 0.36, 0.8),
		CFrame.new(0, -0.18, -1.4),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	for index = -1, 1 do
		decor(
			tool,
			handle,
			"Icicle",
			Vector3.new(0.2 - math.abs(index) * 0.04, 0.2 - math.abs(index) * 0.04, 1.5),
			CFrame.new(index * 0.16, 0.12, -1.95) * CFrame.Angles(0, index * 0.06, 0),
			Color3.fromRGB(200, 235, 255),
			Enum.Material.Glass
		)
	end
	decor(
		tool,
		handle,
		"Frost",
		Vector3.new(0.5, 0.18, 0.5),
		CFrame.new(0, 0.32, -0.4),
		Color3.fromRGB(220, 245, 255),
		Enum.Material.Ice
	)
	decor(
		tool,
		handle,
		"Bead",
		Vector3.new(0.1, 0.1, 0.1),
		CFrame.new(0, 0.3, -2.65),
		Palette.Red,
		Enum.Material.Neon
	)
	-- Shell holder on the right of the stock with three red shells, plus a trigger guard.
	decor(
		tool,
		handle,
		"ShellHolder",
		Vector3.new(0.06, 0.32, 0.9),
		CFrame.new(0.24, -0.1, 1.55),
		Palette.Black,
		Enum.Material.Fabric
	)
	for index = -1, 1 do
		decor(
			tool,
			handle,
			"Shell",
			Vector3.new(0.1, 0.22, 0.2),
			CFrame.new(0.3, -0.1, 1.55 + index * 0.28),
			Palette.Red,
			Enum.Material.SmoothPlastic
		)
	end
	decor(
		tool,
		handle,
		"TriggerGuard",
		Vector3.new(0.12, 0.3, 0.4),
		CFrame.new(0, -0.42, 0.25),
		Palette.Black,
		Enum.Material.Metal
	)
	muzzle(handle, Vector3.new(0, 0.1, -2.7))
	tool.Grip = CFrame.new(0, -0.4, 0.6)
end

builders.PresentBomb = function(tool)
	local handle = handlePart(tool, Vector3.new(1.2, 1.2, 1.2), Palette.Red, Enum.Material.SmoothPlastic)
	decor(
		tool,
		handle,
		"Ribbon",
		Vector3.new(1.25, 1.25, 0.25),
		CFrame.new(),
		Palette.Gold,
		Enum.Material.SmoothPlastic
	)
	decor(
		tool,
		handle,
		"Ribbon",
		Vector3.new(0.25, 1.25, 1.25),
		CFrame.new(),
		Palette.Gold,
		Enum.Material.SmoothPlastic
	)
	decor(
		tool,
		handle,
		"Fuse",
		Vector3.new(0.15, 0.6, 0.15),
		CFrame.new(0, 0.85, 0),
		Palette.Black,
		Enum.Material.Fabric
	)
	muzzle(handle, Vector3.new(0, 0, -0.8))
	tool.Grip = CFrame.new(0, -0.2, 0)
end

builders.SnowballTurret = function(tool)
	-- Carried as a mini snowman, the same look the deployed turret has.
	local handle = handlePart(tool, Vector3.new(1.3, 1.3, 1.3), Palette.Snow, Enum.Material.Snow)
	handle.Shape = Enum.PartType.Ball
	decor(
		tool,
		handle,
		"Head",
		Vector3.new(0.9, 0.9, 0.9),
		CFrame.new(0, 0.95, 0),
		Palette.Snow,
		Enum.Material.Snow,
		Enum.PartType.Ball
	)
	decor(
		tool,
		handle,
		"Hat",
		Vector3.new(0.6, 0.55, 0.6),
		CFrame.new(0, 1.55, 0),
		Palette.Black,
		Enum.Material.SmoothPlastic
	)
	decor(
		tool,
		handle,
		"Brim",
		Vector3.new(0.9, 0.08, 0.9),
		CFrame.new(0, 1.3, 0),
		Palette.Black,
		Enum.Material.SmoothPlastic
	)
	decor(
		tool,
		handle,
		"Scarf",
		Vector3.new(1.0, 0.2, 1.0),
		CFrame.new(0, 0.55, 0),
		Palette.Red,
		Enum.Material.Fabric
	)
	decor(
		tool,
		handle,
		"Barrel",
		Vector3.new(0.9, 0.3, 0.3),
		CFrame.new(0, 0.95, -0.7) * CFrame.Angles(0, math.rad(90), 0),
		Palette.Iron,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	muzzle(handle, Vector3.new(0, 0.95, -1.15))
	tool.Grip = CFrame.new(0, -0.3, 0)
end

-- Present Cannon: a stubby brass barrel with a candy-striped band and a bow on the breech.
builders.PresentCannon = function(tool)
	local handle = handlePart(tool, Vector3.new(1, 1, 3.2), Palette.Brass, Enum.Material.Metal)
	decor(
		tool,
		handle,
		"Barrel",
		Vector3.new(1.5, 1.5, 3.4),
		CFrame.new(0, 0.1, -0.4) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Brass,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	decor(
		tool,
		handle,
		"Band",
		Vector3.new(0.4, 1.6, 1.6),
		CFrame.new(0, 0.1, -1.6) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Red,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	decor(
		tool,
		handle,
		"Bow",
		Vector3.new(0.9, 0.5, 0.5),
		CFrame.new(0, 0.9, 1),
		Palette.Gold,
		Enum.Material.SmoothPlastic
	)
	muzzle(handle, Vector3.new(0, 0.1, -2.2))
	tool.Grip = CFrame.new(0, -0.2, 0.6)
end

-- Arsenal gear (ArsenalConfig). Same conventions as the core weapons: the Handle is the main body, -Z is forward
-- (the Muzzle attachment marks where shots and effects leave), decoration is welded and massless.
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0) -- a cylinder's axis (local X) turned to run along -Z
local UPRIGHT_Y = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder's axis turned upright
local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local Metal, Wood, Neon, Glass =
	Enum.Material.Metal, Enum.Material.Wood, Enum.Material.Neon, Enum.Material.Glass

builders.PeppermintRevolver = function(tool)
	local handle = handlePart(tool, Vector3.new(0.32, 0.45, 1.1), Palette.Steel, Metal) -- frame
	decor(
		tool,
		handle,
		"Grip",
		Vector3.new(0.3, 0.85, 0.42),
		CFrame.new(0, -0.5, 0.45) * CFrame.Angles(math.rad(-18), 0, 0),
		Palette.DarkWood,
		Wood
	)
	-- The peppermint drum: red and white wedges around the cylinder.
	decor(
		tool,
		handle,
		"Drum",
		Vector3.new(0.5, 0.62, 0.62),
		CFrame.new(0, 0.02, -0.05) * ALONG_Z,
		Palette.White,
		nil,
		CYL
	)
	for i = 0, 2 do
		decor(
			tool,
			handle,
			"Swirl",
			Vector3.new(0.52, 0.64, 0.12),
			CFrame.new(0, 0.02, -0.05)
				* CFrame.Angles(0, 0, i * math.pi / 3)
				* CFrame.new(0, 0, 0)
				* ALONG_Z
				* CFrame.Angles(math.rad(i * 60), 0, 0),
			Palette.Red
		)
	end
	decor(
		tool,
		handle,
		"Barrel",
		Vector3.new(1.3, 0.2, 0.2),
		CFrame.new(0, 0.12, -1.05) * ALONG_Z,
		Palette.Red,
		nil,
		CYL
	)
	for i = 0, 2 do
		decor(
			tool,
			handle,
			"Stripe",
			Vector3.new(0.1, 0.22, 0.22),
			CFrame.new(0, 0.12, -0.65 - i * 0.35) * ALONG_Z,
			Palette.White,
			nil,
			CYL
		)
	end
	decor(
		tool,
		handle,
		"Sight",
		Vector3.new(0.06, 0.1, 0.06),
		CFrame.new(0, 0.26, -1.62),
		Palette.Gold,
		Metal
	)
	decor(
		tool,
		handle,
		"Hammer",
		Vector3.new(0.1, 0.2, 0.12),
		CFrame.new(0, 0.3, 0.5) * CFrame.Angles(math.rad(-30), 0, 0),
		Palette.Iron,
		Metal
	)
	decor(
		tool,
		handle,
		"TriggerGuard",
		Vector3.new(0.08, 0.06, 0.4),
		CFrame.new(0, -0.32, 0.05),
		Palette.Gold,
		Metal
	)
	muzzle(handle, Vector3.new(0, 0.12, -1.72))
	tool.Grip = CFrame.new(0, -0.45, 0.4)
end

builders.IcePickaxe = function(tool)
	local handle = handlePart(tool, Vector3.new(0.26, 0.26, 3.2), Palette.Wood, Wood) -- shaft along Z
	for i = 0, 2 do
		decor(
			tool,
			handle,
			"Wrap",
			Vector3.new(0.22, 0.3, 0.3),
			CFrame.new(0, 0, 1.0 + i * 0.25) * ALONG_Z,
			Color3.fromRGB(120, 40, 36),
			Enum.Material.Fabric,
			CYL
		)
	end
	decor(
		tool,
		handle,
		"Collar",
		Vector3.new(0.3, 0.34, 0.34),
		CFrame.new(0, 0, -1.45) * ALONG_Z,
		Palette.Steel,
		Metal,
		CYL
	)
	-- The head crosses the shaft end: a curved ice pick up top, a flat adze below.
	decor(tool, handle, "Eye", Vector3.new(0.34, 0.5, 0.4), CFrame.new(0, 0, -1.6), Palette.Steel, Metal)
	decor(
		tool,
		handle,
		"Pick",
		Vector3.new(0.2, 1.0, 0.3),
		CFrame.new(0, 0.62, -1.66) * CFrame.Angles(math.rad(-15), 0, 0),
		Palette.Ice,
		Enum.Material.Ice
	)
	decor(
		tool,
		handle,
		"PickTip",
		Vector3.new(0.16, 0.55, 0.22),
		CFrame.new(0, 1.2, -1.95) * CFrame.Angles(math.rad(-45), 0, 0),
		Palette.Ice,
		Enum.Material.Ice
	)
	decor(
		tool,
		handle,
		"Adze",
		Vector3.new(0.5, 0.65, 0.12),
		CFrame.new(0, -0.5, -1.65) * CFrame.Angles(math.rad(15), 0, 0),
		Palette.Ice,
		Enum.Material.Ice
	)
	decor(
		tool,
		handle,
		"Frost",
		Vector3.new(0.22, 0.22, 0.22),
		CFrame.new(0, 1.42, -2.12),
		Color3.fromRGB(210, 245, 255),
		Neon,
		BALL
	)
	muzzle(handle, Vector3.new(0, 1.3, -2.0))
	tool.Grip = CFrame.new(0, 0, 1.1)
end

builders.FrostbiteCarbine = function(tool)
	local handle = handlePart(tool, Vector3.new(0.4, 0.5, 2.0), Color3.fromRGB(60, 78, 100), Metal) -- receiver
	decor(
		tool,
		handle,
		"Stock",
		Vector3.new(0.34, 0.55, 1.3),
		CFrame.new(0, -0.08, 1.55) * CFrame.Angles(math.rad(-6), 0, 0),
		Color3.fromRGB(70, 110, 150),
		Wood
	)
	decor(tool, handle, "Butt", Vector3.new(0.36, 0.75, 0.16), CFrame.new(0, -0.15, 2.2), Palette.Iron, Metal)
	decor(
		tool,
		handle,
		"Grip",
		Vector3.new(0.28, 0.6, 0.32),
		CFrame.new(0, -0.5, 0.55) * CFrame.Angles(math.rad(-15), 0, 0),
		Palette.Iron,
		Metal
	)
	decor(
		tool,
		handle,
		"Magazine",
		Vector3.new(0.26, 0.7, 0.36),
		CFrame.new(0, -0.55, -0.2) * CFrame.Angles(math.rad(10), 0, 0),
		Palette.Ice,
		Enum.Material.Ice
	)
	decor(
		tool,
		handle,
		"Barrel",
		Vector3.new(2.2, 0.18, 0.18),
		CFrame.new(0, 0.1, -2.05) * ALONG_Z,
		Palette.Steel,
		Metal,
		CYL
	)
	decor(
		tool,
		handle,
		"Handguard",
		Vector3.new(0.36, 0.34, 1.0),
		CFrame.new(0, 0.02, -1.4),
		Color3.fromRGB(70, 110, 150),
		Wood
	)
	decor(
		tool,
		handle,
		"Scope",
		Vector3.new(1.0, 0.24, 0.24),
		CFrame.new(0, 0.45, -0.2) * ALONG_Z,
		Palette.Iron,
		Metal,
		CYL
	)
	decor(
		tool,
		handle,
		"Lens",
		Vector3.new(0.04, 0.22, 0.22),
		CFrame.new(0, 0.45, -0.72) * ALONG_Z,
		Color3.fromRGB(140, 220, 255),
		Neon,
		CYL
	)
	for i = 0, 2 do
		decor(
			tool,
			handle,
			"Crystal",
			Vector3.new(0.12, 0.3 - i * 0.05, 0.12),
			CFrame.new(0.12 - i * 0.12, 0.25, -2.4 - i * 0.3)
				* CFrame.Angles(math.rad(-20), 0, math.rad(15 - i * 15)),
			Palette.Ice,
			Enum.Material.Ice
		)
	end
	muzzle(handle, Vector3.new(0, 0.1, -3.15))
	tool.Grip = CFrame.new(0, -0.4, 0.5)
end

builders.FurnaceFlamer = function(tool)
	local handle = handlePart(tool, Vector3.new(0.5, 0.5, 1.6), Palette.Iron, Metal) -- body
	decor(
		tool,
		handle,
		"Tank",
		Vector3.new(1.1, 0.7, 0.7),
		CFrame.new(0, 0.45, 0.35) * ALONG_Z,
		Palette.Brass,
		Metal,
		CYL
	)
	decor(
		tool,
		handle,
		"TankCap",
		Vector3.new(0.12, 0.74, 0.74),
		CFrame.new(0, 0.45, 0.92) * ALONG_Z,
		Palette.Red,
		Metal,
		CYL
	)
	decor(
		tool,
		handle,
		"Gauge",
		Vector3.new(0.06, 0.3, 0.3),
		CFrame.new(0.36, 0.45, 0.35) * CFrame.Angles(0, 0, 0),
		Palette.White,
		nil,
		CYL
	)
	decor(
		tool,
		handle,
		"Grip",
		Vector3.new(0.28, 0.6, 0.3),
		CFrame.new(0, -0.5, 0.45) * CFrame.Angles(math.rad(-12), 0, 0),
		Palette.DarkWood,
		Wood
	)
	decor(
		tool,
		handle,
		"Nozzle",
		Vector3.new(1.2, 0.24, 0.24),
		CFrame.new(0, 0, -1.35) * ALONG_Z,
		Palette.Brass,
		Metal,
		CYL
	)
	decor(
		tool,
		handle,
		"Flare",
		Vector3.new(0.2, 0.42, 0.42),
		CFrame.new(0, 0, -1.98) * ALONG_Z,
		Palette.Brass,
		Metal,
		CYL
	)
	decor(
		tool,
		handle,
		"Pilot",
		Vector3.new(0.18, 0.18, 0.18),
		CFrame.new(0, -0.2, -2.0),
		Color3.fromRGB(255, 140, 40),
		Neon,
		BALL
	)
	decor(
		tool,
		handle,
		"Hose",
		Vector3.new(0.12, 0.12, 0.9),
		CFrame.new(0.28, 0.2, -0.3) * CFrame.Angles(math.rad(25), 0, 0),
		Palette.Black
	)
	muzzle(handle, Vector3.new(0, 0, -2.1))
	tool.Grip = CFrame.new(0, -0.45, 0.4)
end

builders.TinselGatling = function(tool)
	local handle = handlePart(tool, Vector3.new(0.8, 0.8, 1.6), Palette.Gold, Metal) -- housing
	for i = 0, 5 do
		local a = i * math.pi / 3
		decor(
			tool,
			handle,
			"Barrel",
			Vector3.new(2.2, 0.16, 0.16),
			CFrame.new(math.cos(a) * 0.24, math.sin(a) * 0.24, -1.85) * ALONG_Z,
			Palette.Steel,
			Metal,
			CYL
		)
	end
	for _, z in { -1.2, -2.85 } do
		decor(
			tool,
			handle,
			"Ring",
			Vector3.new(0.14, 0.75, 0.75),
			CFrame.new(0, 0, z) * ALONG_Z,
			Palette.Gold,
			Metal,
			CYL
		)
	end
	decor(
		tool,
		handle,
		"Drum",
		Vector3.new(0.6, 0.9, 0.9),
		CFrame.new(-0.6, -0.15, 0.2) * UPRIGHT_Y * CFrame.Angles(0, 0, 0),
		Palette.Red,
		Metal,
		CYL
	)
	decor(tool, handle, "Grip", Vector3.new(0.28, 0.6, 0.3), CFrame.new(0, -0.6, 0.45), Palette.Iron, Metal)
	decor(tool, handle, "TopHandle", Vector3.new(0.18, 0.18, 0.9), CFrame.new(0, 0.6, 0), Palette.Iron, Metal)
	for i = 0, 3 do
		decor(
			tool,
			handle,
			"Tinsel",
			Vector3.new(0.05, 0.6, 0.05),
			CFrame.new(0.42, -0.1, -0.5 + i * 0.3) * CFrame.Angles(0, 0, math.rad(12)),
			if i % 2 == 0 then Palette.Gold else Palette.Red,
			Enum.Material.Foil
		)
	end
	muzzle(handle, Vector3.new(0, 0, -3.0))
	tool.Grip = CFrame.new(0, -0.55, 0.45)
end

builders.WarmthLantern = function(tool)
	local handle = handlePart(tool, Vector3.new(0.7, 0.18, 0.7), Palette.Iron, Metal) -- base
	decor(
		tool,
		handle,
		"Glow",
		Vector3.new(0.55, 0.8, 0.55),
		CFrame.new(0, 0.5, 0),
		Color3.fromRGB(255, 205, 120),
		Neon
	)
	for _, x in { -0.3, 0.3 } do
		for _, z in { -0.3, 0.3 } do
			decor(
				tool,
				handle,
				"Post",
				Vector3.new(0.08, 0.9, 0.08),
				CFrame.new(x, 0.5, z),
				Palette.Brass,
				Metal
			)
		end
	end
	decor(tool, handle, "Cap", Vector3.new(0.75, 0.16, 0.75), CFrame.new(0, 0.98, 0), Palette.Iron, Metal)
	decor(tool, handle, "Dome", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, 1.1, 0), Palette.Iron, Metal, BALL)
	decor(tool, handle, "Bail", Vector3.new(0.08, 0.6, 0.08), CFrame.new(0, 1.5, 0), Palette.Brass, Metal)
	BuildUtil.PointLight(handle, Palette.Gold, 3, Arsenal.LanternLightRange)
	muzzle(handle, Vector3.new(0, 0.5, -0.4))
	tool.Grip = CFrame.new(0, 1.45, 0)
end

builders.TowRope = function(tool)
	local handle = handlePart(tool, Vector3.new(0.3, 0.3, 0.6), Palette.Wood, Enum.Material.Fabric) -- grip knot
	-- A coil: a ring of short rope segments.
	for i = 0, 9 do
		local a = i * math.pi / 5
		decor(
			tool,
			handle,
			"Coil",
			Vector3.new(0.18, 0.18, 0.4),
			CFrame.new(math.cos(a) * 0.55, math.sin(a) * 0.55 - 0.1, 0.1)
				* CFrame.Angles(0, 0, a)
				* CFrame.Angles(0, math.rad(90), 0),
			Color3.fromRGB(196, 160, 100),
			Enum.Material.Fabric
		)
	end
	-- The grappling hook out front.
	decor(tool, handle, "Shank", Vector3.new(0.12, 0.12, 0.8), CFrame.new(0, 0, -0.65), Palette.Steel, Metal)
	for i = 0, 2 do
		local a = i * math.pi * 2 / 3
		decor(
			tool,
			handle,
			"Prong",
			Vector3.new(0.08, 0.08, 0.45),
			CFrame.new(math.cos(a) * 0.15, math.sin(a) * 0.15, -1.0)
				* CFrame.Angles(math.sin(a) * 0.9, -math.cos(a) * 0.9, 0),
			Palette.Steel,
			Metal
		)
	end
	muzzle(handle, Vector3.new(0, 0, -1.2))
	tool.Grip = CFrame.new(0, 0, 0.1)
end

builders.Spyglass = function(tool)
	local handle = handlePart(tool, Vector3.new(0.9, 0.34, 0.34), Palette.Brass, Metal) -- eyepiece tube (axis X)
	handle.Shape = Enum.PartType.Cylinder
	handle.CFrame = ALONG_Z
	decor(
		tool,
		handle,
		"Tube2",
		Vector3.new(0.8, 0.44, 0.44),
		CFrame.new(-0.8, 0, 0),
		Color3.fromRGB(120, 40, 36),
		Enum.Material.Fabric,
		CYL
	)
	decor(
		tool,
		handle,
		"Tube3",
		Vector3.new(0.8, 0.54, 0.54),
		CFrame.new(-1.5, 0, 0),
		Palette.Brass,
		Metal,
		CYL
	)
	for _, x in { -0.42, -1.12, -1.88 } do
		decor(
			tool,
			handle,
			"Ring",
			Vector3.new(0.08, 0.6, 0.6),
			CFrame.new(x, 0, 0),
			Palette.Gold,
			Metal,
			CYL
		)
	end
	decor(
		tool,
		handle,
		"Lens",
		Vector3.new(0.04, 0.48, 0.48),
		CFrame.new(-1.92, 0, 0),
		Color3.fromRGB(160, 220, 255),
		Glass,
		CYL
	)
	muzzle(handle, Vector3.new(-1.95, 0, 0))
	tool.Grip = ALONG_Z:Inverse() * CFrame.new(0, 0, 0.2)
end

builders.FrostMine = function(tool)
	local handle = handlePart(tool, Vector3.new(0.3, 1.3, 1.3), Palette.Iron, Metal) -- puck (axis X)
	handle.Shape = Enum.PartType.Cylinder
	handle.CFrame = UPRIGHT_Y
	decor(
		tool,
		handle,
		"Ring",
		Vector3.new(0.12, 1.36, 1.36),
		CFrame.new(0.05, 0, 0),
		Color3.fromRGB(110, 220, 255),
		Neon,
		CYL
	)
	decor(
		tool,
		handle,
		"Crystal",
		Vector3.new(0.5, 0.3, 0.3),
		CFrame.new(0.35, 0, 0),
		Palette.Ice,
		Enum.Material.Ice
	)
	for i = 0, 3 do
		local a = i * math.pi / 2
		decor(
			tool,
			handle,
			"Prong",
			Vector3.new(0.35, 0.12, 0.12),
			CFrame.new(0.25, math.cos(a) * 0.5, math.sin(a) * 0.5),
			Palette.Ice,
			Enum.Material.Ice
		)
	end
	muzzle(handle, Vector3.new(0.3, 0, 0))
	tool.Grip = UPRIGHT_Y:Inverse()
end

builders.HotCocoaThermos = function(tool)
	local handle = handlePart(tool, Vector3.new(1.3, 0.62, 0.62), Palette.Red, Metal) -- flask (axis X)
	handle.Shape = Enum.PartType.Cylinder
	handle.CFrame = UPRIGHT_Y
	decor(tool, handle, "Cup", Vector3.new(0.35, 0.7, 0.7), CFrame.new(0.8, 0, 0), Palette.Steel, Metal, CYL)
	decor(
		tool,
		handle,
		"Band",
		Vector3.new(0.14, 0.66, 0.66),
		CFrame.new(-0.2, 0, 0),
		Palette.White,
		nil,
		CYL
	)
	decor(
		tool,
		handle,
		"Snowflake",
		Vector3.new(0.05, 0.3, 0.3),
		CFrame.new(0.15, 0, -0.32) * CFrame.Angles(math.rad(90), 0, 0),
		Palette.White,
		Neon,
		CYL
	)
	decor(tool, handle, "Handle", Vector3.new(0.9, 0.12, 0.12), CFrame.new(0, 0, 0.42), Palette.Iron, Metal)
	muzzle(handle, Vector3.new(1.0, 0, 0))
	tool.Grip = UPRIGHT_Y:Inverse()
end

-- The Snow Globe: shake it, throw it, and the snowstorm inside freezes everything it catches (CombatService).
local function globe(parent: Instance, root: BasePart, weld: (BasePart, BasePart) -> ())
	local function add(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?,
		transparency: number?
	)
		local part = BuildUtil.Part({
			Name = name,
			Size = size,
			CFrame = root.CFrame * offset,
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			Anchored = false,
			CanCollide = false,
			Massless = true,
			Shape = shape,
			Transparency = transparency,
			Parent = parent,
		})
		part.CanQuery = false
		weld(root, part)
	end
	add(
		"Base",
		Vector3.new(0.4, 1.05, 1.05),
		CFrame.new(0, -0.62, 0) * UPRIGHT_Y,
		Palette.DarkWood,
		Wood,
		CYL
	)
	add("BaseTrim", Vector3.new(0.1, 1.1, 1.1), CFrame.new(0, -0.44, 0) * UPRIGHT_Y, Palette.Gold, Metal, CYL)
	add("Tree", Vector3.new(0.3, 0.5, 0.3), CFrame.new(-0.15, -0.15, 0), Palette.Pine, nil)
	add("TreeTop", Vector3.new(0.18, 0.3, 0.18), CFrame.new(-0.15, 0.2, 0), Palette.Pine, nil)
	add("House", Vector3.new(0.32, 0.28, 0.3), CFrame.new(0.18, -0.24, 0.05), Palette.Red, nil)
	add("Roof", Vector3.new(0.38, 0.1, 0.36), CFrame.new(0.18, -0.05, 0.05), Palette.Snow, Enum.Material.Snow)
	add(
		"Snow",
		Vector3.new(0.9, 0.9, 0.9),
		CFrame.new(0, 0.05, 0),
		Color3.fromRGB(230, 245, 255),
		Neon,
		BALL,
		0.85
	)
end

builders.SnowGlobe = function(tool)
	local handle = handlePart(tool, Vector3.new(1.1, 1.1, 1.1), Color3.fromRGB(200, 235, 255), Glass) -- the glass
	handle.Shape = Enum.PartType.Ball
	handle.Transparency = 0.55
	globe(tool, handle, function(a, b)
		BuildUtil.Weld(a, b, "ToolWeld")
	end)
	muzzle(handle, Vector3.new(0, 0, -0.6))
	tool.Grip = CFrame.new(0, 0.55, 0)
end

-- The thrown globe: a physics ball (like the present bomb) wrapped around the same scene.
function WeaponFactory.BuildGlobe(cf: CFrame): BasePart
	local ball = BuildUtil.Part({
		Name = "SnowGlobe",
		Size = Vector3.new(1.2, 1.2, 1.2),
		CFrame = cf,
		Color = Color3.fromRGB(200, 235, 255),
		Material = Glass,
		Transparency = 0.5,
		Shape = BALL,
		Anchored = false,
		CanCollide = true,
	})
	globe(ball, ball, function(a, b)
		BuildUtil.Weld(a, b)
	end)
	local sparkle = Instance.new("Sparkles")
	sparkle.SparkleColor = Color3.fromRGB(180, 230, 255)
	sparkle.Parent = ball
	BuildUtil.PointLight(ball, Color3.fromRGB(150, 220, 255), 2, 10)
	return ball
end

-- Dresses a placed Frost Mine (SurvivalTools) so it reads as a trap, not a tile: a crystal, prongs, a glow ring.
function WeaponFactory.DecorateMine(mine: BasePart)
	local function add(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	)
		local part = BuildUtil.Part({
			Name = name,
			Size = size,
			CFrame = mine.CFrame * offset,
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			Anchored = mine.Anchored,
			CanCollide = false,
			Massless = true,
			Shape = shape,
			Parent = mine,
		})
		part.CanQuery = false
		part.CanTouch = false
		if not mine.Anchored then
			BuildUtil.Weld(mine, part)
		end
	end
	add("Housing", Vector3.new(0.3, 1.35, 1.35), CFrame.new(0, 0.05, 0) * UPRIGHT_Y, Palette.Iron, Metal, CYL)
	add(
		"Crystal",
		Vector3.new(0.4, 0.55, 0.4),
		CFrame.new(0, 0.4, 0) * CFrame.Angles(0, math.rad(45), 0),
		Palette.Ice,
		Enum.Material.Ice
	)
	for i = 0, 3 do
		local a = i * math.pi / 2
		add(
			"Prong",
			Vector3.new(0.12, 0.35, 0.12),
			CFrame.new(math.cos(a) * 0.55, 0.25, math.sin(a) * 0.55)
				* CFrame.Angles(math.sin(a) * 0.4, 0, -math.cos(a) * 0.4),
			Palette.Ice,
			Enum.Material.Ice
		)
	end
end

function WeaponFactory.GetDefinition(weaponId: string): ExpressConfig.WeaponDef?
	return Arsenal.ById[weaponId] or ExpressConfig.Weapons[weaponId]
end

function WeaponFactory.RegisterBuilder(weaponId: string, builder: (Tool) -> ())
	builders[weaponId] = builder
end

function WeaponFactory.Has(weaponId: string): boolean
	return builders[weaponId] ~= nil and WeaponFactory.GetDefinition(weaponId) ~= nil
end

function WeaponFactory.Create(weaponId: string): Tool
	local def = WeaponFactory.GetDefinition(weaponId)
	local builder = builders[weaponId]
	assert(def and builder, `[WeaponFactory] unknown weapon {weaponId}`)
	local tool = Instance.new("Tool")
	tool.Name = def.DisplayName
	tool.ToolTip = def.DisplayName
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("ExpressWeapon", true)
	tool:SetAttribute("WeaponId", weaponId)
	tool:SetAttribute("Kind", def.Kind)
	tool:SetAttribute("Cooldown", def.Cooldown)
	tool:SetAttribute("Range", def.Range)
	tool:SetAttribute("Damage", def.Damage)
	if def.Magazine then
		tool:SetAttribute("Magazine", def.Magazine)
		tool:SetAttribute("Ammo", def.Magazine)
		tool:SetAttribute("Reserve", def.Reserve or 0)
		tool:SetAttribute("Reloading", false)
	end
	if def.Uses then
		tool:SetAttribute("Uses", def.Uses)
	end
	if def.Pellets and def.Pellets > 1 then
		tool:SetAttribute("Pellets", def.Pellets)
	end
	if def.Spread then
		tool:SetAttribute("Spread", def.Spread)
	end
	builder(tool)
	return tool
end

-- A thrown Present Bomb (one physics part with a fizzing fuse).
function WeaponFactory.BuildBomb(cf: CFrame): BasePart
	local bomb = BuildUtil.Part({
		Name = "PresentBomb",
		Size = Vector3.new(1.3, 1.3, 1.3),
		CFrame = cf,
		Color = Palette.Red,
		Material = Enum.Material.SmoothPlastic,
		Anchored = false,
		CanCollide = true,
	})
	for _, size in { Vector3.new(1.35, 1.35, 0.25), Vector3.new(0.25, 1.35, 1.35) } do
		local ribbon = BuildUtil.Part({
			Name = "Ribbon",
			Size = size,
			CFrame = cf,
			Color = Palette.Gold,
			Anchored = false,
			CanCollide = false,
			Massless = true,
			Parent = bomb,
		})
		BuildUtil.Weld(bomb, ribbon)
	end
	local sparks = Instance.new("Sparkles")
	sparks.SparkleColor = Color3.fromRGB(255, 200, 80)
	sparks.Parent = bomb
	BuildUtil.PointLight(bomb, Color3.fromRGB(255, 150, 60), 2, 10)
	return bomb
end

-- The deployed snowman turret (also mounted on Armored Turret Flatbeds).
function WeaponFactory.BuildTurret(cf: CFrame, anchored: boolean): (Model, BasePart, BasePart)
	local model = BuildUtil.Model("SnowballTurret")
	local base = BuildUtil.Part({
		Name = "Base",
		Size = Vector3.new(2.6, 2.6, 2.6),
		CFrame = cf * CFrame.new(0, 1.3, 0),
		Color = Palette.Snow,
		Material = Enum.Material.Snow,
		Anchored = anchored,
		CanCollide = true,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	model.PrimaryPart = base
	local head = BuildUtil.Part({
		Name = "Head",
		Size = Vector3.new(1.8, 1.8, 1.8),
		CFrame = cf * CFrame.new(0, 3.1, 0),
		Color = Palette.Snow,
		Material = Enum.Material.Snow,
		Anchored = false,
		CanCollide = false,
		Massless = true,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	local swivel = Instance.new("Motor6D")
	swivel.Name = "Swivel"
	swivel.Part0 = base
	swivel.Part1 = head
	swivel.C0 = CFrame.new(0, 1.8, 0)
	swivel.C1 = CFrame.new()
	swivel.Parent = base
	local function onHead(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	)
		local part = BuildUtil.Part({
			Name = name,
			Size = size,
			CFrame = head.CFrame * offset,
			Color = color,
			Material = material,
			Anchored = false,
			CanCollide = false,
			Massless = true,
			Shape = shape,
			Parent = model,
		})
		BuildUtil.Weld(head, part, "TurretWeld")
		return part
	end
	local barrel = onHead(
		"Barrel",
		Vector3.new(0.5, 0.5, 2.2),
		CFrame.new(0, 0, -1.3),
		Palette.Iron,
		Enum.Material.Metal
	)
	local muzzleAttachment = Instance.new("Attachment")
	muzzleAttachment.Name = "Muzzle"
	muzzleAttachment.Position = Vector3.new(0, 0, -1.1)
	muzzleAttachment.Parent = barrel
	onHead(
		"HatBrim",
		Vector3.new(1.8, 0.15, 1.8),
		CFrame.new(0, 0.85, 0),
		Palette.Black,
		Enum.Material.SmoothPlastic
	)
	onHead(
		"HatTop",
		Vector3.new(1.1, 1, 1.1),
		CFrame.new(0, 1.35, 0),
		Palette.Black,
		Enum.Material.SmoothPlastic
	)
	onHead(
		"Nose",
		Vector3.new(0.25, 0.25, 0.6),
		CFrame.new(0.45, -0.1, -0.85),
		Color3.fromRGB(255, 140, 40),
		Enum.Material.SmoothPlastic
	)
	for _, side in { -1, 1 } do
		onHead(
			"Eye",
			Vector3.new(0.2, 0.2, 0.2),
			CFrame.new(side * 0.35, 0.3, -0.85),
			Palette.Black,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
	return model, base, barrel
end

return WeaponFactory
