--!strict
-- Loot POIs beside the track wherever the route plan rolled one: Snowed-In Cabin, Abandoned Toy Shop, Frozen Depot.
-- Each POI is built from placeholder parts facing the track, filled with physical loot, and registers an ambush
-- so enemies spawn when the crew comes near. Builders return loot and guard points so the art pass only has to
-- keep the `LootPoint` / `GuardPoint` contract.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local ItemFactory = require(script.Parent.Parent.Gameplay.ItemFactory)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)
local RouteGenerator = require(script.Parent.RouteGenerator)

local Palette = BuildUtil.Palette
local PoiConfig = ExpressConfig.Poi

local PoiFactory = {}
PoiFactory.__index = PoiFactory

export type PoiLayout = {
	model: Model,
	lootPoints: { CFrame },
	guardPoints: { CFrame },
	guards: { string },
}

-- Names and footprints for every place come from ExpressConfig.Places.
PoiFactory.DisplayNames = (function(): { [string]: string }
	local names = {}
	for kind, def in ExpressConfig.Places do
		names[kind] = def.DisplayName
	end
	return table.freeze(names)
end)()

PoiFactory.Footprints = (function(): { [string]: Vector2 }
	local footprints = {}
	for kind, def in ExpressConfig.Places do
		footprints[kind] = def.Footprint
	end
	return table.freeze(footprints)
end)()

-- Route categories PoiFactory places (Vaults have their own service; Crash sites come from TrackHazardService).
local PLACED_CATEGORIES = { Loot = true, Fuel = true, Rare = true }

-- Static helper: a part relative to the POI origin (origin = ground centre, -Z faces the track).
local function piece(
	model: Model,
	origin: CFrame,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	return BuildUtil.Static(model, name, size, origin * offset, color, material, options)
end

-- Four walls with a doorway in the front (-Z) wall.
local function room(
	model: Model,
	origin: CFrame,
	width: number,
	depth: number,
	height: number,
	color: Color3,
	material: Enum.Material,
	doorWidth: number
)
	piece(
		model,
		origin,
		"Floor",
		Vector3.new(width, 0.6, depth),
		CFrame.new(0, 0.3, 0),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	piece(
		model,
		origin,
		"WallBack",
		Vector3.new(width, height, 1),
		CFrame.new(0, height / 2, depth / 2),
		color,
		material
	)
	for _, side in { -1, 1 } do
		piece(
			model,
			origin,
			"WallSide",
			Vector3.new(1, height, depth),
			CFrame.new(side * width / 2, height / 2, 0),
			color,
			material
		)
		local frontPiece = (width - doorWidth) / 2
		piece(
			model,
			origin,
			"WallFront",
			Vector3.new(frontPiece, height, 1),
			CFrame.new(side * (doorWidth / 2 + frontPiece / 2), height / 2, -depth / 2),
			color,
			material
		)
	end
	piece(
		model,
		origin,
		"Lintel",
		Vector3.new(doorWidth, 2, 1),
		CFrame.new(0, height - 1, -depth / 2),
		color,
		material
	)

	-- Voxel trim that closes the open corner notches where the walls meet: corner posts (inner faces buried
	-- in the walls), a stone plinth hugging the outside of the walls, and a timber door frame.
	local deco = { CanCollide = false, CanQuery = false }
	local stone = Color3.fromRGB(96, 98, 106)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			piece(
				model,
				origin,
				"CornerPost",
				Vector3.new(1.3, height + 0.3, 1.3),
				CFrame.new(sx * width / 2, (height + 0.3) / 2, sz * depth / 2),
				Palette.DarkWood,
				Enum.Material.Wood,
				{ CanQuery = false }
			)
		end
	end
	piece(
		model,
		origin,
		"Plinth",
		Vector3.new(width + 1.8, 0.8, 0.4),
		CFrame.new(0, 0.4, depth / 2 + 0.7),
		stone,
		Enum.Material.Slate,
		{ CanQuery = false }
	)
	for _, side in { -1, 1 } do
		piece(
			model,
			origin,
			"Plinth",
			Vector3.new(0.4, 0.8, depth + 1),
			CFrame.new(side * (width / 2 + 0.7), 0.4, 0),
			stone,
			Enum.Material.Slate,
			{ CanQuery = false }
		)
		local run = width / 2 + 0.9 - doorWidth / 2
		piece(
			model,
			origin,
			"Plinth",
			Vector3.new(run, 0.8, 0.4),
			CFrame.new(side * (doorWidth / 2 + run / 2), 0.4, -depth / 2 - 0.7),
			stone,
			Enum.Material.Slate,
			{ CanQuery = false }
		)
		piece(
			model,
			origin,
			"DoorFrame",
			Vector3.new(0.5, height - 2, 0.3),
			CFrame.new(side * (doorWidth / 2 + 0.25), (height - 2) / 2, -depth / 2 - 0.65),
			Palette.DarkWood,
			Enum.Material.Wood,
			deco
		)
	end
	piece(
		model,
		origin,
		"DoorFrame",
		Vector3.new(doorWidth + 1, 0.5, 0.3),
		CFrame.new(0, height - 2 + 0.25, -depth / 2 - 0.65),
		Palette.DarkWood,
		Enum.Material.Wood,
		deco
	)
end

-- Two-tone log courses on the side and back walls (pure trim, 0.2 proud of the wall faces).
local function logBands(
	model: Model,
	origin: CFrame,
	width: number,
	depth: number,
	height: number,
	color: Color3
)
	local deco = { CanCollide = false, CanQuery = false }
	for y = 1.5, height - 1, 1.5 do
		for _, side in { -1, 1 } do
			piece(
				model,
				origin,
				"LogCourse",
				Vector3.new(0.2, 0.35, depth - 0.4),
				CFrame.new(side * (width / 2 + 0.6), y, 0),
				color,
				Enum.Material.Wood,
				deco
			)
		end
		piece(
			model,
			origin,
			"LogCourse",
			Vector3.new(width - 0.4, 0.35, 0.2),
			CFrame.new(0, y, depth / 2 + 0.6),
			color,
			Enum.Material.Wood,
			deco
		)
	end
end

local function gableRoof(
	model: Model,
	origin: CFrame,
	width: number,
	depth: number,
	height: number,
	color: Color3
)
	local slab = width / 2 / math.cos(math.rad(30)) + 1
	local ridgeHeight = width / 2 * math.tan(math.rad(30))
	for _, side in { -1, 1 } do
		piece(
			model,
			origin,
			"Roof",
			Vector3.new(slab, 0.8, depth + 2),
			CFrame.new(side * width / 4, height + width / 4 * math.tan(math.rad(30)), 0)
				* CFrame.Angles(0, 0, -side * math.rad(30)),
			color,
			Enum.Material.WoodPlanks
		)
		piece(
			model,
			origin,
			"RoofSnow",
			Vector3.new(slab, 0.6, depth + 2.2),
			CFrame.new(side * width / 4, height + width / 4 * math.tan(math.rad(30)) + 0.6, 0)
				* CFrame.Angles(0, 0, -side * math.rad(30)),
			Palette.Snow,
			Enum.Material.Snow,
			{ CanCollide = false }
		)
		for _, endSide in { -1, 1 } do
			piece(
				model,
				origin,
				"GableWall",
				Vector3.new(0.8, ridgeHeight, width / 2),
				CFrame.new(side * width / 4, height + ridgeHeight / 2, endSide * depth / 2)
					* CFrame.Angles(0, -side * math.pi / 2, 0),
				color,
				Enum.Material.WoodPlanks,
				{ ClassName = "WedgePart" }
			)
		end
	end
	-- Ridge beam capping the seam where the two roof slabs cross, with a snow block on top.
	piece(
		model,
		origin,
		"RidgeBeam",
		Vector3.new(1.2, 1, depth + 2.6),
		CFrame.new(0, height + ridgeHeight + 0.45, 0),
		color,
		Enum.Material.Wood,
		{ CanCollide = false, CanQuery = false }
	)
	piece(
		model,
		origin,
		"RidgeSnow",
		Vector3.new(1, 0.4, depth + 2.4),
		CFrame.new(0, height + ridgeHeight + 1.15, 0),
		Palette.Snow,
		Enum.Material.Snow,
		{ CanCollide = false, CanQuery = false }
	)
end

local function lantern(model: Model, origin: CFrame, offset: CFrame)
	local lamp = piece(
		model,
		origin,
		"Lantern",
		Vector3.new(0.8, 1.2, 0.8),
		offset,
		Palette.Warm,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	BuildUtil.PointLight(lamp, Palette.Warm, 1.4, 18)
end

local function buildCabin(origin: CFrame, rng: Random): PoiLayout
	local model = BuildUtil.Model("SnowedInCabin")
	local width, depth, height = 20, 16, 9
	room(model, origin, width, depth, height, Palette.Wood, Enum.Material.Wood, 4)
	logBands(model, origin, width, depth, height, Palette.DarkWood)
	gableRoof(model, origin, width, depth, height, Palette.DarkWood)
	piece(
		model,
		origin,
		"Chimney",
		Vector3.new(2.4, 8, 2.4),
		CFrame.new(width / 2 - 3, height + 3, 4),
		Palette.Stone,
		Enum.Material.Brick
	)
	piece(
		model,
		origin,
		"ChimneyBand",
		Vector3.new(3, 0.5, 3),
		CFrame.new(width / 2 - 3, height + 6.4, 4),
		Color3.fromRGB(70, 72, 78),
		Enum.Material.Slate,
		{ CanCollide = false, CanQuery = false }
	)
	piece(
		model,
		origin,
		"Table",
		Vector3.new(5, 0.5, 3),
		CFrame.new(-3, 3, 2),
		Palette.Wood,
		Enum.Material.Wood
	)
	for _, lx in { -2.1, 2.1 } do
		for _, lz in { -1.1, 1.1 } do
			piece(
				model,
				origin,
				"TableLeg",
				Vector3.new(0.4, 2.75, 0.4),
				CFrame.new(-3 + lx, 1.625, 2 + lz),
				Palette.DarkWood,
				Enum.Material.Wood
			)
		end
	end
	piece(
		model,
		origin,
		"Shelf",
		Vector3.new(8, 0.4, 2),
		CFrame.new(4, 4, depth / 2 - 1.5),
		Palette.Wood,
		Enum.Material.Wood
	)
	for _, bx in { 1, 7 } do
		piece(
			model,
			origin,
			"ShelfBracket",
			Vector3.new(0.35, 1.4, 1.4),
			CFrame.new(bx, 3.2, depth / 2 - 1.2),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	piece(
		model,
		origin,
		"Bed",
		Vector3.new(4, 1.5, 7),
		CFrame.new(width / 2 - 3, 1.35, 3),
		Palette.DeepRed,
		Enum.Material.Fabric
	)
	for index = 1, 3 do
		piece(
			model,
			origin,
			"SnowDrift",
			Vector3.new(6 + index, 2.5, 4),
			CFrame.new((index - 2) * 7, 1, -depth / 2 - 3) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0),
			Palette.Snow,
			Enum.Material.Snow,
			{ CanCollide = false }
		)
	end
	lantern(model, origin, CFrame.new(-4, height - 2, -depth / 2 - 0.8))
	return {
		model = model,
		lootPoints = {
			origin * CFrame.new(-3, 4.5, 2),
			origin * CFrame.new(4, 5.5, depth / 2 - 1.5),
			origin * CFrame.new(-6, 1.8, -3),
			origin * CFrame.new(6, 1.8, -4),
			origin * CFrame.new(0, 1.8, 5),
			origin * CFrame.new(-7, 1.8, 5),
		},
		guardPoints = {
			origin * CFrame.new(-14, 3, 6),
			origin * CFrame.new(14, 3, 8),
			origin * CFrame.new(0, 3, depth / 2 + 8),
		},
		guards = { "ElfZombie", "ElfZombie", "FrostWalker" },
	}
end

local function buildToyShop(origin: CFrame, rng: Random): PoiLayout
	local model = BuildUtil.Model("AbandonedToyShop")
	local width, depth, height = 24, 18, 12
	room(model, origin, width, depth, height, Color3.fromRGB(150, 70, 60), Enum.Material.Brick, 6)
	piece(
		model,
		origin,
		"Roof",
		Vector3.new(width + 2, 1, depth + 2),
		CFrame.new(0, height + 0.5, 0),
		Palette.Iron,
		Enum.Material.Slate
	)
	piece(
		model,
		origin,
		"RoofSnow",
		Vector3.new(width + 1, 0.6, depth + 1),
		CFrame.new(0, height + 1.2, 0),
		Palette.Snow,
		Enum.Material.Snow,
		{
			CanCollide = false,
		}
	)
	-- Candy-striped awning over the shop front.
	for index = 0, 9 do
		piece(
			model,
			origin,
			"Awning",
			Vector3.new(width / 10, 0.4, 5),
			CFrame.new(-width / 2 + width / 20 + index * width / 10, height - 3, -depth / 2 - 2.4)
				* CFrame.Angles(math.rad(-18), 0, 0),
			if index % 2 == 0 then Palette.Red else Palette.White,
			Enum.Material.Fabric,
			{ CanCollide = false }
		)
	end
	local sign = piece(
		model,
		origin,
		"ShopSign",
		Vector3.new(12, 3, 0.5),
		CFrame.new(0, height - 0.5, -depth / 2 - 0.8),
		Palette.DeepGreen,
		Enum.Material.Wood,
		{
			CanCollide = false,
		}
	)
	BuildUtil.Sign(sign, "TOYS & TREATS", Enum.NormalId.Front, Palette.Gold)
	for index = 1, 3 do
		piece(
			model,
			origin,
			"Shelf",
			Vector3.new(1.5, 5, 10),
			CFrame.new(-8 + index * 4, 2.8, 2),
			Palette.Wood,
			Enum.Material.Wood
		)
	end
	-- Broken toy soldiers lying about.
	for _ = 1, 3 do
		piece(
			model,
			origin,
			"ToySoldier",
			Vector3.new(1, 3, 1),
			CFrame.new(rng:NextNumber(-9, 9), 0.8, rng:NextNumber(-10, -6))
				* CFrame.Angles(math.rad(85), rng:NextNumber(0, 6), 0),
			Palette.Red,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false }
		)
	end
	lantern(model, origin, CFrame.new(5, height - 4, -depth / 2 - 0.8))
	return {
		model = model,
		lootPoints = {
			origin * CFrame.new(-4, 1.8, 2),
			origin * CFrame.new(0, 1.8, 2),
			origin * CFrame.new(4, 1.8, 2),
			origin * CFrame.new(-8, 1.8, -5),
			origin * CFrame.new(8, 1.8, -5),
			origin * CFrame.new(0, 1.8, depth / 2 - 2),
			origin * CFrame.new(-9, 1.8, 6),
		},
		guardPoints = {
			origin * CFrame.new(-6, 3, -depth / 2 - 6),
			origin * CFrame.new(6, 3, -depth / 2 - 6),
			origin * CFrame.new(0, 3, 4),
		},
		guards = { "Nutcracker", "Nutcracker", "ElfZombie" },
	}
end

local function buildDepot(origin: CFrame, rng: Random): PoiLayout
	local model = BuildUtil.Model("FrozenDepot")
	piece(
		model,
		origin,
		"Platform",
		Vector3.new(30, 2, 12),
		CFrame.new(0, 1, -6),
		Palette.Stone,
		Enum.Material.Concrete
	)
	-- Yellow safety edge along the track side of the platform.
	piece(
		model,
		origin,
		"PlatformEdge",
		Vector3.new(30, 0.12, 0.8),
		CFrame.new(0, 2.06, -11.4),
		Palette.Gold,
		Enum.Material.SmoothPlastic,
		{ CanCollide = false, CanQuery = false }
	)
	-- Concrete footing so the shed floor sits on something and joins the platform with no gap.
	piece(
		model,
		origin,
		"ShedFoundation",
		Vector3.new(14.6, 2, 11.3),
		CFrame.new(-6, 1, 5.65),
		Palette.Stone,
		Enum.Material.Concrete
	)
	piece(
		model,
		origin,
		"ShedFloor",
		Vector3.new(14, 0.6, 10),
		CFrame.new(-6, 2.3, 6),
		Palette.Iron,
		Enum.Material.DiamondPlate
	)
	piece(
		model,
		origin,
		"ShedBack",
		Vector3.new(14, 8, 0.6),
		CFrame.new(-6, 6, 11),
		Palette.Steel,
		Enum.Material.CorrodedMetal
	)
	for _, side in { -1, 1 } do
		piece(
			model,
			origin,
			"ShedSide",
			Vector3.new(0.6, 8, 10),
			CFrame.new(-6 + side * 7, 6, 6),
			Palette.Steel,
			Enum.Material.CorrodedMetal
		)
	end
	piece(
		model,
		origin,
		"ShedRoof",
		Vector3.new(16, 0.6, 12),
		CFrame.new(-6, 10.3, 6),
		Palette.Iron,
		Enum.Material.CorrodedMetal
	)
	-- Water tower.
	local tankOrigin = CFrame.new(10, 0, 8)
	for _, corner in
		{
			Vector3.new(-2.5, 0, -2.5),
			Vector3.new(2.5, 0, -2.5),
			Vector3.new(-2.5, 0, 2.5),
			Vector3.new(2.5, 0, 2.5),
		}
	do
		piece(
			model,
			origin,
			"TowerLeg",
			Vector3.new(0.8, 12, 0.8),
			tankOrigin * CFrame.new(corner + Vector3.new(0, 6, 0)),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	piece(
		model,
		origin,
		"Tank",
		Vector3.new(7, 8, 8),
		tankOrigin * CFrame.new(0, 16, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Wood,
		Enum.Material.WoodPlanks,
		{ Shape = Enum.PartType.Cylinder }
	)
	-- Deck the tank stands on (legs top out at 12, the tank's base is at 12.5), plus a stepped voxel lid.
	piece(
		model,
		origin,
		"TankDeck",
		Vector3.new(7, 0.5, 7),
		tankOrigin * CFrame.new(0, 12.25, 0),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	for step, size in { 6, 3.6 } do
		piece(
			model,
			origin,
			"TankLid",
			Vector3.new(size, 0.8, size),
			tankOrigin * CFrame.new(0, 19.5 + step * 0.8 - 0.4, 0),
			if step == 1 then Palette.DeepRed else Palette.Snow,
			if step == 1 then Enum.Material.Metal else Enum.Material.Snow,
			{ CanCollide = false, CanQuery = false }
		)
	end
	piece(
		model,
		origin,
		"Icicles",
		Vector3.new(7, 1.5, 7),
		tankOrigin * CFrame.new(0, 11.5, 0),
		Palette.Ice,
		Enum.Material.Ice,
		{
			CanCollide = false,
		}
	)
	for _ = 1, 3 do
		local size = rng:NextNumber(3, 5)
		piece(
			model,
			origin,
			"CoalPile",
			Vector3.new(size, size, size),
			CFrame.new(rng:NextNumber(-12, 4), size * 0.25, rng:NextNumber(-16, -12)),
			Palette.Coal,
			Enum.Material.Slate,
			{ Shape = Enum.PartType.Ball }
		)
	end
	local signalPost = piece(
		model,
		origin,
		"SignalPost",
		Vector3.new(0.6, 10, 0.6),
		CFrame.new(14, 5, -12),
		Palette.Iron,
		Enum.Material.Metal
	)
	signalPost:SetAttribute("Placeholder", true)
	local lamp = piece(
		model,
		origin,
		"SignalLamp",
		Vector3.new(1.2, 1.2, 1.2),
		CFrame.new(14, 10.4, -12),
		Palette.Flare,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	BuildUtil.PointLight(lamp, Palette.Flare, 2, 22)
	return {
		model = model,
		lootPoints = {
			origin * CFrame.new(-9, 3.5, 6),
			origin * CFrame.new(-4, 3.5, 7),
			origin * CFrame.new(-6, 3.5, 3),
			origin * CFrame.new(-10, 3.5, -6),
			origin * CFrame.new(0, 3.5, -6),
			origin * CFrame.new(8, 3.5, -6),
			origin * CFrame.new(8, 1.8, 3),
		},
		guardPoints = {
			origin * CFrame.new(-16, 3, 0),
			origin * CFrame.new(16, 3, 0),
			origin * CFrame.new(0, 3, 14),
		},
		guards = { "ElfZombie", "FrostWalker", "Nutcracker" },
	}
end

local builders: { [string]: (CFrame, Random) -> PoiLayout } = {
	SnowedInCabin = buildCabin,
	AbandonedToyShop = buildToyShop,
	FrozenDepot = buildDepot,
}

function PoiFactory.RegisterBuilder(kind: string, builder: (CFrame, Random) -> PoiLayout)
	builders[kind] = builder
end

function PoiFactory.Build(kind: string, origin: CFrame, rng: Random): PoiLayout
	local builder = builders[kind]
	assert(builder, `[PoiFactory] unknown POI {kind}`)
	local layout = builder(origin, rng)
	layout.model:SetAttribute("PoiKind", kind)
	local labelAnchor = BuildUtil.Static(
		layout.model,
		"LabelAnchor",
		Vector3.new(1, 1, 1),
		origin * CFrame.new(0, 18, 0),
		Palette.White,
		Enum.Material.SmoothPlastic,
		{ Transparency = 1, CanCollide = false, CanQuery = false }
	)
	BuildUtil.Billboard(labelAnchor, PoiFactory.DisplayNames[kind] or kind, 0, Palette.Gold, 420)
	return layout
end

-- Optional hook (RareFindService) for places with extra behaviour, e.g. the Reindeer Stable's hand.
PoiFactory.OnPlaceSpawned = nil :: ((RunUtil.Run, any, Model, CFrame) -> ())?

-- Per-run planner and feature handler.
type Fields = {
	run: RunUtil.Run,
	ambushes: { [string]: boolean },
}

export type PoiService = typeof(setmetatable({} :: Fields, PoiFactory))

-- Places every POI the route plan rolled; call after Safe Zones are registered so POIs avoid the stations.
function PoiFactory.new(run: RunUtil.Run): PoiService
	local self = setmetatable({ run = run, ambushes = {} } :: Fields, PoiFactory)
	local world = run.world
	local rng = Random.new(run.seed + 17)
	for _, placement in run.route.placements do
		if not PLACED_CATEGORIES[placement.category] then
			continue
		end
		local kind = placement.kind
		local side = placement.side
		local x = side * rng:NextNumber(PoiConfig.MinOffset, PoiConfig.MaxOffset)
		local size = PoiFactory.Footprints[kind]
		for attempt = 0, 5 do
			local poiZ = placement.z + attempt * ExpressConfig.Route.SlotShift
			local fp = {
				xMin = x - size.X / 2,
				xMax = x + size.X / 2,
				zMin = poiZ - size.Y / 2,
				zMax = poiZ + size.Y / 2,
			}
			if world:IsAreaFree(fp.xMin, fp.xMax, fp.zMin, fp.zMax, 40) then
				world:AddFeature(
					"Poi",
					poiZ,
					side,
					{ kind = kind, offsetX = x, leg = placement.leg, hand = placement.hand },
					fp
				)
				break
			end
		end
	end
	world:RegisterHandler("Poi", {
		Spawn = function(feature)
			return self:_spawn(feature)
		end,
	})
	return self
end

function PoiFactory._spawn(self: PoiService, feature: any): Instance?
	local run = self.run
	local kind = feature.data.kind :: string
	local position = Vector3.new(run.laneX + feature.data.offsetX, ExpressConfig.Track.GroundY, feature.z)
	local trackPoint = Vector3.new(run.laneX, ExpressConfig.Track.GroundY, feature.z)
	local origin = CFrame.lookAt(position, trackPoint)
	local rng = Random.new(run.seed + math.floor(feature.z))
	local layout = PoiFactory.Build(kind, origin, rng)
	layout.model.Parent = run.world:GetFeatureFolder()

	-- Loot: shuffle the loot points, fill a rolled number of them.
	local counts = ExpressConfig.LootCounts[kind] or { 3, 5 }
	-- Stocking Stuffers (and the Reformed Grinch) add items for the whole crew.
	local bonus = RunUtil.CrewPerk(run, "LootFind", "max")
	local count = math.min(#layout.lootPoints, rng:NextInteger(counts[1], counts[2]) + bonus)
	local points = table.clone(layout.lootPoints)
	for i = #points, 2, -1 do
		local j = rng:NextInteger(1, i)
		points[i], points[j] = points[j], points[i]
	end
	local tableName = if ExpressConfig.LootTables[kind] then kind else "SnowedInCabin"
	local items = ItemFactory.Roll(run, tableName, count)
	for index, itemId in items do
		ItemFactory.Spawn(run, itemId, points[index] * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	end
	for _, itemId in feature.data.guaranteed or {} do
		ItemFactory.Spawn(run, itemId, origin * CFrame.new(rng:NextNumber(-4, 4), 2, rng:NextNumber(-4, 4)))
	end

	if run.enemies and #layout.guardPoints > 0 then
		-- Templated places leave their guards to the leg's own enemy roster.
		local guards = layout.guards
		if #guards == 0 then
			guards = {}
			local roster = RouteGenerator.VariantAt(run.route, feature.z).Enemies.Day
			for _ = 1, #layout.guardPoints do
				table.insert(guards, RunUtil.WeightedPick(rng, roster) or "ElfZombie")
			end
		end
		run.enemies:RegisterAmbush(
			feature.id,
			origin.Position,
			layout.guardPoints,
			guards,
			PoiConfig.AmbushRadius
		)
	end
	local onSpawned = PoiFactory.OnPlaceSpawned
	if onSpawned then
		onSpawned(run, feature, layout.model, origin)
	end
	return layout.model
end

function PoiFactory.Destroy(self: PoiService)
	table.clear(self.ambushes)
end

return PoiFactory
