--!strict
-- Template builders for the route's places (ExpressConfig.Places). Each place names a Template and its colours;
-- the template lays out placeholder parts around the POI origin (ground centre, -Z faces the track) and returns
-- the LootPoint / GuardPoint layout PoiFactory fills. Guards are left empty so the leg's enemy roster fills them.
-- Every place registers with PoiFactory on load, so adding a place is a config change only.
--
-- Templates: Camp (tents + fire), Tower (watch tower + shed), Huts (three small huts), Yard (fenced yard + shed
-- + stacks), Hall (big hall with a doorway), Cave (rock dome with a mouth), Wreck (derailed cars), Tipple (coal
-- bin on stilts), Shrine (standing stones and a glowing altar), FishingCamp and Stable (the mid-leg Halts), and
-- ToyWorkshop (a Hall full of half-made toys, with an Elite inside).

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local PoiFactory = require(script.Parent.PoiFactory)

local Palette = BuildUtil.Palette

local PlaceBuilder = {}

type Layout = PoiFactory.PoiLayout
type Ctx = {
	model: Model,
	origin: CFrame,
	def: ExpressConfig.PlaceDef,
	rng: Random,
	loot: { CFrame },
	guards: { CFrame },
}

local function piece(
	ctx: Ctx,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	return BuildUtil.Static(ctx.model, name, size, ctx.origin * offset, color, material, options)
end

local function main(ctx: Ctx): Color3
	return ctx.def.Main or Palette.Wood
end
local function accent(ctx: Ctx): Color3
	return ctx.def.Accent or Palette.Red
end
local function roof(ctx: Ctx): Color3
	return ctx.def.Roof or Palette.Snow
end
local function material(ctx: Ctx, fallback: Enum.Material): Enum.Material
	return ctx.def.Material or fallback
end

local function lootAt(ctx: Ctx, x: number, z: number, y: number?)
	table.insert(ctx.loot, ctx.origin * CFrame.new(x, y or 2, z))
end
local function guardAt(ctx: Ctx, x: number, z: number)
	table.insert(ctx.guards, ctx.origin * CFrame.new(x, 0, z))
end

local function lamp(ctx: Ctx, offset: CFrame, color: Color3)
	local bulb =
		piece(ctx, "Lamp", Vector3.new(1, 1, 1), offset, color, Enum.Material.Neon, { CanCollide = false })
	BuildUtil.PointLight(bulb, color, 1.4, 18)
end

local DECO = table.freeze({ CanCollide = false, CanQuery = false })

-- Timber corner posts over the four wall junctions of a w x d box centred at (x, z) whose walls are
-- `thickness` thick and centred on its edges. Their inner faces bury inside the walls, closing the open
-- outside-corner notches without z-fighting.
local function cornerPosts(ctx: Ctx, x: number, z: number, w: number, d: number, h: number, thickness: number)
	local size = thickness + 0.3
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			piece(
				ctx,
				"CornerPost",
				Vector3.new(size, h + 0.2, size),
				CFrame.new(x + sx * w / 2, (h + 0.2) / 2, z + sz * d / 2),
				Palette.DarkWood,
				Enum.Material.Wood,
				{ CanQuery = false }
			)
		end
	end
end

-- Timber frame around a doorway in the front (-Z) wall, sitting just proud of the wall face.
local function doorFrame(ctx: Ctx, x: number, frontZ: number, doorWidth: number, doorHeight: number)
	for _, side in { -1, 1 } do
		piece(
			ctx,
			"DoorFrame",
			Vector3.new(0.5, doorHeight, 0.3),
			CFrame.new(x + side * (doorWidth / 2 + 0.25), doorHeight / 2, frontZ - 0.15),
			Palette.DarkWood,
			Enum.Material.Wood,
			DECO
		)
	end
	piece(
		ctx,
		"DoorFrame",
		Vector3.new(doorWidth + 1, 0.5, 0.3),
		CFrame.new(x, doorHeight + 0.25, frontZ - 0.15),
		Palette.DarkWood,
		Enum.Material.Wood,
		DECO
	)
end

-- A small box hut with a pitched cap, doorway facing the track.
local function hut(ctx: Ctx, x: number, z: number, w: number, d: number, h: number)
	local wall = material(ctx, Enum.Material.WoodPlanks)
	piece(
		ctx,
		"HutFloor",
		Vector3.new(w, 0.5, d),
		CFrame.new(x, 0.25, z),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	piece(ctx, "HutBack", Vector3.new(w, h, 0.8), CFrame.new(x, h / 2, z + d / 2), main(ctx), wall)
	for _, side in { -1, 1 } do
		piece(ctx, "HutSide", Vector3.new(0.8, h, d), CFrame.new(x + side * w / 2, h / 2, z), main(ctx), wall)
		piece(
			ctx,
			"HutFront",
			Vector3.new(w / 2 - 2, h, 0.8),
			CFrame.new(x + side * (w / 4 + 1), h / 2, z - d / 2),
			main(ctx),
			wall
		)
	end
	piece(ctx, "HutLintel", Vector3.new(4, 2, 0.8), CFrame.new(x, h - 1, z - d / 2), main(ctx), wall)
	piece(
		ctx,
		"HutRoof",
		Vector3.new(w + 1.6, 0.8, d + 1.6),
		CFrame.new(x, h + 0.4, z),
		roof(ctx),
		Enum.Material.Slate
	)
	piece(
		ctx,
		"HutTrim",
		Vector3.new(w + 0.4, 0.4, 0.4),
		CFrame.new(x, h - 0.3, z - d / 2 - 0.4),
		accent(ctx),
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	-- Stepped snow cap on the roof slab, corner posts and a door frame.
	piece(
		ctx,
		"HutRoofCap",
		Vector3.new(w - 1, 0.6, d - 1),
		CFrame.new(x, h + 1.1, z),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
	cornerPosts(ctx, x, z, w, d, h, 0.8)
	doorFrame(ctx, x, z - d / 2 - 0.4, 4, h - 2)
	lootAt(ctx, x, z)
end

local function crateStack(ctx: Ctx, x: number, z: number)
	for level = 0, ctx.rng:NextInteger(0, 2) do
		piece(
			ctx,
			"Crate",
			Vector3.new(3, 3, 3),
			CFrame.new(x, 1.5 + level * 3, z) * CFrame.Angles(0, ctx.rng:NextNumber(-0.3, 0.3), 0),
			Palette.Wood,
			Enum.Material.WoodPlanks
		)
	end
end

local TEMPLATES: { [string]: (Ctx) -> () } = {}

TEMPLATES.Camp = function(ctx)
	for index, angle in { -0.9, 0, 0.9 } do
		local x, z = math.sin(angle) * 11, math.cos(angle) * 8
		-- A-frame tent: two wedges leaning on a ridge pole, door flap facing the fire.
		local tentCF = CFrame.new(x, 0, z) * CFrame.Angles(0, angle, 0)
		local cloth = if index == 2 then accent(ctx) else main(ctx)
		for _, s in { -1, 1 } do
			piece(
				ctx,
				"Tent",
				Vector3.new(8, 5, 3.5),
				tentCF * CFrame.new(s * 1.75, 2.5, 0) * CFrame.Angles(0, -s * math.pi / 2, 0),
				cloth,
				Enum.Material.Fabric,
				{ ClassName = "WedgePart" }
			)
		end
		piece(
			ctx,
			"TentPole",
			Vector3.new(0.35, 0.35, 8.8),
			tentCF * CFrame.new(0, 5.05, 0),
			Palette.DarkWood,
			Enum.Material.Wood,
			DECO
		)
		piece(
			ctx,
			"TentFlap",
			Vector3.new(1.8, 3, 0.1),
			tentCF * CFrame.new(0, 1.5, -4.05),
			Palette.Black,
			Enum.Material.Fabric,
			DECO
		)
		-- Loot waits on the snow just outside the flap (the tent itself is solid).
		local door = (tentCF * CFrame.new(0, 0, -5.5)).Position
		lootAt(ctx, door.X, door.Z)
	end
	piece(ctx, "FirePit", Vector3.new(4, 0.6, 4), CFrame.new(0, 0.3, -3), Palette.Stone, Enum.Material.Slate)
	lamp(ctx, CFrame.new(0, 1.2, -3), Palette.Warm)
	piece(ctx, "LogPile", Vector3.new(6, 2, 2), CFrame.new(-9, 1, -6), Palette.DarkWood, Enum.Material.Wood)
	lootAt(ctx, 6, -6)
	for _, x in { -14, 14, 0 } do
		guardAt(ctx, x, -12)
	end
end

TEMPLATES.Tower = function(ctx)
	local wood = material(ctx, Enum.Material.Wood)
	for _, x in { -4, 4 } do
		for _, z in { -4, 4 } do
			piece(ctx, "TowerLeg", Vector3.new(1, 16, 1), CFrame.new(x, 8, z), main(ctx), wood)
		end
	end
	piece(
		ctx,
		"TowerDeck",
		Vector3.new(11, 0.8, 11),
		CFrame.new(0, 16, 0),
		main(ctx),
		Enum.Material.WoodPlanks
	)
	piece(ctx, "TowerRoof", Vector3.new(12, 1, 12), CFrame.new(0, 21, 0), roof(ctx), Enum.Material.Slate)
	piece(
		ctx,
		"TowerRoofCap",
		Vector3.new(8, 0.8, 8),
		CFrame.new(0, 21.9, 0),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
	-- Corner posts holding the roof up off the deck (deck top 16.4, roof underside 20.5).
	for _, x in { -5, 5 } do
		for _, z in { -5, 5 } do
			piece(ctx, "TowerPost", Vector3.new(0.6, 4.1, 0.6), CFrame.new(x, 18.45, z), main(ctx), wood)
		end
	end
	for _, x in { -5, 5 } do
		piece(ctx, "Rail", Vector3.new(0.4, 3, 11), CFrame.new(x, 17.9, 0), accent(ctx), wood)
	end
	lamp(ctx, CFrame.new(0, 19, 0), accent(ctx))
	-- Ladder up the track side, and a supply shed at the foot.
	piece(
		ctx,
		"Ladder",
		Vector3.new(2, 16, 0.4),
		CFrame.new(0, 8, -5) * CFrame.Angles(math.rad(-8), 0, 0),
		Palette.DarkWood,
		wood
	)
	lootAt(ctx, 0, 0, 17.5)
	lootAt(ctx, 2.5, 2.5, 17.5)
	hut(ctx, 9, 4, 7, 7, 6)
	lootAt(ctx, -6, -3)
	guardAt(ctx, -8, -9)
	guardAt(ctx, 8, -9)
end

TEMPLATES.Huts = function(ctx)
	hut(ctx, -11, 4, 8, 8, 7)
	hut(ctx, 0, 8, 9, 9, 8)
	hut(ctx, 11, 4, 8, 8, 7)
	lamp(ctx, CFrame.new(0, 5, -4), accent(ctx))
	piece(
		ctx,
		"LampPost",
		Vector3.new(0.4, 5, 0.4),
		CFrame.new(0, 2.5, -4.6),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	lootAt(ctx, -5, -4)
	lootAt(ctx, 5, -4)
	for _, x in { -12, 0, 12 } do
		guardAt(ctx, x, -11)
	end
end

TEMPLATES.Yard = function(ctx)
	local fence = material(ctx, Enum.Material.WoodPlanks)
	piece(ctx, "FenceBack", Vector3.new(34, 4, 0.6), CFrame.new(0, 2, 14), main(ctx), fence)
	for _, side in { -1, 1 } do
		piece(ctx, "FenceSide", Vector3.new(0.6, 4, 28), CFrame.new(side * 17, 2, 0), main(ctx), fence)
		piece(ctx, "FenceFront", Vector3.new(11, 4, 0.6), CFrame.new(side * 11.5, 2, -14), main(ctx), fence)
		-- Gate posts and corner posts, a voxel step taller than the fence boards.
		for _, at in
			{ Vector3.new(side * 6, 0, -14), Vector3.new(side * 17, 0, -14), Vector3.new(side * 17, 0, 14) }
		do
			piece(
				ctx,
				"FencePost",
				Vector3.new(1, 5, 1),
				CFrame.new(at.X, 2.5, at.Z),
				Palette.DarkWood,
				Enum.Material.Wood
			)
		end
	end
	hut(ctx, 9, 7, 12, 10, 8)
	crateStack(ctx, -10, 8)
	crateStack(ctx, -12, -4)
	piece(ctx, "Cart", Vector3.new(4, 2.5, 7), CFrame.new(-3, 1.6, 2), accent(ctx), Enum.Material.Metal)
	lootAt(ctx, -3, 2, 3.6)
	lootAt(ctx, -8, -8)
	lootAt(ctx, 6, -6)
	lootAt(ctx, 0, 10)
	for _, x in { -6, 6 } do
		guardAt(ctx, x, -20)
	end
	guardAt(ctx, 0, 5)
end

TEMPLATES.Hall = function(ctx)
	local wall = material(ctx, Enum.Material.Brick)
	local width, depth, height = 26, 20, 11
	piece(
		ctx,
		"HallFloor",
		Vector3.new(width, 0.6, depth),
		CFrame.new(0, 0.3, 0),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	piece(
		ctx,
		"HallBack",
		Vector3.new(width, height, 1),
		CFrame.new(0, height / 2, depth / 2),
		main(ctx),
		wall
	)
	for _, side in { -1, 1 } do
		piece(
			ctx,
			"HallSide",
			Vector3.new(1, height, depth),
			CFrame.new(side * width / 2, height / 2, 0),
			main(ctx),
			wall
		)
		piece(
			ctx,
			"HallFront",
			Vector3.new(width / 2 - 3, height, 1),
			CFrame.new(side * (width / 4 + 1.5), height / 2, -depth / 2),
			main(ctx),
			wall
		)
		piece(
			ctx,
			"Window",
			Vector3.new(4, 3, 0.3),
			CFrame.new(side * 8, height * 0.6, -depth / 2 - 0.5),
			accent(ctx),
			Enum.Material.Neon,
			{ CanCollide = false, Transparency = 0.3 }
		)
	end
	piece(ctx, "HallLintel", Vector3.new(6, 3, 1), CFrame.new(0, height - 1.5, -depth / 2), main(ctx), wall)
	cornerPosts(ctx, 0, 0, width, depth, height, 1)
	doorFrame(ctx, 0, -depth / 2 - 0.5, 6, height - 3)
	for _, side in { -1, 1 } do
		piece(
			ctx,
			"WindowSill",
			Vector3.new(4.8, 0.4, 0.7),
			CFrame.new(side * 8, height * 0.6 - 1.7, -depth / 2 - 0.85),
			Palette.DarkWood,
			Enum.Material.Wood,
			DECO
		)
	end
	piece(
		ctx,
		"HallRoof",
		Vector3.new(width + 3, 1.2, depth + 3),
		CFrame.new(0, height + 0.6, 0),
		roof(ctx),
		Enum.Material.Slate
	)
	piece(
		ctx,
		"HallRidge",
		Vector3.new(width + 3, 3, 4),
		CFrame.new(0, height + 2.4, 0),
		roof(ctx),
		Enum.Material.Slate
	)
	lamp(ctx, CFrame.new(0, height - 3, -depth / 2 - 1), accent(ctx))
	for _, x in { -8, 0, 8 } do
		lootAt(ctx, x, 4)
	end
	lootAt(ctx, -8, -5)
	lootAt(ctx, 8, -5)
	guardAt(ctx, 0, 0)
	guardAt(ctx, -10, -15)
	guardAt(ctx, 10, -15)
end

TEMPLATES.Cave = function(ctx)
	local rock = material(ctx, Enum.Material.Slate)
	for index = -2, 2 do
		local size = 13 - math.abs(index) * 2
		piece(
			ctx,
			"CaveRock",
			Vector3.new(size, size * 0.9, size),
			CFrame.new(index * 6, size * 0.3, 8 + math.abs(index) * 1.5),
			main(ctx),
			rock,
			{ Shape = Enum.PartType.Ball }
		)
	end
	for _, side in { -1, 1 } do
		piece(ctx, "CaveCheek", Vector3.new(6, 9, 8), CFrame.new(side * 9, 4.5, -2), main(ctx), rock)
	end
	piece(ctx, "CaveLintel", Vector3.new(14, 3, 6), CFrame.new(0, 9, -2), main(ctx), rock)
	for index = 1, 4 do
		piece(
			ctx,
			"Crystal",
			Vector3.new(1.2, ctx.rng:NextNumber(2.5, 4.5), 1.2),
			CFrame.new(ctx.rng:NextNumber(-7, 7), 1.6, ctx.rng:NextNumber(0, 7))
				* CFrame.Angles(ctx.rng:NextNumber(-0.4, 0.4), 0, ctx.rng:NextNumber(-0.4, 0.4)),
			accent(ctx),
			Enum.Material.Neon,
			{ CanCollide = false }
		)
		if index == 1 then
			lamp(ctx, CFrame.new(0, 5, 3), accent(ctx))
		end
	end
	piece(ctx, "MineCart", Vector3.new(3.5, 2.4, 5), CFrame.new(-4, 1.4, -6), roof(ctx), Enum.Material.Metal)
	lootAt(ctx, -4, -6, 3.4)
	lootAt(ctx, 0, 2)
	lootAt(ctx, 4, 5)
	lootAt(ctx, -3, 5)
	lootAt(ctx, 5, -6)
	guardAt(ctx, 0, 4)
	guardAt(ctx, -11, -12)
	guardAt(ctx, 11, -12)
end

TEMPLATES.Wreck = function(ctx)
	for index, angle in { 0.25, -0.15, 0.4 } do
		local z = (index - 2) * 13
		local car = piece(
			ctx,
			"WreckedCar",
			Vector3.new(9, 8, 12),
			CFrame.new((index - 2) * 4, 3.6, z)
				* CFrame.Angles(0, angle, math.rad(if index == 2 then 70 else 12)),
			if index == 2 then accent(ctx) else main(ctx),
			Enum.Material.Metal
		)
		car.CanCollide = true
		lootAt(ctx, (index - 2) * 4 - 6, z)
	end
	for index = 1, 3 do
		piece(
			ctx,
			"SpilledCoal",
			Vector3.new(5, 1.5, 5),
			CFrame.new(ctx.rng:NextNumber(-10, 10), 0.4, ctx.rng:NextNumber(-12, 12)),
			roof(ctx),
			Enum.Material.Slate,
			{ Shape = Enum.PartType.Ball }
		)
		lootAt(ctx, 8, (index - 2) * 10)
	end
	lamp(ctx, CFrame.new(0, 2, -8), Palette.Flare)
	guardAt(ctx, -10, -16)
	guardAt(ctx, 10, -16)
	guardAt(ctx, 0, 16)
end

TEMPLATES.Tipple = function(ctx)
	for _, x in { -5, 5 } do
		for _, z in { -3, 5 } do
			piece(ctx, "Stilt", Vector3.new(1, 9, 1), CFrame.new(x, 4.5, z), main(ctx), Enum.Material.Wood)
		end
	end
	piece(ctx, "CoalBin", Vector3.new(12, 6, 10), CFrame.new(0, 12, 1), main(ctx), Enum.Material.WoodPlanks)
	piece(ctx, "CoalHeap", Vector3.new(11, 3, 9), CFrame.new(0, 15.4, 1), accent(ctx), Enum.Material.Slate, {
		Shape = Enum.PartType.Ball,
	})
	piece(
		ctx,
		"Chute",
		Vector3.new(3, 0.6, 9),
		CFrame.new(0, 7, -6) * CFrame.Angles(math.rad(30), 0, 0),
		Palette.Steel,
		Enum.Material.Metal
	)
	piece(
		ctx,
		"SpillPile",
		Vector3.new(8, 2.4, 6),
		CFrame.new(0, 0.6, -9),
		accent(ctx),
		Enum.Material.Slate,
		{
			Shape = Enum.PartType.Ball,
		}
	)
	local sign = piece(
		ctx,
		"TippleSign",
		Vector3.new(8, 2, 0.4),
		CFrame.new(0, 10.2, -4.2),
		Palette.DeepRed,
		Enum.Material.Wood
	)
	BuildUtil.Sign(sign, "COAL", Enum.NormalId.Front, Palette.Gold)
	for _, x in { -6, -2, 2, 6 } do
		lootAt(ctx, x, -6)
	end
	lootAt(ctx, -3, 1)
	lootAt(ctx, 3, 1)
	lootAt(ctx, 0, 6)
	guardAt(ctx, -9, -12)
	guardAt(ctx, 9, -12)
end

-- Aurora Shrine: a ring of standing stones around a glowing altar (RareFindService adds the Pray prompt).
TEMPLATES.Shrine = function(ctx)
	for index = 1, 6 do
		local angle = index / 6 * math.pi * 2
		piece(
			ctx,
			"StandingStone",
			Vector3.new(2.4, ctx.rng:NextNumber(7, 10), 1.6),
			CFrame.new(math.cos(angle) * 9, 4, math.sin(angle) * 9) * CFrame.Angles(0, -angle, 0),
			main(ctx),
			material(ctx, Enum.Material.Slate)
		)
	end
	piece(
		ctx,
		"Altar",
		Vector3.new(4, 2.4, 4),
		CFrame.new(0, 1.2, 0),
		main(ctx),
		material(ctx, Enum.Material.Slate)
	)
	local glow = piece(
		ctx,
		"ShrineGlow",
		Vector3.new(2, 2, 2),
		CFrame.new(0, 3.6, 0),
		accent(ctx),
		Enum.Material.Neon,
		{
			CanCollide = false,
			Shape = Enum.PartType.Ball,
		}
	)
	BuildUtil.PointLight(glow, accent(ctx), 3, 30)
	for index = 1, 3 do
		piece(
			ctx,
			"AuroraVeil",
			Vector3.new(0.3, 14, 8),
			CFrame.new((index - 2) * 4, 12, 6) * CFrame.Angles(0, 0, math.rad((index - 2) * 10)),
			if index == 2 then roof(ctx) else accent(ctx),
			Enum.Material.Neon,
			{ CanCollide = false, CanQuery = false, CastShadow = false, Transparency = 0.6 }
		)
	end
	guardAt(ctx, -12, -12)
	guardAt(ctx, 12, -12)
end

-- A trackside halt marker at the front of a Halt place (-Z faces the track): a short boardwalk, a named sign on two
-- posts and a lantern, so the crew knows to stop the train here.
local function haltSign(ctx: Ctx, front: number)
	piece(
		ctx,
		"HaltBoardwalk",
		Vector3.new(12, 0.3, 3),
		CFrame.new(0, 0.15, front + 1.5),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	for _, x in { -3.4, 3.4 } do
		piece(
			ctx,
			"HaltSignPost",
			Vector3.new(0.4, 5.2, 0.4),
			CFrame.new(x, 0.3 + 2.6, front + 2.5),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	local sign = piece(
		ctx,
		"HaltSign",
		Vector3.new(6.4, 1.6, 0.3),
		CFrame.new(0, 4.5, front + 2.2),
		accent(ctx),
		Enum.Material.Wood
	)
	BuildUtil.Sign(sign, `{string.upper(ctx.def.DisplayName)} · HALT`, Enum.NormalId.Front, Palette.Snow)
	lamp(ctx, CFrame.new(5.2, 5.4, front + 2.5), Palette.Warm)
end

-- Ice-Fishing Camp (a Halt): three holes in an ice sheet, each good for one Frozen Fish, a fishing shack, and
-- the fisher's barrel by the line, where fish are traded for coal (World/HaltPlaces wires the prompts).
TEMPLATES.FishingCamp = function(ctx)
	piece(ctx, "IceSheet", Vector3.new(26, 0.2, 12), CFrame.new(0, 0.1, -3), Palette.Ice, Enum.Material.Ice)
	for _, x in { -8, 0, 8 } do
		piece(
			ctx,
			"FishingHole",
			Vector3.new(2, 0.06, 2),
			CFrame.new(x, 0.23, -5),
			Color3.fromRGB(16, 40, 70),
			Enum.Material.Glass,
			{ CanCollide = false }
		)
		piece(
			ctx,
			"FishingStool",
			Vector3.new(1.2, 1, 1.2),
			CFrame.new(x, 0.7, -2.4),
			Palette.Wood,
			Enum.Material.Wood
		)
		piece(
			ctx,
			"FishingRod",
			Vector3.new(0.15, 0.15, 3.2),
			CFrame.new(x + 0.6, 1.5, -3.6) * CFrame.Angles(math.rad(-20), 0, 0),
			Palette.DarkWood,
			Enum.Material.Wood,
			DECO
		)
	end
	hut(ctx, -10, 9, 8, 7, 6)
	piece(
		ctx,
		"BarterBarrel",
		Vector3.new(2.2, 3, 2.2),
		CFrame.new(9, 1.5, 7),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	local board = piece(
		ctx,
		"BarterSign",
		Vector3.new(3.6, 1.4, 0.2),
		CFrame.new(9, 3.9, 5.8),
		Palette.Snow,
		Enum.Material.Wood,
		DECO
	)
	BuildUtil.Sign(board, "FISH FOR COAL", Enum.NormalId.Front, Palette.DarkWood)
	for _, x in { 3, 7 } do
		piece(
			ctx,
			"RackPost",
			Vector3.new(0.4, 4, 0.4),
			CFrame.new(x, 2, 11),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	piece(
		ctx,
		"RackBar",
		Vector3.new(4.4, 0.3, 0.3),
		CFrame.new(5, 3.85, 11),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	for index = 1, 3 do
		piece(
			ctx,
			"DryingFish",
			Vector3.new(0.3, 1.2, 0.5),
			CFrame.new(3.4 + index, 3.1, 11),
			Color3.fromRGB(150, 160, 170),
			Enum.Material.SmoothPlastic,
			DECO
		)
	end
	piece(
		ctx,
		"CoalPile",
		Vector3.new(3, 1.2, 2.4),
		CFrame.new(13, 0.6, 7),
		Palette.Coal,
		Enum.Material.Slate
	)
	haltSign(ctx, -15)
	lootAt(ctx, -4, 8)
end

-- Reindeer Livery (a Halt): a stable barn, a fenced paddock with reindeer, hay, and the stablehand's forge, where
-- the stablehand patches up a locomotive stopped alongside once per run (World/HaltPlaces).
TEMPLATES.Stable = function(ctx)
	hut(ctx, -7, 8, 14, 10, 7)
	local wood = Palette.Wood
	for _, x in { 3, 9.5, 16 } do
		piece(
			ctx,
			"PaddockPost",
			Vector3.new(0.5, 3.4, 0.5),
			CFrame.new(x, 1.7, -3),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	for _, z in { 3.5, 10 } do
		piece(
			ctx,
			"PaddockPost",
			Vector3.new(0.5, 3.4, 0.5),
			CFrame.new(16, 1.7, z),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	for _, y in { 1.2, 2.6 } do
		piece(
			ctx,
			"PaddockRail",
			Vector3.new(12.5, 0.3, 0.3),
			CFrame.new(9.5, y, -3),
			wood,
			Enum.Material.Wood
		)
		piece(
			ctx,
			"PaddockRail",
			Vector3.new(0.3, 0.3, 12.5),
			CFrame.new(16, y, 3.5),
			wood,
			Enum.Material.Wood
		)
	end
	for index, at in { Vector2.new(5, 9), Vector2.new(9, 11) } do
		piece(
			ctx,
			"HayBale",
			Vector3.new(3, 1.6, 2),
			CFrame.new(at.X, 0.8, at.Y) * CFrame.Angles(0, index * 0.4, 0),
			Color3.fromRGB(214, 178, 92),
			Enum.Material.Grass
		)
	end
	piece(
		ctx,
		"Trough",
		Vector3.new(4, 1, 1.4),
		CFrame.new(12, 0.5, 11.5),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	piece(
		ctx,
		"StableForge",
		Vector3.new(3, 2.4, 2),
		CFrame.new(-10, 1.2, -6),
		Palette.Stone,
		Enum.Material.Brick
	)
	piece(
		ctx,
		"Anvil",
		Vector3.new(1.6, 0.8, 0.8),
		CFrame.new(-6.5, 1.4, -6),
		Palette.Iron,
		Enum.Material.Metal
	)
	piece(
		ctx,
		"AnvilBlock",
		Vector3.new(1, 1, 1),
		CFrame.new(-6.5, 0.5, -6),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	local coals = piece(
		ctx,
		"ForgeCoals",
		Vector3.new(2, 0.2, 1.4),
		CFrame.new(-10, 2.5, -6),
		Palette.Flare,
		Enum.Material.Neon,
		DECO
	)
	BuildUtil.PointLight(coals, Palette.Warm, 1.2, 12)
	haltSign(ctx, -16)
	lootAt(ctx, -7, 10)
end

-- Abandoned Toy Workshop (Loot): Santa's old outpost workshop, gone dark. Benches of half-made toys inside, crates
-- of them outside, and one of the things waiting in there is an Elite (RouteConfig Elites = 1).
TEMPLATES.ToyWorkshop = function(ctx)
	TEMPLATES.Hall(ctx)
	for index, x in { -8, 0, 8 } do
		piece(
			ctx,
			"Workbench",
			Vector3.new(6, 2.8, 2),
			CFrame.new(x, 0.6 + 1.4, 7.5),
			Palette.Wood,
			Enum.Material.WoodPlanks
		)
		local colors = { Palette.Red, Palette.Gold, Color3.fromRGB(40, 90, 190) }
		for toy = 1, 2 do
			piece(
				ctx,
				"ToyBlock",
				Vector3.new(0.8, 0.8, 0.8),
				CFrame.new(x - 2 + toy * 1.3, 3.8, 7.3) * CFrame.Angles(0, toy + index, 0),
				colors[(index + toy) % #colors + 1],
				Enum.Material.SmoothPlastic
			)
		end
		piece(
			ctx,
			"ToySoldier",
			Vector3.new(0.5, 1.4, 0.5),
			CFrame.new(x + 2, 4.1, 7.8),
			Palette.Red,
			Enum.Material.SmoothPlastic
		)
	end
	local sign = piece(
		ctx,
		"WorkshopSign",
		Vector3.new(9, 1.6, 0.3),
		CFrame.new(0, 9.6, -10.85),
		Palette.DeepRed,
		Enum.Material.Wood,
		DECO
	)
	BuildUtil.Sign(sign, "SANTA'S WORKSHOP No. 7", Enum.NormalId.Front, Palette.Gold)
	crateStack(ctx, -16, -12)
	crateStack(ctx, 16, -10)
	lootAt(ctx, -16, -16)
	guardAt(ctx, 0, 6)
end

function PlaceBuilder.Build(kind: string, origin: CFrame, rng: Random): Layout
	local def = ExpressConfig.Places[kind]
	assert(def, `[PlaceBuilder] unknown place {kind}`)
	local template = TEMPLATES[def.Template]
	assert(template, `[PlaceBuilder] {kind} names unknown template {def.Template}`)
	local ctx: Ctx = {
		model = BuildUtil.Model(kind),
		origin = origin,
		def = def,
		rng = rng,
		loot = {},
		guards = {},
	}
	template(ctx)
	return { model = ctx.model, lootPoints = ctx.loot, guardPoints = ctx.guards, guards = def.Guards or {} }
end

function PlaceBuilder.HasTemplate(name: string): boolean
	return TEMPLATES[name] ~= nil
end

-- Register every templated place with PoiFactory (the Legacy and Vault ones have their own builders).
for kind, def in ExpressConfig.Places do
	if TEMPLATES[def.Template] then
		PoiFactory.RegisterBuilder(kind, function(origin: CFrame, rng: Random): Layout
			return PlaceBuilder.Build(kind, origin, rng)
		end)
	end
end

return PlaceBuilder
