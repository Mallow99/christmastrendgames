--!strict
-- Enemy and boss bodies: the NpcBuilder R6 rig plus a per-kind costume of welded parts.
--
-- Contract (docs/MODELING.md): the rig, part names (Torso, Head, arms, legs, HumanoidRootPart), eyes
-- (LeftEye / RightEye) and Motor6D names never change, so clips, combat (head shots, weak points) and the
-- mimic tells keep working. Costume parts are massless, non-colliding and welded to one body part, so they
-- follow its animation. Bulky parts stay queryable (shots that hit the costume hit the enemy); thin details
-- are not. Offsets and sizes below are in rig units (scale 1: torso 2x2x1, root 3 studs above the feet) and
-- are multiplied by the enemy's Scale. Built from Parts on purpose: no uploads needed, and every piece can
-- later be swapped for a mesh welded the same way.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local NpcBuilder = require(script.Parent.NpcBuilder)

local Palette = BuildUtil.Palette

local EnemyModels = {}

-- Base colours for kinds whose ExpressConfig entry has no Look.
local APPEARANCE: { [string]: { [string]: any } } = {
	-- Naughty Elf: pale elf skin under the coal smudge, glowing red eyes, Krew black and red.
	ElfZombie = {
		skin = Color3.fromRGB(206, 170, 146),
		shirt = Color3.fromRGB(26, 34, 28),
		pants = Color3.fromRGB(122, 18, 26),
		hat = "ElfHat",
		hatColor = Color3.fromRGB(122, 18, 26),
		eyeColor = Color3.fromRGB(255, 40, 28),
	},
	-- Frostbitten Elf: a Naughty Elf frozen solid; the Krew colours show through the ice.
	FrostWalker = {
		skin = Color3.fromRGB(176, 220, 240),
		shirt = Color3.fromRGB(56, 88, 108),
		pants = Color3.fromRGB(104, 70, 92),
		hat = "ElfHat",
		hatColor = Color3.fromRGB(120, 150, 176),
		eyeColor = Color3.fromRGB(90, 240, 255),
		material = Enum.Material.Ice,
	},
	Nutcracker = {
		skin = Palette.Skin,
		shirt = Palette.Red,
		pants = Palette.Black,
		hat = "Helmet",
		hatColor = Palette.Black,
		eyeColor = Palette.Black,
	},
	MimicHorror = {
		skin = Color3.fromRGB(70, 30, 70),
		shirt = Palette.Black,
		pants = Color3.fromRGB(40, 20, 40),
		hat = "Horns",
		hatColor = Palette.Black,
		eyeColor = Palette.Flare,
	},
	AbominableSnowman = {
		skin = Palette.Snow,
		shirt = Palette.White,
		pants = Palette.Snow,
		hat = "None",
		eyeColor = Color3.fromRGB(60, 160, 255),
		material = Enum.Material.Snow,
	},
	Krampus = {
		skin = Color3.fromRGB(96, 62, 50),
		shirt = Color3.fromRGB(58, 40, 34),
		pants = Color3.fromRGB(40, 28, 24),
		hat = "None",
		hatColor = Color3.fromRGB(30, 26, 24),
		eyeColor = Palette.Flare,
	},
}

-- Hat overrides where the costume brings its own headwear.
local HAT_OVERRIDE: { [string]: string } = {
	IceWitch = "None",
	ShadowElf = "None",
	NutcrackerKing = "None",
	Krampus = "None",
}

function EnemyModels.Look(kind: string): { [string]: any }
	local def = ExpressConfig.Enemies[kind]
	return APPEARANCE[kind] or (def and def.Look) or APPEARANCE.ElfZombie
end

------------------------------------------------------------------------------------------------------------
-- Costume kit

type Ctx = {
	model: Model,
	s: number,
	parts: { [string]: BasePart },
	look: { [string]: any },
	variant: string?,
}

type PieceOpts = {
	shape: Enum.PartType?,
	query: boolean?, -- default true (counts as hitting the enemy)
	transparency: number?,
	shadow: boolean?,
	reflectance: number?,
}

local BALL = Enum.PartType.Ball
local CYL = Enum.PartType.Cylinder
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder's axis (local X) points up
local FORWARD = CFrame.Angles(0, math.rad(90), 0) -- a cylinder's axis points along -Z (forward)

local function scaled(offset: CFrame, s: number): CFrame
	return CFrame.new(offset.Position * s) * offset.Rotation
end

local function piece(
	ctx: Ctx,
	on: string,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	opts: PieceOpts?
): BasePart
	local o: PieceOpts = opts or {}
	local base = ctx.parts[on]
	local worldSize = size * ctx.s
	local biggest = math.max(worldSize.X, worldSize.Y, worldSize.Z)
	local part = BuildUtil.Part({
		Name = name,
		Size = worldSize,
		CFrame = base.CFrame * scaled(offset, ctx.s),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Anchored = false,
		CanCollide = false,
		CanTouch = false,
		CanQuery = if o.query == nil then true else o.query,
		Massless = true,
		CastShadow = if o.shadow == nil then biggest >= 1.5 else o.shadow,
		Shape = o.shape,
		Transparency = o.transparency,
		Reflectance = o.reflectance,
		Parent = ctx.model,
	})
	BuildUtil.Weld(base, part, "CostumeWeld")
	return part
end

-- A chain of cylinder segments that bends a little more each step: horns, tails, curled toes.
local function curl(
	ctx: Ctx,
	on: string,
	name: string,
	start: CFrame,
	segments: number,
	length: number,
	radius: number,
	taper: number,
	bend: CFrame,
	colorFrom: Color3,
	colorTo: Color3,
	material: Enum.Material?
)
	local cf = start
	for i = 1, segments do
		local t = (i - 1) / math.max(segments - 1, 1)
		local r = radius * (1 - taper * t)
		piece(
			ctx,
			on,
			name,
			Vector3.new(length, r * 2, r * 2),
			cf * CFrame.new(length / 2, 0, 0),
			colorFrom:Lerp(colorTo, t),
			material,
			{ shape = CYL, query = i <= 2 }
		)
		cf = cf * CFrame.new(length * 0.92, 0, 0) * bend
	end
end

-- A run of chain links between two points on one body part (alternating link orientation).
local function chain(ctx: Ctx, on: string, from: Vector3, to: Vector3, links: number, color: Color3)
	local dir = (to - from)
	local step = dir / links
	local along = CFrame.lookAt(Vector3.zero, dir)
	for i = 0, links - 1 do
		local at = from + step * (i + 0.5)
		local twist = if i % 2 == 0 then CFrame.new() else CFrame.Angles(0, 0, math.rad(90))
		piece(
			ctx,
			on,
			"ChainLink",
			Vector3.new(0.09, 0.22, step.Magnitude * 1.15),
			CFrame.new(at) * along.Rotation * twist,
			color,
			Enum.Material.Metal,
			{ query = false, shadow = false }
		)
	end
end

local function ears(ctx: Ctx, color: Color3, length: number, lift: number)
	for _, side in { -1, 1 } do
		piece(
			ctx,
			"Head",
			"Ear",
			Vector3.new(length, 0.16, 0.3),
			CFrame.new(side * (0.6 + length * 0.4), 0.05, 0.05) * CFrame.Angles(0, 0, side * math.rad(lift)),
			color,
			nil,
			{ query = false }
		)
	end
end

local function mouth(ctx: Ctx, width: number, y: number, color: Color3?)
	piece(
		ctx,
		"Head",
		"Mouth",
		Vector3.new(width, 0.12, 0.06),
		CFrame.new(0, y, -0.6),
		color or Color3.fromRGB(40, 12, 16),
		nil,
		{ query = false, shadow = false }
	)
end

local function fangs(ctx: Ctx, y: number, spread: number, length: number)
	for _, side in { -1, 1 } do
		piece(
			ctx,
			"Head",
			"Fang",
			Vector3.new(0.1, length, 0.08),
			CFrame.new(side * spread, y - length / 2, -0.62),
			Palette.White,
			nil,
			{ query = false, shadow = false }
		)
	end
end

local function boots(ctx: Ctx, color: Color3, height: number, toe: number?)
	for _, leg in { "Left Leg", "Right Leg" } do
		piece(
			ctx,
			leg,
			"Boot",
			Vector3.new(1.08, height, 1.08 + (toe or 0)),
			CFrame.new(0, -1 + height / 2, -(toe or 0) / 2),
			color,
			nil,
			{ reflectance = 0.05 }
		)
	end
end

local function bands(ctx: Ctx, parts: { string }, y: number, color: Color3, material: Enum.Material?)
	for _, name in parts do
		piece(
			ctx,
			name,
			"Band",
			Vector3.new(1.1, 0.22, 1.1),
			CFrame.new(0, y, 0),
			color,
			material,
			{ query = false }
		)
	end
end

local function sleeves(ctx: Ctx, size: Vector3, y: number, color: Color3, material: Enum.Material?)
	for _, arm in { "Left Arm", "Right Arm" } do
		piece(ctx, arm, "Sleeve", size, CFrame.new(0, y, 0), color, material)
	end
end

local function epaulettes(ctx: Ctx, color: Color3)
	for _, arm in { "Left Arm", "Right Arm" } do
		piece(
			ctx,
			arm,
			"Epaulette",
			Vector3.new(1.25, 0.22, 1.15),
			CFrame.new(0, 1.02, 0),
			color,
			Enum.Material.Metal
		)
		for i = -1, 1 do
			piece(
				ctx,
				arm,
				"Fringe",
				Vector3.new(0.12, 0.28, 0.12),
				CFrame.new(if arm == "Left Arm" then -0.55 else 0.55, 0.8, i * 0.35),
				color,
				Enum.Material.Metal,
				{ query = false, shadow = false }
			)
		end
	end
end

local function buttons(ctx: Ctx, color: Color3, count: number)
	for i = 1, count do
		local y = 0.65 - (i - 1) * (1.3 / math.max(count - 1, 1))
		piece(
			ctx,
			"Torso",
			"Button",
			Vector3.new(0.2, 0.2, 0.2),
			CFrame.new(0, y, -0.52),
			color,
			Enum.Material.Metal,
			{ shape = BALL, query = false, shadow = false }
		)
	end
end

local function crossBelt(ctx: Ctx, color: Color3, both: boolean)
	for _, side in (if both then { -1, 1 } else { 1 }) :: { number } do
		piece(
			ctx,
			"Torso",
			"CrossBelt",
			Vector3.new(0.32, 2.5, 0.06),
			CFrame.new(0, 0, -0.52) * CFrame.Angles(0, 0, side * math.rad(38)),
			color,
			Enum.Material.Fabric,
			{ query = false, shadow = false }
		)
	end
end

local function belt(ctx: Ctx, color: Color3, buckle: Color3?)
	piece(
		ctx,
		"Torso",
		"Belt",
		Vector3.new(2.06, 0.3, 1.06),
		CFrame.new(0, -0.82, 0),
		color,
		Enum.Material.Fabric,
		{
			query = false,
		}
	)
	if buckle then
		piece(
			ctx,
			"Torso",
			"Buckle",
			Vector3.new(0.4, 0.32, 0.08),
			CFrame.new(0, -0.82, -0.55),
			buckle,
			Enum.Material.Metal,
			{ query = false, shadow = false }
		)
	end
end

-- Moves the two eye parts (kept by name for the mimic tells and SetEyes) to a new spot on the head.
local function placeEyes(ctx: Ctx, spread: number, y: number, z: number, size: number)
	local head = ctx.parts.Head
	for _, side in { -1, 1 } do
		local eye = ctx.model:FindFirstChild(if side < 0 then "LeftEye" else "RightEye")
		if eye and eye:IsA("BasePart") then
			for _, child in eye:GetChildren() do
				if child:IsA("WeldConstraint") then
					child:Destroy()
				end
			end
			eye.Size = Vector3.new(size, size, 0.1) * ctx.s
			eye.CFrame = head.CFrame * CFrame.new(Vector3.new(side * spread, y, z) * ctx.s)
			BuildUtil.Weld(head, eye, "EyeWeld")
		end
	end
end

local function hide(ctx: Ctx, name: string)
	local part = ctx.parts[name]
	part.Transparency = 1
	local mesh = part:FindFirstChildOfClass("SpecialMesh")
	if mesh then
		mesh:Destroy()
	end
end

local function brow(ctx: Ctx, color: Color3, angle: number)
	for _, side in { -1, 1 } do
		piece(
			ctx,
			"Head",
			"Brow",
			Vector3.new(0.42, 0.12, 0.1),
			CFrame.new(side * 0.27, 0.27, -0.6) * CFrame.Angles(0, 0, -side * math.rad(angle)),
			color,
			nil,
			{ query = false, shadow = false }
		)
	end
end

------------------------------------------------------------------------------------------------------------
-- Costumes

local COSTUMES: { [string]: (Ctx) -> () } = {}
local ELF_VARIANTS: { [string]: { look: { [string]: any }, dress: (Ctx) -> () } }

-- Krampus' Krew colours: elf green dyed near-black, blood red, coal, birch and tarnished brass.
local KREW_BLACK = Color3.fromRGB(26, 34, 28)
local KREW_RED = Color3.fromRGB(122, 18, 26)
local KREW_SHOE = Color3.fromRGB(30, 24, 26)
local SOOT = Color3.fromRGB(34, 30, 30)
local HORN = Color3.fromRGB(104, 80, 64)
local HORN_TIP = Color3.fromRGB(226, 212, 186)
local TARNISH = Color3.fromRGB(116, 96, 52)
local BIRCH = Color3.fromRGB(176, 150, 118)

-- Two short horn nubs pushing up through the hat, the mark of Krampus' Krew.
local function hornNubs(c: Ctx, from: Color3, to: Color3, material: Enum.Material?)
	for _, side in { -1, 1 } do
		curl(
			c,
			"Head",
			"HornNub",
			CFrame.new(side * 0.46, 0.86, -0.05) * CFrame.Angles(0, 0, math.rad(90 - side * 30)),
			2,
			0.34,
			0.19,
			0.55,
			CFrame.Angles(0, 0, side * math.rad(24)),
			from,
			to,
			material
		)
	end
end

-- Curly elf shoes; `tip` colours the curl.
local function curlyShoes(c: Ctx, shoe: Color3, tip: Color3, material: Enum.Material?)
	for _, leg in { "Left Leg", "Right Leg" } do
		piece(
			c,
			leg,
			"Shoe",
			Vector3.new(1.06, 0.35, 1.35),
			CFrame.new(0, -0.83, -0.17),
			shoe,
			material or Enum.Material.Fabric
		)
		curl(
			c,
			leg,
			"ShoeCurl",
			CFrame.new(0, -0.8, -0.8) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(20)),
			2,
			0.28,
			0.12,
			0.3,
			CFrame.Angles(0, 0, math.rad(55)),
			shoe,
			tip,
			material or Enum.Material.Fabric
		)
	end
end

-- The hat bell NpcBuilder adds: tarnished, so it jingles wrong.
local function tarnishBell(c: Ctx, color: Color3)
	local bell = c.model:FindFirstChild("Bell")
	if bell and bell:IsA("BasePart") then
		bell.Color = color
		bell.Material = Enum.Material.CorrodedMetal
	end
end

-- Naughty Elf (internal id ElfZombie): one of Krampus' Krew, the elves he collected off the Naughty List.
-- Coal-smudged face with glowing red eyes, tattered green dyed black and red, horn nubs through the hat.
function COSTUMES.ElfZombie(c: Ctx)
	tarnishBell(c, TARNISH)
	ears(c, c.look.skin :: Color3, 0.55, 30)
	-- A coal smudge across the eyes like a mask; the glowing eyes sit just in front of it.
	piece(
		c,
		"Head",
		"CoalSmudge",
		Vector3.new(1.12, 0.36, 0.06),
		CFrame.new(0, 0.1, -0.58) * CFrame.Angles(0, 0, math.rad(-4)),
		SOOT,
		nil,
		{ query = false, shadow = false }
	)
	mouth(c, 0.56, -0.27, Color3.fromRGB(30, 8, 10))
	fangs(c, -0.22, 0.14, 0.14)
	brow(c, SOOT, 26)
	-- Ragged hem in alternating black and red.
	for i, x in { -0.7, 0, 0.7 } do
		piece(
			c,
			"Torso",
			"Hem",
			Vector3.new(0.62, 0.3 + (i % 2) * 0.2, 1.08),
			CFrame.new(x, -1.1 - (i % 2) * 0.1, 0) * CFrame.Angles(0, 0, math.rad((i - 2) * 9)),
			if i % 2 == 0 then KREW_RED else KREW_BLACK,
			Enum.Material.Fabric,
			{ query = false }
		)
	end
	belt(c, Palette.Black, TARNISH)
	hornNubs(c, HORN, HORN_TIP)
	curlyShoes(c, KREW_SHOE, KREW_RED)
	local variant = c.variant and ELF_VARIANTS[c.variant]
	if variant then
		variant.dress(c)
	end
end

-- Frostbitten Elf (internal id FrostWalker): a Naughty Elf frozen solid, slower and tankier, still wearing the
-- Krew's hat and horns under a crust of ice. Its blows chill (SlowOnHit), so the eyes stay ice-blue.
function COSTUMES.FrostWalker(c: Ctx)
	local ice = Color3.fromRGB(190, 235, 255)
	local frostOpts = { transparency = 0.15, query = false }
	ears(c, c.look.skin :: Color3, 0.55, 30)
	mouth(c, 0.5, -0.27, Color3.fromRGB(30, 50, 70))
	fangs(c, -0.22, 0.13, 0.14)
	brow(c, Palette.White, 20)
	-- Ice shards grown out of the shoulders and the back.
	for _, arm in { "Left Arm", "Right Arm" } do
		local side = if arm == "Left Arm" then -1 else 1
		for i, angle in { 15, -20 } do
			piece(
				c,
				arm,
				"Shard",
				Vector3.new(0.3, 0.8 + i * 0.2, 0.3),
				CFrame.new(side * 0.15, 1.15, (i - 1.5) * 0.45)
					* CFrame.Angles(math.rad((i - 1.5) * 25), 0, -side * math.rad(angle)),
				ice,
				Enum.Material.Ice,
				frostOpts
			)
		end
	end
	for i = 1, 2 do
		piece(
			c,
			"Torso",
			"SpineShard",
			Vector3.new(0.28, 0.7, 0.28),
			CFrame.new(0, 0.75 - i * 0.6, 0.62) * CFrame.Angles(math.rad(-35), 0, 0),
			ice,
			Enum.Material.Ice,
			frostOpts
		)
	end
	-- Icicles hanging off the chin.
	for i = -1, 1 do
		piece(
			c,
			"Head",
			"Icicle",
			Vector3.new(0.14, 0.45 - math.abs(i) * 0.15, 0.14),
			CFrame.new(i * 0.22, -0.62, -0.46),
			ice,
			Enum.Material.Ice,
			{ transparency = 0.1, query = false, shadow = false }
		)
	end
	hornNubs(c, Color3.fromRGB(150, 182, 204), Palette.White, Enum.Material.Ice)
	curlyShoes(c, Color3.fromRGB(70, 96, 120), ice, Enum.Material.Ice)
end

function COSTUMES.Nutcracker(c: Ctx)
	-- The nutcracker face: white moustache and beard, a hinged square jaw.
	piece(c, "Head", "Jaw", Vector3.new(1.05, 0.42, 0.9), CFrame.new(0, -0.42, -0.12), Palette.Skin)
	piece(
		c,
		"Head",
		"Beard",
		Vector3.new(1.15, 0.5, 0.22),
		CFrame.new(0, -0.48, -0.55),
		Palette.White,
		Enum.Material.Fabric,
		{ query = false }
	)
	piece(
		c,
		"Head",
		"Moustache",
		Vector3.new(0.95, 0.16, 0.14),
		CFrame.new(0, -0.14, -0.64),
		Palette.White,
		Enum.Material.Fabric,
		{ query = false, shadow = false }
	)
	mouth(c, 0.55, -0.28, Palette.Black)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Head",
			"Cheek",
			Vector3.new(0.24, 0.24, 0.05),
			CFrame.new(side * 0.42, -0.02, -0.6),
			Color3.fromRGB(230, 110, 110),
			nil,
			{ shape = BALL, query = false, shadow = false }
		)
	end
	epaulettes(c, Palette.Gold)
	crossBelt(c, Palette.White, true)
	buttons(c, Palette.Gold, 3)
	boots(c, Palette.Black, 0.95)
	sleeves(c, Vector3.new(1.1, 0.3, 1.1), -0.55, Palette.Gold, Enum.Material.Metal)
end

function COSTUMES.MimicHorror(c: Ctx)
	-- A passenger's face split open: a jagged maw full of teeth.
	piece(
		c,
		"Head",
		"Maw",
		Vector3.new(1, 0.5, 0.06),
		CFrame.new(0, -0.18, -0.6),
		Color3.fromRGB(120, 10, 24),
		nil,
		{ query = false, shadow = false }
	)
	for i = -2, 2 do
		for _, row in { -1, 1 } do
			piece(
				c,
				"Head",
				"Tooth",
				Vector3.new(0.12, 0.2, 0.06),
				CFrame.new(i * 0.2, -0.18 + row * 0.17, -0.64)
					* CFrame.Angles(0, 0, if row > 0 then math.pi else 0),
				Palette.White,
				nil,
				{ query = false, shadow = false }
			)
		end
	end
	-- Long claws and a hunch of spines.
	for _, arm in { "Left Arm", "Right Arm" } do
		for i = -1, 1 do
			piece(
				c,
				arm,
				"Claw",
				Vector3.new(0.12, 0.75, 0.12),
				CFrame.new(i * 0.32, -1.3, -0.15) * CFrame.Angles(math.rad(-20), 0, math.rad(i * 8)),
				Color3.fromRGB(220, 210, 200),
				nil,
				{ query = false, shadow = false }
			)
		end
	end
	for i = 1, 4 do
		piece(
			c,
			"Torso",
			"Spine",
			Vector3.new(0.3, 0.55, 0.3),
			CFrame.new(((i % 2) - 0.5) * 0.4, 1 - i * 0.45, 0.6) * CFrame.Angles(math.rad(-50), 0, 0),
			Color3.fromRGB(90, 40, 90),
			nil,
			{ query = false }
		)
	end
	-- What is left of a travelling coat.
	for _, side in { -1, 1 } do
		piece(
			c,
			"Torso",
			"CoatTail",
			Vector3.new(0.85, 1.3, 0.14),
			CFrame.new(side * 0.55, -1.35, 0.5) * CFrame.Angles(math.rad(12), 0, side * math.rad(8)),
			Color3.fromRGB(60, 40, 60),
			Enum.Material.Fabric,
			{ query = false }
		)
	end
end

function COSTUMES.GingerbreadBrute(c: Ctx)
	local icing = Palette.White
	local dough = c.look.skin :: Color3
	-- Round cookie head and chunky chest.
	hide(c, "Head")
	piece(
		c,
		"Head",
		"Cookie",
		Vector3.new(1.5, 1.5, 1.5),
		CFrame.new(0, 0.12, 0),
		dough,
		Enum.Material.Sand,
		{ shape = BALL }
	)
	placeEyes(c, 0.3, 0.25, -0.68, 0.25)
	for i = -2, 2 do
		piece(
			c,
			"Head",
			"Smile",
			Vector3.new(0.16, 0.1, 0.08),
			CFrame.new(i * 0.16, -0.22 + math.abs(i) * 0.06, -0.68),
			icing,
			nil,
			{ query = false, shadow = false }
		)
	end
	piece(c, "Torso", "Chest", Vector3.new(2.3, 2.1, 1.25), CFrame.new(0, 0.05, 0), dough, Enum.Material.Sand)
	-- Icing squiggles at wrists and ankles, gumdrop buttons.
	bands(c, { "Left Arm", "Right Arm" }, -0.45, icing)
	bands(c, { "Left Leg", "Right Leg" }, -0.65, icing)
	for i, color in { Color3.fromRGB(230, 40, 50), Color3.fromRGB(60, 190, 80), Color3.fromRGB(230, 40, 50) } do
		piece(
			c,
			"Torso",
			"Gumdrop",
			Vector3.new(0.42, 0.42, 0.42),
			CFrame.new(0, 0.7 - (i - 1) * 0.6, -0.65),
			color,
			Enum.Material.Glass,
			{ shape = BALL, query = false, shadow = false }
		)
	end
	-- A candy-cane club.
	local hand = CFrame.new(0, -1.05, 0)
	for i = 0, 5 do
		piece(
			c,
			"Right Arm",
			"Cane",
			Vector3.new(0.5, 0.32, 0.32),
			hand * CFrame.new(0, 0, -0.3 - i * 0.48) * FORWARD,
			if i % 2 == 0 then Palette.Red else Palette.White,
			nil,
			{ shape = CYL }
		)
	end
	curl(
		c,
		"Right Arm",
		"CaneHook",
		hand * CFrame.new(0, 0, -3.1) * CFrame.Angles(0, math.rad(90), 0),
		4,
		0.42,
		0.16,
		0,
		CFrame.Angles(0, 0, math.rad(48)),
		Palette.Red,
		Palette.White
	)
end

function COSTUMES.IcicleImp(c: Ctx)
	local ice = Color3.fromRGB(200, 240, 255)
	ears(c, c.look.skin, 0.6, 40)
	mouth(c, 0.45, -0.25)
	fangs(c, -0.2, 0.1, 0.16)
	-- Icicle spikes down the back and a pair of crystal wings.
	for i = 1, 4 do
		piece(
			c,
			"Torso",
			"Spike",
			Vector3.new(0.22, 0.8, 0.22),
			CFrame.new(0, 1.05 - i * 0.5, 0.6) * CFrame.Angles(math.rad(-40), 0, 0),
			ice,
			Enum.Material.Ice,
			{ transparency = 0.1, query = false }
		)
	end
	for _, side in { -1, 1 } do
		piece(
			c,
			"Torso",
			"Wing",
			Vector3.new(1.6, 1.3, 0.08),
			CFrame.new(side * 1.1, 0.6, 0.65) * CFrame.Angles(0, side * math.rad(25), side * math.rad(-25)),
			ice,
			Enum.Material.Glass,
			{ transparency = 0.35, query = false }
		)
	end
	-- A tail ending in an icicle.
	curl(
		c,
		"Torso",
		"Tail",
		CFrame.new(0, -0.9, 0.5) * CFrame.Angles(0, math.rad(-90), math.rad(-30)),
		4,
		0.4,
		0.1,
		0.4,
		CFrame.Angles(0, 0, math.rad(25)),
		c.look.shirt,
		ice
	)
end

function COSTUMES.Yeti(c: Ctx)
	local fur = c.look.shirt :: Color3
	local face = Color3.fromRGB(120, 140, 170)
	piece(c, "Torso", "Fur", Vector3.new(2.6, 2.4, 1.5), CFrame.new(0, 0.1, 0.05), fur, Enum.Material.Snow)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Torso",
			"ShoulderFur",
			Vector3.new(1.4, 1.4, 1.4),
			CFrame.new(side * 1.2, 0.95, 0.1),
			fur,
			Enum.Material.Snow,
			{ shape = BALL }
		)
	end
	sleeves(c, Vector3.new(1.35, 2.1, 1.35), 0, fur, Enum.Material.Snow)
	for _, arm in { "Left Arm", "Right Arm" } do
		piece(
			c,
			arm,
			"Fist",
			Vector3.new(1.4, 1.4, 1.4),
			CFrame.new(0, -1.15, 0),
			face,
			Enum.Material.Slate,
			{ shape = BALL }
		)
	end
	for _, leg in { "Left Leg", "Right Leg" } do
		piece(c, leg, "LegFur", Vector3.new(1.3, 1.7, 1.3), CFrame.new(0, 0.2, 0), fur, Enum.Material.Snow)
		piece(
			c,
			leg,
			"Foot",
			Vector3.new(1.35, 0.4, 1.8),
			CFrame.new(0, -0.82, -0.3),
			face,
			Enum.Material.Slate
		)
	end
	-- Face plate, brow and tusks; shaggy crown.
	piece(
		c,
		"Head",
		"Face",
		Vector3.new(1.15, 0.85, 0.12),
		CFrame.new(0, -0.05, -0.58),
		face,
		Enum.Material.Slate,
		{ query = false }
	)
	placeEyes(c, 0.26, 0.12, -0.66, 0.22)
	mouth(c, 0.6, -0.3, Color3.fromRGB(30, 30, 50))
	fangs(c, -0.26, 0.2, 0.22)
	piece(
		c,
		"Head",
		"Brow",
		Vector3.new(1.3, 0.25, 0.35),
		CFrame.new(0, 0.32, -0.52),
		fur,
		Enum.Material.Snow,
		{ query = false }
	)
	piece(
		c,
		"Head",
		"Mane",
		Vector3.new(1.6, 1.1, 1.6),
		CFrame.new(0, 0.35, 0.18),
		fur,
		Enum.Material.Snow,
		{ shape = BALL }
	)
end

function COSTUMES.ToyDrummer(c: Ctx)
	epaulettes(c, Palette.Gold)
	crossBelt(c, Palette.White, false)
	buttons(c, Palette.Gold, 3)
	boots(c, Palette.Black, 0.9)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Head",
			"Cheek",
			Vector3.new(0.24, 0.24, 0.05),
			CFrame.new(side * 0.42, -0.08, -0.6),
			Color3.fromRGB(240, 120, 130),
			nil,
			{ shape = BALL, query = false, shadow = false }
		)
	end
	-- The drum on the hip, with gold rims; a stick in each hand.
	local drum = CFrame.new(0.15, -1.05, -0.85)
	piece(
		c,
		"Torso",
		"Drum",
		Vector3.new(0.85, 1.35, 1.35),
		drum * UPRIGHT,
		Palette.Red,
		nil,
		{ shape = CYL }
	)
	for _, y in { -0.42, 0.42 } do
		piece(
			c,
			"Torso",
			"DrumRim",
			Vector3.new(0.12, 1.45, 1.45),
			drum * CFrame.new(0, y, 0) * UPRIGHT,
			Palette.Gold,
			Enum.Material.Metal,
			{ shape = CYL, query = false }
		)
	end
	piece(
		c,
		"Torso",
		"DrumHead",
		Vector3.new(0.04, 1.3, 1.3),
		drum * CFrame.new(0, 0.44, 0) * UPRIGHT,
		Palette.White,
		nil,
		{ shape = CYL, query = false, shadow = false }
	)
	for _, arm in { "Left Arm", "Right Arm" } do
		piece(
			c,
			arm,
			"Stick",
			Vector3.new(1.4, 0.12, 0.12),
			CFrame.new(0, -1.05, -0.55) * FORWARD * CFrame.Angles(0, 0, math.rad(-25)),
			Palette.Wood,
			Enum.Material.Wood,
			{ shape = CYL, query = false }
		)
		piece(
			c,
			arm,
			"StickTip",
			Vector3.new(0.22, 0.22, 0.22),
			CFrame.new(0, -1.35, -1.2),
			Palette.White,
			nil,
			{ shape = BALL, query = false, shadow = false }
		)
	end
end

function COSTUMES.IceWitch(c: Ctx)
	local robe = c.look.shirt :: Color3
	local trim = Color3.fromRGB(170, 230, 255)
	-- Long robe over the legs, a high ice collar and long white hair.
	piece(
		c,
		"Torso",
		"RobeUpper",
		Vector3.new(2.2, 1.0, 1.25),
		CFrame.new(0, -1.4, 0),
		robe,
		Enum.Material.Fabric
	)
	piece(
		c,
		"Torso",
		"RobeLower",
		Vector3.new(2.6, 1.15, 1.6),
		CFrame.new(0, -2.4, 0),
		c.look.pants,
		Enum.Material.Fabric
	)
	piece(
		c,
		"Torso",
		"RobeTrim",
		Vector3.new(2.65, 0.15, 1.65),
		CFrame.new(0, -2.92, 0),
		trim,
		Enum.Material.Ice,
		{ query = false }
	)
	for i = -2, 2 do
		piece(
			c,
			"Torso",
			"Collar",
			Vector3.new(0.22, 0.75, 0.22),
			CFrame.new(i * 0.42, 1.25, 0.2) * CFrame.Angles(math.rad(-15), 0, math.rad(-i * 14)),
			trim,
			Enum.Material.Ice,
			{ transparency = 0.15, query = false, shadow = false }
		)
	end
	piece(
		c,
		"Head",
		"Hair",
		Vector3.new(1.3, 1.5, 0.35),
		CFrame.new(0, -0.45, 0.48),
		Palette.White,
		Enum.Material.Fabric,
		{ query = false }
	)
	-- Pointed hat, bent at the tip.
	piece(
		c,
		"Head",
		"Brim",
		Vector3.new(0.12, 2.2, 2.2),
		CFrame.new(0, 0.62, 0) * UPRIGHT,
		robe,
		Enum.Material.Fabric,
		{ shape = CYL }
	)
	local hat = CFrame.new(0, 0.7, 0.05)
	for i, size in { 1.15, 0.85, 0.55, 0.3 } do
		piece(
			c,
			"Head",
			"HatCone",
			Vector3.new(0.5, size, size),
			hat
				* CFrame.new(0, 0.25 + (i - 1) * 0.42, (i - 1) * 0.1 + math.max(0, i - 3) * 0.15)
				* CFrame.Angles(math.rad(-6 * i), 0, 0)
				* UPRIGHT,
			robe,
			Enum.Material.Fabric,
			{ shape = CYL, query = i == 1 }
		)
	end
	piece(
		c,
		"Head",
		"HatBand",
		Vector3.new(0.16, 1.18, 1.18),
		hat * CFrame.new(0, 0.12, 0) * UPRIGHT,
		trim,
		Enum.Material.Ice,
		{ shape = CYL, query = false }
	)
	-- Staff with a glowing crystal.
	piece(
		c,
		"Right Arm",
		"Staff",
		Vector3.new(5.2, 0.2, 0.2),
		CFrame.new(0, -1.05, -0.3) * CFrame.Angles(math.rad(-10), 0, 0) * UPRIGHT,
		Palette.DarkWood,
		Enum.Material.Wood,
		{ shape = CYL, query = false }
	)
	piece(
		c,
		"Right Arm",
		"Crystal",
		Vector3.new(0.7, 0.7, 0.7),
		CFrame.new(0, 1.65, -0.75),
		Color3.fromRGB(120, 230, 255),
		Enum.Material.Neon,
		{ shape = BALL, query = false }
	)
end

function COSTUMES.ShadowElf(c: Ctx)
	local cloth = c.look.shirt :: Color3
	ears(c, c.look.skin, 0.55, 28)
	-- An open hood, a face wrap and a short cape.
	piece(
		c,
		"Head",
		"HoodTop",
		Vector3.new(1.45, 0.3, 1.45),
		CFrame.new(0, 0.62, 0.05),
		cloth,
		Enum.Material.Fabric
	)
	piece(
		c,
		"Head",
		"HoodBack",
		Vector3.new(1.45, 1.25, 0.25),
		CFrame.new(0, 0.05, 0.68),
		cloth,
		Enum.Material.Fabric
	)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Head",
			"HoodSide",
			Vector3.new(0.2, 1.1, 1.3),
			CFrame.new(side * 0.74, 0.05, 0.05),
			cloth,
			Enum.Material.Fabric,
			{ query = false }
		)
	end
	piece(
		c,
		"Head",
		"HoodTip",
		Vector3.new(0.4, 0.8, 0.4),
		CFrame.new(0, 0.55, 0.85) * CFrame.Angles(math.rad(-60), 0, 0),
		cloth,
		Enum.Material.Fabric,
		{ query = false }
	)
	piece(
		c,
		"Head",
		"Wrap",
		Vector3.new(1.3, 0.42, 0.12),
		CFrame.new(0, -0.28, -0.58),
		Color3.fromRGB(34, 30, 44),
		Enum.Material.Fabric,
		{ query = false }
	)
	piece(
		c,
		"Torso",
		"Cape",
		Vector3.new(2.2, 2.3, 0.12),
		CFrame.new(0, -0.3, 0.58),
		cloth,
		Enum.Material.Fabric,
		{ query = false }
	)
	-- A dagger in each hand, held point down.
	for _, arm in { "Left Arm", "Right Arm" } do
		piece(
			c,
			arm,
			"Hilt",
			Vector3.new(0.5, 0.12, 0.12),
			CFrame.new(0, -1.05, -0.2) * FORWARD,
			Palette.Black,
			nil,
			{ shape = CYL, query = false }
		)
		piece(
			c,
			arm,
			"Blade",
			Vector3.new(0.08, 0.26, 1.1),
			CFrame.new(0, -1.05, -0.95),
			Color3.fromRGB(150, 140, 180),
			Enum.Material.Metal,
			{ query = false, reflectance = 0.2 }
		)
	end
end

function COSTUMES.NutcrackerKing(c: Ctx)
	local wood = Palette.Skin
	-- Face: a great white beard and mane, moustache, square jaw and heavy brows.
	piece(c, "Head", "Jaw", Vector3.new(1.08, 0.45, 0.95), CFrame.new(0, -0.45, -0.12), wood)
	piece(
		c,
		"Head",
		"Beard",
		Vector3.new(1.3, 0.85, 0.32),
		CFrame.new(0, -0.62, -0.5),
		Palette.White,
		Enum.Material.Fabric
	)
	piece(
		c,
		"Head",
		"Mane",
		Vector3.new(1.5, 1.1, 0.5),
		CFrame.new(0, -0.05, 0.45),
		Palette.White,
		Enum.Material.Fabric,
		{ query = false }
	)
	piece(
		c,
		"Head",
		"Moustache",
		Vector3.new(1.15, 0.2, 0.16),
		CFrame.new(0, -0.14, -0.66),
		Palette.White,
		Enum.Material.Fabric,
		{ query = false, shadow = false }
	)
	brow(c, Palette.White, 14)
	mouth(c, 0.55, -0.3, Palette.Black)
	-- A tall royal shako ringed by a crown.
	piece(
		c,
		"Head",
		"Shako",
		Vector3.new(1.5, 1.25, 1.25),
		CFrame.new(0, 1.3, 0) * UPRIGHT,
		Palette.Red,
		Enum.Material.Fabric,
		{ shape = CYL }
	)
	piece(
		c,
		"Head",
		"ShakoTop",
		Vector3.new(0.12, 1.32, 1.32),
		CFrame.new(0, 2.05, 0) * UPRIGHT,
		Palette.Black,
		nil,
		{ shape = CYL, query = false }
	)
	piece(
		c,
		"Head",
		"CrownBand",
		Vector3.new(0.35, 1.38, 1.38),
		CFrame.new(0, 0.72, 0) * UPRIGHT,
		Palette.Gold,
		Enum.Material.Metal,
		{ shape = CYL, query = false }
	)
	for i = 0, 7 do
		local a = i * math.pi / 4
		piece(
			c,
			"Head",
			"CrownPoint",
			Vector3.new(0.18, 0.4, 0.18),
			CFrame.new(math.sin(a) * 0.66, 0.98, math.cos(a) * 0.66),
			Palette.Gold,
			Enum.Material.Metal,
			{ query = false, shadow = false }
		)
	end
	piece(
		c,
		"Head",
		"Jewel",
		Vector3.new(0.3, 0.3, 0.3),
		CFrame.new(0, 0.74, -0.7),
		Color3.fromRGB(40, 120, 255),
		Enum.Material.Neon,
		{ shape = BALL, query = false, shadow = false }
	)
	-- Regalia: epaulettes, sash, buttons, an ermine-trimmed cape, gold-cuffed boots.
	epaulettes(c, Palette.Gold)
	piece(
		c,
		"Torso",
		"Sash",
		Vector3.new(0.45, 2.6, 0.08),
		CFrame.new(0, 0, -0.53) * CFrame.Angles(0, 0, math.rad(-38)),
		Color3.fromRGB(40, 90, 200),
		Enum.Material.Fabric,
		{ query = false, shadow = false }
	)
	buttons(c, Palette.Gold, 4)
	belt(c, Palette.Black, Palette.Gold)
	piece(
		c,
		"Torso",
		"Cape",
		Vector3.new(2.6, 3.2, 0.15),
		CFrame.new(0, -0.7, 0.62),
		Palette.DeepRed,
		Enum.Material.Fabric
	)
	piece(
		c,
		"Torso",
		"Ermine",
		Vector3.new(2.7, 0.45, 0.4),
		CFrame.new(0, 0.95, 0.55),
		Palette.White,
		Enum.Material.Fabric,
		{ query = false }
	)
	boots(c, Palette.Black, 1.05)
	bands(c, { "Left Leg", "Right Leg" }, 0.05, Palette.Gold, Enum.Material.Metal)
	-- The sabre.
	local grip = CFrame.new(0, -1.05, -0.1)
	piece(
		c,
		"Right Arm",
		"Guard",
		Vector3.new(0.8, 0.14, 0.2),
		grip * CFrame.new(0, 0, -0.35),
		Palette.Gold,
		Enum.Material.Metal,
		{ query = false }
	)
	piece(
		c,
		"Right Arm",
		"Blade",
		Vector3.new(0.1, 0.4, 4),
		grip * CFrame.new(0, 0, -2.4),
		Palette.Steel,
		Enum.Material.Metal,
		{ query = false, reflectance = 0.25 }
	)
	-- The toy's wind-up key: a weak point for gear that hunts them (CombatService.CastShot).
	local back = CFrame.new(0, 0.1, 0.55)
	piece(
		c,
		"Torso",
		"WindUpKey",
		Vector3.new(0.7, 0.22, 0.22),
		back * CFrame.new(0, 0, 0.35) * CFrame.Angles(0, math.rad(90), 0),
		Palette.Brass,
		Enum.Material.Metal,
		{ shape = CYL }
	)
	for _, y in { -0.32, 0.32 } do
		piece(
			c,
			"Torso",
			"WindUpKey",
			Vector3.new(0.16, 0.75, 0.75),
			back * CFrame.new(0, y, 0.75),
			Palette.Brass,
			Enum.Material.Metal,
			{ shape = CYL }
		)
	end
end

-- A block running from `a` to `b` (body-part space, rig units): limbs bent in ways the rigid R6 parts can't.
local function segment(
	ctx: Ctx,
	on: string,
	name: string,
	a: Vector3,
	b: Vector3,
	width: number,
	depth: number,
	color: Color3,
	material: Enum.Material?,
	opts: PieceOpts?
): BasePart
	local dir = b - a
	local up = if math.abs(dir.Unit.X) > 0.9 then Vector3.yAxis else Vector3.xAxis
	local mid = (a + b) / 2
	return piece(
		ctx,
		on,
		name,
		Vector3.new(width, depth, dir.Magnitude),
		CFrame.lookAt(mid, b, up),
		color,
		material,
		opts
	)
end

-- The Abominable Snowman is built like a gorilla: a towering shoulder hump, short legs, and long ice-crusted
-- arms he walks on (his clips are KnuckleWalk and GorillaIdle).
function COSTUMES.AbominableSnowman(c: Ctx)
	local fur = Palette.Snow
	local shade = Color3.fromRGB(214, 224, 238)
	local face = Color3.fromRGB(70, 100, 150)
	local ice = Color3.fromRGB(150, 210, 255)
	-- Chest, belly and the great hump.
	piece(c, "Torso", "Fur", Vector3.new(2.8, 2.5, 1.7), CFrame.new(0, 0.05, 0.05), fur, Enum.Material.Snow)
	piece(
		c,
		"Torso",
		"Belly",
		Vector3.new(1.7, 1.5, 0.3),
		CFrame.new(0, -0.3, -0.78),
		shade,
		Enum.Material.Snow,
		{ query = false }
	)
	piece(
		c,
		"Torso",
		"Hump",
		Vector3.new(2.7, 2.5, 2.7),
		CFrame.new(0, 0.55, 0.85),
		fur,
		Enum.Material.Snow,
		{ shape = BALL }
	)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Torso",
			"ShoulderFur",
			Vector3.new(1.7, 1.7, 1.7),
			CFrame.new(side * 1.4, 0.8, 0.15),
			fur,
			Enum.Material.Snow,
			{ shape = BALL }
		)
	end
	-- Ice crystals along the hump and spine.
	for i, h in { 1.6, 2.1, 1.8, 1.3, 1.0 } do
		piece(
			c,
			"Torso",
			"Crystal",
			Vector3.new(0.5, h, 0.5),
			CFrame.new(((i % 2) - 0.5) * 0.7, 1.75 - i * 0.5, 1.5 + math.min(i, 3) * 0.1)
				* CFrame.Angles(math.rad(-25 - i * 6), 0, math.rad(((i % 2) - 0.5) * 34)),
			ice,
			Enum.Material.Ice,
			{ transparency = 0.1, query = false }
		)
	end
	-- Long gorilla arms: the fists reach the ground well below the hips.
	for _, arm in { "Left Arm", "Right Arm" } do
		piece(c, arm, "UpperFur", Vector3.new(1.4, 1.2, 1.4), CFrame.new(0, 0.45, 0), fur, Enum.Material.Snow)
		piece(c, arm, "Forearm", Vector3.new(1.7, 1.7, 1.7), CFrame.new(0, -0.8, 0), fur, Enum.Material.Snow)
		piece(c, arm, "Fist", Vector3.new(1.75, 1.0, 1.75), CFrame.new(0, -1.9, 0), ice, Enum.Material.Ice)
		for i = -1, 2 do
			piece(
				c,
				arm,
				"Knuckle",
				Vector3.new(0.45, 0.45, 0.45),
				CFrame.new(-0.5 + i * 0.4, -2.3, -0.55),
				ice,
				Enum.Material.Ice,
				{ shape = BALL, query = false, shadow = false }
			)
		end
		for i = -1, 1 do
			piece(
				c,
				arm,
				"Icicle",
				Vector3.new(0.22, 0.75 - math.abs(i) * 0.2, 0.22),
				CFrame.new(i * 0.5, -1.0, 0.85),
				ice,
				Enum.Material.Ice,
				{ transparency = 0.1, query = false, shadow = false }
			)
		end
	end
	-- Short, stocky legs and broad feet.
	for _, leg in { "Left Leg", "Right Leg" } do
		piece(c, leg, "LegFur", Vector3.new(1.5, 1.7, 1.5), CFrame.new(0, 0.2, 0), fur, Enum.Material.Snow)
		piece(
			c,
			leg,
			"Foot",
			Vector3.new(1.5, 0.45, 2.0),
			CFrame.new(0, -0.8, -0.32),
			face,
			Enum.Material.Slate
		)
		for i = -1, 1 do
			piece(
				c,
				leg,
				"Toe",
				Vector3.new(0.4, 0.35, 0.4),
				CFrame.new(i * 0.48, -0.82, -1.3),
				face,
				Enum.Material.Slate,
				{ shape = BALL, query = false, shadow = false }
			)
		end
	end
	-- Face: a dark blue mask, heavy brow, tusks, an icicle beard, a shaggy crown, frosty breath.
	piece(
		c,
		"Head",
		"Face",
		Vector3.new(1.2, 0.95, 0.14),
		CFrame.new(0, -0.05, -0.6),
		face,
		Enum.Material.Slate,
		{ query = false }
	)
	placeEyes(c, 0.28, 0.12, -0.69, 0.24)
	mouth(c, 0.75, -0.33, Color3.fromRGB(20, 20, 40))
	piece(
		c,
		"Head",
		"Brow",
		Vector3.new(1.45, 0.28, 0.4),
		CFrame.new(0, 0.35, -0.52) * CFrame.Angles(math.rad(10), 0, 0),
		fur,
		Enum.Material.Snow,
		{ query = false }
	)
	for _, side in { -1, 1 } do
		curl(
			c,
			"Head",
			"Tusk",
			CFrame.new(side * 0.32, -0.38, -0.66) * CFrame.Angles(0, 0, math.rad(90)),
			3,
			0.22,
			0.09,
			0.4,
			CFrame.Angles(0, -side * math.rad(-25), side * math.rad(10)),
			Palette.White,
			Color3.fromRGB(230, 225, 210)
		)
	end
	for i = -1, 1 do
		piece(
			c,
			"Head",
			"Beard",
			Vector3.new(0.2, 0.55 - math.abs(i) * 0.15, 0.2),
			CFrame.new(i * 0.3, -0.75, -0.5),
			ice,
			Enum.Material.Ice,
			{ transparency = 0.1, query = false, shadow = false }
		)
	end
	piece(
		c,
		"Head",
		"Mane",
		Vector3.new(1.7, 1.1, 1.6),
		CFrame.new(0, 0.45, 0.3),
		fur,
		Enum.Material.Snow,
		{ shape = BALL }
	)
	local breath = Instance.new("ParticleEmitter")
	breath.Name = "FrostBreath"
	breath.Texture = "rbxasset://textures/particles/smoke_main.dds"
	breath.Color = ColorSequence.new(Color3.fromRGB(225, 240, 255))
	breath.Transparency = NumberSequence.new(0.45, 1)
	breath.Size = NumberSequence.new(0.6 * c.s, 2.2 * c.s)
	breath.Lifetime = NumberRange.new(0.8, 1.3)
	breath.Rate = 3
	breath.Speed = NumberRange.new(2, 4)
	breath.EmissionDirection = Enum.NormalId.Front
	breath.SpreadAngle = Vector2.new(15, 15)
	breath.Parent = c.parts.Head
end

-- Krampus is hunched and goat-legged, with a burlap sack on his back for naughty children. The sack's glowing
-- tie is his phase-2 weak point (EnemyModels.KrampusWeakPoint); the sack itself never blocks shots.
local KRAMPUS_SACK_TIE = Vector3.new(0.3, 0.55, 1.6)

function COSTUMES.Krampus(c: Ctx)
	local fur = Color3.fromRGB(52, 38, 32)
	local furLight = Color3.fromRGB(74, 54, 44)
	local hide_ = c.look.skin :: Color3
	local hornBase = Color3.fromRGB(46, 38, 34)
	local hornTip = Color3.fromRGB(190, 176, 150)
	local burlap = Color3.fromRGB(150, 112, 72)
	-- Goat head: a long snout, lolling red tongue, fangs, swept-back ears.
	piece(c, "Head", "Snout", Vector3.new(0.85, 0.6, 0.75), CFrame.new(0, -0.22, -0.72), hide_)
	piece(
		c,
		"Head",
		"Nose",
		Vector3.new(0.4, 0.28, 0.2),
		CFrame.new(0, -0.08, -1.1),
		Palette.Black,
		nil,
		{ query = false, shadow = false }
	)
	piece(
		c,
		"Head",
		"Mouth",
		Vector3.new(0.75, 0.12, 0.1),
		CFrame.new(0, -0.45, -1.06),
		Color3.fromRGB(60, 8, 10),
		nil,
		{ query = false, shadow = false }
	)
	for i, len in { 0.55, 0.5, 0.35 } do
		piece(
			c,
			"Head",
			"Tongue",
			Vector3.new(0.3 - i * 0.05, 0.08, len),
			CFrame.new(0.05, -0.55 - i * 0.22, -1.2 - (i - 1) * 0.05)
				* CFrame.Angles(math.rad(-55 - i * 8), 0, math.rad(5)),
			Color3.fromRGB(200, 30, 50),
			nil,
			{ query = false, shadow = false }
		)
	end
	for _, side in { -1, 1 } do
		piece(
			c,
			"Head",
			"Fang",
			Vector3.new(0.12, 0.3, 0.1),
			CFrame.new(side * 0.25, -0.58, -1.02),
			Palette.White,
			nil,
			{ query = false, shadow = false }
		)
		piece(
			c,
			"Head",
			"Ear",
			Vector3.new(0.75, 0.18, 0.35),
			CFrame.new(side * 0.85, 0.15, 0.15) * CFrame.Angles(0, side * math.rad(25), side * math.rad(-20)),
			hide_,
			nil,
			{ query = false }
		)
	end
	piece(
		c,
		"Head",
		"Beard",
		Vector3.new(0.6, 0.7, 0.35),
		CFrame.new(0, -0.75, -0.6) * CFrame.Angles(math.rad(-15), 0, 0),
		fur,
		Enum.Material.Fabric,
		{ query = false }
	)
	brow(c, fur, 22)
	-- Long goat horns sweeping up and back.
	for _, side in { -1, 1 } do
		curl(
			c,
			"Head",
			"Horn",
			CFrame.new(side * 0.42, 0.45, 0.05)
				* CFrame.Angles(0, 0, math.rad(90 - side * 22))
				* CFrame.Angles(0, math.rad(-35), 0),
			8,
			0.56,
			0.25,
			0.75,
			CFrame.Angles(0, math.rad(-16), side * math.rad(-4)),
			hornBase,
			hornTip,
			Enum.Material.Slate
		)
	end
	-- The hunch: a fur hump behind the neck and a shaggy mantle; tufts down the chest.
	piece(
		c,
		"Torso",
		"Hump",
		Vector3.new(2.3, 2.3, 2.3),
		CFrame.new(0, 0.95, 0.35),
		fur,
		Enum.Material.Fabric,
		{ shape = BALL }
	)
	piece(
		c,
		"Torso",
		"Mantle",
		Vector3.new(2.9, 0.8, 1.6),
		CFrame.new(0, 0.85, -0.05),
		fur,
		Enum.Material.Fabric
	)
	for i = -2, 2 do
		piece(
			c,
			"Torso",
			"Tuft",
			Vector3.new(0.6, 0.7, 0.5),
			CFrame.new(i * 0.55, 0.45, -0.6) * CFrame.Angles(math.rad(10), 0, math.rad(i * 6)),
			if i % 2 == 0 then fur else furLight,
			Enum.Material.Fabric,
			{ query = false }
		)
	end
	piece(
		c,
		"Torso",
		"Belly",
		Vector3.new(1.6, 1.0, 0.25),
		CFrame.new(0, -0.45, -0.55),
		furLight,
		Enum.Material.Fabric,
		{ query = false }
	)
	for _, arm in { "Left Arm", "Right Arm" } do
		piece(c, arm, "Shag", Vector3.new(1.3, 1.5, 1.3), CFrame.new(0, 0.3, 0), fur, Enum.Material.Fabric)
		piece(
			c,
			arm,
			"Cuff",
			Vector3.new(1.2, 0.4, 1.2),
			CFrame.new(0, -0.55, 0),
			furLight,
			Enum.Material.Fabric,
			{ query = false }
		)
		for i = -1, 1 do
			piece(
				c,
				arm,
				"Claw",
				Vector3.new(0.12, 0.5, 0.12),
				CFrame.new(i * 0.3, -1.2, -0.25) * CFrame.Angles(math.rad(-25), 0, 0),
				Palette.Black,
				nil,
				{ query = false, shadow = false }
			)
		end
	end
	-- Goat legs: the straight R6 leg is hidden behind a bent one (thigh forward, shin back, cannon down, hoof).
	for _, leg in { "Left Leg", "Right Leg" } do
		local part = c.parts[leg]
		part.Transparency = 1
		local hip, knee = Vector3.new(0, 1.0, 0.05), Vector3.new(0, 0.1, -0.5)
		local hock, fetlock = Vector3.new(0, -0.5, 0.38), Vector3.new(0, -0.82, 0.05)
		segment(c, leg, "Thigh", hip, knee, 1.3, 1.25, fur, Enum.Material.Fabric)
		segment(c, leg, "Shin", knee, hock, 0.85, 0.85, fur, Enum.Material.Fabric)
		segment(c, leg, "Cannon", hock, fetlock, 0.5, 0.5, hide_, nil)
		piece(
			c,
			leg,
			"Hock",
			Vector3.new(0.9, 0.9, 0.9),
			CFrame.new(hock),
			furLight,
			Enum.Material.Fabric,
			{ shape = BALL, query = false }
		)
		piece(
			c,
			leg,
			"Knee",
			Vector3.new(1.0, 1.0, 1.0),
			CFrame.new(knee),
			fur,
			Enum.Material.Fabric,
			{ shape = BALL, query = false }
		)
		piece(
			c,
			leg,
			"Hoof",
			Vector3.new(0.8, 0.32, 0.85),
			CFrame.new(0, -0.86, -0.05),
			Palette.Black,
			Enum.Material.Slate
		)
		piece(
			c,
			leg,
			"Cleft",
			Vector3.new(0.07, 0.33, 0.4),
			CFrame.new(0, -0.86, -0.3),
			Color3.fromRGB(60, 60, 60),
			nil,
			{ query = false, shadow = false }
		)
	end
	piece(
		c,
		"Torso",
		"Tail",
		Vector3.new(0.4, 0.6, 0.3),
		CFrame.new(0, -0.9, 0.55) * CFrame.Angles(math.rad(30), 0, 0),
		furLight,
		Enum.Material.Fabric,
		{ query = false }
	)
	-- Chains across the chest and trailing from the left wrist; bells on the belt.
	local iron = Color3.fromRGB(80, 80, 86)
	chain(c, "Torso", Vector3.new(-1.0, 0.9, -0.58), Vector3.new(0.9, -0.8, -0.58), 7, iron)
	chain(c, "Left Arm", Vector3.new(0, -0.6, 0), Vector3.new(0.1, -2.6, -0.3), 5, iron)
	belt(c, Color3.fromRGB(70, 44, 30), nil)
	for i = -1, 1 do
		piece(
			c,
			"Torso",
			"Bell",
			Vector3.new(0.42, 0.42, 0.42),
			CFrame.new(i * 0.6, -1.08, -0.58),
			Palette.Gold,
			Enum.Material.Metal,
			{ shape = BALL, query = false, shadow = false }
		)
	end
	-- The sack: slung over the right shoulder on a rope strap, bulging, patched, with a pair of small boots
	-- kicking out of the top. Not queryable, so it never shields the tie (the weak point).
	local sackOpts: PieceOpts = { query = false }
	piece(
		c,
		"Torso",
		"Sack",
		Vector3.new(2.2, 2.2, 2.2),
		CFrame.new(0.3, -0.55, 1.5),
		burlap,
		Enum.Material.Fabric,
		{ shape = BALL, query = false }
	)
	piece(
		c,
		"Torso",
		"SackBulge",
		Vector3.new(1.4, 1.4, 1.4),
		CFrame.new(-0.35, -0.95, 1.55),
		burlap,
		Enum.Material.Fabric,
		{ shape = BALL, query = false }
	)
	piece(
		c,
		"Torso",
		"SackNeck",
		Vector3.new(0.7, 0.85, 0.85),
		CFrame.new(KRAMPUS_SACK_TIE - Vector3.new(0, 0.2, 0.05)) * UPRIGHT,
		burlap,
		Enum.Material.Fabric,
		{ shape = CYL, query = false }
	)
	piece(
		c,
		"Torso",
		"SackPatch",
		Vector3.new(0.55, 0.5, 0.08),
		CFrame.new(0.65, -0.4, 2.48) * CFrame.Angles(0, math.rad(15), math.rad(8)),
		Color3.fromRGB(120, 84, 52),
		Enum.Material.Fabric,
		sackOpts
	)
	piece(
		c,
		"Torso",
		"SackTie",
		Vector3.new(0.18, 0.95, 0.95),
		CFrame.new(KRAMPUS_SACK_TIE) * UPRIGHT,
		Palette.Red,
		Enum.Material.Fabric,
		{ shape = CYL, query = false }
	)
	segment(
		c,
		"Torso",
		"Strap",
		KRAMPUS_SACK_TIE + Vector3.new(0.2, 0.1, -0.2),
		Vector3.new(0.8, 1.05, 0.1),
		0.25,
		0.12,
		Color3.fromRGB(160, 130, 90),
		Enum.Material.Fabric,
		sackOpts
	)
	segment(
		c,
		"Torso",
		"Strap",
		Vector3.new(0.8, 1.05, -0.1),
		Vector3.new(-0.75, -0.75, -0.57),
		0.25,
		0.08,
		Color3.fromRGB(160, 130, 90),
		Enum.Material.Fabric,
		sackOpts
	)
	for i, side in { -1, 1 } do
		local base = KRAMPUS_SACK_TIE + Vector3.new(side * 0.15, 0.3, 0)
		local tip = base + Vector3.new(side * 0.25, 0.65, 0.15 + i * 0.1)
		segment(
			c,
			"Torso",
			"KidLeg",
			base,
			tip,
			0.26,
			0.26,
			Color3.fromRGB(40, 60, 140),
			Enum.Material.Fabric,
			sackOpts
		)
		piece(
			c,
			"Torso",
			"KidBoot",
			Vector3.new(0.32, 0.3, 0.45),
			CFrame.new(tip) * CFrame.Angles(math.rad(-20), 0, side * math.rad(15)),
			Palette.Red,
			nil,
			sackOpts
		)
	end
	-- A bundle of birch switches in the right hand, tied with red ribbon.
	local grip = CFrame.new(0, -1.05, -0.1)
	for i = 0, 5 do
		local a = (i - 2.5) * math.rad(5)
		piece(
			c,
			"Right Arm",
			"Switch",
			Vector3.new(3.2, 0.08, 0.08),
			grip * CFrame.Angles(a, 0, a * 0.6) * CFrame.new(0, 0, -1.5) * FORWARD,
			Color3.fromRGB(176, 140, 104),
			Enum.Material.Wood,
			{ shape = CYL, query = false, shadow = false }
		)
	end
	piece(
		c,
		"Right Arm",
		"Ribbon",
		Vector3.new(0.25, 0.32, 0.32),
		grip * CFrame.new(0, 0, -0.35) * FORWARD,
		Palette.Red,
		Enum.Material.Fabric,
		{ shape = CYL, query = false }
	)
end

-- Naughty Elf outfits: each spawn rolls one (EnemyService), so the Krew reads as a gang with jobs. Internal
-- names stay plain words; the Variant attribute carries them.
ELF_VARIANTS = {
	-- Carries a bundle of birch switches, Krampus-style, tied with a red ribbon.
	SwitchCarrier = {
		look = { shirt = KREW_BLACK, pants = KREW_RED, hat = "ElfHat", hatColor = KREW_RED },
		dress = function(c: Ctx)
			local grip = CFrame.new(0, -1.05, -0.1)
			for i = 0, 3 do
				local a = (i - 1.5) * math.rad(6)
				piece(
					c,
					"Right Arm",
					"Switch",
					Vector3.new(2.4, 0.08, 0.08),
					grip * CFrame.Angles(a, 0, a * 0.6) * CFrame.new(0, 0, -1.1) * FORWARD,
					BIRCH,
					Enum.Material.Wood,
					{ shape = CYL, query = false, shadow = false }
				)
			end
			piece(
				c,
				"Right Arm",
				"Ribbon",
				Vector3.new(0.22, 0.3, 0.3),
				grip * CFrame.new(0, 0, -0.3) * FORWARD,
				Palette.Red,
				Enum.Material.Fabric,
				{ shape = CYL, query = false }
			)
			piece(
				c,
				"Torso",
				"Sash",
				Vector3.new(0.35, 2.6, 0.08),
				CFrame.new(0, 0, -0.53) * CFrame.Angles(0, 0, math.rad(35)),
				KREW_RED,
				Enum.Material.Fabric,
				{ query = false, shadow = false }
			)
		end,
	},
	-- Drags a short chain from an iron cuff, with a padlock hung on the chest.
	ChainDragger = {
		look = {
			shirt = Color3.fromRGB(20, 20, 22),
			pants = Color3.fromRGB(70, 16, 22),
			hat = "ElfHat",
			hatColor = Color3.fromRGB(28, 24, 26),
		},
		dress = function(c: Ctx)
			local iron = Color3.fromRGB(78, 78, 84)
			piece(
				c,
				"Left Arm",
				"Cuff",
				Vector3.new(1.14, 0.32, 1.14),
				CFrame.new(0, -0.55, 0),
				iron,
				Enum.Material.Metal,
				{ query = false }
			)
			chain(c, "Left Arm", Vector3.new(0, -0.7, -0.2), Vector3.new(0.1, -3.2, -0.9), 5, iron)
			piece(
				c,
				"Torso",
				"Padlock",
				Vector3.new(0.42, 0.42, 0.14),
				CFrame.new(0.35, 0.35, -0.57),
				TARNISH,
				Enum.Material.Metal,
				{ query = false, shadow = false }
			)
		end,
	},
	-- Throws coal: a lump in hand with an ember in it, a pouch of spares and soot down the front.
	CoalThrower = {
		look = { shirt = Color3.fromRGB(44, 40, 38), pants = KREW_RED, hat = "ElfHat", hatColor = KREW_BLACK },
		dress = function(c: Ctx)
			local grip = CFrame.new(0, -1.1, -0.25)
			piece(
				c,
				"Right Arm",
				"Coal",
				Vector3.new(0.6, 0.6, 0.6),
				grip,
				Palette.Coal,
				Enum.Material.Slate,
				{ shape = BALL, query = false }
			)
			piece(
				c,
				"Right Arm",
				"Ember",
				Vector3.new(0.26, 0.26, 0.26),
				grip * CFrame.new(0.1, 0.1, -0.22),
				Color3.fromRGB(255, 110, 30),
				Enum.Material.Neon,
				{ shape = BALL, query = false, shadow = false }
			)
			piece(
				c,
				"Torso",
				"CoalPouch",
				Vector3.new(0.7, 0.55, 0.4),
				CFrame.new(-0.55, -0.62, -0.62),
				Color3.fromRGB(70, 54, 42),
				Enum.Material.Fabric,
				{ query = false }
			)
			for i, x in { -0.7, -0.42 } do
				piece(
					c,
					"Torso",
					"CoalLump",
					Vector3.new(0.28, 0.28, 0.28),
					CFrame.new(x, -0.32 + i * 0.04, -0.62),
					Palette.Coal,
					Enum.Material.Slate,
					{ shape = BALL, query = false, shadow = false }
				)
			end
			piece(
				c,
				"Torso",
				"Soot",
				Vector3.new(0.8, 0.5, 0.05),
				CFrame.new(0.35, 0.3, -0.53) * CFrame.Angles(0, 0, math.rad(20)),
				SOOT,
				nil,
				{ query = false, shadow = false }
			)
		end,
	},
	-- Steals presents: a coal sack on the back with a stolen gift poking out of the top.
	SackThief = {
		look = {
			shirt = Color3.fromRGB(92, 20, 26),
			pants = KREW_BLACK,
			hat = "ElfHat",
			hatColor = KREW_BLACK,
		},
		dress = function(c: Ctx)
			local burlap = Color3.fromRGB(62, 50, 42)
			piece(
				c,
				"Torso",
				"Sack",
				Vector3.new(1.7, 1.9, 1.3),
				CFrame.new(0, 0.05, 1.05),
				burlap,
				Enum.Material.Fabric,
				{ shape = BALL }
			)
			piece(
				c,
				"Torso",
				"SackTie",
				Vector3.new(0.3, 0.5, 0.5),
				CFrame.new(0, 0.95, 1.05) * UPRIGHT,
				Palette.Red,
				Enum.Material.Fabric,
				{ shape = CYL, query = false }
			)
			piece(
				c,
				"Torso",
				"SackStrap",
				Vector3.new(0.3, 2.6, 0.06),
				CFrame.new(0, 0, -0.53) * CFrame.Angles(0, 0, math.rad(-35)),
				Color3.fromRGB(46, 36, 30),
				Enum.Material.Fabric,
				{ query = false, shadow = false }
			)
			local gift = CFrame.new(0.3, 1.2, 1.0) * CFrame.Angles(math.rad(-15), math.rad(20), math.rad(12))
			piece(
				c,
				"Torso",
				"StolenGift",
				Vector3.new(0.7, 0.7, 0.7),
				gift,
				Palette.Green,
				Enum.Material.SmoothPlastic,
				{ query = false }
			)
			piece(
				c,
				"Torso",
				"GiftRibbon",
				Vector3.new(0.72, 0.72, 0.16),
				gift,
				Palette.Gold,
				Enum.Material.Fabric,
				{ query = false, shadow = false }
			)
		end,
	},
}

function EnemyModels.Variants(kind: string): { string }?
	if kind == "ElfZombie" then
		return { "SwitchCarrier", "ChainDragger", "CoalThrower", "SackThief" }
	end
	return nil
end

-- The Frost Wolf runs on all fours: every wolf clip lays the torso flat (lean 90), swings the arms and legs down
-- as front and hind legs (raise 90) and tips the head back up (nod -90). The costume is authored in each part's
-- own frame for that pose; the plain R6 parts are hidden.
function COSTUMES.FrostWolf(c: Ctx)
	local fur = c.look.shirt :: Color3
	local pale = Color3.fromRGB(226, 234, 242)
	local dark = Color3.fromRGB(92, 104, 122)
	local ice = Color3.fromRGB(170, 225, 255)
	for _, name in { "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
		hide(c, name)
	end
	for _, child in c.model:GetChildren() do
		if child.Name == "Hand" and child:IsA("BasePart") then
			child.Transparency = 1 -- NpcBuilder's hands would sit beside the front paws
			child.CanQuery = false
		end
	end
	-- Body: torso local +Y is the wolf's forward, -Z its belly.
	piece(
		c,
		"Torso",
		"Barrel",
		Vector3.new(1.3, 2.7, 1.25),
		CFrame.new(0, 0.05, 0.05),
		fur,
		Enum.Material.Fabric
	)
	piece(
		c,
		"Torso",
		"Chest",
		Vector3.new(1.45, 1.45, 1.45),
		CFrame.new(0, 0.85, -0.05),
		pale,
		Enum.Material.Fabric,
		{ shape = BALL }
	)
	piece(
		c,
		"Torso",
		"Haunch",
		Vector3.new(1.35, 1.3, 1.3),
		CFrame.new(0, -0.95, 0.05),
		fur,
		Enum.Material.Fabric,
		{ shape = BALL }
	)
	piece(
		c,
		"Torso",
		"Belly",
		Vector3.new(1.0, 2.0, 0.2),
		CFrame.new(0, 0, -0.6),
		pale,
		Enum.Material.Fabric,
		{ query = false }
	)
	for i = 0, 2 do
		piece(
			c,
			"Torso",
			"IceSpike",
			Vector3.new(0.2, 0.55 - i * 0.08, 0.2),
			CFrame.new(0, 0.85 - i * 0.75, 0.78) * CFrame.Angles(math.rad(-30), 0, 0),
			ice,
			Enum.Material.Ice,
			{ transparency = 0.1, query = false, shadow = false }
		)
	end
	curl(
		c,
		"Torso",
		"Tail",
		CFrame.new(0, -1.35, 0.35) * CFrame.Angles(0, 0, math.rad(-90)) * CFrame.Angles(0, math.rad(-35), 0),
		3,
		0.5,
		0.22,
		0.45,
		CFrame.Angles(0, math.rad(-18), 0),
		fur,
		pale,
		Enum.Material.Fabric
	)
	-- Head (upright in the wolf pose): skull, long snout, jaw with fangs, tall ears, a ruff.
	piece(c, "Head", "Skull", Vector3.new(1.0, 0.85, 1.0), CFrame.new(0, 0.05, 0), fur, Enum.Material.Fabric)
	piece(
		c,
		"Head",
		"Snout",
		Vector3.new(0.55, 0.45, 0.85),
		CFrame.new(0, -0.1, -0.85),
		fur,
		Enum.Material.Fabric
	)
	piece(
		c,
		"Head",
		"Muzzle",
		Vector3.new(0.5, 0.2, 0.8),
		CFrame.new(0, -0.32, -0.82),
		pale,
		Enum.Material.Fabric,
		{ query = false }
	)
	piece(
		c,
		"Head",
		"Nose",
		Vector3.new(0.24, 0.18, 0.12),
		CFrame.new(0, -0.02, -1.3),
		Palette.Black,
		nil,
		{ query = false, shadow = false }
	)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Head",
			"Fang",
			Vector3.new(0.08, 0.2, 0.08),
			CFrame.new(side * 0.16, -0.46, -1.08),
			Palette.White,
			nil,
			{ query = false, shadow = false }
		)
		piece(
			c,
			"Head",
			"Ear",
			Vector3.new(0.3, 0.55, 0.18),
			CFrame.new(side * 0.32, 0.6, 0.15) * CFrame.Angles(math.rad(-10), 0, side * math.rad(-12)),
			dark,
			Enum.Material.Fabric,
			{ query = false }
		)
		piece(
			c,
			"Head",
			"Ruff",
			Vector3.new(0.6, 0.9, 0.9),
			CFrame.new(side * 0.5, -0.25, 0.35),
			pale,
			Enum.Material.Fabric,
			{ shape = BALL, query = false }
		)
	end
	placeEyes(c, 0.24, 0.15, -0.52, 0.16)
	-- Legs: each limb's local -Y points at the ground and -Z forward. Front legs sit under the chest (the R6
	-- shoulders are wide), hind legs bend like a dog's: thigh forward, hock back.
	for _, arm in { "Left Arm", "Right Arm" } do
		local inward = if arm == "Left Arm" then 0.95 else -0.95
		local top, wrist = Vector3.new(inward, 0.4, 0), Vector3.new(inward, -1.2, 0.05)
		segment(c, arm, "Foreleg", top, wrist, 0.42, 0.42, fur, Enum.Material.Fabric)
		piece(
			c,
			arm,
			"Shoulder",
			Vector3.new(0.7, 0.9, 0.7),
			CFrame.new(top),
			fur,
			Enum.Material.Fabric,
			{ shape = BALL, query = false }
		)
		piece(
			c,
			arm,
			"Paw",
			Vector3.new(0.45, 0.22, 0.55),
			CFrame.new(inward, -1.42, -0.12),
			pale,
			Enum.Material.Fabric
		)
	end
	for _, leg in { "Left Leg", "Right Leg" } do
		local hip, knee = Vector3.new(0, 0.85, 0.05), Vector3.new(0, 0.05, -0.4)
		local hock, paw = Vector3.new(0, -0.55, 0.35), Vector3.new(0, -0.9, 0.2)
		segment(c, leg, "Thigh", hip, knee, 0.6, 0.65, fur, Enum.Material.Fabric)
		segment(c, leg, "Shin", knee, hock, 0.4, 0.4, fur, Enum.Material.Fabric)
		segment(c, leg, "Hock", hock, paw, 0.34, 0.34, dark, Enum.Material.Fabric)
		piece(
			c,
			leg,
			"Paw",
			Vector3.new(0.45, 0.22, 0.55),
			CFrame.new(0, -0.98, 0.05),
			pale,
			Enum.Material.Fabric
		)
	end
end

-- Lobby characters (Core/LobbyBuilder). Same rig and rules; the lobby client animates them.
function COSTUMES.LobbyElf(c: Ctx)
	local skin = c.look.skin :: Color3
	local red = Color3.fromRGB(206, 39, 52)
	local gold = Color3.fromRGB(239, 191, 101)
	ears(c, skin, 0.5, 32)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Head",
			"Cheek",
			Vector3.new(0.24, 0.24, 0.05),
			CFrame.new(side * 0.42, -0.1, -0.6),
			Color3.fromRGB(240, 134, 138),
			nil,
			{ shape = BALL, query = false, shadow = false }
		)
	end
	mouth(c, 0.36, -0.3, red)
	-- Tunic: a scalloped collar, a broad belt with a gold buckle, a skirt hem.
	for i = -2, 2 do
		piece(
			c,
			"Torso",
			"Collar",
			Vector3.new(0.42, 0.3, 0.3),
			CFrame.new(i * 0.42, 0.92, -0.42) * CFrame.Angles(0, 0, math.rad(45)),
			red,
			Enum.Material.Fabric,
			{ query = false, shadow = false }
		)
	end
	belt(c, Color3.fromRGB(40, 30, 26), gold)
	piece(
		c,
		"Torso",
		"Hem",
		Vector3.new(2.15, 0.45, 1.15),
		CFrame.new(0, -1.05, 0),
		c.look.shirt,
		Enum.Material.Fabric,
		{ query = false }
	)
	-- Striped stockings and curly shoes.
	for _, leg in { "Left Leg", "Right Leg" } do
		for k = 0, 2 do
			piece(
				c,
				leg,
				"Stripe",
				Vector3.new(1.03, 0.16, 1.03),
				CFrame.new(0, 0.3 - k * 0.38, 0),
				Color3.fromRGB(250, 250, 250),
				Enum.Material.Fabric,
				{ query = false, shadow = false }
			)
		end
		piece(
			c,
			leg,
			"Shoe",
			Vector3.new(1.06, 0.35, 1.35),
			CFrame.new(0, -0.83, -0.17),
			red,
			Enum.Material.Fabric
		)
		curl(
			c,
			leg,
			"ShoeCurl",
			CFrame.new(0, -0.8, -0.8) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(20)),
			3,
			0.24,
			0.12,
			0.3,
			CFrame.Angles(0, 0, math.rad(45)),
			red,
			gold,
			Enum.Material.Fabric
		)
	end
	-- The Quartermaster's class ledger in the left hand, a quill in the right.
	piece(
		c,
		"Left Arm",
		"Ledger",
		Vector3.new(0.9, 1.2, 0.25),
		CFrame.new(0.1, -1.25, -0.35) * CFrame.Angles(math.rad(-20), 0, 0),
		Color3.fromRGB(120, 40, 36),
		Enum.Material.Fabric,
		{ query = false }
	)
	piece(
		c,
		"Left Arm",
		"LedgerPages",
		Vector3.new(0.8, 1.1, 0.27),
		CFrame.new(0.15, -1.25, -0.35) * CFrame.Angles(math.rad(-20), 0, 0),
		Color3.fromRGB(250, 240, 220),
		nil,
		{ query = false, shadow = false }
	)
	piece(
		c,
		"Right Arm",
		"Quill",
		Vector3.new(0.08, 0.9, 0.08),
		CFrame.new(0, -1.25, -0.2) * CFrame.Angles(math.rad(-30), 0, 0),
		Color3.fromRGB(250, 250, 250),
		nil,
		{ query = false, shadow = false }
	)
end

function COSTUMES.LobbyConductor(c: Ctx)
	local navy = Color3.fromRGB(28, 44, 72)
	local gold = Color3.fromRGB(239, 191, 101)
	-- Peaked cap with a gold badge, a big white moustache, rosy nose.
	piece(
		c,
		"Head",
		"CapCrown",
		Vector3.new(0.7, 1.4, 1.4),
		CFrame.new(0, 0.78, 0) * UPRIGHT,
		navy,
		Enum.Material.Fabric,
		{ shape = CYL }
	)
	piece(
		c,
		"Head",
		"CapBand",
		Vector3.new(0.22, 1.43, 1.43),
		CFrame.new(0, 0.55, 0) * UPRIGHT,
		Color3.fromRGB(20, 20, 26),
		Enum.Material.Fabric,
		{ shape = CYL, query = false }
	)
	piece(
		c,
		"Head",
		"CapBrim",
		Vector3.new(1.1, 0.1, 0.55),
		CFrame.new(0, 0.45, -0.75) * CFrame.Angles(math.rad(-12), 0, 0),
		Color3.fromRGB(20, 20, 26),
		nil,
		{ query = false }
	)
	piece(
		c,
		"Head",
		"CapBadge",
		Vector3.new(0.34, 0.26, 0.06),
		CFrame.new(0, 0.82, -0.72),
		gold,
		Enum.Material.Metal,
		{ query = false, shadow = false }
	)
	piece(
		c,
		"Head",
		"Moustache",
		Vector3.new(1.1, 0.22, 0.2),
		CFrame.new(0, -0.18, -0.62),
		Palette.White,
		Enum.Material.Fabric,
		{ query = false, shadow = false }
	)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Head",
			"MoustacheCurl",
			Vector3.new(0.3, 0.3, 0.2),
			CFrame.new(side * 0.6, -0.1, -0.6),
			Palette.White,
			Enum.Material.Fabric,
			{ shape = BALL, query = false, shadow = false }
		)
		piece(
			c,
			"Head",
			"Sideburn",
			Vector3.new(0.16, 0.6, 0.5),
			CFrame.new(side * 0.62, -0.05, 0.05),
			Color3.fromRGB(230, 230, 230),
			Enum.Material.Fabric,
			{ query = false, shadow = false }
		)
	end
	piece(
		c,
		"Head",
		"Nose",
		Vector3.new(0.28, 0.24, 0.2),
		CFrame.new(0, 0, -0.66),
		Color3.fromRGB(236, 150, 140),
		nil,
		{ shape = BALL, query = false, shadow = false }
	)
	-- Double-breasted coat with gold buttons, a coat skirt, a pocket-watch chain.
	for _, x in { -0.42, 0.42 } do
		for k = 0, 2 do
			piece(
				c,
				"Torso",
				"Button",
				Vector3.new(0.18, 0.18, 0.18),
				CFrame.new(x, 0.55 - k * 0.5, -0.52),
				gold,
				Enum.Material.Metal,
				{ shape = BALL, query = false, shadow = false }
			)
		end
	end
	piece(
		c,
		"Torso",
		"CoatSkirt",
		Vector3.new(2.15, 0.9, 1.2),
		CFrame.new(0, -1.3, 0.02),
		c.look.shirt,
		Enum.Material.Fabric,
		{ query = false }
	)
	segment(
		c,
		"Torso",
		"WatchChain",
		Vector3.new(-0.6, -0.2, -0.54),
		Vector3.new(0.3, -0.45, -0.54),
		0.06,
		0.06,
		gold,
		Enum.Material.Metal,
		{ query = false, shadow = false }
	)
	sleeves(c, Vector3.new(1.1, 0.25, 1.1), -0.5, gold, Enum.Material.Metal)
	boots(c, Color3.fromRGB(20, 20, 26), 0.6)
	-- The lantern hangs from his left hand.
	piece(
		c,
		"Left Arm",
		"LanternHandle",
		Vector3.new(0.08, 0.45, 0.08),
		CFrame.new(0, -1.25, 0),
		gold,
		Enum.Material.Metal,
		{ query = false, shadow = false }
	)
	piece(
		c,
		"Left Arm",
		"LanternFrame",
		Vector3.new(0.62, 0.15, 0.62),
		CFrame.new(0, -1.5, 0),
		Color3.fromRGB(40, 40, 46),
		Enum.Material.Metal,
		{ query = false }
	)
	piece(
		c,
		"Left Arm",
		"LanternGlow",
		Vector3.new(0.5, 0.65, 0.5),
		CFrame.new(0, -1.9, 0),
		Color3.fromRGB(255, 210, 120),
		Enum.Material.Neon,
		{ query = false, shadow = false }
	)
	piece(
		c,
		"Left Arm",
		"LanternBase",
		Vector3.new(0.62, 0.15, 0.62),
		CFrame.new(0, -2.3, 0),
		Color3.fromRGB(40, 40, 46),
		Enum.Material.Metal,
		{ query = false }
	)
end

------------------------------------------------------------------------------------------------------------

------------------------------------------------------------------------------------------------------------
-- Voxel accents: a few crisp blocky details layered on after each costume so silhouettes read at a glance
-- (weapons, crowns, claws, badges). All are thin details (query = false), so hit boxes, head shots and the
-- Krampus weak point are untouched, and each kind stays inside the NpcAnimation part budget (45 / 110 bosses).

local ACCENTS: { [string]: (Ctx) -> () } = {}

------------------------------------------------------------------------------------------------------------
-- Krampus' bandits (ChatGPT's Dec 3 NightBandit / BountyOutlaw). Wide-brim hat, bandana over the face, long coat
-- tails, a bandolier of brass cartridges and a candy-cane rifle held in both hands. The outlaw adds a fur collar,
-- a silver hat band, an eyepatch and holstered pistols so the bounty target reads at a glance.

local function bandit(c: Ctx, hatColor: Color3, coat: Color3, bandana: Color3)
	piece(
		c,
		"Head",
		"HatBrim",
		Vector3.new(2.0, 0.12, 1.9),
		CFrame.new(0, 0.55, 0),
		hatColor,
		Enum.Material.Fabric
	)
	piece(
		c,
		"Head",
		"HatCrown",
		Vector3.new(1.15, 0.75, 1.1),
		CFrame.new(0, 0.95, 0),
		hatColor,
		Enum.Material.Fabric
	)
	piece(
		c,
		"Head",
		"HatDent",
		Vector3.new(0.5, 0.12, 1.12),
		CFrame.new(0, 1.33, 0),
		hatColor:Lerp(Color3.new(0, 0, 0), 0.3),
		Enum.Material.Fabric,
		{ query = false, shadow = false }
	)
	piece(
		c,
		"Head",
		"Bandana",
		Vector3.new(1.25, 0.48, 0.12),
		CFrame.new(0, -0.24, -0.56),
		bandana,
		Enum.Material.Fabric,
		{ query = false }
	)
	piece(
		c,
		"Head",
		"BandanaTip",
		Vector3.new(0.42, 0.42, 0.1),
		CFrame.new(0, -0.52, -0.57) * CFrame.Angles(0, 0, math.rad(45)),
		bandana,
		Enum.Material.Fabric,
		{ query = false, shadow = false }
	)
	-- Long coat tails behind and either side of the legs.
	piece(
		c,
		"Torso",
		"CoatTail",
		Vector3.new(2.1, 1.7, 0.14),
		CFrame.new(0, -1.55, 0.55),
		coat,
		Enum.Material.Fabric
	)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Torso",
			"CoatFlap",
			Vector3.new(0.14, 1.5, 1.0),
			CFrame.new(side * 1.05, -1.45, 0.05),
			coat,
			Enum.Material.Fabric,
			{ query = false }
		)
	end
	crossBelt(c, Color3.fromRGB(70, 45, 28), false)
	for i = -1, 1 do
		piece(
			c,
			"Torso",
			"Cartridge",
			Vector3.new(0.14, 0.3, 0.1),
			CFrame.new(i * 0.42, i * -0.33, -0.58) * CFrame.Angles(0, 0, math.rad(38)),
			Palette.Brass,
			Enum.Material.Metal,
			{ query = false, shadow = false }
		)
	end
	belt(c, Color3.fromRGB(50, 32, 22), Palette.Brass)
	boots(c, Color3.fromRGB(40, 28, 22), 0.9, 0.2)
	-- Candy-cane rifle held across the body from the right hand.
	piece(
		c,
		"Right Arm",
		"Rifle",
		Vector3.new(0.24, 0.3, 3.0),
		CFrame.new(0, -1.05, -1.15),
		Palette.White,
		Enum.Material.SmoothPlastic,
		{ query = false }
	)
	for i = 0, 2 do
		piece(
			c,
			"Right Arm",
			"RifleStripe",
			Vector3.new(0.27, 0.33, 0.22),
			CFrame.new(0, -1.05, -0.4 - i * 0.6),
			Palette.Red,
			Enum.Material.SmoothPlastic,
			{ query = false, shadow = false }
		)
	end
	piece(
		c,
		"Right Arm",
		"RifleStock",
		Vector3.new(0.26, 0.55, 0.7),
		CFrame.new(0, -1.2, 0.35),
		Palette.DarkWood,
		Enum.Material.Wood,
		{ query = false }
	)
end

function COSTUMES.NightBandit(c: Ctx)
	local look = c.look
	bandit(
		c,
		Color3.fromRGB(62, 44, 32),
		(look.shirt :: Color3?) or Color3.fromRGB(85, 45, 42),
		(look.scarf :: Color3?) or Color3.fromRGB(142, 23, 37)
	)
end

function COSTUMES.BountyOutlaw(c: Ctx)
	local look = c.look
	bandit(c, Palette.Black, Color3.fromRGB(110, 18, 26), (look.scarf :: Color3?) or Palette.Black)
	piece(
		c,
		"Head",
		"HatBand",
		Vector3.new(1.18, 0.16, 1.13),
		CFrame.new(0, 0.66, 0),
		Palette.Steel,
		Enum.Material.Metal,
		{ query = false, shadow = false }
	)
	piece(
		c,
		"Head",
		"Eyepatch",
		Vector3.new(0.36, 0.3, 0.06),
		CFrame.new(0.28, 0.12, -0.6),
		Palette.Black,
		Enum.Material.Fabric,
		{ query = false, shadow = false }
	)
	piece(
		c,
		"Torso",
		"FurCollar",
		Vector3.new(2.3, 0.45, 1.3),
		CFrame.new(0, 0.95, 0),
		Color3.fromRGB(235, 230, 220),
		Enum.Material.Fabric
	)
	for _, side in { -1, 1 } do
		piece(
			c,
			"Torso",
			"Holster",
			Vector3.new(0.3, 0.6, 0.45),
			CFrame.new(side * 1.12, -1.05, -0.1),
			Color3.fromRGB(50, 32, 22),
			Enum.Material.Fabric,
			{ query = false, shadow = false }
		)
		piece(
			c,
			"Torso",
			"PistolGrip",
			Vector3.new(0.18, 0.35, 0.22),
			CFrame.new(side * 1.12, -0.6, -0.05),
			Palette.Gold,
			Enum.Material.Metal,
			{ query = false, shadow = false }
		)
	end
end

function ACCENTS.FrostWalker(c: Ctx)
	local ice = Color3.fromRGB(190, 235, 255)
	-- A glowing frost core where the heart froze, and blocky ice gauntlets.
	piece(
		c,
		"Torso",
		"FrostCore",
		Vector3.new(0.5, 0.5, 0.08),
		CFrame.new(0, 0.25, -0.54),
		Color3.fromRGB(90, 240, 255),
		Enum.Material.Neon,
		{ query = false, shadow = false }
	)
	for _, arm in { "Left Arm", "Right Arm" } do
		piece(
			c,
			arm,
			"IceGauntlet",
			Vector3.new(1.15, 0.6, 1.15),
			CFrame.new(0, -0.65, 0),
			ice,
			Enum.Material.Ice,
			{ transparency = 0.1, query = false }
		)
	end
end

function ACCENTS.Nutcracker(c: Ctx)
	-- Gold badge on the shako and a sabre on the left hip.
	piece(
		c,
		"Head",
		"ShakoBadge",
		Vector3.new(0.5, 0.5, 0.06),
		CFrame.new(0, 0.75, -0.63),
		Palette.Gold,
		Enum.Material.Metal,
		{ query = false, shadow = false }
	)
	piece(
		c,
		"Torso",
		"Scabbard",
		Vector3.new(0.16, 1.6, 0.3),
		CFrame.new(-1.08, -1.25, 0.1),
		Palette.Black,
		Enum.Material.SmoothPlastic,
		{ query = false }
	)
	piece(
		c,
		"Torso",
		"SabreGuard",
		Vector3.new(0.3, 0.2, 0.45),
		CFrame.new(-1.08, -0.4, 0.1),
		Palette.Gold,
		Enum.Material.Metal,
		{ query = false, shadow = false }
	)
end

function ACCENTS.Yeti(c: Ctx)
	-- Three blocky ice claws on each fist and two horn nubs on the crown.
	local claw = Color3.fromRGB(225, 240, 255)
	for _, arm in { "Left Arm", "Right Arm" } do
		for _, x in { -0.35, 0, 0.35 } do
			piece(
				c,
				arm,
				"Claw",
				Vector3.new(0.2, 0.2, 0.55),
				CFrame.new(x, -1.6, -0.45) * CFrame.Angles(math.rad(-30), 0, 0),
				claw,
				Enum.Material.Ice,
				{ query = false, shadow = false }
			)
		end
	end
	for _, side in { -1, 1 } do
		piece(
			c,
			"Head",
			"HornNub",
			Vector3.new(0.3, 0.5, 0.3),
			CFrame.new(side * 0.55, 0.95, 0.1),
			claw,
			Enum.Material.Ice,
			{ query = false }
		)
	end
end

function ACCENTS.ToyDrummer(c: Ctx)
	-- Gold tension pegs zig-zagging round the front of the drum.
	local drum = CFrame.new(0.15, -1.05, -0.85)
	for _, degrees in { 200, 245, 295, 340 } do
		local a = math.rad(degrees)
		piece(
			c,
			"Torso",
			"DrumPeg",
			Vector3.new(0.12, 0.6, 0.12),
			drum * CFrame.new(math.cos(a) * 0.7, 0, math.sin(a) * 0.7),
			Palette.Gold,
			Enum.Material.Metal,
			{ query = false, shadow = false }
		)
	end
end

function ACCENTS.ShadowElf(c: Ctx)
	-- Crossguards on both daggers and two belt pouches.
	for _, arm in { "Left Arm", "Right Arm" } do
		piece(
			c,
			arm,
			"DaggerGuard",
			Vector3.new(0.4, 0.3, 0.1),
			CFrame.new(0, -1.05, -0.42),
			Color3.fromRGB(110, 70, 160),
			Enum.Material.Metal,
			{ query = false, shadow = false }
		)
	end
	for _, side in { -1, 1 } do
		piece(
			c,
			"Torso",
			"Pouch",
			Vector3.new(0.36, 0.36, 0.2),
			CFrame.new(side * 0.6, -0.8, -0.58),
			Color3.fromRGB(34, 30, 44),
			Enum.Material.Fabric,
			{ query = false, shadow = false }
		)
	end
end

function ACCENTS.NutcrackerKing(c: Ctx)
	-- Blocky gold pauldrons and a big square belt buckle.
	for _, side in { -1, 1 } do
		piece(
			c,
			"Torso",
			"Pauldron",
			Vector3.new(1.1, 0.35, 1.2),
			CFrame.new(side * 1.5, 1.15, 0),
			Palette.Gold,
			Enum.Material.Metal,
			{ query = false }
		)
	end
	piece(
		c,
		"Torso",
		"KingBuckle",
		Vector3.new(0.6, 0.45, 0.1),
		CFrame.new(0, -0.75, -0.56),
		Palette.Gold,
		Enum.Material.Metal,
		{ query = false, shadow = false }
	)
end

-- Where Krampus' phase-2 weak point sits, relative to his Torso, and its diameter: the glowing tie of the sack on
-- his back, scaled with his body. BossMechanics creates it; tests/NpcAnimation checks nothing queryable covers it.
function EnemyModels.KrampusWeakPoint(_torso: BasePart, scale: number): (CFrame, number)
	return CFrame.new(KRAMPUS_SACK_TIE * scale), 0.8 * scale
end

-- Dresses an NpcBuilder rig in the costume named `kind` (an enemy kind, "LobbyElf" or "LobbyConductor").
function EnemyModels.Costume(
	model: Model,
	kind: string,
	look: { [string]: any },
	scale: number,
	variant: string?
)
	local costume = COSTUMES[kind]
	if not costume then
		return
	end
	local parts: { [string]: BasePart } = {}
	for _, name in { "HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
		parts[name] = model:FindFirstChild(name) :: BasePart
	end
	local ctx: Ctx = { model = model, s = scale, parts = parts, look = look, variant = variant }
	costume(ctx)
	local accent = ACCENTS[kind]
	if accent then
		accent(ctx)
	end
	model:SetAttribute("Costume", kind)
	if variant then
		model:SetAttribute("Variant", variant)
	end
end

-- Builds the enemy body for `kind` standing on `feet`. Gameplay fields (health, speed, name) come from options.
function EnemyModels.Build(
	kind: string,
	feet: CFrame,
	options: { health: number?, walkSpeed: number?, displayName: string?, variant: string? }?
): Model
	local def = ExpressConfig.Enemies[kind]
	local look = EnemyModels.Look(kind)
	local variant = options and options.variant
	local variantDef = if variant and kind == "ElfZombie" then ELF_VARIANTS[variant] else nil
	if variantDef then
		look = table.clone(look)
		for key, value in variantDef.look do
			look[key] = value
		end
	end
	local opts: { health: number?, walkSpeed: number?, displayName: string?, variant: string? } = options
		or {}
	local scale = if def then def.Scale else 1
	local model = NpcBuilder.Build({
		name = kind,
		scale = scale,
		skin = look.skin,
		shirt = look.shirt,
		pants = look.pants,
		hat = HAT_OVERRIDE[kind] or look.hat,
		hatColor = look.hatColor,
		eyeColor = look.eyeColor,
		scarf = if COSTUMES[kind] and kind ~= "GingerbreadBrute" then nil else look.scarf,
		material = look.material,
		humanoid = true,
		health = opts.health,
		walkSpeed = opts.walkSpeed,
		displayName = opts.displayName,
	}, feet)
	NpcBuilder.SetEyes(model, look.eyeColor, true)
	model:SetAttribute("AnimSet", kind)
	EnemyModels.Costume(model, kind, look, scale, if variantDef then variant else nil)

	-- Kind extras that are not just shape: the Nutcracker's musket, the Frostbitten Elf's frost, the boss glow.
	if kind == "Nutcracker" then
		local arm = model:FindFirstChild("Right Arm")
		if arm and arm:IsA("BasePart") then
			BuildUtil.Child(
				arm,
				model,
				"Musket",
				Vector3.new(0.3, 0.3, 4) * scale,
				CFrame.new(0, -0.9 * scale, -1.6 * scale),
				Palette.DarkWood,
				Enum.Material.Wood,
				{ CanCollide = false }
			)
			BuildUtil.Child(
				arm,
				model,
				"Bayonet",
				Vector3.new(0.08, 0.12, 0.9) * scale,
				CFrame.new(0, -0.9 * scale, -4 * scale),
				Palette.Steel,
				Enum.Material.Metal,
				{ CanCollide = false, CanQuery = false }
			)
		end
	elseif kind == "FrostWalker" then
		local torso = model:FindFirstChild("Torso")
		if torso then
			local frost = Instance.new("ParticleEmitter")
			frost.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			frost.Color = ColorSequence.new(Palette.Ice)
			frost.LightEmission = 0.6
			frost.Size = NumberSequence.new(0.4, 0)
			frost.Lifetime = NumberRange.new(0.6, 1.2)
			frost.Rate = 12
			frost.Speed = NumberRange.new(1, 2)
			frost.Parent = torso
		end
	elseif def and def.IsBoss then
		local torso = model:FindFirstChild("Torso")
		if torso then
			BuildUtil.PointLight(torso, look.eyeColor, 2, 26)
		end
	end
	return model
end

return EnemyModels
