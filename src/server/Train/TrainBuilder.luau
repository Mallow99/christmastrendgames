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

local Palette = BuildUtil.Palette
local Child = BuildUtil.Child

local TrainBuilder = {}

local FLOOR = 0.5 -- floor top above the chassis centre
local WALL_HEIGHT = 6
local CAR_WIDTH = 10

local function seat(root: BasePart, index: number, offset: CFrame)
	local attachment = Instance.new("Attachment")
	attachment.Name = `PassengerSeat{index}`
	attachment.CFrame = offset
	attachment.Parent = root
end

local function attachmentAt(root: BasePart, name: string, offset: CFrame)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = offset
	attachment.Parent = root
	return attachment
end

local function wheels(root: BasePart, model: Model, zs: { number }, radius: number)
	for _, z in zs do
		for _, side in { -1, 1 } do
			Child(
				root,
				model,
				"Wheel",
				Vector3.new(0.8, radius * 2, radius * 2),
				CFrame.new(
					side * 4.3,
					-ExpressConfig.Train.RootHeight + ExpressConfig.Track.RailTopY + radius - 0.5,
					z
				),
				Palette.Iron,
				Enum.Material.Metal,
				{ Shape = Enum.PartType.Cylinder, CanCollide = false }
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

-- An end wall with a centred doorway.
local function endWall(root: BasePart, model: Model, z: number, color: Color3)
	local doorWidth = 3.6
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
		Vector3.new(doorWidth, 1.2, 0.5),
		CFrame.new(0, FLOOR + WALL_HEIGHT - 0.6, z),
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
		Size = Vector3.new(CAR_WIDTH, 1, def.Length),
		CFrame = cf,
		Color = color,
		Material = Enum.Material.DiamondPlate,
		Anchored = true,
		Parent = model,
	})
	model.PrimaryPart = root
	model:SetAttribute("CarType", carType)
	model:SetAttribute("Length", def.Length)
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
	local cabFront = -4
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

	-- Coal furnace built into the cab front wall; its mouth faces the crew.
	Child(
		root,
		model,
		"Furnace",
		Vector3.new(4.4, 3.6, 2),
		CFrame.new(0, FLOOR + 1.8, cabFront - 1.2),
		Palette.Coal,
		Enum.Material.Slate
	)
	local mouth = Child(
		root,
		model,
		"FurnaceMouth",
		Vector3.new(2.6, 1.6, 0.3),
		CFrame.new(0, FLOOR + 1.9, cabFront - 2.3),
		Color3.fromRGB(255, 120, 40),
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	local glow = BuildUtil.PointLight(mouth, Color3.fromRGB(255, 130, 60), 2, 14)
	glow.Name = "Glow"
	local stokePrompt = BuildUtil.Prompt(mouth, "Burn Held Item", "Coal Furnace", 0, Enum.KeyCode.G, 9)
	stokePrompt.Name = "StokePrompt"
	stokePrompt.GamepadKeyCode = Enum.KeyCode.ButtonX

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
	local gauge = Child(
		root,
		model,
		"FuelGauge",
		Vector3.new(2.4, 1, 0.2),
		CFrame.new(0, FLOOR + 4.4, cabFront - 0.4),
		Palette.White,
		Enum.Material.SmoothPlastic,
		{ CanCollide = false }
	)
	BuildUtil.Sign(gauge, "FUEL 70%", Enum.NormalId.Front, Palette.Black)

	-- Cab spawn points (players start here).
	for index, offset in { Vector3.new(-2, FLOOR, -9), Vector3.new(2, FLOOR, -9), Vector3.new(0, FLOOR, -11) } do
		attachmentAt(root, `Spawn{index}`, CFrame.new(offset))
	end
	return model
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
				local localCF = root.CFrame:ToObjectSpace(child.CFrame)
				local outward = if localCF.Position.X >= 0 then 1 else -1
				Child(
					root,
					model,
					"SteelShutter",
					child.Size + Vector3.new(0.2, 0.3, 0.3),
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

function TrainBuilder.Build(carType: string, cf: CFrame, parent: Instance?): Model
	local builder = builders[carType]
	assert(builder or ExpressConfig.Cars[carType], `[TrainBuilder] unknown car type {carType}`)
	local model = if builder then builder(cf) else buildSpecialCar(carType, cf)
	if parent then
		model.Parent = parent
	end
	return model
end

function TrainBuilder.GetLength(carType: string): number
	local def = ExpressConfig.Cars[carType]
	assert(def, `[TrainBuilder] unknown car type {carType}`)
	return def.Length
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
	return Vector3.new(CAR_WIDTH + 1, 8, (if type(length) == "number" then length else 20) + 1)
end

-- Hull centre offset from the chassis CFrame.
TrainBuilder.HullOffset = CFrame.new(0, 3.5, 0)
TrainBuilder.FloorOffset = FLOOR

return TrainBuilder
