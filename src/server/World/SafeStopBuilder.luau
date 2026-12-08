--!strict
-- The Safe Stop compound (docs/plans/STOPS-OVERHAUL.md): what makes a station safe is its walls and guards. Since
-- the Dec 7 playtest ("stops feel fake, everything is on one side") it spans both sides of the line:
--
--   * Store side (+X): the platform runs along the track, its trackside edge open so the sleigh can dock. A log
--     palisade (World/Palisade) closes both ends and wraps a service yard behind it; two gates face the platform
--     and a ramp runs down through each. In the yard, along a lit path: the Infirmary (where the crew respawns, and
--     heals for a fee) and the General Store (real goods on tables, guns on racks, car catalogues, and the Sell
--     Counter inside), and the Outfitter & Armory (gear counter and the Sheriff's board). On the platform: the Kid Delivery Zone and the Workshop Presents pile.
--   * Workshop side (-X): a mirrored platform, walled behind, with the Repair Yard, the Coal Bunker and the Hiring
--     and Quest Boards. The theme's dressing stands behind its wall.
--   * Level crossings past both platform ends join the two sides when the sleigh isn't docked between them.
--   * Eight Station Guards: one on each corner tower (six), one on the walkway over each gate.
--
-- This module only builds parts, NPCs and ProximityPrompts; SafeZoneService wires the prompts to the run, and its
-- Step fires the guards. Pure enough for tests and tools/preview/dump_world.luau.
--
-- Coordinates: `origin` is the station marker on the track centre line at ground level, axis-aligned; +X is the
-- store side, x is lane-relative and z is along the line. The workshop side is built in `origin` turned half a
-- turn, so the same builders (platform, keepers facing the line) serve both sides. Player scale: about 5 to 6.5 studs tall, 2 wide.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local NpcBuilder = require(script.Parent.Parent.Gameplay.NpcBuilder)
local NpcTemplates = require(script.Parent.Parent.Gameplay.NpcTemplates)
local Palisade = require(script.Parent.Palisade)
local ShopDisplay = require(script.Parent.Parent.Gameplay.ShopDisplay)
local StationDecor = require(script.Parent.StationDecor)
local VoxelRoof = require(script.Parent.VoxelRoof)
local WeaponFactory = require(script.Parent.Parent.Gameplay.WeaponFactory)

local Palette = BuildUtil.Palette

local SafeStopBuilder = {}

export type ShopItem = {
	key: string,
	label: string,
	price: number,
	kind: string?, -- "Item" (default) | "Tool" | "Car": how the store displays it
	itemId: string?, -- the item shown when it differs from `key`
	count: number?, -- how many one purchase gives
}

export type Guard = {
	model: Model,
	root: BasePart,
	eye: Vector3, -- where the guard aims from
	cooldown: number,
}

export type Layout = {
	model: Model,
	guards: { Guard },
	keepers: { [string]: Model }, -- service -> keeper NPC
	shopPrompts: { ProximityPrompt }, -- every "Buy" prompt (attribute ShopKey)
	healPrompt: ProximityPrompt,
	repairPrompt: ProximityPrompt,
	sellPad: BasePart,
	deliveryPad: BasePart,
	spawnCFrame: CFrame, -- the Infirmary: the crew respawns here
	pileOrigin: CFrame, -- the Workshop present pile on the platform
	outfitterOrigin: CFrame, -- the Outfitter counter's floor point inside the Armory (ShopShelfService)
	boardAnchor: CFrame, -- the hiring and quest boards stand along the far platform's back edge (-X faces the line)
}

-- Platform (unchanged from the old stations; SafeZoneService docks against it).
local PLATFORM_X = 19.5
local PLATFORM_WIDTH = 22
local PLATFORM_HEIGHT = 3.9
local PLATFORM_BACK = PLATFORM_X + PLATFORM_WIDTH / 2 -- 30.5
local PLATFORM_HALF = ExpressConfig.SafeZones.StationHalfLength - 20 -- 150

local WALL = table.freeze({ height = 13, thick = 1.6, post = 2.6, bay = 16 })
local FRONT_X = 33 -- the yard's front wall, just behind the platform
local BACK_X = 110
local END_Z = 180 -- end walls, past the platform's ends and the level crossings
-- The far side (across the track, built in a frame turned half a turn so its local +X points away from the line):
-- a mirrored platform with the Repair Yard, the Coal Bunker and the Hiring and Quest Boards, walled behind.
local FAR_BACK_X = 38 -- the far wall, behind the far platform
local DECOR_SHIFT = 16 -- the theme dressing stands behind the far wall
-- Level crossings past each platform end: a ramp down each platform's trackside strip, then a plank deck across
-- the rails, so the crew can walk between the platforms when the sleigh isn't docked between them.
local CROSSING = table.freeze({ x0 = 9, x1 = 17, run = 12, deck = 8 })
local TRACK_TOWER_X = 13.5 -- trackside corner towers stand just off the sleigh (x -7..7)
local TOWER = 8
local TOWER_DECK = 15 -- deck top
local GATES = table.freeze({ -40, 40 })
local GATE_HALF = 6 -- 12-stud openings
local GATE_POST = 3
local GATE_DECK = 14 -- walkway top over each gate
local RAMP_FOOT_X = 45
local PATH_X = 51 -- centre of the yard path (10 wide)

-- Service buildings in the yard: front wall at x0 facing the path (-X), z0..z1.
local STORE = table.freeze({ x0 = 62, x1 = 104, z0 = 56, z1 = 136, door = 96, height = 12 })
local INFIRMARY = table.freeze({ x0 = 62, x1 = 90, z0 = -126, z1 = -86, door = -106, height = 11 })
-- The Outfitter & Armory: gear, armour, storm defences and the Sheriff's bounty board (ShopShelfService builds the
-- counter at `outfitterOrigin`; customers stand on its +X side, between the counter and the back wall).
local ARMORY = table.freeze({ x0 = 62, x1 = 92, z0 = -70, z1 = -14, door = -42, height = 11 })
local OUTFITTER_COUNTER = Vector3.new(71, 0.4, -40)
local REPAIR_Z = -128
local DELIVERY_Z = 16 -- the pad sits between two canopy posts
local COAL_Z = 128
-- General Store layout. The store stocks ~29 items; packed onto one-row shelves they sat 1.9 studs apart with an
-- 8-stud prompt reach, so an E press at the coal stand could buy the Passenger Car. Now every item gets its own
-- display spot 6+ studs from its neighbour (see generalStore), and a prompt reaches only the display the player
-- walks up to. Big buys need a longer hold so a stray tap never spends 150+ JB.
local SHELF_DEPTH = 4
local STAND_REACH = 3
local STAND_HOLD = 0.3
local BIG_BUY_PRICE = 150
local BIG_BUY_HOLD = 0.8
local TALK_REACH = 9

SafeStopBuilder.Layout = table.freeze({
	platformX = PLATFORM_X,
	platformWidth = PLATFORM_WIDTH,
	platformHeight = PLATFORM_HEIGHT,
	platformHalf = PLATFORM_HALF,
	frontX = FRONT_X,
	backX = BACK_X,
	endZ = END_Z,
	gates = GATES,
	gateHalf = GATE_HALF,
	farBackX = FAR_BACK_X,
	crossing = CROSSING,
	-- The world footprint: the compound on both sides, plus the theme dressing behind the far wall.
	footprint = table.freeze({
		xMin = -(98 + DECOR_SHIFT + 10),
		xMax = BACK_X + TOWER / 2 + 4,
		zMin = -END_Z - 10,
		zMax = END_Z + 10,
	}),
})

local DECO = table.freeze({ CanCollide = false, CanQuery = false })

local function piece(
	model: Instance,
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

local function lamp(model: Instance, origin: CFrame, offset: CFrame, color: Color3, range: number): BasePart
	local bulb = piece(model, origin, "Lamp", Vector3.new(1, 1, 1), offset, color, Enum.Material.Neon, DECO)
	BuildUtil.PointLight(bulb, color, 1.6, range)
	return bulb
end

-- A sign board standing flat against a -X-facing surface at x (its back face), centred on (y, z).
local function signboard(
	model: Instance,
	origin: CFrame,
	name: string,
	x: number,
	y: number,
	z: number,
	length: number,
	text: string,
	color: Color3,
	textColor: Color3
): BasePart
	local board = piece(
		model,
		origin,
		name,
		Vector3.new(0.4, 2.4, length),
		CFrame.new(x - 0.2, y, z),
		color,
		Enum.Material.Wood,
		DECO
	)
	BuildUtil.Sign(board, text, Enum.NormalId.Left, textColor)
	return board
end

-- Friendly NPC standing at `feet` (ground point), facing -X (toward the gates and the track).
local function keeper(
	model: Instance,
	origin: CFrame,
	name: string,
	feet: Vector3,
	look: { shirt: Color3, pants: Color3, hat: string, hatColor: Color3?, scarf: Color3? }
): Model
	local standing = origin * CFrame.new(feet) * CFrame.Angles(0, math.pi / 2, 0)
	-- A generated avatar when there is one for this keeper (NpcTemplates), else the Part-built placeholder.
	local npc = NpcTemplates.Place(name, standing)
		or NpcBuilder.Build({
			name = name,
			scale = 1,
			skin = Color3.fromRGB(234, 192, 160),
			shirt = look.shirt,
			pants = look.pants,
			hat = look.hat,
			hatColor = look.hatColor,
			scarf = look.scarf,
			humanoid = false,
			displayName = name,
		}, standing)
	npc:SetAttribute("SafeStopKeeper", true)
	if not npc:GetAttribute("TemplateNpc") then
		npc:SetAttribute("Placeholder", true)
	end
	for _, descendant in npc:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanTouch = false
		end
	end
	npc.Parent = model
	local head = npc:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		BuildUtil.Billboard(head, name, 2.4, Palette.White, 40)
	end
	-- Keepers talk (F; lines in Contracts/KeeperDialogue): SafeZoneService answers the prompt.
	local root = npc:FindFirstChild("HumanoidRootPart")
	if root then
		local talk = BuildUtil.Prompt(root, "Talk", name, 0, Enum.KeyCode.F, TALK_REACH)
		talk.Name = "TalkPrompt"
	end
	return npc
end

---------------------------------------------------------------- walls, towers, gates

local function tower(model: Instance, origin: CFrame, x: number, z: number)
	local wood, dark = Color3.fromRGB(110, 78, 50), Palisade.TrimColor
	-- A solid timber base, so the corner is closed where the walls meet the tower.
	piece(
		model,
		origin,
		"TowerBase",
		Vector3.new(TOWER - 0.4, TOWER_DECK - 1, TOWER - 0.4),
		CFrame.new(x, (TOWER_DECK - 1) / 2, z),
		dark,
		Enum.Material.WoodPlanks
	)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			piece(
				model,
				origin,
				"TowerRoofPost",
				Vector3.new(0.8, 7, 0.8),
				CFrame.new(x + sx * 3, TOWER_DECK + 3.5, z + sz * 3),
				dark,
				Enum.Material.Wood
			)
		end
	end
	piece(
		model,
		origin,
		"TowerDeck",
		Vector3.new(TOWER, 1, TOWER),
		CFrame.new(x, TOWER_DECK - 0.5, z),
		wood,
		Enum.Material.WoodPlanks
	)
	-- Breast-high rails on all four sides (the x rails run the full width, the z rails fit between them).
	for _, s in { -1, 1 } do
		piece(
			model,
			origin,
			"TowerRail",
			Vector3.new(TOWER, 2.6, 0.5),
			CFrame.new(x, TOWER_DECK + 1.3, z + s * (TOWER / 2 - 0.25)),
			wood,
			Enum.Material.WoodPlanks
		)
		piece(
			model,
			origin,
			"TowerRail",
			Vector3.new(0.5, 2.6, TOWER - 1),
			CFrame.new(x + s * (TOWER / 2 - 0.25), TOWER_DECK + 1.3, z),
			wood,
			Enum.Material.WoodPlanks
		)
	end
	piece(
		model,
		origin,
		"TowerRoof",
		Vector3.new(TOWER + 1, 0.8, TOWER + 1),
		CFrame.new(x, TOWER_DECK + 7.4, z),
		Palette.DeepRed,
		Enum.Material.Slate
	)
	piece(
		model,
		origin,
		"TowerRoofSnow",
		Vector3.new(TOWER + 1.4, 0.5, TOWER + 1.4),
		CFrame.new(x, TOWER_DECK + 8.05, z),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
	lamp(model, origin, CFrame.new(x + 1.9, TOWER_DECK + 6.4, z + 1.9), Palette.Warm, 40) -- clear of the guard
end

local function walls(model: Instance, origin: CFrame)
	local half = TOWER / 2
	local towerInset = { startInset = half, endInset = half }
	Palisade.Run(model, origin, {
		Vector2.new(TRACK_TOWER_X, END_Z),
		Vector2.new(BACK_X, END_Z),
	}, WALL, towerInset)
	Palisade.Run(model, origin, {
		Vector2.new(BACK_X, END_Z),
		Vector2.new(BACK_X, -END_Z),
	}, WALL, towerInset)
	Palisade.Run(model, origin, {
		Vector2.new(BACK_X, -END_Z),
		Vector2.new(TRACK_TOWER_X, -END_Z),
	}, WALL, towerInset)
	-- The yard's front wall meets the end walls and stops at the gate posts.
	local meet = END_Z - WALL.thick / 2
	local postHalf = GATE_POST / 2
	local gatePost = GATE_HALF + postHalf
	local stops = { -meet }
	for _, gate in GATES do
		table.insert(stops, gate - gatePost)
		table.insert(stops, gate + gatePost)
	end
	table.insert(stops, meet)
	for index = 1, #stops, 2 do
		local a, b = stops[index], stops[index + 1]
		Palisade.Run(model, origin, { Vector2.new(FRONT_X, a), Vector2.new(FRONT_X, b) }, WALL, {
			startInset = if index == 1 then 0 else postHalf,
			endInset = if index + 1 == #stops then 0 else postHalf,
		})
	end
	for _, x in { TRACK_TOWER_X, BACK_X } do
		for _, z in { -END_Z, END_Z } do
			tower(model, origin, x, z)
		end
	end
end

-- The far side's wall, built in the far frame: back wall, two end walls, a tower on each corner.
local function farWalls(model: Instance, far: CFrame)
	local half = TOWER / 2
	local towerInset = { startInset = half, endInset = half }
	Palisade.Run(
		model,
		far,
		{ Vector2.new(TRACK_TOWER_X, END_Z), Vector2.new(FAR_BACK_X, END_Z) },
		WALL,
		towerInset
	)
	Palisade.Run(
		model,
		far,
		{ Vector2.new(FAR_BACK_X, END_Z), Vector2.new(FAR_BACK_X, -END_Z) },
		WALL,
		towerInset
	)
	Palisade.Run(
		model,
		far,
		{ Vector2.new(FAR_BACK_X, -END_Z), Vector2.new(TRACK_TOWER_X, -END_Z) },
		WALL,
		towerInset
	)
	for _, x in { TRACK_TOWER_X, FAR_BACK_X } do
		for _, z in { -END_Z, END_Z } do
			tower(model, far, x, z)
		end
	end
end

local function crossings(model: Instance, origin: CFrame)
	local c = CROSSING
	local angle = math.atan2(PLATFORM_HEIGHT, c.run)
	local length = math.sqrt(c.run * c.run + PLATFORM_HEIGHT * PLATFORM_HEIGHT) + 0.2
	for _, endSign in { -1, 1 } do
		local z0 = endSign * PLATFORM_HALF
		for _, side in { -1, 1 } do
			-- Down from the platform end, along the line (Rx tips +Z down for the +Z end, up for the -Z end).
			piece(
				model,
				origin,
				"Ramp",
				Vector3.new(c.x1 - c.x0, 0.8, length),
				CFrame.new(side * (c.x0 + c.x1) / 2, PLATFORM_HEIGHT / 2 - 0.4, z0 + endSign * c.run / 2)
					* CFrame.Angles(endSign * angle, 0, 0),
				Palette.Stone,
				Enum.Material.Concrete
			)
		end
		local deckZ = z0 + endSign * (c.run + 0.4 + c.deck / 2)
		piece(
			model,
			origin,
			"LevelCrossing",
			Vector3.new(c.x1 * 2, 0.3, c.deck),
			CFrame.new(0, 0.15, deckZ),
			Palette.Wood,
			Enum.Material.WoodPlanks
		)
		for _, side in { -1, 1 } do
			-- A crossing sign at each end of the deck, facing along the line.
			piece(
				model,
				origin,
				"CrossingSignPost",
				Vector3.new(0.4, 5, 0.4),
				CFrame.new(side * (c.x1 + 1), 2.5, deckZ),
				Palette.DarkWood,
				Enum.Material.Wood
			)
			local sign = piece(
				model,
				origin,
				"CrossingSign",
				Vector3.new(3, 0.6, 0.2),
				CFrame.new(side * (c.x1 + 1), 4.4, deckZ + endSign * 0.31) * CFrame.Angles(0, 0, math.rad(35)),
				Palette.White,
				Enum.Material.SmoothPlastic,
				DECO
			)
			sign:SetAttribute("Placeholder", true)
		end
	end
end

local function gate(model: Instance, origin: CFrame, z: number)
	local dark = Palisade.TrimColor
	local wood = Color3.fromRGB(110, 78, 50)
	local postZ = GATE_HALF + GATE_POST / 2
	for _, s in { -1, 1 } do
		piece(
			model,
			origin,
			"GatePost",
			Vector3.new(GATE_POST, GATE_DECK - 1, GATE_POST),
			CFrame.new(FRONT_X, (GATE_DECK - 1) / 2, z + s * postZ),
			dark,
			Enum.Material.Wood
		)
	end
	-- Walkway over the gate (x 31..36, clear of the platform canopy), with a rail on each long side.
	local deckZ = postZ + GATE_POST / 2
	piece(
		model,
		origin,
		"GateWalk",
		Vector3.new(5, 1, deckZ * 2),
		CFrame.new(33.5, GATE_DECK - 0.5, z),
		wood,
		Enum.Material.WoodPlanks
	)
	for _, x in { 31.25, 35.75 } do
		piece(
			model,
			origin,
			"GateRail",
			Vector3.new(0.5, 2.4, deckZ * 2),
			CFrame.new(x, GATE_DECK + 1.2, z),
			wood,
			Enum.Material.WoodPlanks
		)
	end
	signboard(
		model,
		origin,
		"GateSign",
		31,
		GATE_DECK - 1.6,
		z,
		10,
		"SAFE STOP",
		Palette.DeepGreen,
		Palette.Gold
	)
	lamp(model, origin, CFrame.new(29.5, GATE_DECK - 3.2, z + postZ), Palette.Warm, 28)
	lamp(model, origin, CFrame.new(29.5, GATE_DECK - 3.2, z - postZ), Palette.Warm, 28)
	-- Ramp from the platform's back edge, through the gate, down to the yard.
	local run = RAMP_FOOT_X - PLATFORM_BACK
	local angle = math.atan2(PLATFORM_HEIGHT, run)
	local length = math.sqrt(run * run + PLATFORM_HEIGHT * PLATFORM_HEIGHT) + 0.2
	piece(
		model,
		origin,
		"Ramp",
		Vector3.new(length, 0.8, GATE_HALF * 2 - 0.6),
		CFrame.new(PLATFORM_BACK + run / 2, PLATFORM_HEIGHT / 2 - 0.4, z) * CFrame.Angles(0, 0, -angle),
		Palette.Stone,
		Enum.Material.Concrete
	)
end

---------------------------------------------------------------- buildings

type Box = { x0: number, x1: number, z0: number, z1: number, door: number, height: number }

-- A plank building facing -X: four walls with a door opening in the front, a floor, lit windows on the front and
-- a stepped VoxelRoof whose ridge runs along z.
local function building(
	model: Instance,
	origin: CFrame,
	box: Box,
	color: Color3,
	roof: Color3,
	doorWidth: number
)
	local t = 1
	local w, d, h = box.x1 - box.x0, box.z1 - box.z0, box.height
	local cx, cz = (box.x0 + box.x1) / 2, (box.z0 + box.z1) / 2
	local mat = Enum.Material.WoodPlanks
	piece(model, origin, "BackWall", Vector3.new(t, h, d), CFrame.new(box.x1 - t / 2, h / 2, cz), color, mat)
	for _, s in { -1, 1 } do
		piece(
			model,
			origin,
			"SideWall",
			Vector3.new(w - 2 * t, h, t),
			CFrame.new(cx, h / 2, cz + s * (d / 2 - t / 2)),
			color,
			mat
		)
	end
	local doorHeight = 9
	local left = box.door - doorWidth / 2 - box.z0
	local right = box.z1 - (box.door + doorWidth / 2)
	piece(
		model,
		origin,
		"FrontWall",
		Vector3.new(t, h, left),
		CFrame.new(box.x0 + t / 2, h / 2, box.z0 + left / 2),
		color,
		mat
	)
	piece(
		model,
		origin,
		"FrontWall",
		Vector3.new(t, h, right),
		CFrame.new(box.x0 + t / 2, h / 2, box.z1 - right / 2),
		color,
		mat
	)
	piece(
		model,
		origin,
		"DoorLintel",
		Vector3.new(t, h - doorHeight, doorWidth),
		CFrame.new(box.x0 + t / 2, doorHeight + (h - doorHeight) / 2, box.door),
		color,
		mat
	)
	piece(
		model,
		origin,
		"ShopFloor",
		Vector3.new(w - 2 * t, 0.4, d - 2 * t),
		CFrame.new(cx, 0.2, cz),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	-- Lit windows on the front, either side of the door: warm glass, not Neon (playtest 1: the store's windows
	-- were blinding yellow slabs inside and out).
	for _, wz in { box.z0 + left / 2, box.z1 - right / 2 } do
		piece(
			model,
			origin,
			"Window",
			Vector3.new(0.2, 3.4, math.min(6, left - 4)),
			CFrame.new(box.x0 - 0.1, 5.5, wz),
			Palette.Warm,
			Enum.Material.Glass,
			DECO
		)
	end
	VoxelRoof.Build(model :: Model, origin * CFrame.new(cx, 0, cz), {
		width = w,
		depth = d,
		base = h,
		rise = 7,
		shingle = roof,
		shingleMaterial = Enum.Material.Slate,
		gable = color,
		snow = Palette.Snow,
	})
	lamp(model, origin, CFrame.new(cx, h - 1.5, cz), Palette.Warm, 40)
end

-- The General Store sells the real thing (playtest 1: "identical gold cubes"). Goods sit on two two-sided display
-- tables, the guns hang on a rack along the north wall and the train cars are ordered from catalogue lecterns by
-- the door. Every display is built by ShopDisplay from the same dressing the crew carries, and its buy prompt holds
-- the name and price. Each display has its own spot: wherever a player stands, at most one buy prompt is in reach
-- (see STAND_REACH). The Sell Counter is inside too, in the south-west corner: drop loot on its pad.
-- The store stocks ~30 entries once the Outfitter and Arsenal lines join (CombatService). Displays stand 6+ studs
-- apart (a 3-stud reach each), so: three tables of 4 per face, 8 guns on two racks, 2 lecterns.
local STORE_TABLES = { 108, 118, 128 } -- table centre z
local STORE_TABLE_X0, STORE_TABLE_X1 = 70, 95
local STORE_TABLE_SLOTS = { 73.5, 79.5, 85.5, 91.5 } -- display x along each face
local STORE_RACK_Z = 134.6 -- the north wall's gun rack board
local STORE_RACK_SLOTS = { 66, 72.5, 79, 85.5, 92, 98.5 }
local STORE_BACK_RACK_X = 102.6 -- the back wall's gun rack board, north of the counter
local STORE_BACK_RACK_SLOTS = { 112, 118, 124 }
local STORE_HANG_Y = 4.6 -- above the floor
local STORE_CATALOGUE = { Vector2.new(68, 80), Vector2.new(76, 80) } -- lecterns inside the door (x, z)
local STORE_SELL = table.freeze({ padX = 71, z = 66, counterX = 80.5, clerkX = 84.5 })
local STORE_COUNTER_X = 96

local function hangsOnRack(item: ShopItem): boolean
	if item.kind ~= "Tool" then
		return false
	end
	local def = WeaponFactory.GetDefinition(item.key)
	return def ~= nil and def.Kind ~= "Throwable" and def.Kind ~= "Deployable"
end

local function storeSellCounter(model: Instance, origin: CFrame): (Model, BasePart)
	local floor = 0.4
	local cell = STORE_SELL
	local padSize = ExpressConfig.SafeZones.SellPadSize
	local pad = piece(
		model,
		origin,
		"SellPad",
		Vector3.new(padSize.X, 0.3, padSize.Z),
		CFrame.new(cell.padX, floor + 0.15, cell.z),
		Color3.fromRGB(60, 220, 120),
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	BuildUtil.Marker(pad, 12)
	pad:SetAttribute("Service", "Sell")
	piece(
		model,
		origin,
		"SellCounter",
		Vector3.new(2.5, 3.5, padSize.Z),
		CFrame.new(cell.counterX, floor + 1.75, cell.z),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	signboard(
		model,
		origin,
		"SellSign",
		cell.clerkX + 2,
		floor + 7,
		cell.z,
		10,
		"SELL COUNTER — loot & found presents",
		Palette.DeepGreen,
		Palette.White
	)
	local clerk = keeper(model, origin, "Clerk Tinsel", Vector3.new(cell.clerkX, floor, cell.z), {
		shirt = Palette.DeepRed,
		pants = Palette.DarkWood,
		hat = "TopHat",
		hatColor = Palette.DarkWood,
	})
	return clerk, pad
end

local function generalStore(
	model: Instance,
	origin: CFrame,
	items: { ShopItem },
	prompts: { ProximityPrompt }
): (Model, Model, BasePart)
	local box = STORE
	local floor = 0.4
	building(model, origin, box :: any, Color3.fromRGB(92, 128, 96), Palette.DeepRed, 12)
	signboard(
		model,
		origin,
		"StoreSign",
		box.x0,
		10.5,
		box.door,
		16,
		"GENERAL STORE",
		Palette.DeepGreen,
		Palette.Gold
	)
	for _, z in STORE_TABLES do
		piece(
			model,
			origin,
			"Shelf",
			Vector3.new(STORE_TABLE_X1 - STORE_TABLE_X0, 3.5, SHELF_DEPTH),
			CFrame.new((STORE_TABLE_X0 + STORE_TABLE_X1) / 2, floor + 1.75, z),
			Palette.Wood,
			Enum.Material.WoodPlanks
		)
	end
	piece(
		model,
		origin,
		"GunRack",
		Vector3.new(box.x1 - box.x0 - 4, 4, 0.4),
		CFrame.new((box.x0 + box.x1) / 2, floor + 5, STORE_RACK_Z),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	piece(
		model,
		origin,
		"GunRack",
		Vector3.new(0.4, 4, 20),
		CFrame.new(STORE_BACK_RACK_X, floor + 5, 118),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	local racks: { CFrame } = {}
	for _, x in STORE_RACK_SLOTS do
		-- Hung level along the rack, barrel toward -X, a stud clear of the board.
		table.insert(
			racks,
			CFrame.new(x, floor + STORE_HANG_Y, STORE_RACK_Z - 1) * CFrame.Angles(0, math.pi / 2, 0)
		)
	end
	for _, z in STORE_BACK_RACK_SLOTS do
		table.insert(racks, CFrame.new(STORE_BACK_RACK_X - 1, floor + STORE_HANG_Y, z))
	end
	local rng = Random.new(11)
	local tableSlot, rackSlot, catalogueSlot = 0, 0, 0
	for _, item in items do
		local spec: ShopDisplay.Spec = {
			name = `Stand_{item.key}`,
			kind = item.kind or "Item",
			key = item.key,
			itemId = item.itemId,
			count = item.count,
			label = item.label,
			hang = false,
		}
		local at: CFrame
		if spec.kind == "Car" then
			catalogueSlot += 1
			local spot = STORE_CATALOGUE[(catalogueSlot - 1) % #STORE_CATALOGUE + 1]
			-- The lectern's page faces the door (-X).
			at = CFrame.new(spot.X, floor, spot.Y) * CFrame.Angles(0, -math.pi / 2, 0)
		elseif hangsOnRack(item) and rackSlot < #racks then
			rackSlot += 1
			spec.hang = true
			at = racks[rackSlot]
		else
			tableSlot += 1
			local face = (tableSlot - 1) // #STORE_TABLE_SLOTS -- 0-based: table = face // 2, side = face % 2
			local slot = (tableSlot - 1) % #STORE_TABLE_SLOTS + 1
			local side = if face % 2 == 0 then -1 else 1
			local tableZ = STORE_TABLES[math.min(#STORE_TABLES, face // 2 + 1)]
			at = CFrame.new(STORE_TABLE_SLOTS[slot], floor + 3.5, tableZ + side * (SHELF_DEPTH / 2 - 0.8))
				* CFrame.Angles(0, if side < 0 then math.pi else 0, 0)
		end
		local display = ShopDisplay.Build(model, spec, origin * at, rng)
		display:SetAttribute("Service", "Store")
		local hold = if item.price >= BIG_BUY_PRICE then BIG_BUY_HOLD else STAND_HOLD
		local prompt =
			BuildUtil.Prompt(display, `Buy ({item.price} JB)`, item.label, hold, Enum.KeyCode.E, STAND_REACH)
		prompt.Name = "ShopPrompt"
		prompt:SetAttribute("ShopKey", item.key)
		table.insert(prompts, prompt)
	end
	piece(
		model,
		origin,
		"StoreCounter",
		Vector3.new(3, 3.5, 20),
		CFrame.new(STORE_COUNTER_X, floor + 1.75, box.door),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	local clerk, sellPad = storeSellCounter(model, origin)
	local shopkeeper =
		keeper(model, origin, "Shopkeeper Mabel", Vector3.new(STORE_COUNTER_X + 4, floor, box.door), {
			shirt = Palette.DeepGreen,
			pants = Palette.DarkWood,
			hat = "Beanie",
			hatColor = Palette.Red,
			scarf = Palette.Gold,
		})
	return shopkeeper, clerk, sellPad
end

local function infirmary(model: Instance, origin: CFrame, cost: number): (Model, ProximityPrompt, CFrame)
	local box = INFIRMARY
	building(model, origin, box :: any, Color3.fromRGB(232, 228, 220), Palette.DeepRed, 10)
	signboard(
		model,
		origin,
		"InfirmarySign",
		box.x0,
		9.7,
		box.door,
		12,
		"INFIRMARY",
		Palette.White,
		Palette.Red
	)
	for _, z in { -120, -112, -92 } do
		piece(
			model,
			origin,
			"Bed",
			Vector3.new(7, 1.6, 3.5),
			CFrame.new(84.5, 0.4 + 0.8, z),
			Palette.White,
			Enum.Material.Fabric
		)
	end
	local desk = piece(
		model,
		origin,
		"InfirmaryDesk",
		Vector3.new(3, 3.5, 10),
		CFrame.new(74, 0.4 + 1.75, -100),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	desk:SetAttribute("Service", "Infirmary")
	local prompt = BuildUtil.Prompt(desk, `Heal ({cost} JB)`, "Nurse Ivy", 0.5, Enum.KeyCode.E, 9)
	prompt.Name = "HealPrompt"
	local nurse = keeper(model, origin, "Nurse Ivy", Vector3.new(78, 0.4, -100), {
		shirt = Palette.White,
		pants = Palette.White,
		hat = "Beanie",
		hatColor = Palette.Red,
	})
	return nurse, prompt, origin * CFrame.new(66, 0.4 + 3, box.door)
end

local function armory(model: Instance, origin: CFrame): (Model, CFrame)
	local box = ARMORY
	building(model, origin, box :: any, Color3.fromRGB(120, 92, 70), Palette.Iron, 10)
	signboard(
		model,
		origin,
		"ArmorySign",
		box.x0,
		9.7,
		box.door,
		14,
		"OUTFITTER & ARMORY",
		Palette.Iron,
		Palette.Gold
	)
	local gunsmith = keeper(model, origin, "Gunsmith Flint", Vector3.new(box.x1 - 4, 0.4, box.door), {
		shirt = Color3.fromRGB(88, 70, 52),
		pants = Palette.DarkWood,
		hat = "TopHat",
		hatColor = Palette.Black,
		scarf = Palette.Red,
	})
	return gunsmith, origin * CFrame.new(OUTFITTER_COUNTER)
end

local function repairYard(
	model: Instance,
	origin: CFrame,
	cost: number,
	items: { ShopItem },
	prompts: { ProximityPrompt }
)
	local floor = PLATFORM_HEIGHT
	for _, x in { 21, 30 } do
		for _, z in { REPAIR_Z - 11.5, REPAIR_Z + 11.5 } do
			piece(
				model,
				origin,
				"RepairRoofPost",
				Vector3.new(0.6, 8.6, 0.6),
				CFrame.new(x, floor + 4.3, z),
				Palisade.TrimColor,
				Enum.Material.Wood
			)
		end
	end
	piece(
		model,
		origin,
		"RepairRoof",
		Vector3.new(10.6, 0.4, 24),
		CFrame.new(25.5, floor + 8.8, REPAIR_Z),
		Palette.Iron,
		Enum.Material.CorrodedMetal
	)
	signboard(
		model,
		origin,
		"RepairSign",
		20.6,
		floor + 7.3,
		REPAIR_Z,
		12,
		"REPAIR YARD",
		Palette.Iron,
		Palette.Gold
	)
	local bench = piece(
		model,
		origin,
		"RepairBench",
		Vector3.new(3, 3, 10),
		CFrame.new(25.5, floor + 1.5, REPAIR_Z),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	bench:SetAttribute("Service", "Repair")
	local repair =
		BuildUtil.Prompt(bench, `Repair the sleigh ({cost} JB)`, "Mechanic Bolt", 0.8, Enum.KeyCode.E, 9)
	repair.Name = "SleighRepairPrompt"
	for _, item in items do
		if item.key == "RepairPlanks" then
			local planks = piece(
				model,
				origin,
				"PlankStack",
				Vector3.new(2.4, 1.2, 6),
				CFrame.new(23.5, floor + 0.6, REPAIR_Z - 8),
				Palette.Wood,
				Enum.Material.WoodPlanks
			)
			planks:SetAttribute("Service", "Repair")
			local prompt =
				BuildUtil.Prompt(planks, `Buy ({item.price} JB)`, item.label, 0.3, Enum.KeyCode.E, 8)
			prompt.Name = "ShopPrompt"
			prompt:SetAttribute("ShopKey", item.key)
			table.insert(prompts, prompt)
		end
	end
	local mechanic = keeper(model, origin, "Mechanic Bolt", Vector3.new(29, floor, REPAIR_Z), {
		shirt = Palette.Iron,
		pants = Palette.DarkWood,
		hat = "Helmet",
		hatColor = Palette.Gold,
	})
	return mechanic, repair
end

local function coalBunker(
	model: Instance,
	origin: CFrame,
	items: { ShopItem },
	prompts: { ProximityPrompt }
): Model
	local floor = PLATFORM_HEIGHT
	local stone = Palette.Stone
	piece(
		model,
		origin,
		"BunkerWall",
		Vector3.new(1, 4, 14),
		CFrame.new(29.5, floor + 2, COAL_Z),
		stone,
		Enum.Material.Brick
	)
	for _, s in { -1, 1 } do
		piece(
			model,
			origin,
			"BunkerWall",
			Vector3.new(6, 4, 1),
			CFrame.new(26, floor + 2, COAL_Z + s * 6.5),
			stone,
			Enum.Material.Brick
		)
	end
	local heap = piece(
		model,
		origin,
		"CoalHeap",
		Vector3.new(5.8, 2, 11.8),
		CFrame.new(26.05, floor + 1, COAL_Z),
		Color3.fromRGB(30, 30, 34),
		Enum.Material.Slate
	)
	heap:SetAttribute("Service", "Coal")
	for _, item in items do
		if item.key == "Coal" then
			local prompt = BuildUtil.Prompt(heap, `Buy ({item.price} JB)`, item.label, 0.3, Enum.KeyCode.E, 9)
			prompt.Name = "ShopPrompt"
			prompt:SetAttribute("ShopKey", item.key)
			table.insert(prompts, prompt)
		end
	end
	for _, s in { -1, 1 } do
		piece(
			model,
			origin,
			"BunkerSignPost",
			Vector3.new(0.45, 7, 0.45),
			CFrame.new(29.5, floor + 3.5, COAL_Z + s * 8.5),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	local board = piece(
		model,
		origin,
		"BunkerSign",
		Vector3.new(0.4, 2.2, 16.4),
		CFrame.new(29.5, floor + 8, COAL_Z),
		stone,
		Enum.Material.Wood
	)
	BuildUtil.Sign(board, "COAL BUNKER", Enum.NormalId.Left, Palette.Gold)
	return keeper(model, origin, "Collier Soot", Vector3.new(21, floor, COAL_Z + 10), {
		shirt = Color3.fromRGB(60, 60, 66),
		pants = Palette.DarkWood,
		hat = "Beanie",
		hatColor = Color3.fromRGB(40, 40, 44),
	})
end

---------------------------------------------------------------- platform

local function platform(model: Instance, origin: CFrame, theme: ExpressConfig.StationTheme)
	local floor = PLATFORM_HEIGHT
	piece(
		model,
		origin,
		"Platform",
		Vector3.new(PLATFORM_WIDTH, floor, PLATFORM_HALF * 2),
		CFrame.new(PLATFORM_X, floor / 2, 0),
		theme.Platform,
		theme.PlatformMaterial
	)
	local edge = piece(
		model,
		origin,
		"PlatformEdge",
		Vector3.new(0.6, 0.2, PLATFORM_HALF * 2),
		CFrame.new(PLATFORM_X - PLATFORM_WIDTH / 2 + 0.6, floor + 0.1, 0),
		Palette.Gold,
		Enum.Material.SmoothPlastic,
		{ CanCollide = false }
	)
	BuildUtil.Marker(edge, 0)
	-- Canopy over the middle of the platform, fascia and bunting along its track edge.
	for offset = -60, 60, 30 do
		piece(
			model,
			origin,
			"CanopyPost",
			Vector3.new(0.8, 10, 0.8),
			CFrame.new(PLATFORM_X + 6, floor + 5, offset),
			theme.Canopy,
			Enum.Material.Metal
		)
		lamp(model, origin, CFrame.new(PLATFORM_X + 4, floor + 9, offset), theme.Lamp, 30)
	end
	piece(
		model,
		origin,
		"Canopy",
		Vector3.new(16, 0.6, 140),
		CFrame.new(PLATFORM_X + 3, floor + 10.3, 0),
		theme.Canopy,
		Enum.Material.Metal
	)
	piece(
		model,
		origin,
		"CanopySnow",
		Vector3.new(15, 0.5, 138),
		CFrame.new(PLATFORM_X + 3, floor + 10.9, 0),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
	piece(
		model,
		origin,
		"CanopyFascia",
		Vector3.new(0.4, 1, 140),
		CFrame.new(PLATFORM_X - 5.2, floor + 10.1, 0),
		theme.Canopy,
		Enum.Material.Metal,
		DECO
	)
	local flag = 0
	for dz = -66.5, 66.5, 7 do
		flag += 1
		piece(
			model,
			origin,
			"Bunting",
			Vector3.new(0.2, 1, 1.2),
			CFrame.new(PLATFORM_X - 5.5, floor + 9.1, dz),
			if flag % 2 == 0 then Palette.White else Palette.Red,
			Enum.Material.Fabric,
			DECO
		)
	end
end

local function deliveryZone(model: Instance, origin: CFrame): BasePart
	local floor = PLATFORM_HEIGHT
	local pad = piece(
		model,
		origin,
		"KidDeliveryZone",
		Vector3.new(16, 0.3, 24),
		CFrame.new(PLATFORM_X, floor + 0.15, DELIVERY_Z),
		Palette.Gold,
		Enum.Material.SmoothPlastic,
		{ CanCollide = false }
	)
	BuildUtil.Marker(pad, 14)
	pad:SetAttribute("Service", "Delivery")
	local sign = piece(
		model,
		origin,
		"DeliverySign",
		Vector3.new(0.4, 3, 12),
		CFrame.new(PLATFORM_X + 8, floor + 4.5, DELIVERY_Z),
		Palette.DeepRed,
		Enum.Material.Wood
	)
	for _, dz in { -5, 5 } do
		piece(
			model,
			origin,
			"DeliverySignPost",
			Vector3.new(0.45, 4.5, 0.45),
			CFrame.new(PLATFORM_X + 8.45, floor + 2.25, DELIVERY_Z + dz),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	BuildUtil.Sign(sign, "KID DELIVERY — stop the train here", Enum.NormalId.Left, Palette.Gold)
	return pad
end

-- The station's name, high on posts behind the front wall so the crew sees it over the canopy from the sleigh.
local function nameBoard(model: Instance, origin: CFrame, name: string, theme: ExpressConfig.StationTheme)
	for _, z in { -11, 11 } do
		piece(
			model,
			origin,
			"NameBoardPost",
			Vector3.new(0.8, 21.5, 0.8),
			CFrame.new(35.6, 10.75, z),
			Palisade.TrimColor,
			Enum.Material.Wood
		)
	end
	local board = piece(
		model,
		origin,
		"NameBoard",
		Vector3.new(0.6, 5, 24),
		CFrame.new(34.8, 19.5, 0),
		theme.Canopy,
		Enum.Material.Wood
	)
	BuildUtil.Sign(board, `{name} — SAFE STOP`, Enum.NormalId.Left, Palette.Gold)
end

local function yard(model: Instance, origin: CFrame)
	piece(
		model,
		origin,
		"YardPath",
		Vector3.new(10, 0.2, (END_Z - 15) * 2),
		CFrame.new(PATH_X, 0.1, 0),
		Palette.Stone,
		Enum.Material.Cobblestone
	)
	for z = -140, 140, 40 do
		piece(
			model,
			origin,
			"YardLampPost",
			Vector3.new(0.6, 9, 0.6),
			CFrame.new(PATH_X + 6.5, 4.5, z),
			Palette.Iron,
			Enum.Material.Metal
		)
		lamp(model, origin, CFrame.new(PATH_X + 6.5, 9.5, z), Palette.Warm, 34)
	end
end

local function christmasTree(model: Instance, origin: CFrame, base: Vector3, scale: number)
	piece(
		model,
		origin,
		"TreeTrunk",
		Vector3.new(1.6, 4, 1.6) * scale,
		CFrame.new(base + Vector3.new(0, 2 * scale, 0)),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	local y = 3 * scale
	for tier = 1, 4 do
		local width = (10 - tier * 2) * scale
		piece(
			model,
			origin,
			"TreeTier",
			Vector3.new(width, 3.4 * scale, width),
			CFrame.new(base + Vector3.new(0, y + 1.7 * scale, 0)) * CFrame.Angles(0, tier * math.pi / 4, 0),
			Palette.Pine,
			Enum.Material.Grass
		)
		y += 2.6 * scale
	end
	local star = piece(
		model,
		origin,
		"Star",
		Vector3.new(1.6, 1.6, 1.6) * scale,
		CFrame.new(base + Vector3.new(0, y + 1.4 * scale, 0)) * CFrame.Angles(0, 0, math.pi / 4),
		Palette.Gold,
		Enum.Material.Neon,
		DECO
	)
	BuildUtil.PointLight(star, Palette.Gold, 3, 30)
end

---------------------------------------------------------------- guards

local GUARD_LOOK = table.freeze({
	skin = Color3.fromRGB(226, 184, 150),
	shirt = Color3.fromRGB(150, 24, 32),
	pants = Color3.fromRGB(34, 40, 60),
	hat = "Helmet",
	hatColor = Color3.fromRGB(34, 40, 60),
	scarf = Palette.Gold,
})

local function guard(model: Instance, origin: CFrame, feet: Vector3, faceX: number): Guard
	local feetCF = origin
		* CFrame.new(feet)
		* CFrame.Angles(0, if faceX < 0 then math.pi / 2 else -math.pi / 2, 0)
	local npc = NpcBuilder.Build({
		name = "Station Guard",
		scale = 1,
		skin = GUARD_LOOK.skin,
		shirt = GUARD_LOOK.shirt,
		pants = GUARD_LOOK.pants,
		hat = GUARD_LOOK.hat,
		hatColor = GUARD_LOOK.hatColor,
		scarf = GUARD_LOOK.scarf,
		humanoid = false,
		displayName = "Station Guard",
	}, feetCF)
	npc:SetAttribute("StationGuard", true)
	npc:SetAttribute("Placeholder", true)
	for _, descendant in npc:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanTouch = false
			descendant.CanQuery = false -- shots and rays pass the guards
		end
	end
	npc.Parent = model
	local root = npc:FindFirstChild("HumanoidRootPart") :: BasePart
	return {
		model = npc,
		root = root,
		eye = root.Position + Vector3.new(0, 2, 0),
		cooldown = 0,
	}
end

local function guards(model: Instance, origin: CFrame): { Guard }
	local list = {}
	for _, x in { TRACK_TOWER_X, BACK_X } do
		for _, z in { -END_Z, END_Z } do
			-- Trackside towers watch the line; back towers watch the woods.
			table.insert(
				list,
				guard(model, origin, Vector3.new(x, TOWER_DECK, z), if x == BACK_X then 1 else -1)
			)
		end
	end
	for _, z in GATES do
		table.insert(list, guard(model, origin, Vector3.new(33.5, GATE_DECK, z), -1))
	end
	return list
end

---------------------------------------------------------------- build

export type Options = {
	name: string,
	theme: ExpressConfig.StationTheme,
	items: { ShopItem }, -- the General Store's stock, in shelf order (SafeZoneService.ShopEntries)
	healCost: number,
	repairCost: number,
	rng: Random,
}

function SafeStopBuilder.Build(origin: CFrame, opts: Options): Layout
	local model = BuildUtil.Model("SafeStop")
	model:SetAttribute("SafeZone", true)
	model:SetAttribute("StationName", opts.name)
	local shopPrompts: { ProximityPrompt } = {}
	platform(model, origin, opts.theme)
	walls(model, origin)
	for _, z in GATES do
		gate(model, origin, z)
	end
	nameBoard(model, origin, opts.name, opts.theme)
	yard(model, origin)
	christmasTree(model, origin, Vector3.new(84, 0, 20), 1.4)
	-- The far side, mirrored: the same platform, walled, with the workshop services and the boards.
	local far = origin * CFrame.Angles(0, math.pi, 0)
	platform(model, far, opts.theme)
	farWalls(model, far)
	crossings(model, origin)
	local deliveryPad = deliveryZone(model, origin)
	local mechanic, repairPrompt = repairYard(model, far, opts.repairCost, opts.items, shopPrompts)
	local collier = coalBunker(model, far, opts.items, shopPrompts)
	local nurse, healPrompt, spawnCFrame = infirmary(model, origin, opts.healCost)
	local shopkeeper, clerk, sellPad = generalStore(model, origin, opts.items, shopPrompts)
	local gunsmith, outfitterOrigin = armory(model, origin)
	-- The theme's signature dressing stands behind the far wall, where the crew sees it from the sleigh.
	StationDecor.Build(model, far * CFrame.new(DECOR_SHIFT, 0, 0), opts.theme, opts.rng)
	local guardList = guards(model, origin)
	for _, z in { -END_Z, END_Z } do
		-- The far trackside towers watch the line too.
		table.insert(guardList, guard(model, far, Vector3.new(TRACK_TOWER_X, TOWER_DECK, z), -1))
	end
	return {
		model = model,
		guards = guardList,
		keepers = {
			Store = shopkeeper,
			Sell = clerk,
			Infirmary = nurse,
			Repair = mechanic,
			Coal = collier,
			Armory = gunsmith,
		},
		shopPrompts = shopPrompts,
		healPrompt = healPrompt,
		repairPrompt = repairPrompt,
		sellPad = sellPad,
		deliveryPad = deliveryPad,
		spawnCFrame = spawnCFrame,
		pileOrigin = origin * CFrame.new(PLATFORM_X + 4, PLATFORM_HEIGHT, -22),
		outfitterOrigin = outfitterOrigin,
		-- The far platform's back edge, in the far frame: local -X faces the track.
		boardAnchor = far * CFrame.new(PLATFORM_BACK - 2, PLATFORM_HEIGHT, 0),
	}
end

return SafeStopBuilder
