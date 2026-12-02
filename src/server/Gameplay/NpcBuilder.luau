--!strict
-- Builds blocky placeholder characters for passengers and enemies from parts.
--
-- Rig contract (so real art can replace it):
--   * `HumanoidRootPart` (invisible, 2x2x1 * scale) is the root; the feet sit `PivotHeight(scale)` below it.
--   * Body parts: Torso, Head, Left Arm, Right Arm, Left Leg, Right Leg, joined by Motor6Ds named
--     RootJoint, Neck, Left Shoulder, Right Shoulder, Left Hip, Right Hip with stock R6 C0/C1 frames scaled by
--     `RigScale` (attribute). Clients animate them through `Motor6D.Transform` (client `NpcAnimator`).
--   * Eyes are parts `LeftEye` / `RightEye` welded to the head (mimic tells recolour them).
--   * Passengers have no Humanoid (the root is anchored); enemies get a Humanoid with HipHeight set, so the
--     non-colliding limbs never trip the physics.

local BuildUtil = require(script.Parent.BuildUtil)

local Palette = BuildUtil.Palette

local NpcBuilder = {}

export type NpcSpec = {
	name: string,
	scale: number,
	skin: Color3,
	shirt: Color3,
	pants: Color3,
	hat: string?, -- "Beanie" | "ElfHat" | "TopHat" | "Earmuffs" | "Horns" | "Helmet" | "Crown" | "None"
	hatColor: Color3?,
	scarf: Color3?,
	eyeColor: Color3?,
	material: Enum.Material?,
	humanoid: boolean,
	health: number?,
	walkSpeed: number?,
	displayName: string?,
	castShadow: boolean?,
}

function NpcBuilder.PivotHeight(scale: number): number
	return 3 * scale
end

-- Stock R6 joint frames (docs/MODELING.md §1), so standard R6 KeyframeSequences, the Animation Editor and the
-- generated clips in `ReplicatedStorage.Anim` all pose these rigs correctly. Positions scale with the NPC.
local ROOT_ROTATION = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local RIGHT_ROTATION = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local LEFT_ROTATION = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)

export type JointDef = {
	name: string,
	part0: string,
	part1: string,
	c0: Vector3, -- C0 position (rig units, multiplied by the NPC's scale)
	c1: Vector3, -- C1 position
	rotation: CFrame, -- shared by C0 and C1
}

local function joint(
	name: string,
	part0: string,
	part1: string,
	c0: Vector3,
	c1: Vector3,
	rotation: CFrame
): JointDef
	return { name = name, part0 = part0, part1 = part1, c0 = c0, c1 = c1, rotation = rotation }
end

NpcBuilder.Joints = table.freeze({
	joint("RootJoint", "HumanoidRootPart", "Torso", Vector3.zero, Vector3.zero, ROOT_ROTATION),
	joint("Neck", "Torso", "Head", Vector3.new(0, 1, 0), Vector3.new(0, -0.5, 0), ROOT_ROTATION),
	joint(
		"Right Shoulder",
		"Torso",
		"Right Arm",
		Vector3.new(1, 0.5, 0),
		Vector3.new(-0.5, 0.5, 0),
		RIGHT_ROTATION
	),
	joint(
		"Left Shoulder",
		"Torso",
		"Left Arm",
		Vector3.new(-1, 0.5, 0),
		Vector3.new(0.5, 0.5, 0),
		LEFT_ROTATION
	),
	joint("Right Hip", "Torso", "Right Leg", Vector3.new(1, -1, 0), Vector3.new(0.5, 1, 0), RIGHT_ROTATION),
	joint("Left Hip", "Torso", "Left Leg", Vector3.new(-1, -1, 0), Vector3.new(-0.5, 1, 0), LEFT_ROTATION),
}) :: { JointDef }

-- Turns a head about its own vertical axis through the Neck (stock R6: the C0 frame's Z axis is up).
function NpcBuilder.HeadYaw(angle: number): CFrame
	return CFrame.Angles(0, 0, angle)
end

local function motor(parts: { [string]: BasePart }, def: JointDef, scale: number): Motor6D
	local motor6d = Instance.new("Motor6D")
	motor6d.Name = def.name
	motor6d.Part0 = parts[def.part0]
	motor6d.Part1 = parts[def.part1]
	motor6d.C0 = CFrame.new(def.c0 * scale) * def.rotation
	motor6d.C1 = CFrame.new(def.c1 * scale) * def.rotation
	motor6d.Parent = parts[def.part0]
	return motor6d
end

local function bodyPart(
	model: Model,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	castShadow: boolean
): BasePart
	return BuildUtil.Part({
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color,
		Material = material,
		Anchored = false,
		CanCollide = false,
		Massless = true,
		CastShadow = castShadow,
		Parent = model,
	})
end

local function addHat(model: Model, head: BasePart, style: string, color: Color3, s: number)
	local top = head.CFrame * CFrame.new(0, 0.6 * s, 0)
	local function hatPart(
		name: string,
		size: Vector3,
		offset: CFrame,
		partColor: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	)
		local part = BuildUtil.Part({
			Name = name,
			Size = size,
			CFrame = top * offset,
			Color = partColor,
			Material = material or Enum.Material.Fabric,
			Anchored = false,
			CanCollide = false,
			Massless = true,
			Shape = shape,
			Parent = model,
		})
		BuildUtil.Weld(head, part, "HatWeld")
	end
	if style == "Beanie" then
		hatPart("Beanie", Vector3.new(1.3, 0.6, 1.3) * s, CFrame.new(0, 0.15 * s, 0), color)
		hatPart(
			"Pompom",
			Vector3.new(0.5, 0.5, 0.5) * s,
			CFrame.new(0, 0.6 * s, 0),
			Palette.White,
			nil,
			Enum.PartType.Ball
		)
	elseif style == "ElfHat" then
		hatPart("ElfHat", Vector3.new(1.3, 0.5, 1.3) * s, CFrame.new(0, 0.1 * s, 0), color)
		hatPart(
			"ElfTip",
			Vector3.new(0.7, 0.9, 0.7) * s,
			CFrame.new(0, 0.7 * s, 0.2 * s) * CFrame.Angles(math.rad(-25), 0, 0),
			color
		)
		hatPart(
			"Bell",
			Vector3.new(0.35, 0.35, 0.35) * s,
			CFrame.new(0, 1.1 * s, 0.55 * s),
			Palette.Gold,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
	elseif style == "TopHat" then
		hatPart("Brim", Vector3.new(1.7, 0.15, 1.7) * s, CFrame.new(0, 0, 0), Palette.Black)
		hatPart("Crown", Vector3.new(1.1, 1.2, 1.1) * s, CFrame.new(0, 0.6 * s, 0), Palette.Black)
		hatPart("Band", Vector3.new(1.15, 0.25, 1.15) * s, CFrame.new(0, 0.2 * s, 0), color)
	elseif style == "Earmuffs" then
		for _, side in { -1, 1 } do
			hatPart(
				"Earmuff",
				Vector3.new(0.45, 0.6, 0.6) * s,
				CFrame.new(side * 0.68 * s, -0.55 * s, 0),
				color,
				nil,
				Enum.PartType.Ball
			)
		end
		hatPart("Band", Vector3.new(1.4, 0.15, 0.25) * s, CFrame.new(0, 0.05 * s, 0), color)
	elseif style == "Horns" then
		for _, side in { -1, 1 } do
			hatPart(
				"Horn",
				Vector3.new(0.35, 1.4, 0.35) * s,
				CFrame.new(side * 0.5 * s, 0.4 * s, 0) * CFrame.Angles(0, 0, -side * math.rad(25)),
				color,
				Enum.Material.Slate
			)
		end
	elseif style == "Helmet" then
		hatPart("Shako", Vector3.new(1.2, 1.4, 1.2) * s, CFrame.new(0, 0.6 * s, 0), color)
		hatPart(
			"Plume",
			Vector3.new(0.3, 0.7, 0.3) * s,
			CFrame.new(0, 1.6 * s, 0),
			Palette.Gold,
			Enum.Material.Metal
		)
	elseif style == "Crown" then
		hatPart(
			"Crown",
			Vector3.new(1.2, 0.45, 1.2) * s,
			CFrame.new(0, 0.15 * s, 0),
			Palette.Gold,
			Enum.Material.Foil
		)
	end
end

function NpcBuilder.Build(spec: NpcSpec, feet: CFrame): Model
	local s = spec.scale
	local model = BuildUtil.Model(spec.name)
	local material = spec.material or Enum.Material.SmoothPlastic
	local castShadow = if spec.castShadow == nil then true else spec.castShadow
	local rootCF = feet * CFrame.new(0, NpcBuilder.PivotHeight(s), 0)

	local root = BuildUtil.Part({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2, 2, 1) * s,
		CFrame = rootCF,
		Transparency = 1,
		Anchored = not spec.humanoid,
		CanCollide = spec.humanoid,
		CastShadow = false,
		Parent = model,
	})
	model.PrimaryPart = root

	local torso = bodyPart(model, "Torso", Vector3.new(2, 2, 1) * s, rootCF, spec.shirt, material, castShadow)
	local head = bodyPart(
		model,
		"Head",
		Vector3.new(2, 1, 1) * s,
		rootCF * CFrame.new(0, 1.5 * s, 0),
		spec.skin,
		material,
		castShadow
	)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	local leftArm = bodyPart(
		model,
		"Left Arm",
		Vector3.new(1, 2, 1) * s,
		rootCF * CFrame.new(-1.5 * s, 0, 0),
		spec.shirt,
		material,
		castShadow
	)
	local rightArm = bodyPart(
		model,
		"Right Arm",
		Vector3.new(1, 2, 1) * s,
		rootCF * CFrame.new(1.5 * s, 0, 0),
		spec.shirt,
		material,
		castShadow
	)
	local leftLeg = bodyPart(
		model,
		"Left Leg",
		Vector3.new(1, 2, 1) * s,
		rootCF * CFrame.new(-0.5 * s, -2 * s, 0),
		spec.pants,
		material,
		castShadow
	)
	local rightLeg = bodyPart(
		model,
		"Right Leg",
		Vector3.new(1, 2, 1) * s,
		rootCF * CFrame.new(0.5 * s, -2 * s, 0),
		spec.pants,
		material,
		castShadow
	)
	-- Hands in skin colour.
	for _, arm in { leftArm, rightArm } do
		local hand = bodyPart(
			model,
			"Hand",
			Vector3.new(1.02, 0.5, 1.02) * s,
			arm.CFrame * CFrame.new(0, -0.78 * s, 0),
			spec.skin,
			material,
			castShadow
		)
		BuildUtil.Weld(arm, hand, "HandWeld")
	end

	local parts: { [string]: BasePart } = {
		HumanoidRootPart = root,
		Torso = torso,
		Head = head,
		["Left Arm"] = leftArm,
		["Right Arm"] = rightArm,
		["Left Leg"] = leftLeg,
		["Right Leg"] = rightLeg,
	}
	for _, def in NpcBuilder.Joints do
		motor(parts, def, s)
	end
	model:SetAttribute("RigScale", s)
	model:SetAttribute("AnimSet", "Passenger") -- clip set (ReplicatedStorage.Anim.NpcAnimSets); enemies override

	for _, side in { -1, 1 } do
		local eye = bodyPart(
			model,
			if side < 0 then "LeftEye" else "RightEye",
			Vector3.new(0.22, 0.22, 0.1) * s,
			head.CFrame * CFrame.new(side * 0.25 * s, 0.1 * s, -0.62 * s),
			spec.eyeColor or Palette.Black,
			Enum.Material.SmoothPlastic,
			false
		)
		BuildUtil.Weld(head, eye, "EyeWeld")
	end

	if spec.scarf then
		local scarf = bodyPart(
			model,
			"Scarf",
			Vector3.new(2.1, 0.45, 1.1) * s,
			rootCF * CFrame.new(0, 0.85 * s, 0),
			spec.scarf,
			Enum.Material.Fabric,
			castShadow
		)
		BuildUtil.Weld(torso, scarf, "ScarfWeld")
	end
	if spec.hat and spec.hat ~= "None" then
		addHat(model, head, spec.hat, spec.hatColor or Palette.Red, s)
	end

	if spec.humanoid then
		local humanoid = Instance.new("Humanoid")
		humanoid.RigType = Enum.HumanoidRigType.R15
		humanoid.HipHeight = 2 * s
		humanoid.MaxHealth = spec.health or 100
		humanoid.Health = spec.health or 100
		humanoid.WalkSpeed = spec.walkSpeed or 16
		humanoid.DisplayName = spec.displayName or spec.name
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.DisplayWhenDamaged
		humanoid.NameDisplayDistance = 60
		humanoid.HealthDisplayDistance = 80
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false
		humanoid.Parent = model
	end
	return model
end

function NpcBuilder.SetEyes(model: Model, color: Color3, glowing: boolean)
	for _, name in { "LeftEye", "RightEye" } do
		local eye = model:FindFirstChild(name)
		if eye and eye:IsA("BasePart") then
			eye.Color = color
			eye.Material = if glowing then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
	end
end

return NpcBuilder
