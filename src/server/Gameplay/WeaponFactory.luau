--!strict
-- Builds placeholder weapon Tools. Every tool is a plain Roblox Tool whose `Handle` points its business end
-- along local -Z, with a `Muzzle` attachment for tracers. Gameplay state lives in tool attributes:
--   WeaponId, Kind, Cooldown, Range, Damage, Ammo, Magazine, Reserve, Uses, Reloading, ExpressWeapon
-- The server reads `ExpressConfig.Weapons` for authority; attributes are mirrored for the client presentation.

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

function WeaponFactory.RegisterBuilder(weaponId: string, builder: (Tool) -> ())
	builders[weaponId] = builder
end

function WeaponFactory.Has(weaponId: string): boolean
	return builders[weaponId] ~= nil and ExpressConfig.Weapons[weaponId] ~= nil
end

function WeaponFactory.Create(weaponId: string): Tool
	local def = ExpressConfig.Weapons[weaponId]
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
	builder(tool)
	return tool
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
