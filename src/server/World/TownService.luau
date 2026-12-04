--!strict
-- Dead Rails-style Snow Towns: a main street running off the +X side of the line, six false-front buildings
-- facing it (Toy Bank, Sheriff, Mercantile on one side; Gunsmith, Clinic and a two-storey Saloon on the other),
-- a welcome arch at the trackside end and a town tree at the far end. Every building is lootable from its own
-- table (ExpressConfig.TownLoot) and guarded by its own ambush pack, so a town is the richest and most dangerous
-- stop between stations.
--
-- The Toy Bank is built as a shell around BankVaultService's 5-digit vault, which that service spawns on its own
-- at (laneX + 38, siteZ) with its door facing -Z: the bank's front door opens onto the vault door. Town sites
-- with a vault use the vault's z (VAULT_SITES, checked against BankVaultService by tests/ExpressTowns); the
-- others put a Post Office in the bank's slot.
--
-- Coordinates: x is lane-relative (+ away from the track on side +1), z is along the line relative to the site.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local ItemFactory = require(script.Parent.Parent.Gameplay.ItemFactory)
local RouteGenerator = require(script.Parent.RouteGenerator)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)

local CrewService = require(script.Parent.Parent.Gameplay.CrewService)
local SafeZoneService = require(script.Parent.SafeZoneService)
local VoxelRoof = require(script.Parent.VoxelRoof)

local Palette = BuildUtil.Palette

export type TownSite = { z: number, name: string, bankName: string? }

-- Sites with a Toy Bank vault match BankVaultService's DEFAULT_SITES; the rest get a Post Office.
local SITES: { TownSite } = {
	{ z = 12400, name = "Frostbite", bankName = "Frostbite Toy Bank" },
	{ z = 23200, name = "Hollyhock" },
	{ z = 33800, name = "North Star", bankName = "North Star Mint" },
	{ z = 45200, name = "Tinseltown" },
}

local STREET_Z = -32 -- street centre line, relative to the site
local NORTH_FRONT = -15 -- north-row fronts face -Z (the bank's front wall sits just ahead of the vault door)
local SOUTH_FRONT = -49 -- south-row fronts face +Z
local STREET_X0 = 12
local STREET_X1 = 132
local FOOTPRINT = table.freeze({ xMin = 8, xMax = 150, zMin = -84, zMax = 18 })

local GUARD_RADIUS = 46

local COLORS = table.freeze({
	Road = Color3.fromRGB(196, 200, 210),
	Boardwalk = Color3.fromRGB(112, 78, 50),
	Trim = Color3.fromRGB(60, 40, 28),
	Window = Color3.fromRGB(255, 206, 120),
	BankStone = Color3.fromRGB(176, 170, 160),
	Sheriff = Color3.fromRGB(150, 104, 66),
	Store = Color3.fromRGB(92, 128, 96),
	Gunsmith = Color3.fromRGB(78, 80, 92),
	Clinic = Color3.fromRGB(232, 228, 220),
	Saloon = Color3.fromRGB(148, 52, 48),
	Post = Color3.fromRGB(70, 96, 150),
})

type BuildingSpec = {
	key: string, -- loot table suffix and model name
	title: string,
	x: number, -- centre x (lane-relative)
	front: number, -- front wall z (relative to site)
	dir: number, -- +1: building extends toward +Z (faces -Z); -1: extends toward -Z (faces +Z)
	width: number,
	depth: number,
	height: number,
	color: Color3,
	material: Enum.Material,
	storeys: number,
	guards: number,
	-- The Toy Bank: the vault fills the middle of the room, so no counter or shelves; loot and guards use the
	-- lobby and the two side aisles instead.
	hollow: boolean?,
}

-- Toy Bank interior points, in the bank's frame (centre x 39, front z -15): the vault spans local x -10..9.5
-- and z 5.5..24.5, its dials face the lobby at z ~5.8, and its teller crate stands at (13, 3).
local BANK_LOOT = table.freeze({
	Vector3.new(-12, 1.8, 3.5),
	Vector3.new(-13.5, 1.8, 10),
	Vector3.new(-13.5, 1.8, 21),
	Vector3.new(13, 1.8, 12),
	Vector3.new(13, 1.8, 21),
})
local BANK_GUARDS = table.freeze({
	Vector3.new(-7, 1, 3.5),
	Vector3.new(7, 1, 3.5),
	Vector3.new(-13, 1, 16),
	Vector3.new(13, 1, 17),
})

type Ctx = {
	model: Model,
	origin: CFrame, -- site origin: (laneX, GroundY, siteZ), axis-aligned
	loot: { CFrame },
	guards: { CFrame },
}

type Town = {
	site: TownSite,
	index: number,
	feature: any,
	stock: { [string]: number },
	coalLoaded: boolean,
	sellPad: BasePart?,
}

type Fields = {
	run: RunUtil.Run,
	towns: { Town },
}

local TownService = {}
TownService.__index = TownService
TownService.Sites = SITES
TownService.Footprint = FOOTPRINT

export type TownService = typeof(setmetatable({} :: Fields, TownService))

local DECO = table.freeze({ CanCollide = false, CanQuery = false })
local DECO_CYLINDER = table.freeze({ CanCollide = false, CanQuery = false, Shape = Enum.PartType.Cylinder })
local DECO_BALL = table.freeze({ CanCollide = false, CanQuery = false, Shape = Enum.PartType.Ball })
local CYLINDER = table.freeze({ Shape = Enum.PartType.Cylinder })

local function part(
	ctx: Ctx,
	frame: CFrame,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	return BuildUtil.Static(ctx.model, name, size, frame * offset, color, material, options)
end

local function lamp(ctx: Ctx, frame: CFrame, offset: CFrame, range: number)
	local bulb =
		part(ctx, frame, "Lamp", Vector3.new(1, 1, 1), offset, COLORS.Window, Enum.Material.Neon, DECO)
	BuildUtil.PointLight(bulb, COLORS.Window, 1.3, range)
end

-- Western false-front building. Built in its own frame: front wall at local z = 0, interior toward +z, the
-- street toward -z, ground at y = 0. Returns the building frame and its interior loot/guard points.
local function building(ctx: Ctx, spec: BuildingSpec): (CFrame, { CFrame }, { CFrame })
	local w, d, h = spec.width, spec.depth, spec.height
	local frame = ctx.origin
		* CFrame.new(spec.x, 0, spec.front)
		* (if spec.dir < 0 then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
	local wall, mat = spec.color, spec.material
	local doorW, doorH = 7, 9

	-- Floor, walls (front split around the door), corner posts.
	part(
		ctx,
		frame,
		"Floor",
		Vector3.new(w - 2, 0.6, d - 2),
		CFrame.new(0, 0.3, d / 2),
		COLORS.Boardwalk,
		Enum.Material.WoodPlanks
	)
	part(ctx, frame, "BackWall", Vector3.new(w, h, 1), CFrame.new(0, h / 2, d - 0.5), wall, mat)
	for _, side in { -1, 1 } do
		part(
			ctx,
			frame,
			"SideWall",
			Vector3.new(1, h, d - 2),
			CFrame.new(side * (w / 2 - 0.5), h / 2, d / 2),
			wall,
			mat
		)
		local segW = (w - doorW) / 2
		part(
			ctx,
			frame,
			"FrontWall",
			Vector3.new(segW, h, 1),
			CFrame.new(side * (doorW / 2 + segW / 2), h / 2, 0.5),
			wall,
			mat
		)
		-- Lit windows either side of the door, and on the upper storey of a two-storey building.
		for storey = 1, spec.storeys do
			local wy = 5 + (storey - 1) * 10
			part(
				ctx,
				frame,
				"Window",
				Vector3.new(3.2, 3.6, 0.2),
				CFrame.new(side * (doorW / 2 + segW / 2), wy, -0.1),
				COLORS.Window,
				Enum.Material.Neon,
				DECO
			)
			part(
				ctx,
				frame,
				"WindowSill",
				Vector3.new(4, 0.4, 0.6),
				CFrame.new(side * (doorW / 2 + segW / 2), wy - 2, -0.3),
				COLORS.Trim,
				Enum.Material.Wood,
				DECO
			)
		end
	end
	part(
		ctx,
		frame,
		"Lintel",
		Vector3.new(doorW, h - doorH, 1),
		CFrame.new(0, doorH + (h - doorH) / 2, 0.5),
		wall,
		mat
	)
	VoxelRoof.Build(ctx.model, frame * CFrame.new(0, 0, (d + 1) / 2), {
		width = w,
		depth = d - 1,
		base = h,
		rise = 4,
		gableOverhang = 0,
		shingle = COLORS.Trim,
		snow = Palette.Snow,
	})
	part(ctx, frame, "FalseFront", Vector3.new(w, 6, 1), CFrame.new(0, h + 3, 0.5), wall, mat)
	part(ctx, frame, "FalseFrontCap", Vector3.new(w * 0.5, 2, 1.2), CFrame.new(0, h + 7.6, 0.5), wall, mat)
	part(
		ctx,
		frame,
		"FalseFrontTrim",
		Vector3.new(w + 0.6, 0.6, 1.4),
		CFrame.new(0, h + 6.3, 0.5),
		COLORS.Trim,
		Enum.Material.Wood,
		DECO
	)
	part(
		ctx,
		frame,
		"FacadeSnow",
		Vector3.new(w * 0.5 + 0.3, 0.5, 1.5),
		CFrame.new(0, h + 8.85, 0.5),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
	local board = part(
		ctx,
		frame,
		"SignBoard",
		Vector3.new(w * 0.72, 3.4, 0.3),
		CFrame.new(0, h + 3, -0.15) * CFrame.Angles(0, math.pi, 0),
		Palette.Black,
		Enum.Material.Wood,
		DECO
	)
	BuildUtil.Sign(board, spec.title, Enum.NormalId.Back, Palette.Gold, Palette.Black)

	-- Boardwalk porch with an awning on posts (a two-storey building's balcony is its awning).
	part(
		ctx,
		frame,
		"Boardwalk",
		Vector3.new(w, 0.8, 5),
		CFrame.new(0, 0.4, -2.5),
		COLORS.Boardwalk,
		Enum.Material.WoodPlanks
	)
	if spec.storeys == 1 then
		part(
			ctx,
			frame,
			"Awning",
			Vector3.new(w, 0.5, 5.4),
			CFrame.new(0, 10.2, -2.7),
			COLORS.Trim,
			Enum.Material.WoodPlanks
		)
		part(
			ctx,
			frame,
			"AwningSnow",
			Vector3.new(w + 0.2, 0.4, 5.6),
			CFrame.new(0, 10.65, -2.7),
			Palette.Snow,
			Enum.Material.Snow,
			DECO
		)
	end
	for _, side in { -1, 1 } do
		local px = side * (w / 2 - 0.6)
		part(
			ctx,
			frame,
			"PorchPost",
			Vector3.new(0.8, if spec.storeys == 1 then 9.15 else 10.2, 0.8),
			CFrame.new(px, if spec.storeys == 1 then 5.375 else 5.9, -4.6),
			COLORS.Trim,
			Enum.Material.Wood
		)
	end
	lamp(ctx, frame, CFrame.new(doorW / 2 + 1, 8, -0.6), 22)
	lamp(ctx, frame, CFrame.new(0, h - 1.5, d / 2), 30)

	local loot: { CFrame } = {}
	local guards: { CFrame } = {}
	if spec.hollow then
		for _, local_ in BANK_LOOT do
			table.insert(loot, frame * CFrame.new(local_))
		end
		for index = 1, math.min(spec.guards, #BANK_GUARDS) do
			table.insert(guards, frame * CFrame.new(BANK_GUARDS[index]))
		end
		return frame, loot, guards
	end

	-- Shop counter across the room; loot on, behind and around it.
	part(
		ctx,
		frame,
		"Counter",
		Vector3.new(w - 15, 3.4, 1.6),
		CFrame.new(0, 2.3, d * 0.55),
		COLORS.Trim,
		Enum.Material.WoodPlanks
	)
	part(
		ctx,
		frame,
		"CounterTop",
		Vector3.new(w - 14.6, 0.3, 2),
		CFrame.new(0, 4.15, d * 0.55),
		COLORS.Boardwalk,
		Enum.Material.Wood,
		DECO
	)
	local backZ = d - 3
	local points = {
		Vector3.new(-w * 0.15, 4.9, d * 0.55),
		Vector3.new(w * 0.15, 4.9, d * 0.55),
		Vector3.new(-w / 2 + 3, 1.8, backZ),
		Vector3.new(w / 2 - 3, 1.8, backZ),
		Vector3.new(0, 1.8, backZ),
		Vector3.new(w / 2 - 3, 1.8, 4),
	}
	if spec.storeys == 1 then
		-- (In a two-storey building the stairs run up this corner.)
		table.insert(points, Vector3.new(-w / 2 + 3, 1.8, 4))
	end
	for _, local_ in points do
		table.insert(loot, frame * CFrame.new(local_))
	end
	-- Back shelves along the rear wall.
	for _, y in if spec.key == "Gunsmith" then {} else { 3, 6 } do
		part(
			ctx,
			frame,
			"Shelf",
			Vector3.new(w - 4, 0.4, 1.6),
			CFrame.new(0, y, d - 1.8),
			COLORS.Boardwalk,
			Enum.Material.Wood
		)
	end
	-- Guards: a row inside the door (clear of the stairs, which hug the left wall from z 2 to 16), then a row
	-- behind the counter.
	for index = 1, spec.guards do
		local gx = ((index - 1) % 3 - 1) * (w / 4)
		local gz = if index <= 3 then d * 0.3 else d * 0.8
		table.insert(guards, frame * CFrame.new(gx, 1, gz))
	end

	-- Second storey: a slab over the back half, a ramp up the left wall, upstairs loot and a guard.
	if spec.storeys > 1 then
		local floorY = 11
		local rampZ0, rampZ1 = 2, 16
		part(
			ctx,
			frame,
			"UpperFloor",
			Vector3.new(w - 2, 0.8, d - 1 - rampZ1),
			CFrame.new(0, floorY - 0.4, (rampZ1 + d - 1) / 2),
			COLORS.Boardwalk,
			Enum.Material.WoodPlanks
		)
		local rise = floorY - 0.6
		local steps = math.ceil(rise)
		local tread = (rampZ1 - rampZ0) / steps
		for i = 1, steps do
			local height = rise * i / steps
			part(
				ctx,
				frame,
				"Stairs",
				Vector3.new(5, height, tread),
				CFrame.new(-w / 2 + 3.5, 0.6 + height / 2, rampZ0 + (i - 0.5) * tread),
				COLORS.Boardwalk,
				Enum.Material.WoodPlanks
			)
		end
		-- Rail along the landing's open edge, leaving the stair head (x -w/2+1 .. -w/2+5) clear.
		part(
			ctx,
			frame,
			"UpperRail",
			Vector3.new(w - 7.5, 3, 0.4),
			CFrame.new(1.75, floorY + 1.5, rampZ1 + 0.2),
			COLORS.Trim,
			Enum.Material.Wood
		)
		lamp(ctx, frame, CFrame.new(0, h - 1.5, d - 4), 26)
		for _, local_ in { Vector3.new(-w / 4, floorY + 1.4, d - 3), Vector3.new(w / 4, floorY + 1.4, d - 3) } do
			table.insert(loot, frame * CFrame.new(local_))
		end
		table.insert(guards, frame * CFrame.new(w / 4, floorY + 0.6, rampZ1 + 3))
		-- Front balcony over the boardwalk.
		part(
			ctx,
			frame,
			"Balcony",
			Vector3.new(w, 0.6, 5),
			CFrame.new(0, floorY + 0.3, -2.5),
			COLORS.Boardwalk,
			Enum.Material.WoodPlanks,
			DECO
		)
		part(
			ctx,
			frame,
			"BalconyRail",
			Vector3.new(w - 4, 2.4, 0.3),
			CFrame.new(0, floorY + 1.8, -4.3),
			COLORS.Trim,
			Enum.Material.Wood,
			DECO
		)
	end
	return frame, loot, guards
end

-- Per-building dressing that says what it is.
local function dressSheriff(ctx: Ctx, frame: CFrame, spec: BuildingSpec)
	local w, d = spec.width, spec.depth
	-- Jail cell in the back corner: bars and a cot.
	for index = 0, 6 do
		part(
			ctx,
			frame,
			"JailBar",
			Vector3.new(0.3, 9, 0.3),
			CFrame.new(w / 2 - 1.5 - index * 1.2, 5.1, d - 7),
			Palette.Iron,
			Enum.Material.Metal
		)
	end
	part(
		ctx,
		frame,
		"JailBarTop",
		Vector3.new(8.4, 0.4, 0.4),
		CFrame.new(w / 2 - 5.1, 9.8, d - 7),
		Palette.Iron,
		Enum.Material.Metal
	)
	part(
		ctx,
		frame,
		"Cot",
		Vector3.new(6, 1, 3),
		CFrame.new(w / 2 - 4.5, 1.1, d - 3),
		Palette.DeepRed,
		Enum.Material.Fabric
	)
	-- Wanted posters on the front wall either side of the door (between the door and the windows).
	for _, side in { -1, 1 } do
		local poster = part(
			ctx,
			frame,
			"WantedPoster",
			Vector3.new(2.2, 3.2, 0.15),
			CFrame.new(side * 4.3, 5.2, -0.3) * CFrame.Angles(0, 0, math.rad(side * 3)),
			Color3.fromRGB(230, 210, 170),
			Enum.Material.SmoothPlastic,
			DECO
		)
		BuildUtil.Sign(
			poster,
			"WANTED\nKrampus' Gang",
			Enum.NormalId.Front,
			Palette.DeepRed,
			Color3.fromRGB(230, 210, 170)
		)
	end
	-- Gold badge on the false-front cap (a cylinder lies along X, so turn it to face the street).
	part(
		ctx,
		frame,
		"SheriffStar",
		Vector3.new(0.4, 2.4, 2.4),
		CFrame.new(0, spec.height + 7.6, -0.25) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Gold,
		Enum.Material.Neon,
		DECO_CYLINDER
	)
end

local function dressGunsmith(ctx: Ctx, frame: CFrame, spec: BuildingSpec)
	local w, d = spec.width, spec.depth
	-- Gun rack on the back wall: rifle silhouettes on pegs.
	for index = -2, 2 do
		part(
			ctx,
			frame,
			"RackRifle",
			Vector3.new(0.5, 4.5, 0.4),
			CFrame.new(index * 2, 6.5, d - 1.2) * CFrame.Angles(0, 0, math.rad(8)),
			COLORS.Trim,
			Enum.Material.Wood,
			DECO
		)
		part(
			ctx,
			frame,
			"RackBarrel",
			Vector3.new(0.3, 2.2, 0.3),
			CFrame.new(index * 2 + 0.25, 9.6, d - 1.2) * CFrame.Angles(0, 0, math.rad(8)),
			Palette.Steel,
			Enum.Material.Metal,
			DECO
		)
	end
	-- Giant hanging revolver sign over the boardwalk.
	part(
		ctx,
		frame,
		"SignGunBarrel",
		Vector3.new(4.5, 1, 1),
		CFrame.new(w / 2 - 4, 13.6, -3.6),
		Palette.Steel,
		Enum.Material.Metal,
		DECO
	)
	part(
		ctx,
		frame,
		"SignGunGrip",
		Vector3.new(1.2, 2.4, 1),
		CFrame.new(w / 2 - 1.3, 12.6, -3.6) * CFrame.Angles(0, 0, math.rad(-15)),
		COLORS.Trim,
		Enum.Material.Wood,
		DECO
	)
	-- Ammo crates stacked by the door.
	for index = 0, 2 do
		part(
			ctx,
			frame,
			"AmmoCrate",
			Vector3.new(2.6, 1.8, 2),
			CFrame.new(-w / 2 + 2.5, 1.5 + index * 1.8, 3),
			Palette.DeepGreen,
			Enum.Material.WoodPlanks
		)
	end
end

local function dressClinic(ctx: Ctx, frame: CFrame, spec: BuildingSpec)
	local w, d = spec.width, spec.depth
	-- Red cross sign hanging under the awning's front edge.
	part(
		ctx,
		frame,
		"CrossV",
		Vector3.new(1, 3, 0.3),
		CFrame.new(-w / 2 + 3, 8, -4.6),
		Palette.Red,
		Enum.Material.Neon,
		DECO
	)
	part(
		ctx,
		frame,
		"CrossH",
		Vector3.new(3, 1, 0.3),
		CFrame.new(-w / 2 + 3, 8, -4.65),
		Palette.Red,
		Enum.Material.Neon,
		DECO
	)
	part(
		ctx,
		frame,
		"CrossChain",
		Vector3.new(0.15, 0.4, 0.15),
		CFrame.new(-w / 2 + 3, 9.75, -4.6),
		Palette.Iron,
		Enum.Material.Metal,
		DECO
	)
	-- Sick beds along the side walls, level with the counter and clear of the corner loot spots.
	for _, side in { -1, 1 } do
		part(
			ctx,
			frame,
			"SickBed",
			Vector3.new(3.4, 1.6, 6),
			CFrame.new(side * (w / 2 - 2.4), 1.4, d * 0.55),
			Palette.White,
			Enum.Material.Fabric
		)
		part(
			ctx,
			frame,
			"Pillow",
			Vector3.new(2.6, 0.6, 1.4),
			CFrame.new(side * (w / 2 - 2.4), 2.5, d * 0.55 + 2.2),
			Palette.Snow,
			Enum.Material.Fabric,
			DECO
		)
	end
end

local function dressStore(ctx: Ctx, frame: CFrame, spec: BuildingSpec)
	local w = spec.width
	-- Barrels and sacks out on the boardwalk.
	for index = 0, 2 do
		part(
			ctx,
			frame,
			"Barrel",
			Vector3.new(3, 2.4, 2.4),
			CFrame.new(-w / 2 + 2 + index * 2.8, 2, -2.2) * CFrame.Angles(0, 0, math.pi / 2),
			COLORS.Boardwalk,
			Enum.Material.Wood,
			CYLINDER
		)
	end
	part(
		ctx,
		frame,
		"FlourSack",
		Vector3.new(2, 2.2, 1.6),
		CFrame.new(w / 2 - 3, 1.9, -2.2),
		Color3.fromRGB(226, 214, 190),
		Enum.Material.Fabric
	)
	part(
		ctx,
		frame,
		"Wreath",
		Vector3.new(2.4, 2.4, 0.5),
		CFrame.new(0, 12.3, -0.4),
		Palette.Pine,
		Enum.Material.Grass,
		DECO
	)
	part(
		ctx,
		frame,
		"WreathBow",
		Vector3.new(1.2, 0.7, 0.4),
		CFrame.new(0, 11.35, -0.7),
		Palette.Red,
		Enum.Material.SmoothPlastic,
		DECO
	)
end

local function dressSaloon(ctx: Ctx, frame: CFrame, spec: BuildingSpec)
	local w, d = spec.width, spec.depth
	-- Swinging half-doors, a piano and round tables.
	for _, side in { -1, 1 } do
		part(
			ctx,
			frame,
			"BatwingDoor",
			Vector3.new(2.6, 3.6, 0.3),
			CFrame.new(side * 1.5, 4.2, 0.4) * CFrame.Angles(0, side * math.rad(25), 0),
			COLORS.Boardwalk,
			Enum.Material.Wood,
			DECO
		)
	end
	part(
		ctx,
		frame,
		"Piano",
		Vector3.new(6, 4.4, 2.2),
		CFrame.new(w / 2 - 4.5, 2.8, 6),
		Palette.Black,
		Enum.Material.SmoothPlastic
	)
	part(
		ctx,
		frame,
		"PianoKeys",
		Vector3.new(5, 0.3, 0.8),
		CFrame.new(w / 2 - 4.5, 3.6, 4.6),
		Palette.White,
		Enum.Material.SmoothPlastic,
		DECO
	)
	for _, pos in { Vector2.new(-2, 8), Vector2.new(4, 9.5) } do
		part(
			ctx,
			frame,
			"RoundTable",
			Vector3.new(0.3, 4, 4),
			CFrame.new(pos.X, 3.4, pos.Y) * CFrame.Angles(0, 0, math.pi / 2),
			COLORS.Boardwalk,
			Enum.Material.Wood,
			CYLINDER
		)
		part(
			ctx,
			frame,
			"TableLeg",
			Vector3.new(0.6, 2.8, 0.6),
			CFrame.new(pos.X, 1.9, pos.Y),
			COLORS.Trim,
			Enum.Material.Wood
		)
	end
	part(
		ctx,
		frame,
		"Garland",
		Vector3.new(w - 2, 0.6, 0.6),
		CFrame.new(0, 12.2, -0.6),
		Palette.Pine,
		Enum.Material.Grass,
		DECO
	)
	part(
		ctx,
		frame,
		"Mirror",
		Vector3.new(6, 3, 0.2),
		CFrame.new(0, 7, d - 0.95),
		Palette.Ice,
		Enum.Material.Glass,
		DECO
	)
end

local function dressBank(ctx: Ctx, frame: CFrame, spec: BuildingSpec)
	local w = spec.width
	-- Stone pillars flanking the door and a gold trim band: the bank reads as the solid building in town.
	for _, side in { -1, 1 } do
		part(
			ctx,
			frame,
			"Pillar",
			Vector3.new(1.8, 8.6, 1.8),
			CFrame.new(side * 5.8, 5.1, -1.1),
			Palette.Stone,
			Enum.Material.Marble,
			DECO
		)
		part(
			ctx,
			frame,
			"PillarCap",
			Vector3.new(2.4, 0.5, 2.4),
			CFrame.new(side * 5.8, 9.65, -1.2),
			Palette.Gold,
			Enum.Material.Metal,
			DECO
		)
	end
	part(
		ctx,
		frame,
		"GoldBand",
		Vector3.new(w, 0.5, 0.25),
		CFrame.new(0, spec.height - 1, -0.13),
		Palette.Gold,
		Enum.Material.Metal,
		DECO
	)
end

local function dressPost(ctx: Ctx, frame: CFrame, spec: BuildingSpec)
	local w, d = spec.width, spec.depth
	-- Sorting pigeonholes and mail sacks; parcels make up its loot.
	for row = 0, 2 do
		part(
			ctx,
			frame,
			"Pigeonholes",
			Vector3.new(w - 6, 1.6, 1),
			CFrame.new(0, 7 + row * 1.8, d - 1.4),
			COLORS.Trim,
			Enum.Material.WoodPlanks,
			DECO
		)
	end
	for index = 0, 2 do
		part(
			ctx,
			frame,
			"MailSack",
			Vector3.new(2, 2.6, 2),
			CFrame.new(-w / 2 + 3 + index * 2.4, 1.9, d * 0.3),
			Color3.fromRGB(196, 176, 140),
			Enum.Material.Fabric
		)
	end
	part(
		ctx,
		frame,
		"Mailbox",
		Vector3.new(1.6, 3.4, 1.6),
		CFrame.new(w / 2 + 1.6, 1.7, -2.2),
		Palette.Red,
		Enum.Material.SmoothPlastic
	)
end

-- Street, arch, lamps, tree: everything between the buildings.
local function streetscape(ctx: Ctx, site: TownSite)
	local o = ctx.origin
	local streetLen = STREET_X1 - STREET_X0
	local midX = (STREET_X0 + STREET_X1) / 2
	part(
		ctx,
		o,
		"MainStreet",
		Vector3.new(streetLen, 0.3, NORTH_FRONT - SOUTH_FRONT),
		CFrame.new(midX, 0.15, STREET_Z),
		COLORS.Road,
		Enum.Material.Snow
	)
	-- Packed wheel ruts down the middle.
	for _, dz in { -2.2, 2.2 } do
		part(
			ctx,
			o,
			"Rut",
			Vector3.new(streetLen - 4, 0.12, 1),
			CFrame.new(midX, 0.36, STREET_Z + dz),
			Color3.fromRGB(160, 164, 176),
			Enum.Material.Snow,
			DECO
		)
	end

	-- Welcome arch over the street's trackside end.
	local archX = STREET_X0 + 1
	for _, dz in { -13, 13 } do
		part(
			ctx,
			o,
			"ArchPost",
			Vector3.new(1.6, 14.8, 1.6),
			CFrame.new(archX, 8.6, STREET_Z + dz),
			COLORS.Trim,
			Enum.Material.Wood
		)
		part(
			ctx,
			o,
			"ArchFooting",
			Vector3.new(2.6, 1.2, 2.6),
			CFrame.new(archX, 0.6, STREET_Z + dz),
			Palette.Stone,
			Enum.Material.Slate
		)
		part(
			ctx,
			o,
			"ArchCandy",
			Vector3.new(1.8, 1.2, 1.8),
			CFrame.new(archX, 16.6, STREET_Z + dz),
			Palette.Red,
			Enum.Material.SmoothPlastic,
			DECO
		)
	end
	part(
		ctx,
		o,
		"ArchBeam",
		Vector3.new(1.2, 1.2, 24.4),
		CFrame.new(archX, 15.4, STREET_Z),
		COLORS.Trim,
		Enum.Material.Wood
	)
	local archSign = part(
		ctx,
		o,
		"ArchSign",
		Vector3.new(12, 3.4, 0.4),
		CFrame.new(archX - 0.6, 13.1, STREET_Z) * CFrame.Angles(0, -math.pi / 2, 0),
		Palette.Black,
		Enum.Material.Wood,
		DECO
	)
	-- Faces -X, toward the line: Left is -X in an axis-aligned frame.
	BuildUtil.Sign(
		archSign,
		`Welcome to {string.upper(site.name)}`,
		Enum.NormalId.Back,
		Palette.Gold,
		Palette.Black
	)
	local anchor = part(
		ctx,
		o,
		"TownLabel",
		Vector3.new(1, 1, 1),
		CFrame.new(archX, 20, STREET_Z),
		Palette.White,
		Enum.Material.SmoothPlastic,
		{ Transparency = 1, CanCollide = false, CanQuery = false }
	)
	BuildUtil.Billboard(anchor, `{site.name} (Snow Town)`, 0, Palette.Gold, 520)

	-- Lamp posts down both sides of the street.
	for x = STREET_X0 + 16, STREET_X1 - 8, 22 do
		for _, z in { NORTH_FRONT - 5.6, SOUTH_FRONT + 5.6 } do
			part(
				ctx,
				o,
				"LampPost",
				Vector3.new(0.6, 11, 0.6),
				CFrame.new(x, 5.5, STREET_Z + (z - STREET_Z) * 0.86),
				Palette.Iron,
				Enum.Material.Metal
			)
			lamp(ctx, o, CFrame.new(x, 11.4, STREET_Z + (z - STREET_Z) * 0.86), 26)
		end
	end
	-- Hitching rails for the reindeer.
	for _, x in { 58, 86 } do
		part(
			ctx,
			o,
			"HitchRail",
			Vector3.new(6, 0.4, 0.4),
			CFrame.new(x, 3, NORTH_FRONT - 6.4),
			COLORS.Trim,
			Enum.Material.Wood
		)
		for _, dx in { -2.8, 2.8 } do
			part(
				ctx,
				o,
				"HitchPost",
				Vector3.new(0.5, 3.2, 0.5),
				CFrame.new(x + dx, 1.6, NORTH_FRONT - 6.4),
				COLORS.Trim,
				Enum.Material.Wood
			)
		end
	end

	-- Town tree in the plaza at the street's far end.
	local treeX = STREET_X1 + 8
	part(
		ctx,
		o,
		"PlazaRing",
		Vector3.new(16, 0.6, 16),
		CFrame.new(treeX, 0.3, STREET_Z),
		Palette.Stone,
		Enum.Material.Slate
	)
	part(
		ctx,
		o,
		"TreeTrunk",
		Vector3.new(2, 3.4, 2),
		CFrame.new(treeX, 2.3, STREET_Z),
		COLORS.Trim,
		Enum.Material.Wood
	)
	for tier = 0, 3 do
		local size = 12 - tier * 2.8
		part(
			ctx,
			o,
			"TreeTier",
			Vector3.new(size, 4, size),
			CFrame.new(treeX, 6 + tier * 4.5, STREET_Z),
			Palette.Pine,
			Enum.Material.Grass
		)
		part(
			ctx,
			o,
			"TreeSnow",
			Vector3.new(size * 0.8, 0.5, size * 0.8),
			CFrame.new(treeX, 8.2 + tier * 4.5, STREET_Z),
			Palette.Snow,
			Enum.Material.Snow,
			DECO
		)
		for _, corner in { Vector2.new(1, 1), Vector2.new(-1, -1) } do
			part(
				ctx,
				o,
				"Bauble",
				Vector3.new(0.9, 0.9, 0.9),
				CFrame.new(
					treeX + corner.X * size / 2,
					5.2 + tier * 4.5,
					STREET_Z + corner.Y * size / 2 * (if tier % 2 == 0 then 1 else -1)
				),
				if tier % 2 == 0 then Palette.Red else Palette.Gold,
				Enum.Material.Neon,
				DECO_BALL
			)
		end
	end
	local star = part(
		ctx,
		o,
		"TreeStar",
		Vector3.new(1.8, 1.8, 1.8),
		CFrame.new(treeX, 23.9, STREET_Z),
		Palette.Gold,
		Enum.Material.Neon,
		DECO
	)
	BuildUtil.PointLight(star, Palette.Gold, 2, 40)
end

local function specsFor(site: TownSite, guardBonus: number): { BuildingSpec }
	local hasBank = site.bankName ~= nil
	local g = guardBonus
	return {
		{
			key = if hasBank then "Bank" else "PostOffice",
			title = if hasBank then site.bankName :: string else `{site.name} Post Office`,
			x = 39,
			front = NORTH_FRONT,
			dir = 1,
			width = 38,
			depth = 27,
			height = 14,
			color = if hasBank then COLORS.BankStone else COLORS.Post,
			material = if hasBank then Enum.Material.Brick else Enum.Material.WoodPlanks,
			storeys = 1,
			guards = 3 + g,
			hollow = hasBank,
		},
		{
			key = "Sheriff",
			title = "Sheriff",
			x = 82,
			front = NORTH_FRONT,
			dir = 1,
			width = 30,
			depth = 20,
			height = 12,
			color = COLORS.Sheriff,
			material = Enum.Material.WoodPlanks,
			storeys = 1,
			guards = 2 + g,
		},
		{
			key = "Store",
			title = "Mercantile",
			x = 119,
			front = NORTH_FRONT,
			dir = 1,
			width = 32,
			depth = 22,
			height = 13,
			color = COLORS.Store,
			material = Enum.Material.WoodPlanks,
			storeys = 1,
			guards = 2 + g,
		},
		{
			key = "Gunsmith",
			title = "Nutcracker Arms",
			x = 33,
			front = SOUTH_FRONT,
			dir = -1,
			width = 30,
			depth = 20,
			height = 12,
			color = COLORS.Gunsmith,
			material = Enum.Material.WoodPlanks,
			storeys = 1,
			guards = 3 + g,
		},
		{
			key = "Clinic",
			title = "Elf Clinic",
			x = 69,
			front = SOUTH_FRONT,
			dir = -1,
			width = 32,
			depth = 26,
			height = 12,
			color = COLORS.Clinic,
			material = Enum.Material.WoodPlanks,
			storeys = 1,
			guards = 2 + g,
		},
		{
			key = "Saloon",
			title = "Cocoa Saloon",
			x = 111,
			front = SOUTH_FRONT,
			dir = -1,
			width = 36,
			depth = 32,
			height = 22,
			color = COLORS.Saloon,
			material = Enum.Material.WoodPlanks,
			storeys = 2,
			guards = 3 + g,
		},
	}
end

local DRESS: { [string]: (Ctx, CFrame, BuildingSpec) -> () } = {
	Bank = dressBank,
	PostOffice = dressPost,
	Sheriff = dressSheriff,
	Store = dressStore,
	Gunsmith = dressGunsmith,
	Clinic = dressClinic,
	Saloon = dressSaloon,
}

-- Kinds that guard a town: the leg's own roster plus Krampus' outlaws (ranged) when the config has them.
local function guardKinds(run: RunUtil.Run, z: number, rng: Random, count: number): { string }
	local roster = RouteGenerator.VariantAt(run.route, z).Enemies.Day
	local kinds: { string } = {}
	for index = 1, count do
		local pick: string? = nil
		if index % 3 == 0 then
			local outlaw = if rng:NextNumber() < 0.7 then "NightBandit" else "BountyOutlaw"
			if ExpressConfig.Enemies[outlaw] then
				pick = outlaw
			end
		end
		table.insert(kinds, pick or RunUtil.WeightedPick(rng, roster) or "ElfZombie")
	end
	return kinds
end

-- Builds one town (model only, no loot or guards). Exposed for tests and the /town dev command.
function TownService.Build(
	site: TownSite,
	origin: CFrame
): (Model, { { spec: BuildingSpec, loot: { CFrame }, guards: { CFrame } } })
	local town = BuildUtil.Model(`SnowTown_{site.name}`)
	town:SetAttribute("TownName", site.name)
	town:SetAttribute("HasBank", site.bankName ~= nil)
	local ctx: Ctx = { model = town, origin = origin, loot = {}, guards = {} }
	streetscape(ctx, site)
	local yard = origin * CFrame.new(14, 0, -9)
	part(
		ctx,
		yard,
		"CoalYard",
		Vector3.new(9, 0.6, 12),
		CFrame.new(0, 0.3, 0),
		COLORS.Boardwalk,
		Enum.Material.WoodPlanks
	)
	local board = part(
		ctx,
		yard,
		"CoalYardSign",
		Vector3.new(9, 2, 0.3),
		CFrame.new(0, 3, 6) * CFrame.Angles(0, math.pi, 0),
		COLORS.Trim,
		Enum.Material.Wood,
		DECO
	)
	BuildUtil.Sign(board, "COAL YARD", Enum.NormalId.Back, Palette.Gold)
	for _, x in { -4, 4 } do
		part(
			ctx,
			yard,
			"YardPost",
			Vector3.new(0.5, 2, 0.5),
			CFrame.new(x, 1, 6.3),
			COLORS.Trim,
			Enum.Material.Wood
		)
	end
	local built = {}
	for _, spec in specsFor(site, 0) do
		-- Each building gets its own sub-model, so it reads as one in the explorer (and tests can find it).
		local group = Instance.new("Model")
		group.Name = spec.key
		group:SetAttribute("Title", spec.title)
		group.Parent = town
		ctx.model = group
		local frame, loot, guards = building(ctx, spec)
		if spec.key == "Store" then
			local pad = part(
				ctx,
				frame,
				"TownSellPad",
				Vector3.new(6, 0.2, 5),
				CFrame.new(9, 0.7, 5),
				Palette.DeepGreen,
				Enum.Material.Neon,
				DECO
			)
			BuildUtil.Billboard(pad, "Sell loot", 2, Palette.Gold, 35)
			for index, key in { "Coal", "AmmoBox", "Medkit" } do
				part(
					ctx,
					frame,
					"Stand_" .. key,
					Vector3.new(1.2, 1, 1.2),
					CFrame.new((index - 2) * 5, 4.8, spec.depth * 0.55),
					Palette.Gold,
					Enum.Material.Neon,
					DECO
				)
			end
		end
		local dress = DRESS[spec.key]
		if dress then
			dress(ctx, frame, spec)
		end
		table.insert(built, { spec = spec, loot = loot, guards = guards })
	end
	ctx.model = town
	return town, built
end

function TownService.new(run: RunUtil.Run): TownService
	local self = setmetatable({ run = run, towns = {} } :: Fields, TownService)
	local world = run.world
	for index, site in SITES do
		local fp = {
			xMin = FOOTPRINT.xMin,
			xMax = FOOTPRINT.xMax,
			zMin = site.z + FOOTPRINT.zMin,
			zMax = site.z + FOOTPRINT.zMax,
		}
		-- A vault town must sit on its vault; the others skip a site a station already claimed.
		local safe = run.safeZones and run.safeZones:IsSafeZoneNearby(site.z, 260)
		if site.bankName or (not safe and world:IsAreaFree(fp.xMin, fp.xMax, fp.zMin, fp.zMax, 10)) then
			local feature = world:AddFeature("Town", site.z, 1, { index = index }, fp)
			table.insert(self.towns, {
				site = site,
				index = index,
				feature = feature,
				stock = table.clone(ExpressConfig.Stops.Stock),
				coalLoaded = false,
			})
		end
	end
	world:RegisterHandler("Town", {
		Spawn = function(feature)
			return self:_spawn(feature)
		end,
	})
	return self
end

function TownService.GetTowns(self: TownService): { Town }
	return self.towns
end

function TownService.Step(self: TownService)
	for _, town in self.towns do
		local pad = town.sellPad
		if pad and pad.Parent then
			self.run.safeZones:_sellItems(
				pad.CFrame * CFrame.new(0, 2.5, 0),
				pad.Size,
				ExpressConfig.Stops.TownSellRatio
			)
		end
	end
end

local function clinic(run: RunUtil.Run, stand: BasePart, revive: boolean)
	local cost = if revive then ExpressConfig.Stops.ClinicRevive else ExpressConfig.Stops.ClinicHeal
	local action = if revive then "Revive crewmate" else "Full heal"
	local prompt = BuildUtil.Prompt(
		stand,
		`{action} ({cost} JB)`,
		"Elf Clinic",
		ExpressConfig.Stops.PromptHold,
		Enum.KeyCode.E,
		ExpressConfig.Stops.ServiceRange
	)
	prompt.Name = if revive then "ClinicRevive" else "ClinicHeal"
	prompt.Triggered:Connect(function(player)
		if not run.safeZones:CanUse(player, stand) then
			return
		end
		local target: Player? = nil
		if revive then
			for member, state in run.players do
				if state.state == "Eliminated" and (not target or member.UserId < target.UserId) then
					target = member
				end
			end
			if not target then
				RunUtil.ToastTo(player, "No crewmate needs recovery.", "Info")
				return
			end
		end
		if not RunUtil.SpendBucks(run, cost) then
			RunUtil.ToastTo(player, "Not enough Jingle Bucks.", "Warning")
			return
		end
		local success = if target
			then CrewService.RespawnPlayer(run, target, stand.CFrame * CFrame.new(0, 1.5, -4))
			else CrewService.Heal(run, player, math.huge)
		if not success then
			RunUtil.AddBucks(run, cost)
		else
			RunUtil.Toast(run, `{action} at the Elf Clinic ({cost} JB).`, "Good")
		end
	end)
end

function TownService._spawn(self: TownService, feature: any): Instance?
	local run = self.run
	local site = SITES[feature.data.index :: number]
	local origin = CFrame.new(run.laneX, ExpressConfig.Track.GroundY, site.z)
	local model, buildings = TownService.Build(site, origin)
	model.Parent = run.world:GetFeatureFolder()

	local town: Town? = nil
	for _, candidate in self.towns do
		if candidate.feature == feature then
			town = candidate
			break
		end
	end
	assert(town, "unregistered town")
	local store = model:FindFirstChild("Store") :: Model
	town.sellPad = store:FindFirstChild("TownSellPad") :: BasePart
	for _, entry in SafeZoneService.ShopEntries do
		local stand = store:FindFirstChild("Stand_" .. entry.key)
		if stand and stand:IsA("BasePart") then
			run.safeZones:BindShopStand(stand, entry, town.stock)
		end
	end
	local hospital = model:FindFirstChild("Clinic") :: Model
	clinic(run, hospital:FindFirstChild("Counter") :: BasePart, true)
	clinic(run, hospital:FindFirstChild("SickBed") :: BasePart, false)
	if not town.coalLoaded then
		town.coalLoaded = true
		for i = 1, ExpressConfig.Stops.YardCoal do
			ItemFactory.Spawn(run, "Coal", origin * CFrame.new(14, 2, -15 + i * 3))
		end
	end
	local sheriff = model:FindFirstChild("Sheriff") :: Model
	local porch = sheriff:FindFirstChild("Boardwalk") :: BasePart
	for i = 1, ExpressConfig.Stops.Defenders.Town.Count do
		local x = (if i % 2 == 1 then -1 else 1) * (porch.Size.X / 2 - 3)
		if run.turrets then
			run.turrets:Watch(
				model,
				porch.CFrame * CFrame.new(x, porch.Size.Y / 2, 0),
				"Town",
				`{site.name}_{i}`
			)
		end
	end
	local rng = Random.new(run.seed + math.floor(site.z) + 7)
	local bonus = RunUtil.CrewPerk(run, "LootFind", "max")
	for _, entry in buildings do
		local spec = entry.spec
		local tableName = `Town{spec.key}`
		local counts = ExpressConfig.LootCounts[tableName] or { 3, 5 }
		local points = table.clone(entry.loot)
		for i = #points, 2, -1 do
			local j = rng:NextInteger(1, i)
			points[i], points[j] = points[j], points[i]
		end
		local count = math.min(#points, rng:NextInteger(counts[1], counts[2]) + bonus)
		for slot, itemId in ItemFactory.Roll(run, tableName, count) do
			ItemFactory.Spawn(run, itemId, points[slot] * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
		end
		if run.enemies and #entry.guards > 0 then
			local centre = entry.guards[1].Position
			run.enemies:RegisterAmbush(
				`{feature.id}_{spec.key}`,
				centre,
				entry.guards,
				guardKinds(run, site.z, rng, #entry.guards),
				GUARD_RADIUS
			)
		end
	end
	-- A street pack that jumps whoever walks in under the arch.
	if run.enemies then
		local street: { CFrame } = {}
		for index = 0, 3 do
			table.insert(
				street,
				origin * CFrame.new(40 + index * 22, 0.6, STREET_Z + (if index % 2 == 0 then -3 else 3))
			)
		end
		run.enemies:RegisterAmbush(
			`{feature.id}_Street`,
			(origin * CFrame.new(STREET_X0 + 20, 0, STREET_Z)).Position,
			street,
			guardKinds(run, site.z, rng, #street),
			GUARD_RADIUS
		)
	end
	-- The run card counts towns the crew reached (a town streams in once, as the train nears it).
	local visited = run.folder:GetAttribute("TownsVisited")
	run.folder:SetAttribute("TownsVisited", (if type(visited) == "number" then visited else 0) + 1)
	RunUtil.Toast(run, `Snow Town ahead: {site.name}. Loot the shops, mind the gang.`, "Info")
	return model
end

function TownService.Destroy(self: TownService)
	table.clear(self.towns)
end

return TownService
