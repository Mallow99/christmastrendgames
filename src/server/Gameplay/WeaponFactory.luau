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

local function handlePart(tool: Tool, size: Vector3, color: Color3, material: Enum.Material): BasePart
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
	return handle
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

builders.SnowShovel = function(tool)
	local handle = handlePart(tool, Vector3.new(0.3, 0.3, 4.2), Palette.Wood, Enum.Material.Wood)
	decor(
		tool,
		handle,
		"Blade",
		Vector3.new(1.8, 0.15, 1.6),
		CFrame.new(0, 0, -2.6),
		Palette.Steel,
		Enum.Material.Metal
	)
	decor(
		tool,
		handle,
		"Grip",
		Vector3.new(0.9, 0.35, 0.35),
		CFrame.new(0, 0, 2),
		Palette.Red,
		Enum.Material.SmoothPlastic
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
			CFrame.new(0, 0, index * 0.45) * CFrame.Angles(0, 0, math.rad(30)),
			Palette.Red,
			Enum.Material.SmoothPlastic
		)
	end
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
	local handle = handlePart(tool, Vector3.new(0.5, 0.6, 3), Palette.Ice, Enum.Material.Ice)
	decor(
		tool,
		handle,
		"Stock",
		Vector3.new(0.45, 0.8, 1.2),
		CFrame.new(0, -0.15, 1.6),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	for index = -1, 1 do
		decor(
			tool,
			handle,
			"Icicle",
			Vector3.new(0.22, 0.22, 1.2),
			CFrame.new(index * 0.18, 0.1, -1.9) * CFrame.Angles(0, index * 0.08, 0),
			Color3.fromRGB(200, 235, 255),
			Enum.Material.Glass
		)
	end
	muzzle(handle, Vector3.new(0, 0.1, -2.4))
	tool.Grip = CFrame.new(0, -0.1, 0.5)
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
	local handle = handlePart(tool, Vector3.new(1.4, 1.4, 1.4), Palette.Snow, Enum.Material.Snow)
	decor(
		tool,
		handle,
		"Head",
		Vector3.new(1, 1, 1),
		CFrame.new(0, 1.1, 0),
		Palette.Snow,
		Enum.Material.Snow,
		Enum.PartType.Ball
	)
	decor(
		tool,
		handle,
		"Barrel",
		Vector3.new(0.3, 0.3, 1.2),
		CFrame.new(0, 1.1, -0.7),
		Palette.Iron,
		Enum.Material.Metal
	)
	muzzle(handle, Vector3.new(0, 1.1, -1.3))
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

local shapes: { [string]: { size: Vector3, color: Color3 } } = {
	PeppermintRevolver = { size = Vector3.new(0.5, 0.7, 1.6), color = Palette.Red },
	IcePickaxe = { size = Vector3.new(0.32, 0.32, 3), color = Palette.Ice },
	FrostbiteCarbine = { size = Vector3.new(0.45, 0.5, 4.6), color = Palette.Ice },
	FurnaceFlamer = { size = Vector3.new(1.1, 0.8, 2.6), color = Palette.Brass },
	TinselGatling = { size = Vector3.new(1.2, 1, 4), color = Palette.Gold },
	WarmthLantern = { size = Vector3.new(0.8, 1.4, 0.8), color = Palette.Gold },
	TowRope = { size = Vector3.new(0.8, 0.5, 1.1), color = Palette.Wood },
	Spyglass = { size = Vector3.new(0.46, 0.46, 2.1), color = Palette.Brass },
	FrostMine = { size = Vector3.new(1.3, 0.28, 1.3), color = Palette.Ice },
	HotCocoaThermos = { size = Vector3.new(0.65, 1.4, 0.65), color = Palette.Red },
}
for id, shape in shapes do
	local size, color = shape.size, shape.color
	builders[id] = function(tool)
		tool:SetAttribute("Placeholder", true)
		local handle = handlePart(tool, size, color, Enum.Material.Metal)
		muzzle(handle, Vector3.new(0, 0, -size.Z / 2))
		if id == "IcePickaxe" then
			decor(tool, handle, "PickHead", Vector3.new(1.8, 0.3, 0.4), CFrame.new(0, 0, -1.4), Palette.Steel)
		elseif id == "WarmthLantern" then
			BuildUtil.PointLight(handle, Palette.Gold, 3, Arsenal.LanternLightRange)
		elseif Arsenal.ById[id].Category == "Weapon" then
			decor(
				tool,
				handle,
				"Grip",
				Vector3.new(0.38, 0.8, 0.4),
				CFrame.new(0, -0.45, size.Z / 4),
				Palette.Iron
			)
		end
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
