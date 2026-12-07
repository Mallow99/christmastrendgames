--!strict
-- Builds North Pole Express cars from placeholder parts.
--
-- Contract for every car model (so the art pass can replace geometry without code changes):
--   * PrimaryPart `Chassis` is the only anchored part; every other part is unanchored, massless and welded to it,
--     so TrainController moves the whole car with one CFrame write.
--   * Local +Z is the front of the car. The chassis centre sits `Train.RootHeight` above the ground.
--   * Attributes: CarType, Length, Seats, MaxHealth, Health.
--   * Attachments on the chassis: `PassengerSeat<N>` (floor point + facing for each passenger slot),
--     `BoardPoint` (where leaping enemies land), `TurretMount` (armored flatbed only),
--     `FurnaceMouth` / controls live on the locomotive as named parts.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local MeshLoader = require(script.Parent.Parent.Gameplay.MeshLoader)

MeshLoader.Preload() -- background fetch of any uploaded car meshes (no-op while AssetIds.Meshes are 0)

local SLEIGH = ExpressConfig.Vehicle.Kind == "Sleigh"

-- The uploaded body for a car type in the current vehicle theme (the lead car becomes Santa's sleigh).
local function meshKey(carType: string): string
	if SLEIGH and carType == "Locomotive" then
		return "SantaSleigh"
	end
	return if SLEIGH then "Sleigh_" .. carType else carType
end

local Palette = BuildUtil.Palette

local TrainBuilder = {}

local FLOOR = 0.5 -- floor top above the chassis centre
local WALL_HEIGHT = 7.6
local LOCOMOTIVE_CAB_FRONT = -4
local CAR_WIDTH = 10 -- design width; the built car is CAR_WIDTH * SCALE_X wide

-- Every car is authored in "design" coordinates (10 wide, ExpressConfig.Cars[...].Length long) and stretched on
-- the way out: SCALE_X across, SCALE_Z along the line, heights untouched, so floors still meet the 3.9-stud
-- platforms and the wheels stay on the rails. ExpressConfig lengths stay the design numbers; the built car's
-- Length attribute, GetLength and GetHullSize report the real (scaled) size.
local SCALE_X = 1.4
local SCALE_Z = 1.3
TrainBuilder.Scale = table.freeze({ X = SCALE_X, Z = SCALE_Z })

local function stretch(v: Vector3): Vector3
	return Vector3.new(v.X * SCALE_X, v.Y, v.Z * SCALE_Z)
end

local function scaleOffset(offset: CFrame, keepX: boolean?): CFrame
	local p = offset.Position
	return CFrame.new(if keepX then p.X else p.X * SCALE_X, p.Y, p.Z * SCALE_Z) * offset.Rotation
end

-- Size along each of the part's own axes, stretched by how much that axis points across / along the car.
local function scaleSize(size: Vector3, offset: CFrame, shape: Enum.PartType?): Vector3
	if shape == Enum.PartType.Ball then
		return size
	end
	local fx = stretch(offset.RightVector).Magnitude
	local fy = stretch(offset.UpVector).Magnitude
	local fz = stretch(offset.LookVector).Magnitude
	if shape == Enum.PartType.Cylinder then
		-- Keep the cross-section round: grow it by the mean of the two cross factors.
		local cross = math.sqrt(fy * fz)
		return Vector3.new(size.X * fx, size.Y * cross, size.Z * cross)
	end
	return Vector3.new(size.X * fx, size.Y * fy, size.Z * fz)
end

-- BuildUtil.Child in design coordinates. `options.KeepX` keeps the X position and size as authored (wheels and
-- running gear that must stay over the rails).
local function Child(
	root: BasePart,
	parent: Instance,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	local opts: { [string]: any } = options or {}
	if opts.KeepX then
		local clean = table.clone(opts)
		clean.KeepX = nil
		return BuildUtil.Child(root, parent, name, size, scaleOffset(offset, true), color, material, clean)
	end
	return BuildUtil.Child(
		root,
		parent,
		name,
		scaleSize(size, offset, opts.Shape),
		scaleOffset(offset),
		color,
		material,
		opts
	)
end

local function seat(root: BasePart, index: number, offset: CFrame)
	local attachment = Instance.new("Attachment")
	attachment.Name = `PassengerSeat{index}`
	attachment.CFrame = scaleOffset(offset)
	attachment.Parent = root
end

local function attachmentAt(root: BasePart, name: string, offset: CFrame)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = scaleOffset(offset)
	attachment.Parent = root
	return attachment
end

-- Sleigh mode: two long runners in the trail's grooves (Track.RailGauge apart) spanning the car's wheel stations,
-- curling up at the front, held up to the floor by gold struts.
local function runners(root: BasePart, model: Model, zs: { number }, radius: number)
	local trim = { CanCollide = false, CanQuery = false, KeepX = true }
	local railX = ExpressConfig.Track.RailGauge / 2
	local zMin, zMax = math.huge, -math.huge
	for _, z in zs do
		zMin, zMax = math.min(zMin, z), math.max(zMax, z)
	end
	zMin -= radius * 1.4
	zMax += radius * 1.4
	local runnerY = -ExpressConfig.Train.RootHeight + 0.55 -- rides just on the packed trail
	for _, side in { -1, 1 } do
		local x = side * railX
		Child(
			root,
			model,
			"Runner",
			Vector3.new(0.5, 0.35, zMax - zMin),
			CFrame.new(x, runnerY, (zMin + zMax) / 2),
			Palette.Black,
			Enum.Material.Metal,
			trim
		)
		-- Front curl: three short blocks stepping up and back.
		for step = 1, 3 do
			Child(
				root,
				model,
				"RunnerCurl",
				Vector3.new(0.5, 0.35, 1.2),
				CFrame.new(x, runnerY + step * 0.55, zMax + 0.5 - (step - 1) * 0.35)
					* CFrame.Angles(math.rad(-35 * step), 0, 0),
				Palette.Black,
				Enum.Material.Metal,
				trim
			)
		end
		for _, z in zs do
			Child(
				root,
				model,
				"RunnerStrut",
				Vector3.new(0.3, -0.5 - runnerY, 0.3),
				CFrame.new(x, (runnerY - 0.5) / 2, z),
				Palette.Gold,
				Enum.Material.Metal,
				trim
			)
		end
	end
end

local function wheels(root: BasePart, model: Model, zs: { number }, radius: number)
	if SLEIGH then
		runners(root, model, zs, radius)
		return
	end
	-- Wheels sit on the rail heads (KeepX: the gauge does not stretch with the body).
	local trim = { CanCollide = false, CanQuery = false, KeepX = true }
	local railX = ExpressConfig.Track.RailGauge / 2
	for _, z in zs do
		for _, side in { -1, 1 } do
			local wheelY = -ExpressConfig.Train.RootHeight + ExpressConfig.Track.RailTopY + radius - 0.5
			Child(
				root,
				model,
				"Wheel",
				Vector3.new(0.8, radius * 2, radius * 2),
				CFrame.new(side * railX, wheelY, z),
				Palette.Iron,
				Enum.Material.Metal,
				{ Shape = Enum.PartType.Cylinder, CanCollide = false, KeepX = true }
			)
			-- Voxel wheel centre (square red hub on the outer face) and an iron axlebox outboard of it.
			Child(
				root,
				model,
				"WheelHub",
				Vector3.new(0.2, radius * 1.1, radius * 1.1),
				CFrame.new(side * (railX + 0.5), wheelY, z),
				Palette.Red,
				Enum.Material.SmoothPlastic,
				trim
			)
			Child(
				root,
				model,
				"Axlebox",
				Vector3.new(0.4, 0.6, 0.8),
				CFrame.new(side * (railX + 0.8), wheelY, z),
				Palette.Brass,
				Enum.Material.Metal,
				trim
			)
		end
	end
end

local function gangways(root: BasePart, model: Model, length: number)
	for _, side in { -1, 1 } do
		Child(
			root,
			model,
			"Gangway",
			Vector3.new(4, 0.4, 0.7),
			CFrame.new(0, FLOOR - 0.2, side * (length / 2 + 0.35)),
			Palette.Iron,
			Enum.Material.DiamondPlate
		)
	end
end

-- A side wall with a row of windows. Windows are named `Window<N>` so shutters can be welded over them.
local function sideWall(
	root: BasePart,
	model: Model,
	x: number,
	zFrom: number,
	zTo: number,
	color: Color3,
	windowCount: number,
	windowPrefix: string
)
	local length = zTo - zFrom
	local midZ = (zFrom + zTo) / 2
	local lowerHeight = 2.6
	local glassHeight = 2.2
	local upperHeight = WALL_HEIGHT - lowerHeight - glassHeight
	Child(
		root,
		model,
		"WallLower",
		Vector3.new(0.5, lowerHeight, length),
		CFrame.new(x, FLOOR + lowerHeight / 2, midZ),
		color,
		Enum.Material.Wood
	)
	Child(
		root,
		model,
		"WallUpper",
		Vector3.new(0.5, upperHeight, length),
		CFrame.new(x, FLOOR + lowerHeight + glassHeight + upperHeight / 2, midZ),
		color,
		Enum.Material.Wood
	)
	-- Pillars between windows, glass in the gaps.
	local slot = length / windowCount
	for index = 0, windowCount do
		local z = zFrom + index * slot
		Child(
			root,
			model,
			"Pillar",
			Vector3.new(0.55, glassHeight, 0.6),
			CFrame.new(x, FLOOR + lowerHeight + glassHeight / 2, math.clamp(z, zFrom + 0.3, zTo - 0.3)),
			Palette.Gold,
			Enum.Material.Metal
		)
		if index < windowCount then
			local window = Child(
				root,
				model,
				`{windowPrefix}{index + 1}`,
				Vector3.new(0.2, glassHeight, slot - 0.6),
				CFrame.new(x, FLOOR + lowerHeight + glassHeight / 2, z + slot / 2),
				Palette.Ice,
				Enum.Material.Glass,
				{ Transparency = 0.55 }
			)
			window:SetAttribute("Window", true)
		end
	end
end

-- An end wall with a centred doorway (6.6 studs vertical x 4.6 studs wide so avatars never snag).
local function endWall(root: BasePart, model: Model, z: number, color: Color3)
	local doorWidth = 4.6
	local sideWidth = (CAR_WIDTH - doorWidth) / 2
	for _, side in { -1, 1 } do
		Child(
			root,
			model,
			"EndWall",
			Vector3.new(sideWidth, WALL_HEIGHT, 0.5),
			CFrame.new(side * (doorWidth / 2 + sideWidth / 2), FLOOR + WALL_HEIGHT / 2, z),
			color,
			Enum.Material.Wood
		)
	end
	Child(
		root,
		model,
		"DoorHeader",
		Vector3.new(doorWidth, 1.0, 0.5),
		CFrame.new(0, FLOOR + WALL_HEIGHT - 0.5, z),
		color,
		Enum.Material.Wood
	)
end

local function roof(root: BasePart, model: Model, zFrom: number, zTo: number, color: Color3)
	local length = zTo - zFrom
	local midZ = (zFrom + zTo) / 2
	Child(
		root,
		model,
		"Roof",
		Vector3.new(CAR_WIDTH + 1, 0.5, length + 0.6),
		CFrame.new(0, FLOOR + WALL_HEIGHT + 0.25, midZ),
		color,
		Enum.Material.SmoothPlastic
	)
	Child(
		root,
		model,
		"RoofSnow",
		Vector3.new(CAR_WIDTH - 1, 0.35, length - 1),
		CFrame.new(0, FLOOR + WALL_HEIGHT + 0.6, midZ),
		Palette.Snow,
		Enum.Material.Snow,
		{ CanCollide = false }
	)
end

local function interiorLamp(root: BasePart, model: Model, z: number)
	local lamp = Child(
		root,
		model,
		"Lamp",
		Vector3.new(1, 0.4, 1),
		CFrame.new(0, FLOOR + WALL_HEIGHT - 0.3, z),
		Palette.Warm,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	BuildUtil.PointLight(lamp, Palette.Warm, 1.2, 16)
end

local function bench(root: BasePart, model: Model, x: number, z: number, length: number)
	Child(
		root,
		model,
		"Bench",
		Vector3.new(1.6, 1.2, length),
		CFrame.new(x, FLOOR + 0.6, z),
		Palette.DeepRed,
		Enum.Material.Fabric
	)
end

local function chassis(carType: string, cf: CFrame, color: Color3): (Model, BasePart)
	local def = ExpressConfig.Cars[carType]
	local model = BuildUtil.Model(carType)
	local root = BuildUtil.Part({
		Name = "Chassis",
		Size = Vector3.new(CAR_WIDTH * SCALE_X, 1, def.Length * SCALE_Z),
		CFrame = cf,
		Color = color,
		Material = Enum.Material.DiamondPlate,
		Anchored = true,
		Parent = model,
	})
	model.PrimaryPart = root
	model:SetAttribute("CarType", carType)
	model:SetAttribute("Length", def.Length * SCALE_Z)
	model:SetAttribute("Seats", def.Seats)
	model:SetAttribute("MaxHealth", def.MaxHealth)
	model:SetAttribute("Health", def.MaxHealth)
	model:SetAttribute("ExpressCar", true)
	attachmentAt(root, "BoardPoint", CFrame.new(0, FLOOR, 0))
	return model, root
end

local function buildLocomotive(cf: CFrame): Model
	local model, root = chassis("Locomotive", cf, Palette.Iron)
	local half = ExpressConfig.Cars.Locomotive.Length / 2
	wheels(root, model, { 9, 4, -1, -7, -11 }, 1.4)
	gangways(root, model, half * 2)

	-- Boiler runs along +Z: cylinders are X-axis aligned, so turn them a quarter.
	local alongZ = CFrame.Angles(0, math.pi / 2, 0)
	Child(
		root,
		model,
		"Boiler",
		Vector3.new(16, 6, 6),
		CFrame.new(0, FLOOR + 3.2, 4) * alongZ,
		Palette.Black,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder }
	)
	for _, z in { -1, 4, 9 } do
		Child(
			root,
			model,
			"BoilerBand",
			Vector3.new(0.5, 6.3, 6.3),
			CFrame.new(0, FLOOR + 3.2, z) * alongZ,
			Palette.Brass,
			Enum.Material.Metal,
			{ Shape = Enum.PartType.Cylinder, CanCollide = false }
		)
	end
	Child(
		root,
		model,
		"SmokeBox",
		Vector3.new(6.4, 6.4, 1.2),
		CFrame.new(0, FLOOR + 3.2, 12.4),
		Palette.Coal,
		Enum.Material.Metal
	)
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	Child(
		root,
		model,
		"Smokestack",
		Vector3.new(4, 2.2, 2.2),
		CFrame.new(0, FLOOR + 7.6, 10) * upright,
		Palette.Coal,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder }
	)
	local stackTop = Child(
		root,
		model,
		"StackTop",
		Vector3.new(0.8, 3.2, 3.2),
		CFrame.new(0, FLOOR + 9.9, 10) * upright,
		Palette.Coal,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder, CanCollide = false }
	)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 90, 96), Color3.fromRGB(200, 200, 210))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 9) })
	if SLEIGH then
		-- Santa's sleigh trails gold magic dust instead of coal smoke.
		smoke.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		smoke.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 255, 255))
		smoke.LightEmission = 0.8
		smoke.Size =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0.2) })
	end
	smoke.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(2.5, 4)
	smoke.Speed = NumberRange.new(8, 12)
	smoke.Rate = 4
	smoke.EmissionDirection = Enum.NormalId.Right -- cylinder rotated so +X points up
	smoke.Acceleration = Vector3.new(0, 2, -6)
	smoke.Parent = stackTop

	Child(
		root,
		model,
		"SteamDome",
		Vector3.new(2.6, 2.6, 2.6),
		CFrame.new(0, FLOOR + 6.5, 5),
		Palette.Brass,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Ball }
	)
	local whistle = Child(
		root,
		model,
		"Whistle",
		Vector3.new(1.4, 0.6, 0.6),
		CFrame.new(0, FLOOR + 6.9, 0) * upright,
		Palette.Brass,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder, CanCollide = false }
	)
	local hornSound = Instance.new("Sound")
	hornSound.Name = "Horn"
	hornSound.SoundId = ExpressConfig.Sounds.Horn
	hornSound.Volume = 1
	hornSound.RollOffMaxDistance = 600
	hornSound.Parent = whistle
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(Color3.new(1, 1, 1))
	steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 4) })
	steam.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	steam.Lifetime = NumberRange.new(0.8, 1.4)
	steam.Speed = NumberRange.new(10, 14)
	steam.Rate = 0
	steam.EmissionDirection = Enum.NormalId.Right
	steam.Parent = whistle

	local headlight = Child(
		root,
		model,
		"Headlight",
		Vector3.new(1.8, 1.8, 0.6),
		CFrame.new(0, FLOOR + 6.9, 13.2),
		Palette.Warm,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	local beam = Instance.new("SpotLight")
	beam.Name = "Beam"
	beam.Face = Enum.NormalId.Back -- local +Z, the direction of travel
	beam.Angle = 55
	beam.Range = 60
	beam.Brightness = 5
	beam.Color = Palette.Warm
	beam.Shadows = true
	beam.Parent = headlight

	local catcher = Child(
		root,
		model,
		"Cowcatcher",
		Vector3.new(9, 2, 3),
		CFrame.new(0, -1.1, half + 1.4) * CFrame.Angles(0, math.pi, 0),
		Palette.Red,
		Enum.Material.Metal,
		{ ClassName = "WedgePart", CanCollide = false }
	)
	catcher:SetAttribute("Placeholder", true)

	-- Cab: rear 9 studs, open at the back so the crew can climb in from the next car.
	local cabFront = LOCOMOTIVE_CAB_FRONT
	local cabBack = -half + 0.5
	for _, side in { -1, 1 } do
		sideWall(
			root,
			model,
			side * 4.75,
			cabBack,
			cabFront,
			Palette.DeepRed,
			2,
			if side < 0 then "CabWindowL" else "CabWindowR"
		)
	end
	Child(
		root,
		model,
		"CabFront",
		Vector3.new(CAR_WIDTH, WALL_HEIGHT, 0.5),
		CFrame.new(0, FLOOR + WALL_HEIGHT / 2, cabFront),
		Palette.DeepRed,
		Enum.Material.Wood
	)
	roof(root, model, cabBack - 0.5, cabFront + 0.5, Palette.Black)
	local plate = Child(
		root,
		model,
		"NamePlate",
		Vector3.new(0.3, 1.2, 7),
		CFrame.new(4.95, FLOOR + 1.6, (cabFront + cabBack) / 2),
		Palette.Gold,
		Enum.Material.Metal,
		{ CanCollide = false }
	)
	BuildUtil.Sign(plate, "NORTH POLE EXPRESS", Enum.NormalId.Right, Palette.DeepRed)
	local plateLeft = Child(
		root,
		model,
		"NamePlate",
		Vector3.new(0.3, 1.2, 7),
		CFrame.new(-4.95, FLOOR + 1.6, (cabFront + cabBack) / 2),
		Palette.Gold,
		Enum.Material.Metal,
		{ CanCollide = false }
	)
	BuildUtil.Sign(plateLeft, "NORTH POLE EXPRESS", Enum.NormalId.Left, Palette.DeepRed)

	Child(
		root,
		model,
		"RoofLadder",
		Vector3.new(2.0, WALL_HEIGHT, 0.8),
		CFrame.new(-3.8, FLOOR + WALL_HEIGHT / 2, cabBack - 0.5),
		Palette.DarkWood,
		Enum.Material.Wood,
		{ ClassName = "TrussPart" }
	)

	-- Cab spawn points (respawns and rejoins land here): open floor in both the Part cab and the sleigh, clear of
	-- the driver seat and stove hopper, the sleigh's rear bench and Santa's sack.
	for index, offset in
		{ Vector3.new(-2.2, FLOOR, -9.6), Vector3.new(0.2, FLOOR, -9.6), Vector3.new(0.2, FLOOR, -8.4) }
	do
		attachmentAt(root, `Spawn{index}`, CFrame.new(offset))
	end
	return model
end

local function buildLocomotiveCab(model: Model, root: BasePart, openSleigh: boolean)
	-- The sleigh has a front rail and open floor ahead of the bench. Keep the stove to the left of the driver.
	local stoveX = if openSleigh then -2.45 else 0
	local stoveZ = if openSleigh then -3.75 else LOCOMOTIVE_CAB_FRONT - 1.2
	local dashboardZ = if openSleigh then -1.4 else LOCOMOTIVE_CAB_FRONT - 0.8
	local driverSeatZ = if openSleigh then -4.1 else -7.4
	-- In the sleigh the seat sits toward the right side, leaving a 3.5+ stud aisle past the stove: at x 2.2 the only
	-- way between the front of the cab and the rest of the sleigh was ~2.7 studs wide and players got boxed in.
	local driverSeatX = if openSleigh then 2.9 else 2.2

	-- Magic Stove: physical fuel dropped or placed in the mouth burns automatically.
	Child(
		root,
		model,
		"Furnace",
		Vector3.new(if openSleigh then 3.4 else 4.4, 3.6, 2),
		CFrame.new(stoveX, FLOOR + 1.8, stoveZ),
		Palette.Coal,
		Enum.Material.Slate
	)
	Child(
		root,
		model,
		"FurnaceHopper",
		Vector3.new(3.2, 0.5, 1.4),
		CFrame.new(stoveX, FLOOR + 1.0, stoveZ - 1.4),
		Palette.Iron,
		Enum.Material.Metal,
		{ CanCollide = false }
	)
	local mouth = Child(
		root,
		model,
		"FurnaceMouth",
		Vector3.new(2.6, 1.6, 0.3),
		CFrame.new(stoveX, FLOOR + 1.9, stoveZ - 1.1),
		Color3.fromRGB(255, 120, 40),
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	local glow = BuildUtil.PointLight(mouth, Color3.fromRGB(255, 130, 60), 2, 14)
	glow.Name = "Glow"
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 190, 80), Color3.fromRGB(255, 90, 30))
	embers.LightEmission = 0.9
	embers.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.1) })
	embers.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	embers.Lifetime = NumberRange.new(0.5, 1.1)
	embers.Speed = NumberRange.new(1.5, 3)
	embers.Rate = 6
	embers.EmissionDirection = Enum.NormalId.Top
	embers.Parent = mouth
	BuildUtil.Billboard(mouth, "MAGIC STOVE\nDROP FUEL IN", 2.2, Color3.fromRGB(255, 185, 85), 26)

	local controls = {
		{
			Name = "ThrottleUp",
			Action = "Throttle Up",
			Key = Enum.KeyCode.E,
			Pad = Enum.KeyCode.ButtonY,
			X = 3.2,
			Z = -6.5,
		},
		{
			Name = "ThrottleDown",
			Action = "Throttle Down",
			Key = Enum.KeyCode.Q,
			Pad = Enum.KeyCode.ButtonB,
			X = 3.2,
			Z = -8.2,
		},
		{
			Name = "HornCord",
			Action = "Sound Horn",
			Key = Enum.KeyCode.H,
			Pad = Enum.KeyCode.DPadUp,
			X = -3.2,
			Z = -6.5,
		},
		{
			Name = "HeadlightSwitch",
			Action = "Toggle Headlight",
			Key = Enum.KeyCode.L,
			Pad = Enum.KeyCode.DPadDown,
			X = -3.2,
			Z = -8.2,
		},
	}
	for _, control in controls do
		local lever = Child(
			root,
			model,
			control.Name,
			Vector3.new(0.5, 2.4, 0.5),
			CFrame.new(control.X, FLOOR + 1.2, control.Z),
			Palette.Brass,
			Enum.Material.Metal,
			{ CanCollide = false }
		)
		local prompt = BuildUtil.Prompt(lever, control.Action, "Cab Controls", 0, control.Key, 8)
		prompt.Name = "ControlPrompt"
		prompt.GamepadKeyCode = control.Pad
		prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
		prompt.UIOffset = Vector2.new(0, 0)
		lever:SetAttribute("Control", control.Name)
	end
	-- Sloped dashboard with fuel, speed, distance and time gauges.
	Child(
		root,
		model,
		"DashboardConsole",
		Vector3.new(if openSleigh then 7.8 else 8.8, 0.8, 1.6),
		CFrame.new(0, FLOOR + 3.9, dashboardZ) * CFrame.Angles(math.rad(-25), 0, 0),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	local gauges = {
		{
			name = "TimeGauge",
			x = if openSleigh then -2.85 else -3.4,
			text = "DAY 6:00",
			bg = Color3.fromRGB(22, 28, 38),
			fg = Palette.Gold,
		},
		{
			name = "FuelGauge",
			x = if openSleigh then -0.95 else -1.6,
			text = "FUEL 70%",
			bg = Palette.White,
			fg = Palette.Black,
		},
		{
			name = "SpeedGauge",
			x = if openSleigh then 0.95 else 0.8,
			text = "SPEED 0 · STOP",
			bg = Palette.White,
			fg = Palette.Black,
		},
		{
			name = "DistanceGauge",
			x = if openSleigh then 2.85 else 3.1,
			text = "0.0 / 60.0 KM",
			bg = Color3.fromRGB(22, 28, 38),
			fg = Palette.Ice,
		},
	}
	for _, spec in gauges do
		local gaugePlate = Child(
			root,
			model,
			spec.name,
			Vector3.new(if openSleigh then 1.75 else 2.0, 0.9, 0.2),
			CFrame.new(spec.x, FLOOR + 4.72, dashboardZ - 0.28) * CFrame.Angles(math.rad(-25), 0, 0),
			spec.bg,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false }
		)
		BuildUtil.Sign(gaugePlate, spec.text, Enum.NormalId.Front, spec.fg)
	end
	local driverSeat = Child(
		root,
		model,
		"DriverSeat",
		Vector3.new(2.1, 0.6, 2.0),
		CFrame.new(driverSeatX, FLOOR + 1.1, driverSeatZ) * CFrame.Angles(0, math.pi, 0),
		Palette.DeepRed,
		Enum.Material.Fabric,
		{ ClassName = "Seat" }
	)
	Child(
		root,
		model,
		"DriverSeatPedestal",
		Vector3.new(1.0, 0.8, 1.0),
		CFrame.new(driverSeatX, FLOOR + 0.4, driverSeatZ),
		Palette.Iron,
		Enum.Material.Metal
	)
	Child(
		root,
		model,
		"DriverSeatBack",
		Vector3.new(2.1, 1.6, 0.4),
		CFrame.new(driverSeatX, FLOOR + 2.0, driverSeatZ - 0.8),
		Palette.DeepRed,
		Enum.Material.Fabric
	)
	driverSeat:SetAttribute("ExpressDriverSeat", true)
end

local function buildCabooseVariant(cf: CFrame, carType: string): Model
	local armored = carType == "ArmoredCaboose"
	local model, root = chassis(carType, cf, if armored then Palette.Steel else Palette.Iron)
	local half = ExpressConfig.Cars[carType].Length / 2
	wheels(root, model, { 5, -5 }, 1.2)
	gangways(root, model, half * 2)
	local bodyBack = -half + 2.5 -- open rear platform behind the body
	local bodyFront = half - 0.5
	for _, side in { -1, 1 } do
		sideWall(
			root,
			model,
			side * 4.75,
			bodyBack,
			bodyFront,
			Palette.Red,
			2,
			if side < 0 then "WindowL" else "WindowR"
		)
	end
	endWall(root, model, bodyFront, Palette.Red)
	endWall(root, model, bodyBack, Palette.Red)
	roof(root, model, bodyBack - 0.3, bodyFront + 0.3, Palette.DeepRed)
	Child(
		root,
		model,
		"Cupola",
		Vector3.new(5, 2.4, 5),
		CFrame.new(0, FLOOR + WALL_HEIGHT + 1.5, 0),
		Palette.Red,
		Enum.Material.Wood
	)
	for _, side in { -1, 1 } do
		Child(
			root,
			model,
			"Railing",
			Vector3.new(0.3, 2.4, 2.2),
			CFrame.new(side * 4.8, FLOOR + 1.2, -half + 1.2),
			Palette.Gold,
			Enum.Material.Metal
		)
	end
	bench(root, model, -3.6, 1, 6)
	bench(root, model, 3.6, 1, 6)
	interiorLamp(root, model, 1)
	seat(root, 1, CFrame.new(-2.4, FLOOR, 1) * CFrame.Angles(0, -math.pi / 2, 0))
	seat(root, 2, CFrame.new(2.4, FLOOR, 1) * CFrame.Angles(0, math.pi / 2, 0))
	if armored then
		-- Two more seats, steel shutters factory-fitted over every window, and a turret on the rear platform.
		seat(root, 3, CFrame.new(-2.4, FLOOR, 4.5) * CFrame.Angles(0, -math.pi / 2, 0))
		seat(root, 4, CFrame.new(2.4, FLOOR, 4.5) * CFrame.Angles(0, math.pi / 2, 0))
		local shutters = 0
		for _, child in model:GetChildren() do
			if child:IsA("BasePart") and child:GetAttribute("Window") then
				-- Back to design coordinates (the window is already stretched; Child stretches again).
				local real = root.CFrame:ToObjectSpace(child.CFrame)
				local localCF = CFrame.new(real.X / SCALE_X, real.Y, real.Z / SCALE_Z) * real.Rotation
				local designSize = Vector3.new(child.Size.X / SCALE_X, child.Size.Y, child.Size.Z / SCALE_Z)
				local outward = if localCF.Position.X >= 0 then 1 else -1
				Child(
					root,
					model,
					"SteelShutter",
					designSize + Vector3.new(0.2, 0.3, 0.3),
					localCF * CFrame.new(outward * 0.25, 0, 0),
					Palette.Steel,
					Enum.Material.DiamondPlate
				)
				child:SetAttribute("Shuttered", true)
				shutters += 1
			end
		end
		model:SetAttribute("Shutters", shutters)
		for _, side in { -1, 1 } do
			Child(
				root,
				model,
				"ArmorPlate",
				Vector3.new(0.4, 2.2, half * 2 - 2),
				CFrame.new(side * 5.05, FLOOR + 1.3, 0.5),
				Palette.Steel,
				Enum.Material.DiamondPlate,
				{ CanCollide = false }
			)
		end
		attachmentAt(root, "TurretMount", CFrame.new(0, FLOOR, -half + 1.3))
	end
	return model
end

local function buildCaboose(cf: CFrame): Model
	return buildCabooseVariant(cf, "Caboose")
end

local function buildArmoredCaboose(cf: CFrame): Model
	return buildCabooseVariant(cf, "ArmoredCaboose")
end

local function buildPassengerCar(cf: CFrame): Model
	local model, root = chassis("PassengerCar", cf, Palette.Iron)
	local half = ExpressConfig.Cars.PassengerCar.Length / 2
	wheels(root, model, { 7, -7 }, 1.2)
	gangways(root, model, half * 2)
	local bodyBack, bodyFront = -half + 0.5, half - 0.5
	for _, side in { -1, 1 } do
		sideWall(
			root,
			model,
			side * 4.75,
			bodyBack,
			bodyFront,
			Palette.Green,
			3,
			if side < 0 then "WindowL" else "WindowR"
		)
	end
	endWall(root, model, bodyFront, Palette.Green)
	endWall(root, model, bodyBack, Palette.Green)
	roof(root, model, bodyBack - 0.3, bodyFront + 0.3, Palette.DeepGreen)
	for _, side in { -1, 1 } do
		Child(
			root,
			model,
			"Trim",
			Vector3.new(0.6, 0.4, half * 2 - 1),
			CFrame.new(side * 4.85, FLOOR + 2.6, 0),
			Palette.Gold,
			Enum.Material.Metal,
			{ CanCollide = false }
		)
	end
	bench(root, model, -3.6, 4, 6)
	bench(root, model, 3.6, 4, 6)
	bench(root, model, -3.6, -4, 6)
	bench(root, model, 3.6, -4, 6)
	interiorLamp(root, model, 4)
	interiorLamp(root, model, -4)
	seat(root, 1, CFrame.new(-2.4, FLOOR, 4) * CFrame.Angles(0, -math.pi / 2, 0))
	seat(root, 2, CFrame.new(2.4, FLOOR, 4) * CFrame.Angles(0, math.pi / 2, 0))
	seat(root, 3, CFrame.new(-2.4, FLOOR, -4) * CFrame.Angles(0, -math.pi / 2, 0))
	seat(root, 4, CFrame.new(2.4, FLOOR, -4) * CFrame.Angles(0, math.pi / 2, 0))
	return model
end

local function buildArmoredFlatbed(cf: CFrame): Model
	local model, root = chassis("ArmoredFlatbed", cf, Palette.Steel)
	local half = ExpressConfig.Cars.ArmoredFlatbed.Length / 2
	wheels(root, model, { 6, -6 }, 1.2)
	gangways(root, model, half * 2)
	for _, side in { -1, 1 } do
		Child(
			root,
			model,
			"ArmorWall",
			Vector3.new(0.8, 3, half * 2 - 1),
			CFrame.new(side * 4.6, FLOOR + 1.5, 0),
			Palette.Steel,
			Enum.Material.DiamondPlate
		)
		for index = -3, 3 do
			Child(
				root,
				model,
				"Merlon",
				Vector3.new(0.8, 1, 1.4),
				CFrame.new(side * 4.6, FLOOR + 3.5, index * 2.6),
				Palette.Steel,
				Enum.Material.DiamondPlate
			)
		end
		Child(
			root,
			model,
			"Stripe",
			Vector3.new(0.9, 0.5, half * 2 - 1),
			CFrame.new(side * 4.6, FLOOR + 0.6, 0),
			Palette.Red,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false }
		)
	end
	Child(
		root,
		model,
		"TurretBase",
		Vector3.new(4, 0.6, 4),
		CFrame.new(0, FLOOR + 0.3, 0),
		Palette.Iron,
		Enum.Material.Metal
	)
	attachmentAt(root, "TurretMount", CFrame.new(0, FLOOR + 0.6, 0))
	return model
end

local function buildSpecialCar(carType: string, cf: CFrame): Model
	local color = if carType == "CoalTender"
		then Palette.Iron
		elseif carType == "WorkshopCar" then Palette.Wood
		else Palette.Steel
	local model, root = chassis(carType, cf, color)
	local length = ExpressConfig.Cars[carType].Length
	model:SetAttribute("Placeholder", true)
	wheels(root, model, { -6, 6 }, 1.2)
	gangways(root, model, length)
	if carType == "CoalTender" then
		local hopper = Child(
			root,
			model,
			"TenderHopper",
			Vector3.new(6, 3, 7),
			CFrame.new(0, FLOOR + 1.5, 3),
			Palette.Iron,
			Enum.Material.DiamondPlate
		)
		BuildUtil.Sign(hopper, "RESERVE COAL", Enum.NormalId.Front, Palette.Gold)
	elseif carType == "WorkshopCar" then
		Child(
			root,
			model,
			"Workbench",
			Vector3.new(2.4, 2.6, 12),
			CFrame.new(-3.2, FLOOR + 1.3, 0),
			Palette.Wood,
			Enum.Material.Wood
		)
		for index = 1, 3 do
			Child(
				root,
				model,
				"Recipe" .. index,
				Vector3.new(1.25, 0.24, 1.25),
				CFrame.new(-3, FLOOR + 2.75, (index - 2) * 4),
				Palette.Gold,
				Enum.Material.Neon,
				{ CanCollide = false }
			)
		end
	else
		roof(root, model, -length / 2, length / 2, Palette.White)
		bench(root, model, -2.6, -4, 6)
		interiorLamp(root, model, -4)
		attachmentAt(root, "QuarantineSeat", CFrame.new(0, FLOOR, 4.5))
		for _, side in { -1, 1 } do
			for index = 0, 5 do
				local offset = -2.5 + index
				local bar = Vector3.new(0.16, 6, 0.16)
				Child(
					root,
					model,
					"CageBar",
					bar,
					CFrame.new(side * 2.75, FLOOR + 3, 4.5 + offset),
					Palette.Iron,
					Enum.Material.Metal
				)
				Child(
					root,
					model,
					"CageBar",
					bar,
					CFrame.new(offset, FLOOR + 3, 4.5 + side * 2.75),
					Palette.Iron,
					Enum.Material.Metal
				)
			end
		end
		local panel = Child(
			root,
			model,
			"QuarantinePanel",
			Vector3.new(2.7, 1.3, 0.4),
			CFrame.new(0, FLOOR + 2.6, 1.55),
			Palette.Green,
			Enum.Material.Metal
		)
		BuildUtil.Sign(panel, "QUARANTINE", Enum.NormalId.Front, Palette.White)
	end
	return model
end

local builders: { [string]: (CFrame) -> Model } = {
	Locomotive = buildLocomotive,
	Caboose = buildCaboose,
	ArmoredCaboose = buildArmoredCaboose,
	PassengerCar = buildPassengerCar,
	ArmoredFlatbed = buildArmoredFlatbed,
}

-- Holiday dressing and mechanical detail on top of every car: garland with bulbs along the roof edges, wreaths,
-- corner lanterns, and per-type extras (the locomotive's domes, bell, wreath, coupling rods and nameplate; the
-- caboose's chimney; the flatbed's sandbags). Pure decoration: no collision, no queries, no touch, so the hull,
-- seats, prompts and combat are untouched (TrainBuilder.GetHullSize is attribute-based).
local BULB_COLORS = {
	Color3.fromRGB(255, 70, 70),
	Color3.fromRGB(255, 210, 80),
	Color3.fromRGB(80, 220, 120),
	Color3.fromRGB(90, 170, 255),
}

local function deco(
	root: BasePart,
	model: Model,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): BasePart
	local part = Child(root, model, name, size, offset, color, material, {
		Shape = shape,
		CanCollide = false,
		CanQuery = false,
		CastShadow = size.Magnitude > 2.5,
	})
	return part
end

local function wreath(root: BasePart, model: Model, at: CFrame, radius: number)
	for i = 0, 9 do
		local a = i * math.pi / 5
		deco(
			root,
			model,
			"Wreath",
			Vector3.one * radius * 0.55,
			at * CFrame.new(math.cos(a) * radius, math.sin(a) * radius, 0),
			Palette.Pine,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
	end
	for i = 0, 4 do
		local a = i * math.pi * 2 / 5 + 0.3
		deco(
			root,
			model,
			"Berry",
			Vector3.one * radius * 0.22,
			at * CFrame.new(math.cos(a) * radius, math.sin(a) * radius, -radius * 0.2),
			Palette.Red,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
	end
	for _, side in { -1, 1 } do
		deco(
			root,
			model,
			"Bow",
			Vector3.new(radius * 0.6, radius * 0.45, radius * 0.2),
			at * CFrame.new(side * radius * 0.3, -radius, -radius * 0.25) * CFrame.Angles(0, 0, side * 0.5),
			Palette.Red,
			Enum.Material.Fabric
		)
	end
end

local function garland(root: BasePart, model: Model, length: number, y: number, zCenter: number?)
	local run = length - 1.2
	local zc = zCenter or 0
	for _, side in { -1, 1 } do
		local x = side * (CAR_WIDTH / 2 + 0.55)
		deco(
			root,
			model,
			"Garland",
			Vector3.new(run, 0.42, 0.42),
			CFrame.new(x, y, zc) * CFrame.Angles(0, math.pi / 2, 0),
			Palette.Pine,
			Enum.Material.Grass,
			Enum.PartType.Cylinder
		)
		local count = math.floor(run / 2.4)
		for i = 0, count - 1 do
			local z = zc - run / 2 + (i + 0.5) * run / count
			deco(
				root,
				model,
				"Bulb",
				Vector3.one * 0.32,
				CFrame.new(x + side * 0.15, y - 0.25, z),
				BULB_COLORS[i % #BULB_COLORS + 1],
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
		end
	end
end

local function lanterns(root: BasePart, model: Model, length: number, y: number)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local at = CFrame.new(x * (CAR_WIDTH / 2 + 0.45), y, z * (length / 2 - 0.5))
			deco(root, model, "Lantern", Vector3.new(0.45, 0.6, 0.45), at, Palette.Warm, Enum.Material.Neon)
			deco(
				root,
				model,
				"LanternCap",
				Vector3.new(0.6, 0.15, 0.6),
				at * CFrame.new(0, 0.38, 0),
				Palette.Iron,
				Enum.Material.Metal
			)
		end
	end
end

local function festoon(model: Model, carType: string)
	local root = model.PrimaryPart :: BasePart
	local length = ((model:GetAttribute("Length") :: number?) or 20) / SCALE_Z -- design length
	local roofEdge = FLOOR + WALL_HEIGHT + 0.55
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	if carType == "Locomotive" then
		local boilerY = FLOOR + 3.2
		deco(
			root,
			model,
			"SteamDome",
			Vector3.new(2.3, 2.3, 2.3),
			CFrame.new(0, boilerY + 3.1, 5), -- concentric with the built SteamDome (no lumpy double dome)
			Palette.Brass,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		deco(
			root,
			model,
			"DomeBase",
			Vector3.new(1.2, 2.2, 2.2),
			CFrame.new(0, boilerY + 2.7, 5) * upright,
			Palette.Brass,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		deco(
			root,
			model,
			"SandDome",
			Vector3.new(1.8, 1.8, 1.8),
			CFrame.new(0, boilerY + 2.95, -0.5),
			Palette.Red,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		deco(
			root,
			model,
			"BellYoke",
			Vector3.new(0.2, 1.1, 0.2),
			CFrame.new(0, boilerY + 3.4, 7.4),
			Palette.Brass,
			Enum.Material.Metal
		)
		deco(
			root,
			model,
			"Bell",
			Vector3.new(0.9, 0.9, 0.9),
			CFrame.new(0, boilerY + 3.9, 7.4),
			Palette.Gold,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		for i = 0, 2 do
			deco(
				root,
				model,
				"StackStripe",
				Vector3.new(0.35, 2.25, 2.25),
				CFrame.new(0, FLOOR + 6.4 + i * 0.9, 10) * upright,
				if i % 2 == 0 then Palette.Red else Palette.White,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder
			)
		end
		wreath(root, model, CFrame.new(0, boilerY, 13.15) * CFrame.Angles(0, math.pi, 0), 1.5)
		-- Coupling rods tie the driving wheels together on both sides.
		local wheelY = -ExpressConfig.Train.RootHeight + ExpressConfig.Track.RailTopY + 1.4 - 0.5
		for _, side in { -1, 1 } do
			if not SLEIGH then
				Child(
					root,
					model,
					"CouplingRod",
					Vector3.new(0.25, 0.35, 16.5),
					CFrame.new(side * (ExpressConfig.Track.RailGauge / 2 + 0.65), wheelY - 0.45, 1),
					Palette.Steel,
					Enum.Material.Metal,
					{ CanCollide = false, CanQuery = false, KeepX = true }
				)
			end
			deco(
				root,
				model,
				"RunningStripe",
				Vector3.new(0.12, 0.35, 24),
				CFrame.new(side * 5.05, FLOOR + 0.25, 0),
				Palette.Gold,
				Enum.Material.Metal
			)
			local plate = deco(
				root,
				model,
				"Nameplate",
				Vector3.new(0.12, 0.9, 5.5),
				CFrame.new(side * 5.1, FLOOR + 1.6, -8.5),
				Palette.Brass,
				Enum.Material.Metal
			)
			local gui = Instance.new("SurfaceGui")
			gui.Face = if side > 0 then Enum.NormalId.Right else Enum.NormalId.Left
			gui.CanvasSize = Vector2.new(550, 90)
			gui.Parent = plate
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.TextColor3 = Palette.DeepRed
			label.Text = "NORTH POLE EXPRESS"
			label.Parent = gui
		end
		garland(root, model, 9, roofEdge + 0.05, -8.5) -- along the cab roof only (cab spans z -13..-4)
		return
	end
	if carType == "ArmoredFlatbed" then
		for i = -2, 2 do
			for _, side in { -1, 1 } do
				deco(
					root,
					model,
					"Sandbag",
					Vector3.new(1.4, 0.7, 2.2),
					CFrame.new(side * 3.6, FLOOR + 0.35, i * 3.4) * CFrame.Angles(0, 0.15 * i, 0),
					Color3.fromRGB(176, 150, 104),
					Enum.Material.Fabric
				)
			end
		end
		deco(
			root,
			model,
			"AmmoCrate",
			Vector3.new(1.6, 1.0, 1.2),
			CFrame.new(-2.6, FLOOR + 0.5, -length / 2 + 1.6),
			Palette.DeepGreen,
			Enum.Material.Wood
		)
		deco(
			root,
			model,
			"AmmoCrate",
			Vector3.new(1.6, 1.0, 1.2),
			CFrame.new(2.6, FLOOR + 0.5, length / 2 - 1.6),
			Palette.DeepGreen,
			Enum.Material.Wood
		)
		lanterns(root, model, length, FLOOR + 2.6)
		return
	end
	if carType == "CoalTender" then
		-- An open tender: low side boards, a heaped load behind the hopper, lanterns on the boards.
		for _, side in { -1, 1 } do
			deco(
				root,
				model,
				"TenderSide",
				Vector3.new(0.4, 2.2, length - 1),
				CFrame.new(side * (CAR_WIDTH / 2 - 0.2), FLOOR + 1.1, 0),
				Palette.Coal,
				Enum.Material.Metal
			)
			deco(
				root,
				model,
				"TenderTrim",
				Vector3.new(0.5, 0.25, length - 0.9),
				CFrame.new(side * (CAR_WIDTH / 2 - 0.2), FLOOR + 2.3, 0),
				Palette.Brass,
				Enum.Material.Metal
			)
			wreath(
				root,
				model,
				CFrame.new(side * (CAR_WIDTH / 2 + 0.15), FLOOR + 1.2, length / 4)
					* CFrame.Angles(0, side * math.pi / 2, 0),
				0.6
			)
		end
		local seed = Random.new(11)
		for _ = 1, 16 do
			deco(
				root,
				model,
				"CoalLump",
				Vector3.one * seed:NextNumber(0.9, 1.5),
				CFrame.new(
					seed:NextNumber(-3.4, 3.4),
					FLOOR + seed:NextNumber(0.3, 1.1),
					seed:NextNumber(-length / 2 + 1.5, -1)
				),
				Palette.Coal,
				Enum.Material.Slate,
				Enum.PartType.Ball
			)
		end
		lanterns(root, model, length, FLOOR + 2.8)
		return
	end
	if not model:FindFirstChild("Roof") or carType == "MimicQuarantineCar" then
		-- Open cars get corner posts; the workshop also gets a striped canvas canopy over its benches.
		for _, x in { -1, 1 } do
			for _, z in { -1, 1 } do
				deco(
					root,
					model,
					"Post",
					Vector3.new(0.4, WALL_HEIGHT, 0.4),
					CFrame.new(x * (CAR_WIDTH / 2 - 0.3), FLOOR + WALL_HEIGHT / 2, z * (length / 2 - 0.4)),
					Palette.DarkWood,
					Enum.Material.Wood
				)
			end
		end
		if not model:FindFirstChild("Roof") then
			local strips = 6
			for i = 0, strips - 1 do
				deco(
					root,
					model,
					"Canopy",
					Vector3.new(CAR_WIDTH + 1, 0.3, length / strips),
					CFrame.new(0, FLOOR + WALL_HEIGHT + 0.15, -length / 2 + (i + 0.5) * length / strips),
					if i % 2 == 0 then Palette.Red else Palette.White,
					Enum.Material.Fabric
				)
			end
			for _, side in { -1, 1 } do
				for k = 0, 5 do
					deco(
						root,
						model,
						"Scallop",
						Vector3.new(0.2, 0.5, length / 6 - 0.2),
						CFrame.new(
							side * (CAR_WIDTH / 2 + 0.5),
							FLOOR + WALL_HEIGHT - 0.15,
							-length / 2 + (k + 0.5) * length / 6
						),
						if k % 2 == 0 then Palette.Red else Palette.White,
						Enum.Material.Fabric
					)
				end
			end
		end
	end
	garland(root, model, length, roofEdge)
	lanterns(root, model, length, FLOOR + WALL_HEIGHT - 0.9)
	for _, side in { -1, 1 } do
		wreath(
			root,
			model,
			CFrame.new(side * (CAR_WIDTH / 2 + 0.35), FLOOR + WALL_HEIGHT - 1.6, 0)
				* CFrame.Angles(0, side * math.pi / 2, 0),
			0.75
		)
	end
	if carType == "Caboose" or carType == "ArmoredCaboose" then
		local chimneyAt = CFrame.new(-2.8, roofEdge + 1.1, -length / 2 + 2.5)
		local chimney = deco(
			root,
			model,
			"Chimney",
			Vector3.new(2.0, 0.7, 0.7),
			chimneyAt * upright,
			Palette.Iron,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		deco(
			root,
			model,
			"ChimneyCap",
			Vector3.new(0.3, 1.0, 1.0),
			chimneyAt * CFrame.new(0, 1.0, 0) * upright,
			Palette.Iron,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(Color3.fromRGB(200, 200, 210))
		smoke.Transparency = NumberSequence.new(0.5, 1)
		smoke.Size = NumberSequence.new(0.6, 2.4)
		smoke.Lifetime = NumberRange.new(1.5, 2.5)
		smoke.Rate = 4
		smoke.Speed = NumberRange.new(2, 3)
		smoke.EmissionDirection = Enum.NormalId.Top
		smoke.Parent = chimney
		for i = 0, 4 do
			deco(
				root,
				model,
				"LadderRung",
				Vector3.new(1.4, 0.14, 0.14),
				CFrame.new(3.2, FLOOR + 1.2 + i * 1.1, -length / 2 - 0.25),
				Palette.Iron,
				Enum.Material.Metal
			)
		end
	end
end

-- Crisp voxel trim layered on every car after festoon(): brass belt rails along the window sills and dark skirt
-- boards along the bottom of each side wall, a plank roof walk, and on the locomotive a red buffer beam, diamond
-- running boards beside the boiler, brass boiler handrails and cab steps. Same rules as festoon(): no collision,
-- no queries, and every strip sits just proud of the face it decorates so nothing z-fights.
local function voxelTrim(model: Model, carType: string)
	local root = model.PrimaryPart :: BasePart
	-- Work in design coordinates (the built parts are already stretched; Child stretches again on the way out).
	local length = ((model:GetAttribute("Length") :: number?) or 20) / SCALE_Z
	for _, part in model:GetChildren() do
		if part.Name == "WallLower" and part:IsA("BasePart") then
			local real = root.CFrame:ToObjectSpace(part.CFrame).Position
			local x, z = real.X / SCALE_X, real.Z / SCALE_Z
			local halfX, sizeZ = part.Size.X / SCALE_X / 2, part.Size.Z / SCALE_Z
			local side = if x >= 0 then 1 else -1
			local outer = x + side * (halfX + 0.05)
			local top = real.Y + part.Size.Y / 2
			local bottom = real.Y - part.Size.Y / 2
			deco(
				root,
				model,
				"BeltRail",
				Vector3.new(0.1, 0.22, sizeZ),
				CFrame.new(outer, top - 0.11, z),
				Palette.Brass,
				Enum.Material.Metal
			)
			deco(
				root,
				model,
				"Skirt",
				Vector3.new(0.1, 0.5, sizeZ),
				CFrame.new(outer, bottom + 0.25, z),
				Palette.Coal,
				Enum.Material.Metal
			)
		end
	end
	local roofSnow = model:FindFirstChild("RoofSnow")
	if roofSnow and roofSnow:IsA("BasePart") then
		local real = root.CFrame:ToObjectSpace(roofSnow.CFrame).Position
		deco(
			root,
			model,
			"RoofWalk",
			Vector3.new(1.2, 0.2, math.max(roofSnow.Size.Z / SCALE_Z - 2, 1)),
			CFrame.new(0, real.Y + roofSnow.Size.Y / 2 + 0.1, real.Z / SCALE_Z),
			Palette.DarkWood,
			Enum.Material.WoodPlanks
		)
	end
	if carType ~= "Locomotive" then
		return
	end
	local half = length / 2
	deco(
		root,
		model,
		"BufferBeam",
		Vector3.new(CAR_WIDTH, 1.1, 0.5),
		CFrame.new(0, 0, half + 0.25),
		Palette.Red,
		Enum.Material.SmoothPlastic
	)
	for _, side in { -1, 1 } do
		deco(
			root,
			model,
			"Buffer",
			Vector3.new(0.9, 0.9, 0.5),
			CFrame.new(side * 3.6, 0, half + 0.75),
			Palette.Iron,
			Enum.Material.Metal
		)
		deco(
			root,
			model,
			"RunningBoard",
			Vector3.new(1.6, 0.2, 16),
			CFrame.new(side * 4.15, FLOOR + 0.1, 4.5),
			Palette.Iron,
			Enum.Material.DiamondPlate
		)
		deco(
			root,
			model,
			"BoilerHandrail",
			Vector3.new(0.15, 0.15, 14),
			CFrame.new(side * 3.25, FLOOR + 4.6, 4.5),
			Palette.Brass,
			Enum.Material.Metal
		)
		for _, z in { -1.5, 4.5, 10.5 } do
			deco(
				root,
				model,
				"HandrailStanchion",
				Vector3.new(0.6, 0.12, 0.12),
				CFrame.new(side * 2.95, FLOOR + 4.6, z),
				Palette.Brass,
				Enum.Material.Metal
			)
		end
		-- Two voxel steps up to the cab on each side, just ahead of the open rear.
		for step = 1, 2 do
			deco(
				root,
				model,
				"CabStep",
				Vector3.new(0.9, 0.2, 1.4),
				CFrame.new(side * (CAR_WIDTH / 2 + 0.45), -0.6 - (step - 1) * 0.9, -half + 0.8),
				Palette.Iron,
				Enum.Material.DiamondPlate
			)
		end
	end
end

function TrainBuilder.Build(carType: string, cf: CFrame, parent: Instance?): Model
	local builder = builders[carType]
	assert(builder or ExpressConfig.Cars[carType], `[TrainBuilder] unknown car type {carType}`)
	local model = if builder then builder(cf) else buildSpecialCar(carType, cf)
	festoon(model, carType)
	voxelTrim(model, carType)
	-- An uploaded Blender body replaces the look (not the gameplay parts) once it has loaded.
	local meshApplied = MeshLoader.Apply(model, meshKey(carType))
	if builder == buildLocomotive then
		buildLocomotiveCab(
			model,
			assert(model.PrimaryPart, "Locomotive is missing its chassis"),
			SLEIGH and meshApplied
		)
	end
	if parent then
		model.Parent = parent
	end
	return model
end

function TrainBuilder.GetLength(carType: string): number
	local def = ExpressConfig.Cars[carType]
	assert(def, `[TrainBuilder] unknown car type {carType}`)
	return def.Length * SCALE_Z
end

function TrainBuilder.GetSeatAttachments(car: Model): { Attachment }
	local root = car.PrimaryPart
	local seats = {}
	if not root then
		return seats
	end
	for index = 1, 16 do
		local attachment = root:FindFirstChild(`PassengerSeat{index}`)
		if attachment and attachment:IsA("Attachment") then
			table.insert(seats, attachment)
		else
			break
		end
	end
	return seats
end

-- Size of a car's collision envelope (used for hit tests and enemy reach).
function TrainBuilder.GetHullSize(car: Model): Vector3
	local length = car:GetAttribute("Length")
	return Vector3.new(CAR_WIDTH * SCALE_X + 1, 9.5, (if type(length) == "number" then length else 20) + 1)
end

-- Hull centre offset from the chassis CFrame.
TrainBuilder.HullOffset = CFrame.new(0, 4.2, 0)
TrainBuilder.FloorOffset = FLOOR

return TrainBuilder
