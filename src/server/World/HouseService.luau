--!strict
-- Houses along the line: the elves' delivery route.
--
-- Every few hundred studs a cottage sits beside the track with a wish list (1-3 presents). Two ways to deliver:
--   * Sneak in through the front door and leave the present under the tree (pays SneakBonus more), without
--     the house's night owl seeing you. Stay in its sight cone too long and the house is spoiled: no more
--     deliveries there, and the commotion draws monsters.
--   * Flick-throw (or Present Cannon) the present down the chimney. Safe, but pays the base rate.
--   * Or climb the side ladder onto the roof and slide down the chimney yourself, landing in the fireplace
--     (and climb back up it to leave).
-- Some houses are fast asleep. Night owls sweep the room and doze off now and then: that's the window.
-- Getting caught costs the crew: the house is spoiled, the present you're holding is taken back, the crew pays
-- a fine (HouseConfig.CaughtFine), the windows flash red and the commotion draws monsters.
--
-- Deliverable items carry a `DeliverValue` attribute (Present, Lost Present, Golden Present).

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local NpcBuilder = require(script.Parent.Parent.Gameplay.NpcBuilder)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)
local VoxelRoof = require(script.Parent.VoxelRoof)

local Palette = BuildUtil.Palette
local HouseConfig = ExpressConfig.Houses

local HouseService = {}
HouseService.__index = HouseService

local WIDTH = 28 -- local X
local DEPTH = 22 -- local Z (-Z faces the track: the front door)
local WALL = 12
local ROOF = 7
local DOOR_WIDTH = 6
local DOOR_HEIGHT = 9
local CHIMNEY_LOCAL = Vector3.new(8, 0, 6)
local TREE_LOCAL = Vector3.new(-9, 0, 6)
local WATCHER_LOCAL = Vector3.new(10, 0.6, 7.5)
local WATCHER_LOOK_LOCAL = Vector3.new(-4, 0.6, -3) -- the middle of the sweep: door and tree both in view
local CHIMNEY_PROMPT_RANGE = 9
local CAUGHT_FINE_DEFAULT = 60
local AWAKE_SECONDS = 9
local DOZE_SECONDS = 5

-- Shingle colours that stand out against the snow (a white roof vanished into the white world).
local ROOF_COLORS = {
	Color3.fromRGB(122, 40, 42), -- holly red
	Color3.fromRGB(58, 70, 98), -- slate blue
	Color3.fromRGB(86, 60, 44), -- cedar brown
	Color3.fromRGB(40, 84, 62), -- pine green
}

-- The house roof's shape (VoxelRoof): over the ceiling, ROOF tall, ridge front to back.
local function roofOptions(shingle: Color3, wallColor: Color3?): VoxelRoof.Options
	return {
		width = WIDTH,
		depth = DEPTH,
		base = WALL + 0.4,
		rise = ROOF,
		steps = ROOF,
		overhang = 1,
		gableOverhang = 1,
		shingle = shingle,
		gable = if wallColor then wallColor:Lerp(Color3.new(0, 0, 0), 0.2) else nil,
	}
end

export type House = {
	id: string,
	family: string,
	wants: number,
	delivered: number,
	caught: boolean,
	asleep: boolean, -- nobody awake at all
	phaseOffset: number,
	origin: CFrame,
	chimneyTop: Vector3,
	treeBase: Vector3,
	interiorCFrame: CFrame,
	interiorSize: Vector3,
	model: Model?,
	watcher: Model?,
	watcherHead: BasePart?,
	label: TextLabel?,
	watcherLabel: TextLabel?,
	lights: { BasePart },
	notice: { [Player]: number },
	facing: Vector3, -- current look direction (world, flat)
	dozing: boolean,
}

type Fields = {
	run: RunUtil.Run,
	houses: { [string]: House },
	order: { House },
	clock: number,
}

export type HouseService = typeof(setmetatable({} :: Fields, HouseService))

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-4 then f.Unit else Vector3.new(0, 0, 1)
end

-- Plans every house on the route. Call after stations, POIs and passenger stops so houses take the gaps.
function HouseService.new(run: RunUtil.Run): HouseService
	local self = setmetatable({ run = run, houses = {}, order = {}, clock = 0 } :: Fields, HouseService)
	local world = run.world
	local rng = Random.new(run.seed + 29)
	local families = table.clone(HouseConfig.Families)
	local z = HouseConfig.FirstZ
	local index = 0
	while z < ExpressConfig.Track.FinishZ - 400 do
		local houseZ = z + rng:NextNumber(-HouseConfig.Jitter, HouseConfig.Jitter)
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local offset = rng:NextNumber(HouseConfig.MinOffset, HouseConfig.MaxOffset)
		local x = side * offset
		local half = Vector2.new(WIDTH / 2 + 3, DEPTH / 2 + 3)
		local fp = { xMin = x - half.X, xMax = x + half.X, zMin = houseZ - half.Y, zMax = houseZ + half.Y }
		local safe = run.safeZones and run.safeZones:IsSafeZoneNearby(houseZ, 220)
		if not safe and world:IsAreaFree(fp.xMin, fp.xMax, fp.zMin, fp.zMax, 12) then
			index += 1
			local family = families[(index - 1) % #families + 1]
			local feature = world:AddFeature("House", houseZ, side, { offsetX = x }, fp)
			local origin = CFrame.lookAt(
				Vector3.new(run.laneX + x, ExpressConfig.Track.GroundY, houseZ),
				Vector3.new(run.laneX, ExpressConfig.Track.GroundY, houseZ)
			)
			local house: House = {
				id = feature.id,
				family = family,
				wants = rng:NextInteger(HouseConfig.WantsMin, HouseConfig.WantsMax),
				delivered = 0,
				caught = false,
				asleep = rng:NextNumber() < HouseConfig.AsleepChance,
				phaseOffset = rng:NextNumber(0, AWAKE_SECONDS + DOZE_SECONDS),
				origin = origin,
				chimneyTop = (origin * CFrame.new(CHIMNEY_LOCAL.X, WALL + ROOF + 2, CHIMNEY_LOCAL.Z)).Position,
				treeBase = (origin * CFrame.new(TREE_LOCAL)).Position,
				interiorCFrame = origin * CFrame.new(0, WALL / 2, 0),
				interiorSize = Vector3.new(WIDTH - 1, WALL, DEPTH - 1),
				model = nil,
				watcher = nil,
				watcherHead = nil,
				label = nil,
				watcherLabel = nil,
				lights = {},
				notice = {},
				facing = Vector3.new(0, 0, 1),
				dozing = false,
			}
			self.houses[feature.id] = house
			table.insert(self.order, house)
		end
		z += HouseConfig.Spacing
	end
	world:RegisterHandler("House", {
		Spawn = function(feature)
			return (self :: any):_spawn(feature)
		end,
		Despawn = function(feature)
			local house = self.houses[feature.id]
			if house then
				house.model = nil
				house.watcher = nil
				house.watcherHead = nil
				house.label = nil
				house.watcherLabel = nil
				table.clear(house.lights)
				table.clear(house.notice)
			end
		end,
	})
	return self
end

function HouseService.GetHouses(self: HouseService): { House }
	return self.order
end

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

local WALL_COLORS = {
	Color3.fromRGB(196, 72, 64),
	Color3.fromRGB(92, 128, 168),
	Color3.fromRGB(226, 206, 160),
	Color3.fromRGB(110, 150, 110),
	Color3.fromRGB(176, 140, 196),
}

local TRIM_COLORS = {
	Color3.fromRGB(28, 84, 56),
	Color3.fromRGB(118, 18, 26),
	Color3.fromRGB(40, 60, 104),
}

-- Voxel exterior dressing: stone plinth, corner timber posts, door frame and porch step, window sills with
-- snow and shutters, eave fascias with stepped icicles, gable boards, ridge cap and a chimney band.
-- Pure trim: CanQuery is off so the night owl's line of sight and delivery checks ignore it, and every piece
-- sits outside the wall planes (or opposite-facing on them) so nothing z-fights.
local function dressHouse(model: Model, origin: CFrame, _wallColor: Color3, rng: Random)
	local trim = TRIM_COLORS[rng:NextInteger(1, #TRIM_COLORS)]
	local timber = Palette.DarkWood
	local stone = Color3.fromRGB(96, 98, 106)
	local solid = { CanQuery = false }
	local deco = { CanCollide = false, CanQuery = false }
	local halfW, halfD = WIDTH / 2, DEPTH / 2

	-- Foundation plinth hugging the outside of the walls (front split around the door).
	piece(
		model,
		origin,
		"Plinth",
		Vector3.new(WIDTH + 1, 1, 0.5),
		CFrame.new(0, 0.5, halfD + 0.25),
		stone,
		Enum.Material.Slate,
		solid
	)
	for _, side in { -1, 1 } do
		piece(
			model,
			origin,
			"Plinth",
			Vector3.new(0.5, 1, DEPTH),
			CFrame.new(side * (halfW + 0.25), 0.5, 0),
			stone,
			Enum.Material.Slate,
			solid
		)
		local segment = (WIDTH - DOOR_WIDTH) / 2 + 0.5
		piece(
			model,
			origin,
			"Plinth",
			Vector3.new(segment, 1, 0.5),
			CFrame.new(side * (DOOR_WIDTH / 2 + segment / 2), 0.5, -halfD - 0.25),
			stone,
			Enum.Material.Slate,
			solid
		)
	end
	piece(
		model,
		origin,
		"PorchStep",
		Vector3.new(DOOR_WIDTH + 1, 0.3, 1.4),
		CFrame.new(0, 0.15, -halfD - 0.7),
		stone,
		Enum.Material.Slate
	)

	-- Corner timber posts, inset so their inner faces hide inside the walls.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			piece(
				model,
				origin,
				"CornerPost",
				Vector3.new(1, WALL, 1),
				CFrame.new(sx * (halfW - 0.3), WALL / 2, sz * (halfD - 0.3)),
				timber,
				Enum.Material.Wood,
				solid
			)
		end
	end

	-- Door frame.
	for _, side in { -1, 1 } do
		piece(
			model,
			origin,
			"DoorFrame",
			Vector3.new(0.4, DOOR_HEIGHT + 0.4, 0.3),
			CFrame.new(side * (DOOR_WIDTH / 2 + 0.2), (DOOR_HEIGHT + 0.4) / 2, -halfD - 0.15),
			timber,
			Enum.Material.Wood,
			deco
		)
	end
	piece(
		model,
		origin,
		"DoorFrame",
		Vector3.new(DOOR_WIDTH + 0.8, 0.4, 0.3),
		CFrame.new(0, DOOR_HEIGHT + 0.2, -halfD - 0.15),
		timber,
		Enum.Material.Wood,
		deco
	)

	-- Window sills (with a snow cap) and shutters, matching the window centres on the front wall.
	for _, side in { -1, 1 } do
		local cx = side * (DOOR_WIDTH / 2 + (WIDTH - DOOR_WIDTH) / 4)
		piece(
			model,
			origin,
			"WindowSill",
			Vector3.new(3.8, 0.3, 0.6),
			CFrame.new(cx, 3.9, -halfD - 0.3),
			timber,
			Enum.Material.Wood,
			deco
		)
		piece(
			model,
			origin,
			"SillSnow",
			Vector3.new(3.6, 0.16, 0.5),
			CFrame.new(cx, 4.12, -halfD - 0.32),
			Palette.Snow,
			Enum.Material.Snow,
			deco
		)
		for _, s in { -1, 1 } do
			piece(
				model,
				origin,
				"Shutter",
				Vector3.new(1.1, 2.8, 0.2),
				CFrame.new(cx + s * 2.3, 5.5, -halfD - 0.1),
				trim,
				Enum.Material.WoodPlanks,
				deco
			)
			piece(
				model,
				origin,
				"ShutterBar",
				Vector3.new(0.9, 0.2, 0.12),
				CFrame.new(cx + s * 2.3, 5.5, -halfD - 0.26),
				timber,
				Enum.Material.Wood,
				deco
			)
		end
	end

	-- Eave fascias along both long sides, with stepped voxel icicles hanging under them.
	local roofEdge = halfW + 1
	for _, side in { -1, 1 } do
		piece(
			model,
			origin,
			"EaveFascia",
			Vector3.new(1.2, 0.5, DEPTH + 2),
			CFrame.new(side * (halfW + 0.6), WALL + 0.15, 0),
			trim,
			Enum.Material.Wood,
			deco
		)
		for z = -halfD + 1, halfD - 1, 2.5 do
			local long = rng:NextNumber() < 0.5
			piece(
				model,
				origin,
				"Icicle",
				Vector3.new(0.4, if long then 1 else 0.6, 0.4),
				CFrame.new(side * (roofEdge - 0.3), WALL - 0.1 - (if long then 0.5 else 0.3), z),
				Palette.Ice,
				Enum.Material.Ice,
				deco
			)
		end
	end

	-- A lit attic vent in each stepped gable (the gable boards themselves come with the roof: VoxelRoof).
	for _, endSide in { -1, 1 } do
		piece(
			model,
			origin,
			"GableVent",
			Vector3.new(1.4, 1.4, 0.2),
			CFrame.new(0, WALL + 2.4, endSide * (halfD + 1.4)),
			Color3.fromRGB(255, 224, 156),
			Enum.Material.Neon,
			deco
		)
	end

	-- Chimney band and snow cap ring (the mouth itself stays clear).
	local chimneyTop = WALL + ROOF + 3
	piece(
		model,
		origin,
		"ChimneyBand",
		Vector3.new(3.8, 0.5, 3.8),
		CFrame.new(CHIMNEY_LOCAL.X, chimneyTop - 0.45, CHIMNEY_LOCAL.Z),
		Color3.fromRGB(70, 72, 78),
		Enum.Material.Slate,
		deco
	)

	-- Mailbox head on the sign post.
	piece(
		model,
		origin,
		"MailboxBox",
		Vector3.new(1.2, 0.9, 1.6),
		CFrame.new(-halfW + 1, 4.45, -halfD - 5),
		trim,
		Enum.Material.Metal,
		deco
	)
	piece(
		model,
		origin,
		"MailboxFlag",
		Vector3.new(0.12, 0.6, 0.4),
		CFrame.new(-halfW + 1.66, 4.7, -halfD - 5),
		Palette.Red,
		Enum.Material.SmoothPlastic,
		deco
	)
end

-- Interior furniture so the bigger house reads as a home: rug, dining table and chairs, bookshelf, kitchen
-- counter, and a mantel with stockings over the fireplace. CanQuery is off on all of it, so the night owl's
-- sight lines and the delivery checks are unchanged (hiding still means staying out of its cone).
local function furnish(model: Model, origin: CFrame)
	local halfW, halfD = WIDTH / 2, DEPTH / 2
	local solid = { CanQuery = false }
	local deco = { CanCollide = false, CanQuery = false }
	piece(
		model,
		origin,
		"Rug",
		Vector3.new(9, 0.06, 6),
		CFrame.new(0, 0.63, -2),
		Palette.DeepRed,
		Enum.Material.Fabric,
		deco
	)
	piece(
		model,
		origin,
		"RugBorder",
		Vector3.new(9.6, 0.05, 6.6),
		CFrame.new(0, 0.62, -2),
		Palette.Gold,
		Enum.Material.Fabric,
		deco
	)
	-- Dining table and two chairs.
	piece(
		model,
		origin,
		"DiningTable",
		Vector3.new(4.5, 0.4, 2.8),
		CFrame.new(4, 3.4, -4),
		Palette.Wood,
		Enum.Material.WoodPlanks,
		solid
	)
	for _, lx in { -1.9, 1.9 } do
		for _, lz in { -1.1, 1.1 } do
			piece(
				model,
				origin,
				"TableLeg",
				Vector3.new(0.35, 2.6, 0.35),
				CFrame.new(4 + lx, 1.9, -4 + lz),
				Palette.DarkWood,
				Enum.Material.Wood,
				solid
			)
		end
	end
	for _, dx in { -3.3, 3.3 } do
		piece(
			model,
			origin,
			"Chair",
			Vector3.new(1.4, 1.8, 1.4),
			CFrame.new(4 + dx, 1.5, -4),
			Palette.DarkWood,
			Enum.Material.Wood,
			solid
		)
		piece(
			model,
			origin,
			"ChairBack",
			Vector3.new(0.25, 2, 1.4),
			CFrame.new(4 + dx + (if dx > 0 then 0.6 else -0.6), 3.4, -4),
			Palette.DarkWood,
			Enum.Material.Wood,
			solid
		)
	end
	-- Bookshelf against the left wall, with a row of coloured books.
	piece(
		model,
		origin,
		"Bookshelf",
		Vector3.new(1.2, 6, 4.5),
		CFrame.new(-halfW + 1.6, 3.6, -5),
		Palette.DarkWood,
		Enum.Material.WoodPlanks,
		solid
	)
	local bookColors = { Palette.Red, Palette.Green, Color3.fromRGB(40, 90, 190), Palette.Gold }
	for shelf = 0, 1 do
		for index = 0, 3 do
			piece(
				model,
				origin,
				"Book",
				Vector3.new(0.3, 1.1, 0.8),
				CFrame.new(-halfW + 2.3, 2.5 + shelf * 2.2, -6.5 + index * 1),
				bookColors[(index + shelf) % #bookColors + 1],
				Enum.Material.SmoothPlastic,
				deco
			)
		end
	end
	-- Kitchen counter along the back wall, between the tree and the fireplace.
	piece(
		model,
		origin,
		"Counter",
		Vector3.new(5, 3, 1.8),
		CFrame.new(0, 2.1, halfD - 2),
		Color3.fromRGB(220, 214, 200),
		Enum.Material.SmoothPlastic,
		solid
	)
	piece(
		model,
		origin,
		"CounterTop",
		Vector3.new(5.3, 0.3, 2),
		CFrame.new(0, 3.75, halfD - 2),
		Palette.DarkWood,
		Enum.Material.WoodPlanks,
		deco
	)
	-- Mantel with three stockings over the fireplace.
	piece(
		model,
		origin,
		"Mantel",
		Vector3.new(5.2, 0.35, 1.9),
		CFrame.new(CHIMNEY_LOCAL.X, 4.2, halfD - 1.65),
		Palette.DarkWood,
		Enum.Material.Wood,
		deco
	)
	for index = -1, 1 do
		piece(
			model,
			origin,
			"Stocking",
			Vector3.new(0.6, 1.1, 0.3),
			CFrame.new(CHIMNEY_LOCAL.X + index * 1.5, 3.4, halfD - 2.7),
			if index == 0 then Palette.Green else Palette.Red,
			Enum.Material.Fabric,
			deco
		)
	end
end

-- The chimney route: a ladder up the chimney-side wall to the roof, a "Slide Down" prompt on the chimney mouth
-- that drops you into the fireplace, and a "Climb Up" prompt on the fireplace that puts you back on the roof.
function HouseService._chimneyRoute(
	self: HouseService,
	house: House,
	model: Model,
	mouth: BasePart,
	hearth: BasePart
)
	local origin = house.origin
	local ladder = BuildUtil.Static(
		model,
		"RoofLadder",
		Vector3.new(2, WALL + 1.5, 2),
		origin * CFrame.new(WIDTH / 2 + 1.6, (WALL + 1.5) / 2, CHIMNEY_LOCAL.Z),
		Palette.DarkWood,
		Enum.Material.Wood,
		{ ClassName = "TrussPart" }
	)
	ladder:SetAttribute("Placeholder", true)
	local run = self.run
	local function canUse(player: Player): boolean
		return not run.ended and RunUtil.GetRunForPlayer(player) == run and RunUtil.IsUp(run, player)
	end
	local down =
		BuildUtil.Prompt(mouth, "Slide Down Chimney", "Chimney", 0.6, Enum.KeyCode.F, CHIMNEY_PROMPT_RANGE)
	down.Name = "ChimneyPrompt"
	down.RequiresLineOfSight = false
	down.Triggered:Connect(function(player: Player)
		local character = player.Character
		if not canUse(player) or not character then
			return
		end
		-- Land on the hearth facing into the room, in a puff of soot.
		character:PivotTo(origin * CFrame.new(CHIMNEY_LOCAL.X, 3.2, DEPTH / 2 - 4.5))
		RunUtil.Fx(run, { kind = "Poof", position = mouth.Position })
		RunUtil.Fx(run, { kind = "Poof", position = hearth.Position })
		RunUtil.ToastTo(player, "Down the chimney! Sneak the present under the tree.", "Info")
	end)
	local up = BuildUtil.Prompt(hearth, "Climb Up Chimney", "Fireplace", 0.8, Enum.KeyCode.F, 8)
	up.Name = "ChimneyClimbPrompt"
	up.Triggered:Connect(function(player: Player)
		local character = player.Character
		if not canUse(player) or not character then
			return
		end
		-- Back out on the roof beside the chimney (roof surface height at that X, plus standing height).
		local x = CHIMNEY_LOCAL.X - 2.8
		local roofY = VoxelRoof.SurfaceY(roofOptions(Palette.Snow, nil), x)
		character:PivotTo(origin * CFrame.new(x, roofY + 3, CHIMNEY_LOCAL.Z))
		RunUtil.Fx(run, { kind = "Poof", position = mouth.Position })
	end)
end

function HouseService._build(self: HouseService, house: House): Model
	local origin = house.origin
	local model = BuildUtil.Model(`House_{house.family}`)
	model:SetAttribute("House", true)
	model:SetAttribute("HouseId", house.id)
	local rng = Random.new(self.run.seed + math.floor(origin.Position.Z))
	local wallColor = WALL_COLORS[rng:NextInteger(1, #WALL_COLORS)]

	piece(
		model,
		origin,
		"Floor",
		Vector3.new(WIDTH, 0.6, DEPTH),
		CFrame.new(0, 0.3, 0),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	piece(
		model,
		origin,
		"Ceiling",
		Vector3.new(WIDTH, 0.4, DEPTH),
		CFrame.new(0, WALL + 0.2, 0),
		Palette.Snow,
		Enum.Material.SmoothPlastic
	)
	piece(
		model,
		origin,
		"WallBack",
		Vector3.new(WIDTH, WALL, 1),
		CFrame.new(0, WALL / 2, DEPTH / 2 - 0.5),
		wallColor,
		Enum.Material.WoodPlanks
	)
	for _, side in { -1, 1 } do
		piece(
			model,
			origin,
			"WallSide",
			Vector3.new(1, WALL, DEPTH),
			CFrame.new(side * (WIDTH / 2 - 0.5), WALL / 2, 0),
			wallColor,
			Enum.Material.WoodPlanks
		)
		-- Front wall halves either side of the door, each with a lit window.
		local segment = (WIDTH - DOOR_WIDTH) / 2
		local cx = side * (DOOR_WIDTH / 2 + segment / 2)
		piece(
			model,
			origin,
			"WallFront",
			Vector3.new(segment, WALL, 1),
			CFrame.new(cx, WALL / 2, -DEPTH / 2 + 0.5),
			wallColor,
			Enum.Material.WoodPlanks
		)
		local window = piece(
			model,
			origin,
			"Window",
			Vector3.new(3, 2.6, 0.25),
			CFrame.new(cx, 5.5, -DEPTH / 2 - 0.05),
			Color3.fromRGB(255, 224, 156),
			Enum.Material.Glass,
			{ CanCollide = false, Transparency = 0.45 }
		)
		table.insert(house.lights, window)
		for _, frameSpec in
			{
				{ size = Vector3.new(3.4, 0.24, 0.35), offset = Vector3.new(cx, 6.8, -DEPTH / 2 - 0.1) },
				{ size = Vector3.new(3.4, 0.24, 0.35), offset = Vector3.new(cx, 4.2, -DEPTH / 2 - 0.1) },
				{
					size = Vector3.new(0.24, 2.8, 0.35),
					offset = Vector3.new(cx - 1.58, 5.5, -DEPTH / 2 - 0.1),
				},
				{
					size = Vector3.new(0.24, 2.8, 0.35),
					offset = Vector3.new(cx + 1.58, 5.5, -DEPTH / 2 - 0.1),
				},
				{ size = Vector3.new(3, 0.14, 0.32), offset = Vector3.new(cx, 5.5, -DEPTH / 2 - 0.1) },
				{ size = Vector3.new(0.14, 2.6, 0.32), offset = Vector3.new(cx, 5.5, -DEPTH / 2 - 0.1) },
			}
		do
			piece(
				model,
				origin,
				"WindowFrame",
				frameSpec.size,
				CFrame.new(frameSpec.offset),
				Palette.DarkWood,
				Enum.Material.Wood,
				{ CanCollide = false }
			)
		end
	end
	piece(
		model,
		origin,
		"Lintel",
		Vector3.new(DOOR_WIDTH, WALL - DOOR_HEIGHT, 1),
		CFrame.new(0, DOOR_HEIGHT + (WALL - DOOR_HEIGHT) / 2, -DEPTH / 2 + 0.5),
		wallColor,
		Enum.Material.WoodPlanks
	)
	piece(
		model,
		origin,
		"Doormat",
		Vector3.new(4, 0.1, 2.4),
		CFrame.new(0, 0.05, -DEPTH / 2 - 1.6),
		Palette.Red,
		Enum.Material.Fabric,
		{ CanCollide = false }
	)
	local wreath = piece(
		model,
		origin,
		"Wreath",
		Vector3.new(0.4, 2, 2),
		CFrame.new(0, DOOR_HEIGHT + 1.2, -DEPTH / 2 - 0.1) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Pine,
		Enum.Material.Grass,
		{ Shape = Enum.PartType.Cylinder, CanCollide = false }
	)
	wreath.CastShadow = false

	-- Pitched roof, ridge front to back: solid stepped shingle courses with snow on every step and stepped
	-- wall-toned gables (VoxelRoof). Its colour comes from its own Random so the house's other rolls are unchanged.
	local roofRng = Random.new(self.run.seed * 3 + math.floor(origin.Position.Z) + 1)
	VoxelRoof.Build(model, origin, roofOptions(ROOF_COLORS[roofRng:NextInteger(1, #ROOF_COLORS)], wallColor))
	local chimneyHeight = ROOF + 3
	piece(
		model,
		origin,
		"Chimney",
		Vector3.new(3.2, chimneyHeight, 3.2),
		CFrame.new(CHIMNEY_LOCAL.X, WALL + chimneyHeight / 2, CHIMNEY_LOCAL.Z),
		Palette.Stone,
		Enum.Material.Brick
	)
	local smoke = piece(
		model,
		origin,
		"ChimneyMouth",
		Vector3.new(2.4, 0.2, 2.4),
		CFrame.new(CHIMNEY_LOCAL.X, WALL + chimneyHeight + 0.05, CHIMNEY_LOCAL.Z),
		Palette.Coal,
		Enum.Material.Slate,
		{ CanCollide = false }
	)
	smoke:SetAttribute("ChimneyMouth", true)

	-- Fireplace under the chimney.
	local hearth = piece(
		model,
		origin,
		"Fireplace",
		Vector3.new(4, 3.4, 1.4),
		CFrame.new(CHIMNEY_LOCAL.X, 2.3, DEPTH / 2 - 1.5),
		Palette.Stone,
		Enum.Material.Brick
	)
	local fire = piece(
		model,
		origin,
		"Fire",
		Vector3.new(2.2, 1.2, 0.4),
		CFrame.new(CHIMNEY_LOCAL.X, 1.4, DEPTH / 2 - 2.3),
		Color3.fromRGB(255, 140, 60),
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	table.insert(house.lights, fire)
	BuildUtil.PointLight(hearth, Palette.Warm, 1.2, 18)
	self:_chimneyRoute(house, model, smoke, hearth)
	furnish(model, origin)

	-- The tree, with a glowing rug marking where presents go.
	local tree = TREE_LOCAL
	piece(
		model,
		origin,
		"TreeRug",
		Vector3.new(0.12, HouseConfig.TreeRadius * 2, HouseConfig.TreeRadius * 2),
		CFrame.new(tree.X, 0.62, tree.Z) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Gold,
		Enum.Material.Neon,
		{ Shape = Enum.PartType.Cylinder, CanCollide = false, Transparency = 0.55 }
	)
	piece(
		model,
		origin,
		"TreeTrunk",
		Vector3.new(0.8, 1.6, 0.8),
		CFrame.new(tree.X, 1.4, tree.Z),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	local y = 2.2
	for tier = 1, 3 do
		local width = 5.2 - tier * 1.3
		piece(
			model,
			origin,
			"TreeTier",
			Vector3.new(width, 2, width),
			CFrame.new(tree.X, y + 1, tree.Z) * CFrame.Angles(0, tier * math.pi / 4, 0),
			Palette.Pine,
			Enum.Material.Grass
		)
		y += 1.6
	end
	local star = piece(
		model,
		origin,
		"TreeStar",
		Vector3.new(0.8, 0.8, 0.8),
		CFrame.new(tree.X, y + 0.8, tree.Z),
		Palette.Gold,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	table.insert(house.lights, star)

	-- Armchair for the night owl.
	piece(
		model,
		origin,
		"Armchair",
		Vector3.new(3, 1.6, 3),
		CFrame.new(WATCHER_LOCAL.X, 1.4, WATCHER_LOCAL.Z + 0.6),
		Palette.DeepRed,
		Enum.Material.Fabric
	)

	-- Sign out front with the family name and wish list.
	local post = piece(
		model,
		origin,
		"Mailbox",
		Vector3.new(0.5, 4, 0.5),
		CFrame.new(-WIDTH / 2 + 1, 2, -DEPTH / 2 - 5),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	local gui = BuildUtil.Billboard(post, "", 9, Palette.Gold, 260)
	gui.Size = UDim2.fromOffset(260, 56)
	house.label = gui:FindFirstChild("Text") :: TextLabel?

	dressHouse(model, origin, wallColor, rng)

	if not house.asleep then
		local watcher = NpcBuilder.Build({
			name = "NightOwl",
			scale = 0.8,
			skin = Palette.Skin,
			shirt = Color3.fromRGB(80, 110, 190),
			pants = Color3.fromRGB(60, 60, 80),
			hat = "Beanie",
			hatColor = Palette.Red,
			humanoid = false,
			displayName = "Night Owl",
		}, origin * CFrame.new(WATCHER_LOCAL))
		watcher.Parent = model
		house.watcher = watcher
		local head = watcher:FindFirstChild("Head")
		house.watcherHead = if head and head:IsA("BasePart") then head else nil
		if house.watcherHead then
			local owlGui = BuildUtil.Billboard(house.watcherHead :: BasePart, "", 2.4, Palette.White, 120)
			owlGui.Size = UDim2.fromOffset(80, 40)
			house.watcherLabel = owlGui:FindFirstChild("Text") :: TextLabel?
		end
		house.facing = flat(origin:VectorToWorldSpace(WATCHER_LOOK_LOCAL - WATCHER_LOCAL))
	end
	return model
end

function HouseService._spawn(self: HouseService, feature: any): Instance?
	local house = self.houses[feature.id]
	if not house then
		return nil
	end
	local model = self:_build(house)
	model.Parent = self.run.world:GetFeatureFolder()
	house.model = model
	self:_refresh(house)
	return model
end

function HouseService._refresh(_self: HouseService, house: House)
	local label = house.label
	if label then
		if house.caught then
			label.Text = `The {house.family} — spoiled tonight`
			label.TextColor3 = Palette.Flare
		elseif house.delivered >= house.wants then
			label.Text = `The {house.family} — all delivered!`
			label.TextColor3 = Color3.fromRGB(120, 230, 140)
		else
			label.Text = `The {house.family} — wants {house.wants - house.delivered} present(s)`
		end
	end
	if house.caught then
		for _, light in house.lights do
			if light.Parent then
				light.Color = Color3.fromRGB(255, 240, 220)
			end
		end
	end
end

function HouseService.IsOpen(_self: HouseService, house: House): boolean
	return not house.caught and house.delivered < house.wants
end

-- The open house whose chimney is closest to a ray (Present Cannon lock-on), within `maxOffset` of the line.
function HouseService.FindChimneyNear(
	self: HouseService,
	origin: Vector3,
	direction: Vector3,
	range: number,
	maxOffset: number
): House?
	local best: House? = nil
	local bestOffset = maxOffset
	for _, house in self.order do
		if self:IsOpen(house) then
			local toChimney = house.chimneyTop - origin
			local along = toChimney:Dot(direction)
			if along > 0 and toChimney.Magnitude <= range then
				local offset = (toChimney - direction * along).Magnitude
				if offset <= bestOffset then
					best = house
					bestOffset = offset
				end
			end
		end
	end
	return best
end

local function deliverer(item: BasePart): Player?
	local userId = item:GetAttribute("LastHeldBy")
	if type(userId) ~= "number" then
		return nil
	end
	for _, player in game:GetService("Players"):GetPlayers() do
		if player.UserId == userId then
			return player
		end
	end
	return nil
end

-- Credits a delivery. `method` is "Tree" (sneaked in), "Chimney" (thrown) or "Cannon".
function HouseService.Deliver(
	self: HouseService,
	house: House,
	item: BasePart?,
	method: string,
	by: Player?,
	carriedValue: number?
): boolean
	local run = self.run
	if run.ended or not self:IsOpen(house) then
		return false
	end
	local value = carriedValue or ExpressConfig.Items.Present.Deliver or 45
	if item then
		local raw = item:GetAttribute("DeliverValue")
		value = if type(raw) == "number" then raw else value
		by = by or deliverer(item)
		item:Destroy()
	end
	house.delivered += 1
	run.presentsDelivered += 1
	local bonus = math.max(1, RunUtil.CrewPerk(run, "DeliveryBonus", "max"))
	local sneak = if method == "Tree" then HouseConfig.SneakBonus else 1
	local payout = RunUtil.Payout(run, value * bonus * sneak)
	RunUtil.AddBucks(run, payout)
	local state = if by then run.players[by] else nil
	if state then
		state.deliveries += 1
	end
	local how = if method == "Tree"
		then "under the tree"
		elseif method == "Cannon" then "by cannon"
		else "down the chimney"
	RunUtil.Toast(run, `Delivered to the {house.family} {how}! +{payout} JB`, "Good")
	RunUtil.Fx(run, {
		kind = "Delivered",
		position = if method == "Tree" then house.treeBase else house.chimneyTop,
		amount = payout,
		method = method,
	})
	if house.delivered >= house.wants then
		run.housesCompleted += 1
		RunUtil.AddOrnaments(run, HouseConfig.CompleteOrnaments)
		RunUtil.Toast(
			run,
			`The {house.family}' wish list is complete! +{HouseConfig.CompleteOrnaments} Ornaments`,
			"Good"
		)
	end
	self:_refresh(house)
	return true
end

function HouseService.Catch(self: HouseService, house: House, player: Player)
	local run = self.run
	if house.caught then
		return
	end
	house.caught = true
	run.housesSpoiled += 1
	table.clear(house.notice)
	player:SetAttribute("Noticed", nil)
	if house.watcherLabel then
		house.watcherLabel.Text = "!!"
		house.watcherLabel.TextColor3 = Palette.Flare
	end
	-- Real consequences: the family snatches back any present the intruder is carrying, and the crew pays a fine.
	local confiscated = 0
	for _, item in run.itemsFolder:GetChildren() do
		if
			item:IsA("BasePart")
			and item:GetAttribute("HeldBy") == player.UserId
			and item:GetAttribute("DeliverValue") ~= nil
		then
			item:Destroy()
			confiscated += 1
		end
	end
	local fine = math.min(run.jingleBucks, HouseConfig.CaughtFine or CAUGHT_FINE_DEFAULT)
	if fine > 0 then
		RunUtil.SpendBucks(run, fine)
	end
	local penalties = `-{fine} JB fine`
	if confiscated > 0 then
		penalties ..= `, {confiscated} present(s) taken back`
	end
	RunUtil.Toast(
		run,
		`The {house.family}' night owl spotted {player.DisplayName}! House spoiled ({penalties}). RUN!`,
		"Danger"
	)
	RunUtil.Fx(run, { kind = "Caught", position = house.interiorCFrame.Position, player = player })
	self:_refresh(house)
	-- Alarm: every window and the fire flash red.
	for _, light in house.lights do
		if light.Parent then
			light.Color = Palette.Flare
		end
	end
	-- The commotion draws monsters to the house, a few seconds later and outside, so a caught player can run.
	-- (Playtest 1: the woken resident used to turn into a monster right in the room, which read as "hitting an
	-- inhabitant kills you instantly". The resident now just stays up, shouting.)
	if run.enemies then
		local origin = house.origin.Position
		task.delay(HouseConfig.CaughtAmbushDelay or 3, function()
			if run.ended or not run.enemies then
				return
			end
			for index = 1, HouseConfig.CaughtAmbush do
				local angle = index / HouseConfig.CaughtAmbush * math.pi * 2
				local at = origin + Vector3.new(math.cos(angle) * 30, 0, math.sin(angle) * 30)
				run.enemies:Spawn("ElfZombie", CFrame.new(at), { forced = true })
			end
		end)
	end
end

function HouseService._stepWatcher(self: HouseService, house: House, dt: number)
	local watcher = house.watcher
	local head = house.watcherHead
	if not watcher or not head or house.caught then
		return
	end
	local cycle = (self.clock + house.phaseOffset) % (AWAKE_SECONDS + DOZE_SECONDS)
	local dozing = cycle >= AWAKE_SECONDS
	house.dozing = dozing
	local base = flat(house.origin:VectorToWorldSpace(WATCHER_LOOK_LOCAL - WATCHER_LOCAL))
	if not dozing then
		local sweep = math.rad(HouseConfig.SweepDegrees / 2)
			* math.sin(self.clock * 2 * math.pi / HouseConfig.SweepPeriod + house.phaseOffset)
		house.facing = (CFrame.fromAxisAngle(Vector3.yAxis, sweep) :: CFrame):VectorToWorldSpace(base)
	end
	local pivot = watcher:GetPivot().Position
	watcher:PivotTo(CFrame.lookAt(pivot, pivot + house.facing))

	local strongest = 0
	local range = HouseConfig.WatcherRange
	local halfFov = math.rad(HouseConfig.WatcherFovDegrees / 2)
	local eye = head.Position
	for player in self.run.players do
		local previous = house.notice[player] or 0
		local seen = false
		if not dozing and RunUtil.IsUp(self.run, player) then
			local root = RunUtil.GetRoot(player)
			if
				root
				and RunUtil.DistanceToBox(root.Position, house.interiorCFrame, house.interiorSize) <= 0.5
			then
				local offset = root.Position - eye
				local distance = offset.Magnitude
				if distance <= range then
					local angle = math.acos(math.clamp(flat(offset):Dot(house.facing), -1, 1))
					if angle <= halfFov then
						local params = RaycastParams.new()
						params.FilterType = Enum.RaycastFilterType.Exclude
						local ignore: { Instance } = { watcher, self.run.itemsFolder }
						for other in self.run.players do
							if other.Character then
								table.insert(ignore, other.Character)
							end
						end
						params.FilterDescendantsInstances = ignore
						seen = workspace:Raycast(eye, offset, params) == nil
					end
				end
			end
		end
		local value = previous
		if seen then
			local state = self.run.players[player]
			local stealth = if state then math.max(0.1, state.perks.StealthBonus) else 1
			local crouched = if player:GetAttribute("Crouching") == true then 2 else 1
			value += dt / (HouseConfig.NoticeSeconds * stealth * crouched)
		else
			value -= dt * HouseConfig.NoticeDecayPerSecond
		end
		value = math.clamp(value, 0, 1)
		if value ~= previous then
			if value > 0 then
				house.notice[player] = value
			else
				house.notice[player] = nil
			end
			player:SetAttribute("Noticed", if value > 0 then math.floor(value * 100) / 100 else nil)
		end
		if value >= 1 then
			self:Catch(house, player)
			return
		end
		strongest = math.max(strongest, value)
	end
	local label = house.watcherLabel
	if label then
		label.Text = if dozing then "Zzz" elseif strongest > 0.5 then "!" elseif strongest > 0 then "?" else ""
		label.TextColor3 = if strongest > 0.5 then Palette.Flare else Palette.White
	end
end

function HouseService._stepDeliveries(self: HouseService, house: House)
	if not self:IsOpen(house) or not house.model then
		return
	end
	local catchRadius = HouseConfig.ChimneyCatchRadius
	local treeRadius = HouseConfig.TreeRadius
	for _, child in self.run.itemsFolder:GetChildren() do
		if not self:IsOpen(house) then
			return
		end
		if child:IsA("BasePart") and child:GetAttribute("DeliverValue") ~= nil then
			local position = child.Position
			local toChimney = position - house.chimneyTop
			local horizontal = Vector3.new(toChimney.X, 0, toChimney.Z).Magnitude
			if
				horizontal <= catchRadius
				and toChimney.Y >= -1.5
				and toChimney.Y <= HouseConfig.ChimneyCatchHeight
				and child:GetAttribute("HeldBy") == 0
			then
				self:Deliver(house, child, "Chimney", nil)
			else
				local toTree = position - house.treeBase
				if
					Vector3.new(toTree.X, 0, toTree.Z).Magnitude <= treeRadius
					and toTree.Y <= 4
					and child:GetAttribute("HeldBy") == 0
				then
					self:Deliver(house, child, "Tree", nil)
				end
			end
		end
	end
end

-- Every frame: deliveries must catch fast throws. Watchers think every frame too (cheap: few houses live).
function HouseService.Step(self: HouseService, dt: number)
	if self.run.ended then
		return
	end
	self.clock += dt
	for _, house in self.order do
		if house.model then
			self:_stepDeliveries(house)
			self:_stepWatcher(house, dt)
		end
	end
end

function HouseService.Destroy(self: HouseService)
	for player in self.run.players do
		if player.Parent then
			player:SetAttribute("Noticed", nil)
		end
	end
	table.clear(self.houses)
	table.clear(self.order)
end

return HouseService
