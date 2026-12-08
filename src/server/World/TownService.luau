--!strict
-- Dead Rails-style Snow Towns: a walled main street set back off the +X side of the line, six false-front
-- buildings facing it (Toy Bank, Sheriff, Mercantile on one side; Gunsmith, Clinic and a two-storey Saloon on the
-- other), a welcome arch over the gate at the trackside end and a town tree at the far end. The crew stops the
-- sleigh at a trackside halt (sign, boardwalk, lantern) and walks a road to the gate. Every building is lootable from its own
-- table (ExpressConfig.TownLoot) and guarded by its own ambush pack, so a town is the richest and most dangerous
-- stop between stations.
--
-- The Toy Bank is built as a shell around BankVaultService's 5-digit vault, which that service spawns on its own
-- at (laneX + BankVaultService.SiteX, siteZ) with its door facing -Z: the bank's front door opens onto the vault
-- door. Town sites with a vault use the vault's z (VAULT_SITES, checked against BankVaultService by
-- tests/ExpressTowns); the others put a Post Office in the bank's slot.
--
-- Coordinates: x is lane-relative (+ away from the track on side +1), z is along the line relative to the site.
-- The halt and the road are built in that frame; everything from the street to the wall is built in the town
-- frame, SETBACK studs further out, so its numbers below (WALL, STREET_X0, building x) are town-frame x.
-- Towns have no friendly NPCs and sell nothing (owner, Dec 4): buying happens at Safe Stops only.

local BankVaultService = require(script.Parent.Parent.Gameplay.BankVaultService)
local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local ItemFactory = require(script.Parent.Parent.Gameplay.ItemFactory)
local Palisade = require(script.Parent.Palisade)
local RouteGenerator = require(script.Parent.RouteGenerator)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)

local Palette = BuildUtil.Palette

export type TownSite = { z: number, name: string, bankName: string? }

-- Sites with a Toy Bank vault match BankVaultService's DEFAULT_SITES; the rest get a Post Office.
local SITES: { TownSite } = {
	{ z = 12400, name = "Frostbite", bankName = "Frostbite Toy Bank" },
	{ z = 23200, name = "Hollyhock" },
	{ z = 33800, name = "North Star", bankName = "North Star Mint" },
	{ z = 45200, name = "Tinseltown" },
}

-- How far the town frame sits off the line (owner, Dec 4: towns stand back, with a road from a trackside halt).
-- With the halt's back edge at x 15 and the gate at SETBACK + 16, the crew walks 49 studs of road to the gate.
local SETBACK = 48
-- The halt's boardwalk runs beside the sleds (which pass at x -7..7), centred on the road.
local HALT = table.freeze({ x0 = 9, x1 = 15, halfLength = 14 })
local ROAD_WIDTH = 14

local STREET_Z = -39 -- street centre line, relative to the site
local NORTH_FRONT = -15 -- north-row fronts face -Z (the bank's front wall sits just ahead of the vault door)
-- 48 between the fronts: two 5-stud boardwalks and 38 studs of open street, room for a crew, its sleds and a gang
-- to fight in without everything stacking up (owner, Dec 5: the old 16-stud street was too squashed).
local SOUTH_FRONT = -63 -- south-row fronts face +Z
local STREET_X0 = 10 -- the street starts outside the gate, where the crew steps off the sleds
local STREET_X1 = 178
-- A log palisade rings the town (owner, Dec 5: towns are walled like Dead Rails' forts; enemies still come, through
-- the gate, and the town's defenders shoot them). The only gate faces the line, under the welcome arch.
local WALL = table.freeze({
	x0 = 16, -- trackside wall line (the sleds pass at x -7..7)
	x1 = 224,
	z0 = -116,
	z1 = 36,
	height = 13,
	thick = 1.6,
	post = 2.6,
	bay = 16,
})
local ARCH_HALF = 25 -- the gate posts stand just outside the street, so the wall never crosses it
-- Lane-relative: from the halt to the back wall.
local FOOTPRINT =
	table.freeze({ xMin = 8, xMax = SETBACK + WALL.x1 + 4, zMin = WALL.z0 - 4, zMax = WALL.z1 + 4 })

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

-- Toy Bank interior points, in the bank's frame (centre lane x SiteX + 1, front z -15): the vault spans local x -10..9.5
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
	origin: CFrame, -- town frame: the site origin (laneX, GroundY, siteZ) moved SETBACK along +X, axis-aligned
	loot: { CFrame },
	guards: { CFrame },
}

type Town = {
	site: TownSite,
	index: number,
	feature: any,
}

type Fields = {
	run: RunUtil.Run,
	towns: { Town },
}

local TownService = {}
TownService.__index = TownService
TownService.Sites = SITES
TownService.Footprint = FOOTPRINT
TownService.Setback = SETBACK
-- Wall, gate, halt and street, lane-relative (the build origin's frame), for tests and previews.
TownService.Wall = table.freeze({
	x0 = SETBACK + WALL.x0,
	x1 = SETBACK + WALL.x1,
	z0 = WALL.z0,
	z1 = WALL.z1,
	height = WALL.height,
	bay = WALL.bay,
})
TownService.Gate =
	table.freeze({ x = SETBACK + WALL.x0, zMin = STREET_Z - ARCH_HALF, zMax = STREET_Z + ARCH_HALF })
TownService.Halt = table.freeze({ x0 = HALT.x0, x1 = HALT.x1, z = STREET_Z })
TownService.Street = table.freeze({
	x0 = SETBACK + STREET_X0,
	x1 = SETBACK + STREET_X1,
	zMin = SOUTH_FRONT,
	zMax = NORTH_FRONT,
})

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
	local doorW, doorH = 6, 9

	-- Floor inside the walls; side walls run the full depth and the front and back walls fit between them, so no
	-- two walls overlap at a corner; corner trim posts stand just outside each corner.
	part(
		ctx,
		frame,
		"Floor",
		Vector3.new(w - 2, 0.6, d - 2),
		CFrame.new(0, 0.3, d / 2),
		COLORS.Boardwalk,
		Enum.Material.WoodPlanks
	)
	part(ctx, frame, "BackWall", Vector3.new(w - 2, h, 1), CFrame.new(0, h / 2, d - 0.5), wall, mat)
	for _, side in { -1, 1 } do
		part(
			ctx,
			frame,
			"SideWall",
			Vector3.new(1, h, d),
			CFrame.new(side * (w / 2 - 0.5), h / 2, d / 2),
			wall,
			mat
		)
		local segW = (w - 2 - doorW) / 2
		part(
			ctx,
			frame,
			"FrontWall",
			Vector3.new(segW, h, 1),
			CFrame.new(side * (doorW / 2 + segW / 2), h / 2, 0.5),
			wall,
			mat
		)
		for _, z in { -0.35, d + 0.35 } do
			part(
				ctx,
				frame,
				"CornerPost",
				Vector3.new(0.7, h + 0.4, 0.7),
				CFrame.new(side * (w / 2 + 0.35), (h + 0.4) / 2, z),
				COLORS.Trim,
				Enum.Material.Wood,
				DECO
			)
		end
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
				Enum.Material.Glass,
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
	part(
		ctx,
		frame,
		"DoorFrame",
		Vector3.new(doorW + 1, 0.8, 0.3),
		CFrame.new(0, doorH + 0.4, -0.15),
		COLORS.Trim,
		Enum.Material.Wood,
		DECO
	)

	-- Flat roof with snow, and the tall false front above it carrying the sign.
	part(
		ctx,
		frame,
		"Roof",
		Vector3.new(w, 1, d - 1),
		CFrame.new(0, h + 0.5, (d + 1) / 2),
		COLORS.Trim,
		Enum.Material.WoodPlanks
	)
	part(
		ctx,
		frame,
		"RoofSnow",
		Vector3.new(w + 0.4, 0.6, d - 0.6),
		CFrame.new(0, h + 1.3, (d + 1) / 2),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
	part(ctx, frame, "FalseFront", Vector3.new(w, 6, 1), CFrame.new(0, h + 3, 0.5), wall, mat)
	-- Stacked: false front (h..h+6), cornice trim (..h+6.6), cap (..h+8.6), snow on the cap.
	part(ctx, frame, "FalseFrontCap", Vector3.new(w * 0.5, 2, 1), CFrame.new(0, h + 7.6, 0.5), wall, mat)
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
		CFrame.new(0, h + 3, -0.15),
		Palette.Black,
		Enum.Material.Wood,
		DECO
	)
	BuildUtil.Sign(board, spec.title, Enum.NormalId.Front, Palette.Gold, Palette.Black)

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
	for index = 0, 2 do
		local px = (index - 1) * (w / 2 - 0.6)
		part(
			ctx,
			frame,
			"PorchPost",
			Vector3.new(0.8, 9.15, 0.8), -- boardwalk top (0.8) to the awning's underside (9.95)
			CFrame.new(px, 5.375, -4.8),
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
		Vector3.new(w * 0.5, 3.4, 1.6),
		CFrame.new(0, 2.3, d * 0.55),
		COLORS.Trim,
		Enum.Material.WoodPlanks
	)
	part(
		ctx,
		frame,
		"CounterTop",
		Vector3.new(w * 0.5 + 0.4, 0.3, 2),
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
	for _, y in { 3, 6 } do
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
		part(
			ctx,
			frame,
			"Stairs",
			Vector3.new(4, rise, rampZ1 - rampZ0),
			CFrame.new(-w / 2 + 3, 0.6 + rise / 2, (rampZ0 + rampZ1) / 2),
			COLORS.Boardwalk,
			Enum.Material.WoodPlanks,
			{ ClassName = "WedgePart" }
		)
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
			Vector3.new(w - 4, 0.6, 4),
			CFrame.new(0, floorY + 0.3, -2.4),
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
		CFrame.new(w / 2 - 5.1, 9.4, d - 7),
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
		CFrame.new(0, spec.height + 7, -0.25) * CFrame.Angles(0, math.pi / 2, 0),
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
		CFrame.new(w / 2 - 1.6, 12.6, -3.6) * CFrame.Angles(0, 0, math.rad(-15)),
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
			CFrame.new(side * (w / 2 - 2.8), 1.4, d * 0.55),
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
			CFrame.new(side * (w / 2 - 1.6), 5.1, -0.9), -- at the facade's ends, in front of the wall
			Palette.Stone,
			Enum.Material.Marble,
			DECO
		)
		part(
			ctx,
			frame,
			"PillarCap",
			Vector3.new(2.4, 0.5, 1.8),
			CFrame.new(side * (w / 2 - 1.6), 9.65, -0.9),
			Palette.Gold,
			Enum.Material.Metal,
			DECO
		)
	end
	part(
		ctx,
		frame,
		"GoldBand",
		Vector3.new(w, 0.5, 0.3),
		CFrame.new(0, spec.height - 1, -0.15),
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

-- The palisade (World/Palisade): it runs from one gate post (the arch) round the town to the other, so the arch
-- posts close both ends.
local function palisade(ctx: Ctx)
	local gateInset = (WALL.post + 0.8) / 2 -- the arch footings are wider than a wall post
	Palisade.Run(ctx.model, ctx.origin, {
		Vector2.new(WALL.x0, STREET_Z + ARCH_HALF),
		Vector2.new(WALL.x0, WALL.z1),
		Vector2.new(WALL.x1, WALL.z1),
		Vector2.new(WALL.x1, WALL.z0),
		Vector2.new(WALL.x0, WALL.z0),
		Vector2.new(WALL.x0, STREET_Z - ARCH_HALF),
	}, WALL, { startInset = gateInset, endInset = gateInset, trim = COLORS.Trim })
end

-- The trackside halt and the road to the gate, built in the site frame (not the town frame): a boardwalk beside
-- the sleds, a sign over the way off it, a lantern, and a packed-snow road with lamp posts out to the street.
local function haltAndRoad(ctx: Ctx, site: TownSite, o: CFrame)
	local deckX = (HALT.x0 + HALT.x1) / 2
	part(
		ctx,
		o,
		"HaltBoardwalk",
		Vector3.new(HALT.x1 - HALT.x0, 0.8, HALT.halfLength * 2),
		CFrame.new(deckX, 0.4, STREET_Z),
		COLORS.Boardwalk,
		Enum.Material.WoodPlanks
	)
	-- Edge beam along the trackside lip, so the deck reads as a platform from the sleigh.
	part(
		ctx,
		o,
		"HaltEdge",
		Vector3.new(0.6, 0.3, HALT.halfLength * 2),
		CFrame.new(HALT.x0 + 0.3, 0.95, STREET_Z),
		COLORS.Trim,
		Enum.Material.Wood,
		DECO
	)
	-- The halt sign spans the way off the deck onto the road, facing the line.
	local signX = HALT.x1 - 1
	for _, dz in { -5.4, 5.4 } do
		part(
			ctx,
			o,
			"HaltSignPost",
			Vector3.new(0.8, 10.6, 0.8),
			CFrame.new(signX, 0.8 + 5.3, STREET_Z + dz),
			COLORS.Trim,
			Enum.Material.Wood
		)
	end
	local board = part(
		ctx,
		o,
		"HaltSign",
		Vector3.new(0.4, 3, 10),
		CFrame.new(signX, 9.6, STREET_Z),
		Palette.Black,
		Enum.Material.Wood,
		DECO
	)
	-- Faces -X, toward the line: Left is -X in an axis-aligned frame.
	BuildUtil.Sign(board, `{string.upper(site.name)} HALT`, Enum.NormalId.Left, Palette.Gold, Palette.Black)
	part(
		ctx,
		o,
		"HaltSignSnow",
		Vector3.new(0.6, 0.4, 10),
		CFrame.new(signX, 11.3, STREET_Z),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
	-- A lantern on a post at the deck's north end.
	part(
		ctx,
		o,
		"HaltLanternPost",
		Vector3.new(0.6, 8, 0.6),
		CFrame.new(deckX, 4.8, STREET_Z + HALT.halfLength - 2),
		Palette.Iron,
		Enum.Material.Metal
	)
	lamp(ctx, o, CFrame.new(deckX, 9.3, STREET_Z + HALT.halfLength - 2), 28)

	-- The road, flush with the deck's back edge and the main street's trackside end.
	local roadX0, roadX1 = HALT.x1, SETBACK + STREET_X0
	local roadMid = (roadX0 + roadX1) / 2
	part(
		ctx,
		o,
		"TownRoad",
		Vector3.new(roadX1 - roadX0, 0.3, ROAD_WIDTH),
		CFrame.new(roadMid, 0.15, STREET_Z),
		COLORS.Road,
		Enum.Material.Snow
	)
	for _, dz in { -2.2, 2.2 } do
		part(
			ctx,
			o,
			"RoadRut",
			Vector3.new(roadX1 - roadX0 - 2, 0.12, 1),
			CFrame.new(roadMid, 0.36, STREET_Z + dz),
			Color3.fromRGB(160, 164, 176),
			Enum.Material.Snow,
			DECO
		)
	end
	-- Lamp posts beside the road, staggered, lighting the walk in.
	for index, x in { roadX0 + 12, roadX0 + 30 } do
		local z = STREET_Z + (if index % 2 == 0 then 1 else -1) * (ROAD_WIDTH / 2 + 1.5)
		part(
			ctx,
			o,
			"RoadLampPost",
			Vector3.new(0.6, 11, 0.6),
			CFrame.new(x, 5.5, z),
			Palette.Iron,
			Enum.Material.Metal
		)
		lamp(ctx, o, CFrame.new(x, 11.5, z), 26)
	end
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
	local archX = WALL.x0
	-- Posts stand on their footings either side of the street; the beam spans between them.
	for _, dz in { -ARCH_HALF, ARCH_HALF } do
		part(
			ctx,
			o,
			"ArchPost",
			Vector3.new(WALL.post, 18.8, WALL.post),
			CFrame.new(archX, 10.6, STREET_Z + dz),
			COLORS.Trim,
			Enum.Material.Wood
		)
		part(
			ctx,
			o,
			"ArchFooting",
			Vector3.new(WALL.post + 0.8, 1.2, WALL.post + 0.8),
			CFrame.new(archX, 0.6, STREET_Z + dz),
			Palette.Stone,
			Enum.Material.Slate
		)
		part(
			ctx,
			o,
			"ArchCandy",
			Vector3.new(1.8, 1.2, 1.8),
			CFrame.new(archX, 20.6, STREET_Z + dz),
			Palette.Red,
			Enum.Material.SmoothPlastic,
			DECO
		)
	end
	part(
		ctx,
		o,
		"ArchBeam",
		Vector3.new(1.2, 1.2, ARCH_HALF * 2 - WALL.post),
		CFrame.new(archX, 19.4, STREET_Z),
		COLORS.Trim,
		Enum.Material.Wood
	)
	local archSign = part(
		ctx,
		o,
		"ArchSign",
		Vector3.new(0.4, 4, 24),
		CFrame.new(archX - 0.6, 16.6, STREET_Z),
		Palette.Black,
		Enum.Material.Wood,
		DECO
	)
	-- Faces -X, toward the line: Left is -X in an axis-aligned frame.
	BuildUtil.Sign(
		archSign,
		`Welcome to {string.upper(site.name)}`,
		Enum.NormalId.Left,
		Palette.Gold,
		Palette.Black
	)
	local anchor = part(
		ctx,
		o,
		"TownLabel",
		Vector3.new(1, 1, 1),
		CFrame.new(archX, 24, STREET_Z),
		Palette.White,
		Enum.Material.SmoothPlastic,
		{ Transparency = 1, CanCollide = false, CanQuery = false }
	)
	BuildUtil.Billboard(anchor, `{site.name} (Snow Town)`, 0, Palette.Gold, 520)

	-- Lamp posts down both sides of the street.
	for x = STREET_X0 + 16, STREET_X1 - 8, 26 do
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
	for _, x in { 109, 135 } do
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
	local treeX = STREET_X1 + 14
	part(
		ctx,
		o,
		"PlazaRing",
		Vector3.new(24, 0.6, 24),
		CFrame.new(treeX, 0.3, STREET_Z),
		Palette.Stone,
		Enum.Material.Slate
	)
	part(
		ctx,
		o,
		"TreeTrunk",
		Vector3.new(2, 5, 2),
		CFrame.new(treeX, 3, STREET_Z),
		COLORS.Trim,
		Enum.Material.Wood
	)
	for tier = 0, 3 do
		local size = 16 - tier * 3.6
		part(
			ctx,
			o,
			"TreeTier",
			Vector3.new(size, 5, size),
			CFrame.new(treeX, 6 + tier * 4.5, STREET_Z),
			Palette.Pine,
			Enum.Material.Grass
		)
		part(
			ctx,
			o,
			"TreeSnow",
			Vector3.new(size * 0.8, 0.5, size * 0.8),
			CFrame.new(treeX, 8.7 + tier * 4.5, STREET_Z),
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
					5.7 + tier * 4.5,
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
		CFrame.new(treeX, 24.2, STREET_Z),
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
			x = BankVaultService.SiteX - SETBACK + 1, -- town frame
			front = NORTH_FRONT,
			dir = 1,
			width = 34,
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
			x = 101,
			front = NORTH_FRONT,
			dir = 1,
			width = 26,
			depth = 24,
			height = 12,
			color = COLORS.Sheriff,
			material = Enum.Material.WoodPlanks,
			storeys = 1,
			guards = 2 + g,
		},
		{
			key = "Store",
			title = "Mercantile",
			x = 145,
			front = NORTH_FRONT,
			dir = 1,
			width = 30,
			depth = 26,
			height = 13,
			color = COLORS.Store,
			material = Enum.Material.WoodPlanks,
			storeys = 1,
			guards = 2 + g,
		},
		{
			key = "Gunsmith",
			title = "Nutcracker Arms",
			x = 52,
			front = SOUTH_FRONT,
			dir = -1,
			width = 26,
			depth = 24,
			height = 12,
			color = COLORS.Gunsmith,
			material = Enum.Material.WoodPlanks,
			storeys = 1,
			guards = 3 + g,
		},
		{
			key = "Clinic",
			title = "Elf Clinic",
			x = 95,
			front = SOUTH_FRONT,
			dir = -1,
			width = 24,
			depth = 22,
			height = 12,
			color = COLORS.Clinic,
			material = Enum.Material.WoodPlanks,
			storeys = 1,
			guards = 2 + g,
		},
		{
			key = "Saloon",
			title = "Cocoa Saloon",
			x = 141,
			front = SOUTH_FRONT,
			dir = -1,
			width = 32,
			depth = 28,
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
	local ctx: Ctx = { model = town, origin = origin * CFrame.new(SETBACK, 0, 0), loot = {}, guards = {} }
	haltAndRoad(ctx, site, origin)
	streetscape(ctx, site)
	palisade(ctx)
	local built = {}
	for _, spec in specsFor(site, 0) do
		-- Each building gets its own sub-model, so it reads as one in the explorer (and tests can find it).
		local group = Instance.new("Model")
		group.Name = spec.key
		group:SetAttribute("Title", spec.title)
		group.Parent = town
		ctx.model = group
		local frame, loot, guards = building(ctx, spec)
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
			table.insert(self.towns, { site = site, index = index, feature = feature })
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

function TownService._spawn(self: TownService, feature: any): Instance?
	local run = self.run
	local site = SITES[feature.data.index :: number]
	local origin = CFrame.new(run.laneX, ExpressConfig.Track.GroundY, site.z)
	local model, buildings = TownService.Build(site, origin)
	local townOrigin = origin * CFrame.new(SETBACK, 0, 0)
	model.Parent = run.world:GetFeatureFolder()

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
	-- A street pack that jumps whoever walks in under the arch (its trigger is just inside the gate, out of reach
	-- of the halt).
	if run.enemies then
		local street: { CFrame } = {}
		for index = 0, 3 do
			table.insert(
				street,
				townOrigin * CFrame.new(56 + index * 34, 0.6, STREET_Z + (if index % 2 == 0 then -6 else 6))
			)
		end
		run.enemies:RegisterAmbush(
			`{feature.id}_Street`,
			(townOrigin * CFrame.new(STREET_X0 + 20, 0, STREET_Z)).Position,
			street,
			guardKinds(run, site.z, rng, #street),
			GUARD_RADIUS
		)
	end
	-- The run card counts towns the crew reached (a town streams in once, as the train nears it).
	local visited = run.folder:GetAttribute("TownsVisited")
	run.folder:SetAttribute("TownsVisited", (if type(visited) == "number" then visited else 0) + 1)
	RunUtil.Toast(run, `Snow Town ahead: {site.name}. Loot the shops, mind Krampus's Krew.`, "Info")
	return model
end

function TownService.Destroy(self: TownService)
	table.clear(self.towns)
end

return TownService
