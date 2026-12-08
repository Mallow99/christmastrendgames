--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)

export type QueuePad = {
	id: number,
	center: Vector3,
	halfSize: number,
	label: TextLabel,
	trim: { Part },
}

local PromoCodes = require(ReplicatedStorage.Contracts.PromoCodesConfig)
local SeasonalLobby = require("./SeasonalLobby")
local EnemyModels = require(script.Parent.Parent.Gameplay.EnemyModels)
-- Already loaded through EnemyModels, so reading the vehicle kind here changes no load order.
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local NpcBuilder = require(script.Parent.Parent.Gameplay.NpcBuilder)
local SocialConfig = require(ReplicatedStorage.Contracts.SocialConfig)
local VoxelRoof = require(script.Parent.Parent.World.VoxelRoof)

local LobbyBuilder = {}
local origin = Vector3.new(GameConfig.LobbyX, 0, GameConfig.LobbyZ)
local snow = Color3.fromRGB(222, 237, 248)
local wood = Color3.fromRGB(125, 77, 52)
local darkWood = Color3.fromRGB(66, 41, 40)
local red = Color3.fromRGB(135, 31, 44)
local gold = Color3.fromRGB(239, 191, 101)
local iron = Color3.fromRGB(31, 35, 55)
local slate = Color3.fromRGB(69, 88, 117)
local pine = Color3.fromRGB(33, 75, 85)
local cream = Color3.fromRGB(255, 238, 214)
local burgundy = Color3.fromRGB(95, 43, 58)
local hollyRed = Color3.fromRGB(206, 39, 52)
local evergreen = Color3.fromRGB(28, 107, 64)
local needleGreen = Color3.fromRGB(39, 139, 80)
local lightColors = {
	Color3.fromRGB(255, 200, 102),
	Color3.fromRGB(255, 94, 83),
	Color3.fromRGB(144, 233, 148),
}

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Anchored = true
	piece.Size = size
	piece.Position = origin + position
	piece.Color = color
	piece.Material = material or Enum.Material.SmoothPlastic
	piece.TopSurface = Enum.SurfaceType.Smooth
	piece.BottomSurface = Enum.SurfaceType.Smooth
	piece.Parent = parent
	return piece
end

local function prompt(parent: Instance, name: string, action: string, object: string)
	local interaction = Instance.new("ProximityPrompt")
	interaction.Name = name
	interaction.ActionText = action
	interaction.ObjectText = object
	interaction.MaxActivationDistance = 12
	interaction.Style = Enum.ProximityPromptStyle.Default
	interaction.RequiresLineOfSight = false
	interaction.Parent = parent
end

function LobbyBuilder.Sign(parent: BasePart, message: string, face: Enum.NormalId?): TextLabel
	local surface = Instance.new("SurfaceGui")
	surface.Face = face or Enum.NormalId.Back
	surface.MaxDistance = 110
	surface.LightInfluence = 0.25
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 35
	surface.Parent = parent
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.92, 0.9)
	label.Position = UDim2.fromScale(0.04, 0.05)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 228, 180)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = message
	label.Parent = surface
	return label
end

-- The midnight train that pulls in when a run boards: a 4-4-0 locomotive, a coal tender and one lit coach, built
-- along +X (its direction of travel) on the Track 01 gauge. Everything is anchored decoration; Arrival() glides
-- the whole model by its pivot (the locomotive frame).
local function buildTrain(parent: Model): (Model, Sound?, SpotLight, CFrame)
	local model = Instance.new("Model")
	model.Name = "Midnight Arrival Train"
	model.Parent = parent
	local Z = -26 -- centre line before the train is moved onto the rails
	local GAUGE = 2.5 -- half the distance between the two rails
	local RAIL_TOP = 0.34
	local function block(
		name: string,
		size: Vector3,
		x: number,
		y: number,
		z: number,
		color: Color3,
		material: Enum.Material?
	): Part
		return part(model, name, size, Vector3.new(x, y, Z + z), color, material)
	end
	-- Roblox cylinders run along X; `axis` turns them upright (Y) or across the track (Z).
	local function cyl(
		name: string,
		length: number,
		diameter: number,
		x: number,
		y: number,
		z: number,
		color: Color3,
		material: Enum.Material?,
		axis: string?
	): Part
		local piece = block(name, Vector3.new(length, diameter, diameter), x, y, z, color, material)
		piece.Shape = Enum.PartType.Cylinder
		if axis == "Y" then
			piece.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
		elseif axis == "Z" then
			piece.CFrame *= CFrame.Angles(0, math.pi / 2, 0)
		end
		return piece
	end
	local function ball(
		name: string,
		diameter: number,
		x: number,
		y: number,
		z: number,
		color: Color3,
		material: Enum.Material?
	): Part
		local piece = block(name, Vector3.one * diameter, x, y, z, color, material)
		piece.Shape = Enum.PartType.Ball
		return piece
	end
	local function wheelSet(x: number, radius: number, color: Color3)
		for _, side in { -1, 1 } do
			cyl(
				"Wheel",
				0.45,
				radius * 2,
				x,
				RAIL_TOP + radius,
				side * GAUGE,
				color,
				Enum.Material.Metal,
				"Z"
			)
			cyl(
				"Hub",
				0.55,
				radius * 0.55,
				x,
				RAIL_TOP + radius,
				side * GAUGE,
				gold,
				Enum.Material.Metal,
				"Z"
			)
		end
	end
	local function bulbs(fromX: number, toX: number, y: number, z: number)
		local count = math.floor((toX - fromX) / 1.8)
		for i = 0, count do
			local bulb = ball(
				"Bulb",
				0.32,
				fromX + i * 1.8,
				y,
				z,
				lightColors[i % #lightColors + 1],
				Enum.Material.Neon
			)
			bulb.CastShadow = false
		end
		local wire = block(
			"Garland",
			Vector3.new(toX - fromX, 0.16, 0.22),
			(fromX + toX) / 2,
			y + 0.12,
			z,
			evergreen,
			Enum.Material.Grass
		)
		wire.CastShadow = false
	end
	local function wreath(x: number, y: number, z: number, radius: number, facing: string)
		for i = 0, 7 do
			local angle = i / 8 * math.pi * 2
			local u, v = math.cos(angle) * radius, math.sin(angle) * radius
			if facing == "X" then
				ball(
					"Wreath",
					radius * 0.8,
					x,
					y + v,
					z + u,
					if i % 4 == 0 then hollyRed else needleGreen,
					Enum.Material.Grass
				)
			else
				ball(
					"Wreath",
					radius * 0.8,
					x + u,
					y + v,
					z,
					if i % 4 == 0 then hollyRed else needleGreen,
					Enum.Material.Grass
				)
			end
		end
	end

	-- Locomotive frame, the model's pivot.
	local base = block("Locomotive", Vector3.new(16.4, 0.7, 4.6), 0.4, 2.35, 0, iron, Enum.Material.Metal)
	model.PrimaryPart = base
	for _, side in { -1, 1 } do
		block(
			"Running Board",
			Vector3.new(10.4, 0.18, 0.9),
			2.6,
			3.6,
			side * 2.45,
			darkWood,
			Enum.Material.Wood
		)
		block(
			"Running Board Edge",
			Vector3.new(10.4, 0.12, 0.08),
			2.6,
			3.6,
			side * 2.92,
			gold,
			Enum.Material.Metal
		)
		block("Frame Stripe", Vector3.new(16.4, 0.14, 0.06), 0.4, 2.35, side * 2.32, red, Enum.Material.Metal)
	end
	-- Drivers, pony truck and the rods that tie the drivers together.
	for _, x in { -4.6, -0.9 } do
		wheelSet(x, 1.55, red)
	end
	for _, x in { 4.6, 6.6 } do
		wheelSet(x, 0.8, red)
	end
	for _, side in { -1, 1 } do
		block(
			"Side Rod",
			Vector3.new(4.3, 0.24, 0.16),
			-2.75,
			RAIL_TOP + 1.2,
			side * (GAUGE + 0.4),
			gold,
			Enum.Material.Metal
		)
		block(
			"Main Rod",
			Vector3.new(5.4, 0.22, 0.14),
			1.8,
			RAIL_TOP + 1.55,
			side * (GAUGE + 0.55),
			iron,
			Enum.Material.Metal
		)
		cyl("Cylinder", 2.2, 1.3, 5.6, 2.62, side * 2.6, iron, Enum.Material.Metal)
		cyl("Cylinder Cap", 0.25, 1.38, 6.75, 2.62, side * 2.6, gold, Enum.Material.Metal)
	end
	-- Boiler, smokebox and everything on top of them.
	cyl("Boiler", 10, 3.6, 1.8, 4.55, 0, iron, Enum.Material.Metal)
	for _, x in { -1.6, 1.4, 4.4 } do
		cyl("Boiler Band", 0.28, 3.72, x, 4.55, 0, gold, Enum.Material.Metal)
	end
	cyl("Smokebox", 1.7, 3.7, 7.65, 4.55, 0, Color3.fromRGB(22, 24, 34), Enum.Material.Metal)
	cyl("Smokebox Door", 0.2, 3.0, 8.55, 4.55, 0, iron, Enum.Material.Metal)
	ball("Door Boss", 0.45, 8.65, 4.55, 0, gold, Enum.Material.Metal)
	wreath(8.72, 4.55, 0, 1.05, "X")
	ball("Wreath Bow", 0.5, 8.8, 3.45, 0, hollyRed, Enum.Material.Fabric)
	cyl("Smokestack", 2.3, 1.2, 7.3, 7.35, 0, iron, Enum.Material.Metal, "Y")
	local crown = cyl("Stack Crown", 0.55, 1.9, 7.3, 8.7, 0, iron, Enum.Material.Metal, "Y")
	cyl("Stack Band", 0.22, 1.32, 7.3, 7.0, 0, gold, Enum.Material.Metal, "Y")
	cyl("Steam Dome", 1.0, 1.6, 3.6, 6.6, 0, gold, Enum.Material.Metal, "Y")
	ball("Steam Dome Cap", 1.6, 3.6, 7.05, 0, gold, Enum.Material.Metal)
	cyl("Sand Dome", 0.9, 1.4, 0.6, 6.55, 0, red, Enum.Material.Metal, "Y")
	ball("Sand Dome Cap", 1.4, 0.6, 6.95, 0, red, Enum.Material.Metal)
	block("Bell Yoke", Vector3.new(0.2, 0.7, 0.9), 5.6, 6.65, 0, gold, Enum.Material.Metal)
	ball("Bell", 0.85, 5.6, 6.75, 0, gold, Enum.Material.Metal)
	cyl("Whistle", 0.7, 0.28, -1.8, 6.65, 0, gold, Enum.Material.Metal, "Y")
	local headlight =
		block("Headlight", Vector3.new(0.2, 0.95, 0.95), 9.25, 7.0, 0, cream, Enum.Material.Neon)
	block("Headlight Housing", Vector3.new(1.3, 1.25, 1.25), 8.55, 7.0, 0, iron, Enum.Material.Metal)
	block("Headlight Hood", Vector3.new(1.5, 0.15, 1.45), 8.6, 7.7, 0, gold, Enum.Material.Metal)
	-- Pilot (cowcatcher) and buffer beam.
	block("Buffer Beam", Vector3.new(0.5, 0.95, 5.0), 8.85, 2.15, 0, red, Enum.Material.Metal)
	for i = -2, 2 do
		local bar =
			block("Pilot Bar", Vector3.new(1.9, 0.18, 0.28), 9.6, 1.25, i * 0.95, iron, Enum.Material.Metal)
		bar.CFrame *= CFrame.Angles(0, 0, math.rad(-38))
	end
	block("Pilot Rail", Vector3.new(0.25, 0.25, 4.6), 10.25, 0.62, 0, iron, Enum.Material.Metal)
	-- Cab.
	block("Cab", Vector3.new(4.9, 4.4, 5.3), -5.25, 5.0, 0, red, Enum.Material.Metal)
	block("Cab Stripe", Vector3.new(4.95, 0.22, 5.36), -5.25, 3.35, 0, gold, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		for _, x in { -6.3, -4.2 } do
			local window = block(
				"Cab Window",
				Vector3.new(1.5, 1.4, 0.1),
				x,
				5.8,
				side * 2.66,
				Color3.fromRGB(255, 214, 140),
				Enum.Material.Neon
			)
			window.Transparency = 0.15
			block(
				"Window Frame",
				Vector3.new(1.75, 1.65, 0.06),
				x,
				5.8,
				side * 2.63,
				gold,
				Enum.Material.Metal
			)
		end
	end
	for _, z in { -1.4, 1.4 } do
		local window = block(
			"Cab Front Window",
			Vector3.new(0.1, 1.1, 1.2),
			-2.78,
			6.2,
			z,
			Color3.fromRGB(255, 214, 140),
			Enum.Material.Neon
		)
		window.Transparency = 0.15
	end
	block("Cab Roof", Vector3.new(6.0, 0.4, 6.1), -5.25, 7.4, 0, iron, Enum.Material.Metal)
	block("Cab Roof Snow", Vector3.new(5.7, 0.3, 5.8), -5.25, 7.75, 0, snow, Enum.Material.Snow)
	bulbs(-8.0, -2.4, 7.05, 3.1)
	bulbs(-8.0, -2.4, 7.05, -3.1)
	-- Faces the platform side (+Z).
	local plate = block("Nameplate", Vector3.new(6.2, 1.1, 0.1), 2.0, 4.3, 2.92, darkWood, Enum.Material.Wood)
	LobbyBuilder.Sign(plate, "NORTH POLE EXPRESS", Enum.NormalId.Back)
	block("Nameplate Trim", Vector3.new(6.45, 1.3, 0.06), 2.0, 4.3, 2.88, gold, Enum.Material.Metal)

	-- Tender.
	block("Tender Frame", Vector3.new(7.2, 0.6, 4.6), -11.9, 2.25, 0, iron, Enum.Material.Metal)
	block("Tender", Vector3.new(7.0, 2.9, 5.2), -11.9, 4.0, 0, evergreen, Enum.Material.Metal)
	block("Tender Trim", Vector3.new(7.05, 0.2, 5.26), -11.9, 5.35, 0, gold, Enum.Material.Metal)
	block("Tender Stripe", Vector3.new(7.05, 0.16, 5.26), -11.9, 3.0, 0, hollyRed, Enum.Material.Metal)
	block("Coal", Vector3.new(6.2, 0.7, 4.4), -11.6, 5.7, 0, Color3.fromRGB(18, 18, 22), Enum.Material.Slate)
	for i, offset in
		{
			Vector3.new(-1.8, 0, -1),
			Vector3.new(0.4, 0, 1.1),
			Vector3.new(1.9, 0, -0.6),
			Vector3.new(-0.6, 0, 0.2),
		}
	do
		ball(
			"Coal Lump",
			0.9 + (i % 2) * 0.3,
			-11.6 + offset.X,
			6.1,
			offset.Z,
			Color3.fromRGB(26, 26, 30),
			Enum.Material.Slate
		)
	end
	block("Tender Snow", Vector3.new(2.2, 0.3, 4.2), -14.4, 5.95, 0, snow, Enum.Material.Snow)
	wreath(-11.9, 4.2, 2.64, 0.75, "Z")
	wreath(-11.9, 4.2, -2.64, 0.75, "Z")
	for _, x in { -9.7, -14.1 } do
		wheelSet(x, 0.85, iron)
		block("Tender Bogie", Vector3.new(2.6, 0.45, 4.4), x, RAIL_TOP + 1.2, 0, iron, Enum.Material.Metal)
	end
	block("Coupler", Vector3.new(1.2, 0.35, 0.5), -8.1, 2.1, 0, iron, Enum.Material.Metal)

	-- One warmly lit coach.
	local COACH = -24.6
	block("Coupler", Vector3.new(1.4, 0.35, 0.5), -16.0, 2.1, 0, iron, Enum.Material.Metal)
	block("Coach Frame", Vector3.new(16, 0.6, 4.8), COACH, 2.3, 0, iron, Enum.Material.Metal)
	block("Coach", Vector3.new(15.6, 4.4, 5.6), COACH, 4.85, 0, burgundy, Enum.Material.Wood)
	block("Coach Skirt", Vector3.new(15.65, 1.0, 5.66), COACH, 3.0, 0, darkWood, Enum.Material.Wood)
	block("Coach Stripe", Vector3.new(15.65, 0.18, 5.68), COACH, 3.62, 0, gold, Enum.Material.Metal)
	block("Coach Eave", Vector3.new(15.65, 0.18, 5.68), COACH, 6.7, 0, gold, Enum.Material.Metal)
	block("Coach Roof", Vector3.new(16.4, 0.45, 6.2), COACH, 7.3, 0, iron, Enum.Material.Metal)
	block("Clerestory", Vector3.new(13.6, 0.75, 3.0), COACH, 7.85, 0, iron, Enum.Material.Metal)
	block("Coach Roof Snow", Vector3.new(15.8, 0.28, 1.4), COACH, 7.62, 2.25, snow, Enum.Material.Snow)
	block("Coach Roof Snow", Vector3.new(15.8, 0.28, 1.4), COACH, 7.62, -2.25, snow, Enum.Material.Snow)
	block("Clerestory Snow", Vector3.new(13.4, 0.25, 2.8), COACH, 8.33, 0, snow, Enum.Material.Snow)
	for _, side in { -1, 1 } do
		for i = -2, 2 do
			local x = COACH + i * 2.8
			local window = block(
				"Coach Window",
				Vector3.new(1.9, 1.7, 0.1),
				x,
				5.2,
				side * 2.82,
				Color3.fromRGB(255, 214, 140),
				Enum.Material.Neon
			)
			window.Transparency = 0.15
			block(
				"Window Frame",
				Vector3.new(2.15, 1.95, 0.06),
				x,
				5.2,
				side * 2.8,
				gold,
				Enum.Material.Metal
			)
		end
		bulbs(COACH - 7.6, COACH + 7.6, 6.95, side * 3.15)
		for _, x in { COACH - 7.55, COACH + 7.55 } do
			block(
				"Vestibule Rail",
				Vector3.new(0.18, 3.2, 0.18),
				x,
				4.4,
				side * 2.4,
				gold,
				Enum.Material.Metal
			)
		end
	end
	for _, x in { COACH - 7.85, COACH + 7.85 } do
		block("End Door", Vector3.new(0.12, 3.0, 1.6), x, 4.5, 0, darkWood, Enum.Material.Wood)
	end
	for _, x in { COACH - 5.6, COACH + 5.6 } do
		block("Coach Bogie", Vector3.new(3.4, 0.45, 4.4), x, RAIL_TOP + 1.2, 0, iron, Enum.Material.Metal)
		wheelSet(x - 0.9, 0.85, iron)
		wheelSet(x + 0.9, 0.85, iron)
	end
	block("Tail Lamp", Vector3.new(0.2, 0.55, 0.55), COACH - 8.1, 5.9, 1.8, hollyRed, Enum.Material.Neon)

	local beam = Instance.new("SpotLight")
	beam.Face = Enum.NormalId.Right -- +X, the way the train runs
	beam.Color = Color3.fromRGB(255, 218, 145)
	beam.Angle = 70
	beam.Range = 48
	beam.Brightness = 8
	beam.Enabled = false
	beam.Parent = headlight
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 196, 120)
	glow.Range = 14
	glow.Brightness = 1.2
	local glowPart = block("Coach Glow", Vector3.one, COACH, 5.2, 0, burgundy)
	glowPart.Transparency = 1
	glow.Parent = glowPart
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(205, 210, 220)
	smoke.Opacity = 0.18
	smoke.RiseVelocity = 4
	smoke.Size = 1.6
	smoke.Parent = crown
	local horn
	if AssetIds.ArrivalHorn > 0 then
		horn = Instance.new("Sound")
		horn.SoundId = "rbxassetid://" .. AssetIds.ArrivalHorn
		horn.RollOffMaxDistance = 150
		horn.Parent = base
	end
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			child.CanCollide = false
			child.CanTouch = false
			child.CanQuery = false
			if
				child.Material == Enum.Material.Neon
				or string.find(child.Name, "Wreath")
				or child.Name == "Bulb"
			then
				child.CastShadow = false
			end
		end
	end
	local arrival = base.CFrame + Vector3.new(0, 0, -29)
	model:PivotTo(arrival + Vector3.new(-36, 0, 0))
	return model, horn, beam, arrival
end

-- Where the sleigh waits before a run boards: high above and behind the station, so Arrival() swoops it down
-- onto Track 01 instead of rolling it in along the rails.
local SLEIGH_WAIT = Vector3.new(-120, 46, 0)

-- Santa's sleigh for Vehicle.Kind == "Sleigh": a red, gold-trimmed sleigh on curled runners with a velvet bench and
-- Santa's sack, pulled by two pairs of reindeer and Rudolph out front, built along +X like the train (same
-- return values, so Arrival() glides it by its pivot, the sleigh floor). Anchored decoration, never collides.
local function buildSleigh(parent: Model): (Model, Sound?, SpotLight, CFrame)
	local model = Instance.new("Model")
	model.Name = "Midnight Arrival Sleigh"
	model.Parent = parent
	local Z = -26
	local RUNNER_Y = 0.5
	local sleighRed = Color3.fromRGB(196, 32, 42)
	local fur = Color3.fromRGB(122, 82, 52)
	local tan = Color3.fromRGB(214, 180, 136)
	local antler = Color3.fromRGB(226, 206, 168)
	local function block(
		name: string,
		size: Vector3,
		x: number,
		y: number,
		z: number,
		color: Color3,
		material: Enum.Material?
	): Part
		return part(model, name, size, Vector3.new(x, y, Z + z), color, material)
	end
	local function ball(
		name: string,
		diameter: number,
		x: number,
		y: number,
		z: number,
		color: Color3,
		material: Enum.Material?
	): Part
		local piece = block(name, Vector3.one * diameter, x, y, z, color, material)
		piece.Shape = Enum.PartType.Ball
		return piece
	end
	-- A thin rod between two lobby-relative points (reins, traces).
	local function rod(name: string, a: Vector3, b: Vector3, thickness: number, color: Color3): Part
		local from = Vector3.new(a.X, a.Y, Z + a.Z)
		local to = Vector3.new(b.X, b.Y, Z + b.Z)
		local piece = part(
			model,
			name,
			Vector3.new(thickness, thickness, (to - from).Magnitude),
			(from + to) / 2,
			color,
			Enum.Material.Metal
		)
		piece.CFrame = CFrame.lookAt(origin + (from + to) / 2, origin + to)
		return piece
	end

	-- Floor (the pivot), runners with struts and a front curl.
	local base = block("Sleigh", Vector3.new(9, 0.6, 4.4), 0, 1.9, 0, darkWood, Enum.Material.WoodPlanks)
	model.PrimaryPart = base
	for _, side in { -1, 1 } do
		local z = side * 1.9
		block("Runner", Vector3.new(11, 0.3, 0.35), 0.5, RUNNER_Y, z, gold, Enum.Material.Metal)
		for _, x in { -3, 0, 3 } do
			block("Runner Strut", Vector3.new(0.3, 1.2, 0.3), x, 1.1, z, gold, Enum.Material.Metal)
		end
		for index, curl in
			{
				Vector2.new(6.2, 0.85),
				Vector2.new(6.75, 1.45),
				Vector2.new(6.95, 2.2),
				Vector2.new(6.6, 2.85),
			}
		do
			block("Runner Curl", Vector3.new(0.6, 0.6, 0.35), curl.X, curl.Y, z, gold, Enum.Material.Metal).CFrame *= CFrame.Angles(
				0,
				0,
				math.rad(index * 25)
			)
		end
		-- Red body sides with a gold rail along the top.
		block(
			"Side Panel",
			Vector3.new(9, 1.7, 0.35),
			0,
			3.05,
			side * 2.05,
			sleighRed,
			Enum.Material.SmoothPlastic
		)
		block("Side Trim", Vector3.new(9.2, 0.25, 0.5), 0, 4.0, side * 2.05, gold, Enum.Material.Metal)
	end
	block("Back Panel", Vector3.new(0.4, 3.6, 4.4), -4.3, 3.9, 0, sleighRed, Enum.Material.SmoothPlastic)
	block("Back Trim", Vector3.new(0.5, 0.3, 4.6), -4.3, 5.8, 0, gold, Enum.Material.Metal)
	block("Dash", Vector3.new(0.4, 2.0, 4.4), 4.3, 3.0, 0, sleighRed, Enum.Material.SmoothPlastic)
	block("Front Scroll", Vector3.new(0.5, 1.3, 4.0), 4.7, 4.3, 0, sleighRed, Enum.Material.SmoothPlastic)
	block("Scroll Cap", Vector3.new(0.7, 0.3, 4.2), 4.7, 5.05, 0, gold, Enum.Material.Metal)
	-- Velvet bench facing forward, and Santa's sack bulging over the back with toys poking out.
	block("Bench", Vector3.new(2.4, 0.8, 4.0), 1.2, 2.6, 0, burgundy, Enum.Material.Fabric)
	block("Bench Back", Vector3.new(0.4, 1.5, 3.8), 0.1, 3.55, 0, burgundy, Enum.Material.Fabric)
	ball("Santa's Sack", 3.4, -2.5, 3.7, 0, Color3.fromRGB(150, 112, 72), Enum.Material.Fabric)
	block("Sack Tie", Vector3.new(0.5, 0.35, 0.5), -2.5, 5.45, 0, hollyRed, Enum.Material.SmoothPlastic)
	for index, toy in
		{
			{ x = -3.1, z = 0.8, color = lightColors[1] },
			{ x = -2.0, z = -0.7, color = lightColors[2] },
			{ x = -2.7, z = -1.1, color = lightColors[3] },
		}
	do
		block(
			"Toy",
			Vector3.new(0.8, 0.8, 0.8),
			toy.x,
			5.3 + index * 0.1,
			toy.z,
			toy.color,
			Enum.Material.SmoothPlastic
		).CFrame *= CFrame.Angles(
			0,
			math.rad(index * 30),
			math.rad(15)
		)
	end
	-- Lanterns on the dash corners and a garland of bulbs along both rails.
	for _, side in { -1, 1 } do
		block("Lantern Post", Vector3.new(0.2, 1.4, 0.2), 4.6, 5.6, side * 2.1, iron, Enum.Material.Metal)
		block("Lantern", Vector3.new(0.5, 0.7, 0.5), 4.6, 6.55, side * 2.1, gold, Enum.Material.Neon)
		for i = 0, 5 do
			local bulb = ball(
				"Bulb",
				0.3,
				-3.8 + i * 1.5,
				4.25,
				side * 2.3,
				lightColors[i % #lightColors + 1],
				Enum.Material.Neon
			)
			bulb.CastShadow = false
		end
	end
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		ball(
			"Wreath",
			0.55,
			-4.6,
			3.9 + math.sin(angle) * 0.75,
			math.cos(angle) * 0.75,
			if i % 4 == 0 then hollyRed else needleGreen,
			Enum.Material.Grass
		)
	end
	-- The beam points down the line from a headlamp under the scroll (the arrival tests look for it).
	local headlamp = block("Headlamp", Vector3.new(0.4, 0.6, 0.8), 5.0, 3.3, 0, gold, Enum.Material.Neon)

	-- The team: two pairs and Rudolph leading, on a gold trace pole, with reins back to the dash.
	local function reindeer(x: number, z: number, rudolph: boolean)
		block("Reindeer Body", Vector3.new(2.6, 1.2, 1.1), x, 2.45, z, fur, Enum.Material.Fabric)
		block("Reindeer Belly", Vector3.new(2.0, 0.5, 1.0), x, 1.85, z, tan, Enum.Material.Fabric)
		for _, dx in { -0.9, 0.9 } do
			for _, dz in { -0.35, 0.35 } do
				block(
					"Reindeer Leg",
					Vector3.new(0.28, 1.6, 0.28),
					x + dx,
					0.95,
					z + dz,
					fur,
					Enum.Material.Fabric
				)
				block(
					"Hoof",
					Vector3.new(0.34, 0.22, 0.34),
					x + dx,
					0.11,
					z + dz,
					darkWood,
					Enum.Material.SmoothPlastic
				)
			end
		end
		block("Reindeer Neck", Vector3.new(0.6, 1.0, 0.6), x + 1.3, 3.1, z, fur, Enum.Material.Fabric)
		block("Reindeer Head", Vector3.new(0.9, 0.7, 0.7), x + 1.75, 3.7, z, fur, Enum.Material.Fabric)
		block("Snout", Vector3.new(0.5, 0.45, 0.5), x + 2.25, 3.6, z, tan, Enum.Material.Fabric)
		local nose = ball(
			"Nose",
			if rudolph then 0.42 else 0.28,
			x + 2.55,
			3.65,
			z,
			if rudolph then Color3.fromRGB(255, 40, 30) else Color3.fromRGB(30, 22, 20),
			if rudolph then Enum.Material.Neon else Enum.Material.SmoothPlastic
		)
		if rudolph then
			local glow = Instance.new("PointLight")
			glow.Color = Color3.fromRGB(255, 60, 40)
			glow.Range = 12
			glow.Brightness = 2
			glow.Parent = nose
		end
		for _, side in { -1, 1 } do
			block(
				"Ear",
				Vector3.new(0.12, 0.35, 0.25),
				x + 1.55,
				4.05,
				z + side * 0.38,
				fur,
				Enum.Material.Fabric
			)
			block(
				"Antler",
				Vector3.new(0.14, 1.0, 0.14),
				x + 1.6,
				4.5,
				z + side * 0.3,
				antler,
				Enum.Material.SmoothPlastic
			)
			block(
				"Antler Tine",
				Vector3.new(0.12, 0.5, 0.12),
				x + 1.85,
				4.75,
				z + side * 0.5,
				antler,
				Enum.Material.SmoothPlastic
			)
		end
		block("Reindeer Tail", Vector3.new(0.25, 0.3, 0.25), x - 1.35, 2.75, z, snow, Enum.Material.Fabric)
		block("Harness", Vector3.new(0.3, 0.12, 1.15), x, 3.08, z, hollyRed, Enum.Material.Fabric)
		block("Collar", Vector3.new(0.5, 0.25, 0.75), x + 1.15, 2.85, z, hollyRed, Enum.Material.Fabric)
		ball("Bell", 0.25, x + 1.35, 2.6, z, gold, Enum.Material.Metal)
	end
	for _, pair in { 9.5, 13.5 } do
		reindeer(pair, -1.1, false)
		reindeer(pair, 1.1, false)
	end
	reindeer(17.5, 0, true)
	rod("Trace", Vector3.new(4.9, 2.4, 0), Vector3.new(16.6, 2.4, 0), 0.18, gold)
	for _, side in { -1, 1 } do
		rod("Rein", Vector3.new(4.6, 3.6, side * 1.4), Vector3.new(18.6, 2.9, side * 0.4), 0.08, hollyRed)
	end

	local beam = Instance.new("SpotLight")
	beam.Face = Enum.NormalId.Right -- +X, the way the sleigh flies
	beam.Color = Color3.fromRGB(255, 218, 145)
	beam.Angle = 70
	beam.Range = 48
	beam.Brightness = 8
	beam.Enabled = false
	beam.Parent = headlamp
	local seatGlow = Instance.new("PointLight")
	seatGlow.Color = Color3.fromRGB(255, 196, 120)
	seatGlow.Range = 14
	seatGlow.Brightness = 1.2
	seatGlow.Parent = base
	-- Gold magic dust trailing off the runners.
	for _, runner in model:GetChildren() do
		if runner.Name == "Runner" then
			local dust = Instance.new("ParticleEmitter")
			dust.Name = "Magic Dust"
			dust.Color = ColorSequence.new(gold, cream)
			dust.LightEmission = 1
			dust.Rate = 18
			dust.Lifetime = NumberRange.new(0.8, 1.6)
			dust.Speed = NumberRange.new(0.5, 1.5)
			dust.Size = NumberSequence.new(0.3, 0)
			dust.Parent = runner
		end
	end
	local bells: Sound? = nil
	local bellsId = (AssetIds :: any).Sounds and (AssetIds :: any).Sounds.SleighBells or 0
	if type(bellsId) == "number" and bellsId > 0 then
		local sound = Instance.new("Sound")
		sound.Name = "Sleigh Bells"
		sound.SoundId = "rbxassetid://" .. bellsId
		sound.RollOffMaxDistance = 150
		sound.Parent = base
		bells = sound
	end
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			child.CanCollide = false
			child.CanTouch = false
			child.CanQuery = false
			if child.Material == Enum.Material.Neon or child.Name == "Wreath" or child.Name == "Bulb" then
				child.CastShadow = false
			end
		end
	end
	-- Lands on Track 01 like the train, runners just above the rails.
	local arrival = base.CFrame + Vector3.new(0, 0, -29)
	model:PivotTo(arrival + SLEIGH_WAIT)
	return model, bells, beam, arrival
end

local function model(parent: Instance, name: string): Model
	local group = Instance.new("Model")
	group.Name = name
	group:SetAttribute("Placeholder", true)
	group.Parent = parent
	return group
end

local function decor(piece: Part): Part
	piece.CanCollide = false
	piece.CanTouch = false
	return piece
end

local function festiveProp(
	parent: Instance,
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local piece = decor(part(parent, name, size, position, color, material))
	piece.CanQuery = false
	return piece
end

local function stringLights(parent: Instance, start: Vector3, finish: Vector3, sag: number, bulbCount: number)
	local strand = model(parent, "Christmas Lights")
	local previous = start
	for index = 1, bulbCount + 1 do
		local alpha = index / (bulbCount + 1)
		local position = start:Lerp(finish, alpha) - Vector3.yAxis * (4 * sag * alpha * (1 - alpha))
		local length = (position - previous).Magnitude
		local wire = festiveProp(
			strand,
			"Light String",
			Vector3.new(0.13, 0.13, length + 0.05),
			(previous + position) * 0.5,
			evergreen
		)
		wire.CFrame = CFrame.lookAt(wire.Position, origin + position)
		wire.CastShadow = false
		previous = position
		if index <= bulbCount then
			local bulb = festiveProp(
				strand,
				"Christmas Bulb",
				Vector3.new(0.38, 0.62, 0.38),
				position - Vector3.yAxis * 0.24,
				lightColors[(index - 1) % #lightColors + 1],
				Enum.Material.Neon
			)
			bulb.Shape = Enum.PartType.Ball
			bulb.CastShadow = false
		end
	end
end

local function wreath(parent: Instance, center: Vector3, scale: number, face: number)
	local group = model(parent, "Christmas Wreath")
	for index = 1, 10 do
		local angle = index * math.pi / 5
		local leaves = festiveProp(
			group,
			"Holly Leaves",
			Vector3.new(0.82, 0.67, 0.5) * scale,
			center + Vector3.new(math.cos(angle), math.sin(angle), 0) * (1.12 * scale),
			if index % 2 == 0 then needleGreen else evergreen
		)
		leaves.Shape = Enum.PartType.Ball
		leaves.CFrame *= CFrame.Angles(0, 0, angle + math.pi / 2)
	end
	local bow = center + Vector3.new(0, -1.04, 0.35 * face) * scale
	for _, side in { -1, 1 } do
		local ribbon = festiveProp(
			group,
			"Wreath Bow",
			Vector3.new(0.66, 0.43, 0.25) * scale,
			bow + Vector3.xAxis * (side * 0.4 * scale),
			hollyRed,
			Enum.Material.Fabric
		)
		ribbon.CFrame *= CFrame.Angles(0, 0, side * 0.34)
	end
	festiveProp(group, "Bow Knot", Vector3.one * (0.31 * scale), bow, hollyRed, Enum.Material.Fabric)
end

local function lamp(parent: Instance, position: Vector3, radius: number)
	decor(part(parent, "Lantern Cap", Vector3.new(1.25, 0.2, 1.25), position + Vector3.new(0, 0.77, 0), iron))
	decor(
		part(parent, "Lantern Foot", Vector3.new(1.25, 0.2, 1.25), position - Vector3.new(0, 0.77, 0), iron)
	)
	local bulb =
		decor(part(parent, "Amber Lantern", Vector3.new(0.9, 1.45, 0.9), position, gold, Enum.Material.Neon))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 186, 108)
	light.Brightness = 1.6
	light.Range = radius
	light.Parent = bulb
end

-- A board with its text on the Back face, brass trim behind it and optional posts. `yaw` turns the whole sign
-- about Y: 0 reads from +Z, math.pi from -Z, math.pi / 2 from +X. Returns the board and its trim; the posts
-- flank the trim, so `signBack` can letter the trim's other face as well.
local function sign(
	parent: Instance,
	name: string,
	text: string,
	position: Vector3,
	width: number,
	height: number,
	withPosts: boolean?,
	yaw: number?
): (Part, Part)
	local turn = CFrame.new(origin + position) * CFrame.Angles(0, yaw or 0, 0)
	local board = part(parent, name, Vector3.new(width, height, 0.45), position, iron)
	board.CFrame = turn
	local trim = decor(
		part(
			parent,
			"Sign Brass Trim",
			Vector3.new(width + 0.32, height + 0.28, 0.2),
			position,
			gold,
			Enum.Material.Metal
		)
	)
	trim.CFrame = turn * CFrame.new(0, 0, -0.22)
	local bottomY = position.Y - height / 2
	if withPosts and bottomY > 0.1 then
		-- Either side of the trim, up to its top edge, so neither face has a post across its lettering.
		local postHeight = position.Y + height / 2 + 0.14 + 0.05
		local offsetX = (width + 0.32) / 2 + 0.23
		for _, side in { -1, 1 } do
			local post = part(
				parent,
				"Sign Post",
				Vector3.new(0.42, postHeight, 0.42),
				position,
				darkWood,
				Enum.Material.Wood
			)
			post.CFrame = turn * CFrame.new(side * offsetX, postHeight / 2 - 0.05 - position.Y, -0.11)
		end
	end
	LobbyBuilder.Sign(board, text)
	return board, trim
end

-- Letters the brass trim's outer face (the sign's back) on an iron panel, so a sign reads from both sides.
local function signBack(trim: Part, text: string)
	local label = LobbyBuilder.Sign(trim, text, Enum.NormalId.Front)
	label.BackgroundColor3 = iron
	label.BackgroundTransparency = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.06, 0)
	corner.Parent = label
end

-- A solid stepped roof (World/VoxelRoof): closed underside, stepped gables, no wedges. `center` is lobby-local and
-- sits on the wall tops; the ridge runs along Z and the gables face ±Z.
local function roof(parent: Model, center: Vector3, width: number, depth: number, rise: number)
	VoxelRoof.Build(parent, CFrame.new(origin + center), {
		width = width - 2,
		depth = depth - 2,
		base = 0,
		rise = rise,
		overhang = 1,
		gableOverhang = 1,
		shingle = slate,
		shingleMaterial = Enum.Material.Slate,
		gable = wood,
		snow = snow,
	})
end

local function window(parent: Instance, position: Vector3)
	decor(part(parent, "Window Frame", Vector3.new(4.15, 5.85, 0.5), position, darkWood, Enum.Material.Wood))
	decor(
		part(
			parent,
			"Window Glow",
			Vector3.new(3.46, 5.05, 0.52),
			position + Vector3.new(0, 0, 0.1),
			gold,
			Enum.Material.Neon
		)
	)
	for _, size in { Vector3.new(0.19, 5.13, 0.22), Vector3.new(3.56, 0.19, 0.22) } do
		decor(part(parent, "Window Lattice", size, position + Vector3.new(0, 0, 0.43), darkWood))
	end
	decor(
		part(
			parent,
			"Frosted Sill",
			Vector3.new(4.42, 0.26, 0.8),
			position + Vector3.new(0, -2.8, 0.41),
			snow,
			Enum.Material.Snow
		)
	)
end

local function storefront(town: Model, center: Vector3, stock: string, color: Color3, promptName: string)
	local shop = model(town, stock)
	part(shop, "Shop Floor", Vector3.new(24, 0.44, 17), center, wood, Enum.Material.WoodPlanks)
	part(
		shop,
		"Rear Wall",
		Vector3.new(22.75, 10.5, 0.65),
		center + Vector3.new(0, 5.25, -8.2),
		color,
		Enum.Material.WoodPlanks
	)
	for _, side in { -1, 1 } do
		part(
			shop,
			"Side Wall",
			Vector3.new(0.65, 10.5, 17),
			center + Vector3.new(side * 11.7, 5.25, 0),
			color,
			Enum.Material.WoodPlanks
		)
		part(
			shop,
			"Front Window Wall",
			Vector3.new(7.725, 10.5, 0.65),
			center + Vector3.new(side * 7.5125, 5.25, 8.2),
			color,
			Enum.Material.WoodPlanks
		)
		window(shop, center + Vector3.new(side * 7.8, 5.3, 8.64))
		lamp(shop, center + Vector3.new(side * 10.55, 6.9, 9.05), 11)
		stringLights(
			shop,
			center + Vector3.new(side * 12.5, 9.75, 9.08),
			center + Vector3.new(side * 7.25, 9.75, 9.08),
			0.55,
			4
		)
	end
	part(
		shop,
		"Door Header",
		Vector3.new(7.5, 3.9, 0.7),
		center + Vector3.new(0, 8.55, 8.2),
		darkWood,
		Enum.Material.Wood
	)
	part(shop, "Shop Step", Vector3.new(8, 0.26, 3), center + Vector3.new(0, 0.05, 9.5), slate)
	roof(shop, center + Vector3.new(0, 10.5, 0), 27, 19.5, 10.4)
	-- 11.1 wide: the trim stops just inside the two window frames.
	sign(shop, "Storefront Sign", string.upper(stock), center + Vector3.new(0, 8.55, 8.95), 11.1, 2.65)
	-- On the front gable, just proud of the stepped gable boards.
	wreath(shop, center + Vector3.new(0, 10.5 + 3.2, 19.5 / 2 + 0.7), 1.15, 1)
	local counter = part(
		shop,
		"Counter",
		Vector3.new(10, 2.8, 2.75),
		center + Vector3.new(0, 1.55, -1.2),
		darkWood,
		Enum.Material.Wood
	)
	part(
		shop,
		"Counter Top",
		Vector3.new(10.5, 0.26, 3.08),
		center + Vector3.new(0, 3, -1.2),
		wood,
		Enum.Material.Wood
	)
	local interaction = decor(
		part(
			shop,
			"Shop Counter Prompt",
			Vector3.one,
			counter.Position - origin + Vector3.new(0, 1.65, 1.5),
			cream
		)
	)
	interaction.Transparency = 1
	interaction.CanQuery = false
	prompt(interaction, "Express" .. promptName, "Browse", stock)
	for i = 1, 3 do
		local x = (i - 2) * 2.9
		decor(
			part(
				shop,
				"Wrapped Stock",
				Vector3.new(1.55, 1.3 + i * 0.15, 1.45),
				center + Vector3.new(x, 3.8 + i * 0.07, -2),
				if i % 2 == 0 then burgundy else pine
			)
		)
		decor(
			part(
				shop,
				"Ribbon",
				Vector3.new(0.22, 1.32 + i * 0.15, 1.48),
				center + Vector3.new(x, 3.8 + i * 0.07, -2),
				gold
			)
		)
	end
end

local function candyCane(parent: Instance, foot: Vector3, scale: number, hookSide: number)
	local group = model(parent, "Candy Cane")
	local points = { foot }
	local shaft, radius, thickness = 17 * scale, 3.4 * scale, 1.12 * scale
	local shaftSegments, arcSegments = 9, 9
	for step = 1, shaftSegments do
		local rise = step / shaftSegments
		table.insert(
			points,
			foot + Vector3.new(-hookSide * 1.9 * scale * rise ^ 2, shaft * rise, -scale * rise ^ 2)
		)
	end
	for step = 1, arcSegments do
		local angle = math.rad(199) * step / arcSegments
		table.insert(
			points,
			foot
				+ Vector3.new(
					hookSide * (radius * (1 - math.cos(angle)) - 1.9 * scale),
					shaft + radius * 1.36 * math.sin(angle),
					-scale * math.cos(angle)
				)
		)
	end
	for index = 2, #points do
		local first, second = points[index - 1], points[index]
		local delta = second - first
		local stripe = if index % 2 == 0 then hollyRed else cream
		local cylinder = part(
			group,
			"Peppermint Stripe",
			Vector3.new(delta.Magnitude + 0.08, thickness, thickness),
			(first + second) / 2,
			stripe,
			Enum.Material.SmoothPlastic
		)
		cylinder.Shape = Enum.PartType.Cylinder
		cylinder.CFrame = CFrame.lookAlong(cylinder.Position, delta) * CFrame.Angles(0, math.pi / 2, 0)
		if index > shaftSegments + 1 then
			local joint = part(
				group,
				"Rounded Peppermint Joint",
				Vector3.one * thickness,
				second,
				stripe,
				Enum.Material.SmoothPlastic
			)
			joint.Shape = Enum.PartType.Ball
		end
	end
end

local function fir(parent: Instance, position: Vector3, height: number, festive: boolean?)
	local group = model(parent, if festive then "Christmas Tree" else "Snow Fir")
	part(
		group,
		"Trunk",
		Vector3.new(1.25, height * 0.8, 1.25), -- ends inside the top tier, under the topper
		position + Vector3.new(0, height * 0.4, 0),
		darkWood,
		Enum.Material.Wood
	)
	local topPeak = position.Y + height * 0.86
	for tier = 1, 4 do
		local width = height * (0.58 - 0.11 * (tier - 1))
		local tierHeight = height * 0.19
		local center = position + Vector3.new(0, height * (0.24 + 0.175 * (tier - 1)), 0)
		topPeak = math.max(topPeak, center.Y + tierHeight * 0.5)
		local green = if festive then evergreen else pine
		local branches = part(
			group,
			"Fir Tier",
			Vector3.new(tierHeight, width, width),
			center,
			if tier % 2 == 0 then green:Lerp(snow, 0.09) else green
		)
		branches.Shape = Enum.PartType.Cylinder
		branches.CFrame = CFrame.new(origin + center) * CFrame.Angles(0, 0, math.pi / 2) -- lobby-local, like part()
		if tier > 2 then
			branches.CanCollide = false
		end
		local cap = decor(
			part(
				group,
				"Fir Snow",
				Vector3.new(tierHeight * 0.35, width * 0.84, width * 0.84),
				center + Vector3.new(0, tierHeight * 0.42, 0),
				snow,
				Enum.Material.Snow
			)
		)
		cap.Shape = Enum.PartType.Cylinder
		cap.CFrame = CFrame.new(origin + center + Vector3.new(0, tierHeight * 0.42, 0))
			* CFrame.Angles(0, 0, math.pi / 2)
		if festive then
			local edgeRadius = width * 0.5 + 0.08
			for index = 1, 8 do
				local angle = index * math.pi / 4 + tier * 0.35
				local offset = Vector3.new(
					math.cos(angle) * edgeRadius,
					-tierHeight * 0.12,
					math.sin(angle) * edgeRadius
				)
				local isLight = index % 2 == 0
				local bauble = part(
					group,
					if isLight then "Tree Light" else "Christmas Bauble",
					Vector3.one * (if isLight then height * 0.025 else height * 0.042),
					center + offset,
					if isLight then lightColors[1] else hollyRed,
					if isLight then Enum.Material.Neon else Enum.Material.Glass
				)
				bauble.CanCollide = false
				bauble.Shape = Enum.PartType.Ball
				bauble.CastShadow = false
			end
		end
	end
	if festive then
		local crown = Vector3.new(position.X, topPeak + height * 0.03, position.Z)
		for index = 0, 3 do
			local ray = part(
				group,
				"Tree Topper",
				Vector3.new(0.24, if index % 2 == 0 then 3.3 else 1.95, 0.24) * (height / 21),
				crown,
				lightColors[1],
				Enum.Material.Neon
			)
			ray.CanCollide = false
			ray.CFrame *= CFrame.Angles(0, 0, index * math.pi / 4)
			ray.CastShadow = false
		end
		local star = part(
			group,
			"Tree Star",
			Vector3.one * (height * 0.065),
			crown,
			lightColors[1],
			Enum.Material.Neon
		)
		star.CanCollide = false
		star.CFrame *= CFrame.Angles(0, 0, math.pi / 4)
		star.CastShadow = false
		local starLight = Instance.new("PointLight")
		starLight.Color = Color3.fromRGB(255, 186, 108)
		starLight.Brightness = 1.6
		starLight.Range = 17
		starLight.Parent = star
	end
end

local function presents(parent: Instance, center: Vector3)
	local group = model(parent, "Christmas Presents")
	local boxes = {
		{ offset = Vector3.new(2.85, 0, 2.8), size = Vector3.new(2.6, 2.1, 2.2), wrap = hollyRed },
		{ offset = Vector3.new(0.15, 0, 4.4), size = Vector3.new(2.8, 1.7, 2.5), wrap = evergreen },
		{ offset = Vector3.new(-2.5, 0, 3), size = Vector3.new(2.1, 2.65, 2.15), wrap = hollyRed },
		{ offset = Vector3.new(3.25, 0, 5), size = Vector3.new(1.4, 1.2, 1.4), wrap = evergreen },
	}
	for index, box in boxes do
		local height = box.size.Y
		local gift = part(
			group,
			"Wrapped Gift",
			box.size,
			center + box.offset + Vector3.yAxis * (height / 2),
			box.wrap
		)
		gift.CFrame *= CFrame.Angles(0, (index - 2) * 0.18, 0)
		local ribbon = if index % 2 == 0 then gold else cream
		for _, size in
			{
				Vector3.new(0.37, height + 0.035, box.size.Z + 0.055),
				Vector3.new(box.size.X + 0.055, height + 0.04, 0.36),
			}
		do
			local band =
				festiveProp(group, "Gift Ribbon", size, gift.Position - origin, ribbon, Enum.Material.Fabric)
			band.CFrame = gift.CFrame
		end
	end
end

local function buildLodge(town: Model): SpawnLocation
	local lodge = model(town, "Warming Lodge")
	part(
		lodge,
		"Lodge Floor",
		Vector3.new(34, 0.5, 19),
		Vector3.new(0, 0.04, 68),
		wood,
		Enum.Material.WoodPlanks
	)
	part(
		lodge,
		"Lodge Back",
		Vector3.new(32.9, 9.5, 0.6),
		Vector3.new(0, 4.75, 77.3),
		darkWood,
		Enum.Material.WoodPlanks
	)
	for _, side in { -1, 1 } do
		part(
			lodge,
			"Lodge Side",
			Vector3.new(0.6, 9.5, 19),
			Vector3.new(side * 16.75, 4.75, 68),
			wood,
			Enum.Material.WoodPlanks
		)
		part(
			lodge,
			"Canopy Post",
			Vector3.new(0.88, 8.1, 0.88),
			Vector3.new(side * 13.7, 4.05, 58.7),
			wood,
			Enum.Material.Wood
		)
		-- High on the post, clear of the Welcome Notice Board standing in front of the east one.
		lamp(lodge, Vector3.new(side * 13.7, 6.6, 57.6), 17)
	end
	part(
		lodge,
		"Lodge Eave",
		Vector3.new(32.9, 1.45, 0.8),
		Vector3.new(0, 8.85, 58.5),
		wood,
		Enum.Material.Wood
	)
	roof(lodge, Vector3.new(0, 9.6, 68.3), 37, 21, 10)
	stringLights(lodge, Vector3.new(-13.7, 8.24, 59.04), Vector3.new(13.7, 8.24, 59.04), 0.85, 12)
	part(
		lodge,
		"Lodge Runner",
		Vector3.new(8.25, 0.1, 17),
		Vector3.new(0, 0.34, 68),
		burgundy,
		Enum.Material.Fabric
	)
	part(lodge, "Lodge Step", Vector3.new(16, 0.25, 2.5), Vector3.new(0, 0.1, 57.25), slate)
	-- High on the front gable (above the welcome arch, seen from the plaza), turned to read from -Z.
	sign(
		lodge,
		"Warming Lodge Sign",
		"WARMING LODGE",
		Vector3.new(0, 9.6 + 5, 68.3 - 10.5 - 0.6),
		13,
		2.3,
		false,
		math.pi
	)
	local hearth = part(
		lodge,
		"Hearth",
		Vector3.new(5.6, 0.55, 3.3),
		Vector3.new(-10.2, 0.5, 74.5),
		slate,
		Enum.Material.Brick
	)
	part(
		lodge,
		"Hearth Mantel",
		Vector3.new(6.4, 0.7, 2),
		Vector3.new(-10.2, 3.1, 75.8),
		wood,
		Enum.Material.Wood
	)
	for _, x in { -12.55, -7.85 } do
		part(
			lodge,
			"Hearth Stone",
			Vector3.new(0.9, 1.975, 1.1),
			Vector3.new(x, 1.7625, 75.8),
			slate,
			Enum.Material.Brick
		)
	end
	local fire = Instance.new("Fire")
	fire.Size = 3
	fire.Heat = 5
	fire.Parent = hearth
	-- On the mantel's west end, clear of the wreath above the fire.
	lamp(lodge, Vector3.new(-12.7, 4.35, 76), 14)
	wreath(lodge, Vector3.new(-10.2, 6.3, 76.66), 1.2, -1)
	local guide = sign(
		lodge,
		"Travel Guide",
		"FIRST TRIP?\nRead the travel guide",
		Vector3.new(9.6, 3.7, 69),
		7,
		3.25,
		true
	)
	guide.CFrame *= CFrame.Angles(0, math.pi, 0)
	LobbyBuilder.Sign(guide, "FIRST TRIP?\nRead the travel guide", Enum.NormalId.Front)
	prompt(guide, "ExpressGuide", "Read guide", "Travel Guide")
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Express Lobby Spawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.CanCollide = false
	spawn.CanQuery = false
	spawn.Transparency = 1
	spawn.Size = Vector3.new(6, 0.8, 4)
	spawn.CFrame = CFrame.new(origin + Vector3.new(0, 0.85, 68.5))
	spawn.Parent = lodge
	return spawn
end

local function buildStation(town: Model): (Part, { QueuePad })
	local station = model(town, "Boarding Station")
	part(
		station,
		"Boarding Platform",
		Vector3.new(61, 0.7, 12),
		Vector3.new(0, 0.23, -45.5),
		wood,
		Enum.Material.WoodPlanks
	)
	part(station, "Platform Step", Vector3.new(59, 0.28, 2), Vector3.new(0, 0.1, -38.5), slate)
	decor(part(station, "Platform Edge", Vector3.new(60.6, 0.14, 0.45), Vector3.new(0, 0.63, -50.25), gold))
	for _, x in { -28, -12, 12, 28 } do
		part(station, "Canopy Column", Vector3.new(1, 8.4, 1), Vector3.new(x, 4.55, -42.1), iron)
		lamp(station, Vector3.new(x, 6.8, -41.2), 14)
	end
	local canopy = part(
		station,
		"Station Canopy",
		Vector3.new(64, 0.68, 12),
		Vector3.new(0, 9.45, -45.5),
		slate,
		Enum.Material.Slate
	)
	canopy.CFrame *= CFrame.Angles(math.rad(5), 0, 0)
	local canopySnow = decor(
		part(
			station,
			"Canopy Snow",
			Vector3.new(64.3, 0.3, 12.25),
			Vector3.new(0, 9.95, -45.5),
			snow,
			Enum.Material.Snow
		)
	)
	canopySnow.CFrame *= CFrame.Angles(math.rad(5), 0, 0)
	sign(station, "Station Sign", "BOARDING STATION", Vector3.new(0, 8.4, -39.35), 24, 3.05)
	for _, side in { -1, 1 } do
		stringLights(
			station,
			Vector3.new(side * 29.9, 9.15, -39.46),
			Vector3.new(side * 12.75, 9.15, -39.46),
			0.75,
			7
		)
	end
	local ticket = sign(
		station,
		"Crew Queue Sign",
		"CREW QUEUE\nStep on a pad or browse",
		Vector3.new(23.5, 3.8, -33.9),
		7.6,
		3.2,
		true
	)
	prompt(ticket, "ExpressBoarding", "Open boarding", "Crew Queue")
	local platformMarker =
		decor(part(station, "Platform Prompt", Vector3.one, Vector3.new(0, 2.2, -46.8), gold))
	platformMarker.Transparency = 1
	platformMarker.CanQuery = false
	prompt(platformMarker, "ExpressPlatform", "Open boarding", "Track 01")

	local pads: { QueuePad } = {}
	local padColor = Color3.fromRGB(123, 211, 232)
	local padBase = Color3.fromRGB(27, 42, 60)
	for index, padX in { -15, 0, 15 } do
		local padModel = model(station, "Boarding Pad " .. tostring(index))
		local center = Vector3.new(padX, 0, -31.5)
		local half = 5
		local mat = festiveProp(
			padModel,
			"Pad Floor",
			Vector3.new(half * 2, 0.12, half * 2),
			center + Vector3.new(0, 0.08, 0),
			padBase,
			Enum.Material.SmoothPlastic
		)
		mat.Transparency = 0.25
		local trim: { Part } = {}
		local edges = {
			{ size = Vector3.new(half * 2 + 0.35, 0.16, 0.32), offset = Vector3.new(0, 0.14, -half) },
			{ size = Vector3.new(half * 2 + 0.35, 0.16, 0.32), offset = Vector3.new(0, 0.14, half) },
			{ size = Vector3.new(0.32, 0.16, half * 2 + 0.35), offset = Vector3.new(-half, 0.14, 0) },
			{ size = Vector3.new(0.32, 0.16, half * 2 + 0.35), offset = Vector3.new(half, 0.14, 0) },
		}
		for _, edge in edges do
			local strip = festiveProp(
				padModel,
				"Pad Border",
				edge.size,
				center + edge.offset,
				padColor,
				Enum.Material.Neon
			)
			strip.CastShadow = false
			table.insert(trim, strip)
		end
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local post = festiveProp(
					padModel,
					"Pad Bollard",
					Vector3.new(0.38, 1.4, 0.38),
					center + Vector3.new(sx * (half + 0.15), 0.72, sz * (half + 0.15)),
					iron,
					Enum.Material.Metal
				)
				post.CastShadow = false
				local cap = festiveProp(
					padModel,
					"Pad Cap",
					Vector3.one * 0.44,
					center + Vector3.new(sx * (half + 0.15), 1.54, sz * (half + 0.15)),
					gold,
					Enum.Material.Neon
				)
				cap.Shape = Enum.PartType.Ball
				cap.CastShadow = false
			end
		end
		local anchor = festiveProp(
			padModel,
			"Pad Sign Anchor",
			Vector3.one * 0.5,
			center + Vector3.new(0, 0.4, 0),
			padColor
		)
		anchor.Transparency = 1
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "PadStatus"
		billboard.Size = UDim2.fromOffset(250, 92)
		billboard.StudsOffset = Vector3.new(0, 6.2, 0)
		billboard.MaxDistance = 75
		billboard.AlwaysOnTop = false
		billboard.Parent = anchor
		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = Color3.fromRGB(17, 30, 40)
		bg.BackgroundTransparency = 0.18
		bg.BorderSizePixel = 0
		bg.Parent = billboard
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = bg
		local stroke = Instance.new("UIStroke")
		stroke.Color = padColor
		stroke.Thickness = 1.5
		stroke.Parent = bg
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -12, 1, -8)
		label.Position = UDim2.fromOffset(6, 4)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = Color3.fromRGB(243, 240, 226)
		label.TextScaled = true
		label.TextWrapped = true
		label.Text = string.format("BOARDING PAD %d\nStep in to host a crew", index)
		label.Parent = bg
		table.insert(pads, {
			id = index,
			center = origin + center,
			halfSize = half,
			label = label,
			trim = trim,
		})
	end

	local gate = part(
		station,
		"Boarding Gate",
		Vector3.new(11, 3, 0.48),
		Vector3.new(0, 1.95, -40),
		iron,
		Enum.Material.Metal
	)
	part(
		station,
		"Gate Post",
		Vector3.new(0.6, 5.84, 0.62),
		Vector3.new(-5.8, 3.5, -40),
		iron,
		Enum.Material.Metal
	)
	part(
		station,
		"Gate Post",
		Vector3.new(0.6, 5.84, 0.62),
		Vector3.new(5.8, 3.5, -40),
		iron,
		Enum.Material.Metal
	)
	LobbyBuilder.Sign(gate, "TRACK 01")
	for _, x in { -20, 20 } do
		part(
			station,
			"Platform Fence",
			Vector3.new(26, 2.065, 0.48),
			Vector3.new(x, 1.6125, -40),
			iron,
			Enum.Material.Metal
		)
	end
	for _, z in { -52.5, -57.5 } do
		part(station, "Rail", Vector3.new(164, 0.28, 0.22), Vector3.new(0, 0.2, z), iron, Enum.Material.Metal)
	end
	for x = -78, 78, 6 do
		part(
			station,
			"Rail Tie",
			Vector3.new(1.06, 0.19, 6.4),
			Vector3.new(x, 0.06, -55),
			darkWood,
			Enum.Material.Wood
		)
	end
	return gate, pads
end

local function aurora(parent: Model)
	-- The ribbons sit beyond the platform and belong to the lobby skyline.
	local cool = Color3.fromRGB(95, 189, 195)
	local violet = Color3.fromRGB(127, 121, 204)
	for ribbon = 1, 2 do
		local function point(index: number): Vector3
			local x = -110 + index * 24 + ribbon * 10
			local height = 30 + ribbon * 6 + math.sin(index * 0.51 + ribbon) * (6 + ribbon * 2)
			return Vector3.new(x, height, -148 - ribbon * 6 + 3 * math.sin(index * 0.8))
		end
		for index = 1, 9 do
			local first, second = point(index - 1), point(index)
			local delta = second - first
			local color = cool:Lerp(violet, index / 10)
			local ribbonPart = decor(
				part(
					parent,
					"Aurora Ribbon",
					Vector3.new(delta.Magnitude + 0.2, 1.7 + ribbon, 0.18),
					(first + second) / 2,
					color,
					Enum.Material.Neon
				)
			)
			ribbonPart.CFrame = CFrame.lookAlong(ribbonPart.Position, delta)
				* CFrame.Angles(0, math.pi / 2, 0)
			ribbonPart.Transparency = 0.72 + 0.11 * math.abs(index - 5) / 4
			ribbonPart.CastShadow = false
			ribbonPart.CanQuery = false
		end
	end
end

local function buildScenery(town: Model)
	local scenery = model(town, "Town Scenery")
	for _, side in { -1, 1 } do
		for _, z in { 26, -9, -30 } do
			local caneX = if z == -30 then 23 elseif z == -9 then 22 else 16
			local caneZ = if z == -30 then -28 else z
			candyCane(
				scenery,
				Vector3.new(side * caneX, 0, caneZ),
				if z == -30 then 1.21 elseif side == -1 then 0.98 else 0.9,
				-side
			)
		end
		for _, z in { 70, 39, 0, -19, -37, -67 } do
			fir(
				scenery,
				Vector3.new(side * (if z == -67 then 51 else 92), 0, z),
				if z % 2 == 0 then 16 else 22
			)
		end
		for _, z in { 20, -16 } do
			local position = Vector3.new(side * 7.4, 0, z)
			part(
				scenery,
				"Path Lantern Post",
				Vector3.new(0.26, 8.45, 0.26),
				position + Vector3.new(0, 4.12, 0),
				iron,
				Enum.Material.Metal
			)
			lamp(scenery, position + Vector3.new(0, 9.23, 0), 16)
		end
		for i = 1, 4 do
			local drift = decor(
				part(
					scenery,
					"Snowdrift",
					Vector3.new(8 + i, 1.75, 6 + i),
					Vector3.new(side * (88 + i * 3.4), 0.2, -38 + 25 * i),
					snow,
					Enum.Material.Snow
				)
			)
			drift.Shape = Enum.PartType.Ball
		end
	end
	for _, z in { 20, -16 } do
		stringLights(scenery, Vector3.new(-7.4, 8.56, z), Vector3.new(7.4, 8.56, z), 1.25, 10)
	end
	local townTree = Vector3.new(-24, 0, -2.5)
	fir(scenery, townTree, 22, true)
	presents(scenery, townTree)
	fir(scenery, Vector3.new(28, 0, -12), 16, true)

	local skyline = model(town, "Dream Skyline")
	aurora(skyline)
	local random = Random.new(414)
	for index = 1, 44 do
		local size = random:NextNumber(0.19, 0.59)
		local position = Vector3.new(
			random:NextNumber(-112, 112),
			random:NextNumber(16, 88),
			random:NextNumber(-154, -101)
		)
		local color = if index % 4 == 0 then Color3.fromRGB(175, 208, 244) else cream
		local glint = if index % 5 == 0
			then Vector3.new(size, size * 2.15, size * 0.7)
			else Vector3.one * size
		local star = decor(part(skyline, "Star", glint, position, color, Enum.Material.Neon))
		star.CFrame *= CFrame.Angles(0, 0, math.rad(45))
		star.CastShadow = false
		star.CanQuery = false
	end
	local moon = decor(
		part(
			skyline,
			"Winter Moon",
			Vector3.one * 11,
			Vector3.new(36, 46, -126),
			Color3.fromRGB(213, 230, 254),
			Enum.Material.Neon
		)
	)
	moon.Shape = Enum.PartType.Ball
	moon.CastShadow = false
	moon.CanQuery = false
end

local function setupLighting()
	pcall(function()
		Lighting.ClockTime = 0.25
		Lighting.Brightness = 1.8
		Lighting.ExposureCompensation = 0
		Lighting.EnvironmentDiffuseScale = 0.65
		Lighting.EnvironmentSpecularScale = 0.85
		Lighting.Ambient = Color3.fromRGB(72, 84, 118)
		Lighting.OutdoorAmbient = Color3.fromRGB(88, 112, 164)
		Lighting.ColorShift_Top = Color3.fromRGB(140, 184, 246)
		Lighting.GlobalShadows = true
		Lighting.FogColor = Color3.fromRGB(22, 34, 62)
		Lighting.FogStart = 45
		Lighting.FogEnd = 280
	end)
	pcall(function()
		(Lighting :: any).LightingStyle = Enum.LightingStyle.Realistic
	end)
	local atmosphere = Lighting:FindFirstChild("ExpressAtmosphere")
	if not atmosphere then
		local atmo = Instance.new("Atmosphere")
		atmo.Name = "ExpressAtmosphere"
		atmo.Density = 0.32
		atmo.Offset = 0.25
		atmo.Color = Color3.fromRGB(142, 174, 224)
		atmo.Decay = Color3.fromRGB(48, 66, 108)
		atmo.Glare = 0.35
		atmo.Haze = 2.0
		atmo.Parent = Lighting
	end
	if not Lighting:FindFirstChild("ExpressBloom") then
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "ExpressBloom"
		-- Playtest 1: snow and signs bloomed into a white glare. Only truly bright lights bloom now.
		bloom.Intensity = 0.3
		bloom.Size = 20
		bloom.Threshold = 1.8
		bloom.Parent = Lighting
	end
	if not Lighting:FindFirstChild("ExpressColorCorrection") then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "ExpressColorCorrection"
		cc.Brightness = 0
		cc.Contrast = 0.1
		cc.Saturation = 0.14
		cc.TintColor = Color3.fromRGB(238, 244, 255)
		cc.Parent = Lighting
	end
	if not Lighting:FindFirstChild("ExpressSky") then
		local sky = Instance.new("Sky")
		sky.Name = "ExpressSky"
		sky.StarCount = 3500
		sky.CelestialBodiesShown = true
		pcall(function()
			sky.MoonAngularSize = 14
		end)
		sky.Parent = Lighting
	end
	pcall(function()
		local terrain = workspace:FindFirstChildOfClass("Terrain")
		if terrain and not terrain:FindFirstChild("ExpressClouds") then
			local clouds = Instance.new("Clouds")
			clouds.Name = "ExpressClouds"
			clouds.Cover = 0.55
			clouds.Density = 0.65
			clouds.Color = Color3.fromRGB(185, 205, 235)
			clouds.Parent = terrain
		end
	end)
end

local function buildSnowfall(town: Model)
	local emitterPart =
		festiveProp(town, "Lobby Snowfall", Vector3.new(130, 1, 110), Vector3.new(0, 42, -5), snow)
	emitterPart.Transparency = 1
	emitterPart.CastShadow = false
	local snowEmitter = Instance.new("ParticleEmitter")
	snowEmitter.Name = "Snowflakes"
	snowEmitter.Color = ColorSequence.new(Color3.fromRGB(240, 248, 255))
	snowEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 0.14),
	})
	snowEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.85, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	snowEmitter.Lifetime = NumberRange.new(7, 11)
	snowEmitter.Rate = 48
	snowEmitter.Speed = NumberRange.new(4.5, 7)
	snowEmitter.SpreadAngle = Vector2.new(16, 16)
	snowEmitter.EmissionDirection = Enum.NormalId.Bottom
	snowEmitter.Parent = emitterPart
end

-- Lobby NPCs are NpcBuilder rigs dressed by EnemyModels.Costume, so the lobby client animates them with the same
-- clips as the run (NpcAnimSets "LobbyElf" / "LobbyConductor"); they wave when a player walks up.
local function lobbyNpc(
	town: Model,
	name: string,
	base: Vector3,
	costume: string,
	look: { [string]: any },
	scale: number
): (Model, BasePart, BasePart)
	-- Face +Z, toward the Shop Walk (rigs face -Z by default).
	local feet = CFrame.new(origin + base + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, math.pi, 0)
	local npc = NpcBuilder.Build({
		name = name,
		scale = scale,
		skin = look.skin,
		shirt = look.shirt,
		pants = look.pants,
		hat = look.hat,
		hatColor = look.hatColor,
		scarf = look.scarf,
		eyeColor = look.eyeColor,
		material = Enum.Material.SmoothPlastic,
		humanoid = false,
	}, feet)
	EnemyModels.Costume(npc, costume, look, scale)
	npc:SetAttribute("AnimSet", costume)
	npc:SetAttribute("LobbyNpc", true)
	npc:SetAttribute("Placeholder", true)
	for _, descendant in npc:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanTouch = false
		end
	end
	npc.Parent = town
	return npc, npc:FindFirstChild("Torso") :: BasePart, npc:FindFirstChild("Head") :: BasePart
end

local function nameTag(head: BasePart, name: string, text: string)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = name
	billboard.Size = UDim2.fromOffset(210, 58)
	billboard.StudsOffset = Vector3.new(0, 2.5, 0)
	billboard.MaxDistance = 55
	billboard.Parent = head
	local tag = Instance.new("TextLabel")
	tag.Size = UDim2.fromScale(1, 1)
	tag.BackgroundColor3 = Color3.fromRGB(17, 30, 40)
	tag.BackgroundTransparency = 0.2
	tag.Font = Enum.Font.GothamBold
	tag.TextColor3 = gold
	tag.TextScaled = true
	tag.Text = text
	tag.Parent = billboard
	local tagCorner = Instance.new("UICorner")
	tagCorner.CornerRadius = UDim.new(0, 8)
	tagCorner.Parent = tag
end

local function buildClassesElf(town: Model)
	-- Stands right beside the Crew Classes entrance facing the Shop Walk so players see the Elf immediately.
	local base = Vector3.new(-47.2, 0.12, 11.8)
	local elfGreen = Color3.fromRGB(32, 132, 72)
	local elf, torso, head = lobbyNpc(town, "Classes Elf", base, "LobbyElf", {
		skin = Color3.fromRGB(248, 206, 178),
		shirt = elfGreen,
		pants = elfGreen,
		hat = "ElfHat",
		hatColor = hollyRed,
		scarf = nil,
		eyeColor = Color3.fromRGB(31, 35, 55),
	}, 0.95)

	-- Festive display mat
	local mat = festiveProp(elf, "Elf Mat", Vector3.new(3.8, 0.12, 3.8), base, hollyRed, Enum.Material.Fabric)
	mat.Shape = Enum.PartType.Cylinder
	mat.CFrame *= CFrame.Angles(0, 0, math.pi / 2)

	-- Warm spotlight + overhead nameplate + interaction prompt
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 224, 160)
	light.Brightness = 1.4
	light.Range = 14
	light.Parent = torso
	nameTag(head, "ElfTag", "ELF QUARTERMASTER\nCrew Classes")
	prompt(torso, "ExpressClasses", "Talk to Elf", "Crew Classes")
end

local function buildTrainConductor(town: Model)
	-- Mirrors the Elf Quartermaster on the Train Shop side facing the Shop Walk.
	local base = Vector3.new(47.2, 0.12, 11.8)
	local navy = Color3.fromRGB(28, 44, 72)
	local npc, torso, head = lobbyNpc(town, "Train Shop Conductor", base, "LobbyConductor", {
		skin = Color3.fromRGB(242, 198, 170),
		shirt = burgundy,
		pants = navy,
		hat = "None",
		scarf = hollyRed,
		eyeColor = Color3.fromRGB(31, 35, 55),
	}, 1.05)

	local mat =
		festiveProp(npc, "Conductor Mat", Vector3.new(3.8, 0.12, 3.8), base, navy, Enum.Material.Fabric)
	mat.Shape = Enum.PartType.Cylinder
	mat.CFrame *= CFrame.Angles(0, 0, math.pi / 2)

	local lantern = npc:FindFirstChild("LanternGlow")
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 214, 146)
	light.Brightness = 1.4
	light.Range = 14
	light.Parent = if lantern then lantern else torso
	nameTag(head, "ConductorTag", "CHIEF CONDUCTOR\nTrain Shop")
	prompt(torso, "ExpressTrainShop", "Talk to Conductor", "Train Shop")
end

local function buildDonationSpot(town: Model): TextLabel
	local spot = model(town, "Donation Spot")
	local center = Vector3.new(35.5, 0, 34)
	local _, bannerTrim =
		sign(spot, "Donation Banner", "DONATIONS & GOALS", center + Vector3.new(0, 7.7, 0), 24, 2.3)
	-- Faces the lodge (read on the way out); the plaza side carries the same banner.
	signBack(bannerTrim, "DONATIONS & GOALS")
	-- The banner hangs between two posts behind its trim (clear of the goals board to the west).
	for _, side in { -1, 1 } do
		part(
			spot,
			"Banner Post",
			Vector3.new(0.42, 9, 0.42),
			center + Vector3.new(side * 12.4, 4.5, -0.53),
			darkWood,
			Enum.Material.Wood
		)
	end

	-- Centerpiece Donation Kiosk / Tip Jar Stand
	part(
		spot,
		"Donation Pedestal",
		Vector3.new(5.8, 2.4, 3.6),
		center + Vector3.new(0, 1.2, 0),
		darkWood,
		Enum.Material.Wood
	)
	part(
		spot,
		"Donation Counter",
		Vector3.new(6.4, 0.28, 4.1),
		center + Vector3.new(0, 2.52, 0),
		gold,
		Enum.Material.Metal
	)
	local jar = festiveProp(
		spot,
		"Donation Jar",
		Vector3.new(2.2, 2.2, 2.2),
		center + Vector3.new(0, 3.72, 0),
		Color3.fromRGB(185, 232, 255),
		Enum.Material.Glass
	)
	jar.Transparency = 0.35
	jar.Shape = Enum.PartType.Cylinder
	jar.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
	local coins = festiveProp(
		spot,
		"Donation Glow",
		Vector3.new(1.5, 1.2, 1.5),
		center + Vector3.new(0, 3.35, 0),
		gold,
		Enum.Material.Neon
	)
	coins.Shape = Enum.PartType.Cylinder
	coins.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 214, 118)
	glow.Brightness = 1.8
	glow.Range = 18
	glow.Parent = coins
	local standSign = sign(
		spot,
		"Donation Stand Sign",
		"SUPPORT THE EXPRESS\nDonate Robux",
		center + Vector3.new(0, 5.85, 0),
		6.8,
		1.9
	)
	-- Its posts stand on the counter top (2.66) rather than through the pedestal.
	for _, side in { -1, 1 } do
		part(
			spot,
			"Sign Post",
			Vector3.new(0.42, 2.24, 0.42),
			center + Vector3.new(side * 2.45, 2.66 + 1.12, -0.18),
			darkWood,
			Enum.Material.Wood
		)
	end
	prompt(standSign, "ExpressDonations", "Donate", "Donation Spot")

	-- Left side: Donation Goals Board
	local goalLabel = LobbyBuilder.Board(
		spot,
		"DonationGoalsBoard",
		Vector3.new(26, 3.7, 34),
		"DONATION GOALS\n\n0 / 100 R$\nNext: Warm Hearth"
	)
	return goalLabel
end

local function buildBaseLobbyExtras(town: Model)
	local extras = model(town, "Base Lobby Extras")

	-- Welcome Archway over the Station Walk (clears spawn sightline by > 6 studs)
	for _, side in { -1, 1 } do
		part(
			extras,
			"Welcome Arch Post",
			Vector3.new(0.95, 10.1, 0.95),
			Vector3.new(side * 6.8, 5.05, 51.5),
			darkWood,
			Enum.Material.Wood
		)
		lamp(extras, Vector3.new(side * 6.8, 8.2, 50.4), 14)
	end
	local archBeam = part(
		extras,
		"Welcome Arch Beam",
		Vector3.new(15.2, 1.2, 1.1),
		Vector3.new(0, 10.7, 51.5),
		darkWood,
		Enum.Material.Wood
	)
	-- The sign faces the lodge door; walking back from the plaza you read the beam instead.
	sign(extras, "Welcome Arch Sign", "NORTH POLE EXPRESS", Vector3.new(0, 10.7, 52.2), 13.6, 2.2)
	LobbyBuilder.Sign(archBeam, "NORTH POLE EXPRESS", Enum.NormalId.Front)

	-- What's New / Quick Guide Board outside Warming Lodge. Like the codes board beside the other canopy post it is
	-- read on the way out; its back (seen from the plaza) carries the same text.
	local howToPlay =
		"HOW TO PLAY\n1. Visit the Elf for a Class\n2. Step on a Boarding Pad\n3. Deliver presents and break the Frost Seals"
	local _, noticeTrim =
		sign(extras, "Welcome Notice Board", howToPlay, Vector3.new(11.2, 3.7, 57.8), 7.6, 3.5, true)
	signBack(noticeTrim, howToPlay)

	local codesText = "CODES & UPDATES\n" .. PromoCodes.Update .. "\nOpen the board for active codes"
	local codesBoard, codesTrim =
		sign(extras, "Codes & Updates Board", codesText, Vector3.new(-13, 3.7, 56), 8.4, 3.5, true)
	signBack(codesTrim, codesText)
	prompt(codesBoard, "ExpressCodes", "Read updates & redeem", "Codes & Updates")

	local groupStand = sign(
		extras,
		"Roblox Group Perk Stand",
		string.format("ROBLOX GROUP\n+%g%% RUN ORNAMENTS", SocialConfig.GroupOrnamentsBonus * 100),
		Vector3.new(-16, 4.2, 70),
		8.4,
		3.4,
		false,
		math.pi / 2
	)
	prompt(groupStand, "ExpressGroupPerk", "View perk", "Roblox Group")

	-- Holiday timetable near the Christmas tree, faced in enamel and aged brass.
	local calendar = model(extras, "Holiday Calendar")
	local calendarPosition = Vector3.new(-24, 3.7, 12)
	local dailySign =
		sign(calendar, "Holiday Calendar Board", "CHRISTMAS ADVENT", calendarPosition, 8.8, 3.65)
	dailySign.Material = Enum.Material.Metal
	prompt(dailySign, "ExpressDaily", "Open calendar", "Holiday Calendar")
	local fireworks: { ParticleEmitter } = {}
	for side = -1, 1, 2 do
		-- Posts outside the board's trim, tall enough that the lamps on them clear the board top.
		local post = calendarPosition + Vector3.new(side * 4.85, -0.95, -0.15)
		part(calendar, "Calendar Oak Post", Vector3.new(0.45, 5.5, 0.55), post, darkWood, Enum.Material.Wood)
		decor(
			part(
				calendar,
				"Calendar Brass Cap",
				Vector3.new(0.67, 0.24, 0.75),
				post + Vector3.new(0, 2.87, 0),
				gold,
				Enum.Material.Metal
			)
		)
		lamp(calendar, post + Vector3.new(0, 3.86, 0), 13)
		local fixture = decor(
			part(
				calendar,
				"New Year Firework Mount",
				Vector3.new(0.45, 0.45, 0.45),
				calendarPosition + Vector3.new(side * 14, 14, 10),
				gold
			)
		)
		fixture.Transparency = 1
		table.insert(
			fireworks,
			SeasonalLobby.BurstEmitter(fixture, if side < 0 then Color3.fromRGB(217, 189, 255) else gold)
		)
	end
	local face = dailySign:FindFirstChildOfClass("SurfaceGui")
	local label = face and face:FindFirstChildOfClass("TextLabel")
	if label then
		SeasonalLobby.Start(label, fireworks)
	end

	-- Quests & Milestones Board on the west plaza
	local questSign, questTrim = sign(
		extras,
		"Quests Board",
		"DAILY QUESTS\n& MILESTONES",
		Vector3.new(-22, 3.6, 23.2),
		6.8,
		2.8,
		true
	)
	signBack(questTrim, "DAILY QUESTS\n& MILESTONES")
	prompt(questSign, "ExpressQuests", "View quests", "Daily Quests")

	-- Gift Postbox & Holiday Shop Booth on the east plaza
	local holidaySign, holidayTrim = sign(
		extras,
		"Holiday Shop Booth",
		"HOLIDAY SHOP\n& PROMO CODES",
		Vector3.new(22, 3.6, 23.2),
		6.8,
		2.8,
		true
	)
	signBack(holidayTrim, "HOLIDAY SHOP\n& PROMO CODES")
	prompt(holidaySign, "ExpressHoliday", "Open shop", "Holiday & Codes")
	local postbox = part(
		extras,
		"Gift Postbox",
		Vector3.new(2.2, 3.8, 2.2),
		Vector3.new(24, 1.9, 8),
		hollyRed,
		Enum.Material.Metal
	)
	festiveProp(
		extras,
		"Postbox Cap",
		Vector3.new(2.6, 0.55, 2.6),
		Vector3.new(24, 4, 8),
		gold,
		Enum.Material.Metal
	)
	LobbyBuilder.Sign(postbox, "SEND\nA GIFT")
	LobbyBuilder.Sign(postbox, "SEND\nA GIFT", Enum.NormalId.Front)
	prompt(postbox, "ExpressGifts", "Send a gift", "Gift Postbox")

	-- Cozy Benches along the plaza
	for _, side in { -1, 1 } do
		local bx = side * 12
		local seat = Instance.new("Seat")
		seat.Name = "Plaza Bench Seat"
		seat.Anchored = true
		seat.CanCollide = true
		seat.Size = Vector3.new(5.2, 0.35, 1.6)
		seat.CFrame = CFrame.lookAt(origin + Vector3.new(bx, 1.35, 21), origin + Vector3.new(0, 1.35, 21))
		seat.Color = wood
		seat.Material = Enum.Material.Wood
		seat.Parent = extras
		part(
			extras,
			"Plaza Bench Back",
			Vector3.new(0.28, 1.5, 5.2),
			Vector3.new(bx + side * 0.72, 2.1, 21),
			darkWood,
			Enum.Material.Wood
		)
		for _, dz in { -2.1, 2.1 } do
			for _, dx in { -0.58, 0.58 } do
				part(
					extras,
					"Plaza Bench Leg",
					Vector3.new(0.24, 1.3, 0.24),
					Vector3.new(bx + dx, 0.62, 21 + dz),
					darkWood,
					Enum.Material.Wood
				)
			end
		end
	end

	-- Friendly Snowman near the north-west lawn (the lobby client rocks it gently: Wobble degrees)
	local sm = Vector3.new(-30, 0, -20)
	local lawnSnowman = model(extras, "Lobby Snowman")
	lawnSnowman:SetAttribute("Wobble", 3)
	festiveProp(
		lawnSnowman,
		"Snowman Base",
		Vector3.one * 3.1,
		sm + Vector3.new(0, 1.4, 0),
		snow,
		Enum.Material.Snow
	).Shape =
		Enum.PartType.Ball
	festiveProp(
		lawnSnowman,
		"Snowman Mid",
		Vector3.one * 2.3,
		sm + Vector3.new(0, 3.4, 0),
		snow,
		Enum.Material.Snow
	).Shape =
		Enum.PartType.Ball
	festiveProp(
		lawnSnowman,
		"Snowman Head",
		Vector3.one * 1.6,
		sm + Vector3.new(0, 4.9, 0),
		snow,
		Enum.Material.Snow
	).Shape =
		Enum.PartType.Ball
	festiveProp(
		lawnSnowman,
		"Snowman Scarf",
		Vector3.new(1.8, 0.38, 1.8),
		sm + Vector3.new(0, 4.2, 0),
		hollyRed,
		Enum.Material.Fabric
	)
	festiveProp(
		lawnSnowman,
		"Snowman Hat",
		Vector3.new(1.3, 1.2, 1.3),
		sm + Vector3.new(0, 6.0, 0),
		iron,
		Enum.Material.Fabric
	)
	festiveProp(
		lawnSnowman,
		"Snowman Nose",
		Vector3.new(0.26, 0.26, 0.85),
		sm + Vector3.new(0, 4.9, 0.9),
		Color3.fromRGB(245, 134, 48)
	)
end

-- Plaza dressing (lobby overhaul step 4): a shovelled loop path round the south lawn (the town tree, the small tree
-- and the snowman), snow banks along the Station Walk, low two-step drifts against the buildings and in the fence
-- corners, and a lamp post at each outer corner of the walks. All of it is decor: no collision, no ray hits.
local function buildPlazaDressing(town: Model)
	local dressing = model(town, "Plaza Dressing")
	local walk = Color3.fromRGB(132, 149, 175)
	local function flat(piece: Part): Part
		piece.CanQuery = false
		piece.CastShadow = false
		return piece
	end
	-- Loop path: down each side of the lawn (x ±38, clear of the shop floors at |x| 40 and the small tree's
	-- branches) from the Shop Walk to z -24, then in along z -24 to the Station Walk's edges (|x| 5.8).
	for _, side in { -1, 1 } do
		flat(
			decor(
				part(
					dressing,
					"Plaza Path",
					Vector3.new(3.6, 0.09, 34.6),
					Vector3.new(side * 38, 0.025, -8.5),
					walk,
					Enum.Material.Cobblestone
				)
			)
		)
		flat(
			decor(
				part(
					dressing,
					"Plaza Path",
					Vector3.new(30.4, 0.09, 3.6),
					Vector3.new(side * 21, 0.025, -24),
					walk,
					Enum.Material.Cobblestone
				)
			)
		)
	end

	-- A low drift: a wide bottom course and a narrower top one, `size` being the bottom course.
	local function drift(name: string, size: Vector3, position: Vector3)
		local low = Vector3.new(size.X, size.Y * 0.6, size.Z)
		local high = Vector3.new(size.X * 0.55, size.Y * 0.4, size.Z * 0.7)
		flat(
			decor(
				part(
					dressing,
					name,
					low,
					position + Vector3.new(0, low.Y / 2 - 0.05, 0),
					snow,
					Enum.Material.Snow
				)
			)
		)
		flat(
			decor(
				part(
					dressing,
					name,
					high,
					position + Vector3.new(0, low.Y - 0.05 + high.Y / 2, 0),
					snow,
					Enum.Material.Snow
				)
			)
		)
	end
	-- Snow banks either side of the Station Walk (|x| 5.8), shovelled off it: from the loop path to the Shop Walk,
	-- and from the Shop Walk to the Leaderboard and Donation Walks. They pass inside the path lantern posts.
	for _, side in { -1, 1 } do
		drift("Snow Bank", Vector3.new(1.2, 0.9, 29.8), Vector3.new(side * 6.45, 0, -6.95))
		drift("Snow Bank", Vector3.new(1.2, 0.9, 17.8), Vector3.new(side * 6.45, 0, 26.6))
	end
	-- Against the shops' outer side walls and backs, the lodge's sides and back, and in the four fence corners.
	for _, side in { -1, 1 } do
		drift("Snow Drift", Vector3.new(2.6, 1.3, 13), Vector3.new(side * 65.4, 0, 2))
		drift("Snow Drift", Vector3.new(15, 1.2, 2.4), Vector3.new(side * 52, 0, -7.8))
		drift("Snow Drift", Vector3.new(2.6, 1.3, 14), Vector3.new(side * 18.4, 0, 69))
		drift("Snow Drift", Vector3.new(5.5, 1.4, 5.5), Vector3.new(side * 104.6, 0, -76.9))
		drift("Snow Drift", Vector3.new(5.5, 1.4, 5.5), Vector3.new(side * 104.6, 0, 86.9))
	end
	drift("Snow Drift", Vector3.new(22, 1.3, 2.6), Vector3.new(0, 0, 78.95))

	-- Lit corners: a lantern on its own post just outside each south corner of the loop path and at the outer end
	-- of the Leaderboard and Donation Walks (same post and lantern as the Station Walk's path lanterns).
	for _, side in { -1, 1 } do
		for _, spot in { Vector3.new(side * 41, 0, -27), Vector3.new(side * 58.2, 0, 42.4) } do
			part(
				dressing,
				"Corner Lamp Post",
				Vector3.new(0.26, 8.45, 0.26),
				spot + Vector3.new(0, 4.12, 0),
				iron,
				Enum.Material.Metal
			)
			lamp(dressing, spot + Vector3.new(0, 9.23, 0), 18)
		end
	end
end

-- The world around the lobby, so it is no longer a square floating in the void: snowfields out to the horizon
-- (cut around the lobby's own Snowfield, so nothing overlaps), Track 01 running on into the trees both ways, a
-- ring of snowy pines, and snow-capped stepped mountains in the haze. All of it is cheap backdrop: blocky
-- 5-part pines, 4-layer mountains, anchored, no collision or ray hits outside the fence.
local SURROUND_RADIUS = 900
local function backdrop(piece: Part): Part
	piece.CanCollide = false
	piece.CanTouch = false
	piece.CanQuery = false
	return piece
end

local function voxelPine(parent: Instance, position: Vector3, height: number, rng: Random)
	local group = model(parent, "Backdrop Pine")
	backdrop(
		part(
			group,
			"Pine Trunk",
			Vector3.new(1.6, height * 0.22, 1.6),
			position + Vector3.new(0, height * 0.11, 0),
			darkWood,
			Enum.Material.Wood
		)
	)
	local needle = if rng:NextNumber() < 0.5 then pine else evergreen:Lerp(pine, 0.5)
	local top = 0
	for k = 0, 2 do
		local size = height * (0.5 - 0.13 * k)
		local thick = height * 0.26
		local y = height * (0.2 + 0.24 * k) + thick / 2
		local tier = backdrop(
			part(
				group,
				"Pine Tier",
				Vector3.new(size, thick, size),
				position + Vector3.new(0, y, 0),
				needle,
				Enum.Material.Grass
			)
		)
		tier.CFrame *= CFrame.Angles(0, if k % 2 == 1 then math.rad(45) else 0, 0)
		top = y + thick / 2
	end
	backdrop(
		part(
			group,
			"Pine Snow",
			Vector3.new(height * 0.2, 0.6, height * 0.2),
			position + Vector3.new(0, top + 0.3, 0),
			snow,
			Enum.Material.Snow
		)
	)
end

local function buildSurroundings(town: Model)
	local around = model(town, "Lobby Surroundings")
	local R = SURROUND_RADIUS
	-- The lobby's Snowfield covers x -110..110, z -82..92; these four slabs fill the rest.
	local x0, x1, z0, z1 = -110, 110, -82, 92
	local groundY = -0.53
	backdrop(
		part(
			around,
			"Far Snowfield",
			Vector3.new(2 * R, 1, R + z0),
			Vector3.new(0, groundY, (z0 - R) / 2),
			snow,
			Enum.Material.Snow
		)
	).CanCollide =
		true
	backdrop(
		part(
			around,
			"Far Snowfield",
			Vector3.new(2 * R, 1, R - z1),
			Vector3.new(0, groundY, (z1 + R) / 2),
			snow,
			Enum.Material.Snow
		)
	).CanCollide =
		true
	for _, side in { -1, 1 } do
		local inner = if side < 0 then -x0 else x1
		backdrop(
			part(
				around,
				"Far Snowfield",
				Vector3.new(R - inner, 1, z1 - z0),
				Vector3.new(side * (inner + R) / 2, groundY, (z0 + z1) / 2),
				snow,
				Enum.Material.Snow
			)
		).CanCollide =
			true
	end

	-- Track 01 carries on out of the station both ways (rails at z -52.5 / -57.5 on a sleeper bed at z -55).
	local runOut = 340
	for _, side in { -1, 1 } do
		local x = side * (82 + runOut / 2) -- from the station rails' ends, through the fence
		backdrop(
			part(
				around,
				"Distant Sleepers",
				Vector3.new(runOut, 0.19, 6.4),
				Vector3.new(x, 0.06, -55),
				darkWood,
				Enum.Material.WoodPlanks
			)
		)
		for _, z in { -52.5, -57.5 } do
			backdrop(
				part(
					around,
					"Distant Rail",
					Vector3.new(runOut, 0.28, 0.22),
					Vector3.new(x, 0.2, z),
					iron,
					Enum.Material.Metal
				)
			)
		end
	end

	-- A closer ring of low two-step hills (radius 280-340) that hides where the snowfield meets the haze, kept off
	-- the track corridor (z -55).
	local rng = Random.new(1225)
	local rock = Color3.fromRGB(86, 98, 126)
	type Hill = { centre: Vector3, reach: number }
	local hills: { Hill } = {}
	for i = 0, 7 do
		local angle = (i + 0.5) * math.pi / 4 + rng:NextNumber(-0.12, 0.12)
		local radius = rng:NextNumber(280, 340)
		local width = rng:NextNumber(90, 130)
		local depth = width * 0.7
		local height = rng:NextNumber(18, 30)
		local reach = math.sqrt(width * width + depth * depth) / 2
		local centre = Vector3.new(math.cos(angle) * radius, 0, -11 + math.sin(angle) * radius)
		local clearance = reach + 8 - math.abs(centre.Z + 55)
		if clearance > 0 then
			centre += Vector3.new(0, 0, if centre.Z > -55 then clearance else -clearance)
		end
		table.insert(hills, { centre = centre, reach = reach })
		for k = 0, 1 do
			local scale = 1 - k * 0.35
			local piece = backdrop(
				part(
					around,
					if k == 1 then "Hill Snowcap" else "Hill",
					Vector3.new(width * scale, height / 2, depth * scale),
					centre + Vector3.new(0, height / 2 * (k + 0.5), 0),
					if k == 1 then snow else rock:Lerp(snow, 0.55),
					if k == 1 then Enum.Material.Snow else Enum.Material.Slate
				)
			)
			piece.CFrame *= CFrame.Angles(0, -angle + k * 0.25, 0)
			piece.CastShadow = false
		end
	end

	-- Snowy pines outside the fence, clear of the track corridor and the hills: the first 25 crowd close round the
	-- fence (130-200 studs from the plaza), the rest scatter further out.
	local placed: { Vector3 } = {}
	local attempts = 0
	while #placed < 50 and attempts < 4000 do
		attempts += 1
		local p
		if #placed < 25 then
			local angle = rng:NextNumber(0, 2 * math.pi)
			local radius = rng:NextNumber(130, 200)
			p = Vector3.new(math.cos(angle) * radius, 0, -11 + math.sin(angle) * radius)
		else
			p = Vector3.new(rng:NextNumber(-280, 280), 0, rng:NextNumber(-290, 270))
		end
		local insideLobby = p.X > x0 - 18 and p.X < x1 + 18 and p.Z > z0 - 18 and p.Z < z1 + 18
		local onTrack = math.abs(p.Z + 55) < 16
		local crowded = false
		for _, other in placed do
			if (other - p).Magnitude < 16 then
				crowded = true
				break
			end
		end
		for _, hill in hills do
			if (hill.centre - p).Magnitude < hill.reach + 6 then
				crowded = true
				break
			end
		end
		if not insideLobby and not onTrack and not crowded then
			table.insert(placed, p)
			voxelPine(around, p, rng:NextNumber(16, 34), rng)
		end
	end

	-- Snow-capped stepped mountains in the haze all the way round: six courses, each narrower and turned a little
	-- further, the top two snow.
	for i = 0, 11 do
		local angle = i * math.pi / 6 + rng:NextNumber(-0.15, 0.15)
		local radius = rng:NextNumber(390, 470)
		local centre = Vector3.new(math.cos(angle) * radius, 0, -11 + math.sin(angle) * radius)
		local width = rng:NextNumber(150, 230)
		local height = rng:NextNumber(90, 150)
		local layer = height / 6
		for k = 0, 5 do
			local scale = 1 - k * 0.16
			local snowy = k >= 4
			local piece = backdrop(
				part(
					around,
					if snowy then "Mountain Snowcap" else "Mountain",
					Vector3.new(width * scale, layer, width * scale * 0.8),
					centre + Vector3.new(0, layer * (k + 0.5), 0),
					if snowy then snow elseif k == 3 then rock:Lerp(snow, 0.35) else rock,
					if snowy then Enum.Material.Snow else Enum.Material.Slate
				)
			)
			piece.CFrame *= CFrame.Angles(0, angle + k * 0.28, 0)
			piece.CastShadow = false
		end
	end
end

function LobbyBuilder.Build()
	setupLighting()
	local town = model(workspace, "Midnight Dream Town")
	-- Lobby ground: x -110..110, z -82..92 (station and track to the south, the lodge to the north).
	part(town, "Snowfield", Vector3.new(220, 1, 174), Vector3.new(0, -0.53, 5), snow, Enum.Material.Snow)
	local walk = Color3.fromRGB(132, 149, 175)
	decor(
		part(
			town,
			"Station Walk",
			Vector3.new(11.6, 0.09, 98),
			Vector3.new(0, 0.02, 9),
			walk,
			Enum.Material.Cobblestone
		)
	)
	decor(
		part(
			town,
			"Shop Walk",
			Vector3.new(120, 0.09, 8.4),
			Vector3.new(0, 0.03, 13),
			walk,
			Enum.Material.Cobblestone
		)
	)
	decor(
		part(
			town,
			"Leaderboard Walk",
			Vector3.new(50, 0.09, 5),
			Vector3.new(-31, 0.03, 38.5),
			walk,
			Enum.Material.Cobblestone
		)
	)
	decor(
		part(
			town,
			"Donation Walk",
			Vector3.new(50, 0.09, 5),
			Vector3.new(31, 0.03, 38.5),
			walk,
			Enum.Material.Cobblestone
		)
	)
	for _, side in { -1, 1 } do
		local edge =
			part(town, "Town Boundary", Vector3.new(1, 60, 174), Vector3.new(side * 110.7, 29.5, 5), snow)
		edge.Transparency = 1
		edge.CanQuery = false
		edge.CanTouch = false
		-- Visible wooden perimeter rails (split north/south of Track 01)
		for _, span in { { z = -69, len = 24 }, { z = 25, len = 130 } } do
			for _, railY in { 1.4, 2.8 } do
				part(
					town,
					"Perimeter Fence Rail",
					Vector3.new(0.28, 0.28, span.len),
					Vector3.new(side * 108.2, railY, span.z),
					darkWood,
					Enum.Material.Wood
				)
			end
		end
		for _, pz in { -80, -58, -40, -16, 8, 33, 58, 83 } do
			part(
				town,
				"Perimeter Fence Post",
				Vector3.new(0.45, 3.8, 0.45),
				Vector3.new(side * 108.2, 1.85, pz),
				darkWood,
				Enum.Material.Wood
			)
		end
	end
	for _, z in { -81.7, 91.7 } do
		local edge = part(town, "Town Boundary", Vector3.new(222, 60, 1), Vector3.new(0, 29.5, z), snow)
		edge.Transparency = 1
		edge.CanQuery = false
		edge.CanTouch = false
		local fenceZ = if z < 0 then -80.2 else 90.2
		for _, railY in { 1.4, 2.8 } do
			part(
				town,
				"Perimeter Fence Rail",
				Vector3.new(217, 0.28, 0.28),
				Vector3.new(0, railY, fenceZ),
				darkWood,
				Enum.Material.Wood
			)
		end
		for px = -96, 96, 32 do
			part(
				town,
				"Perimeter Fence Post",
				Vector3.new(0.45, 3.8, 0.45),
				Vector3.new(px, 1.85, fenceZ),
				darkWood,
				Enum.Material.Wood
			)
		end
	end

	local spawn = buildLodge(town)
	storefront(town, Vector3.new(-52, 0, 2), "Crew Classes", pine, "Classes")
	storefront(town, Vector3.new(52, 0, 2), "Train Shop", burgundy, "TrainShop")
	buildClassesElf(town)
	buildTrainConductor(town)
	-- Read from the lodge side; from the station side the backs point the same way, so their arrows flip.
	local _, crewTrim =
		sign(town, "Crew Wayfinding", "‹  CREW CLASSES", Vector3.new(-12, 3.6, 16.5), 8.3, 2, true)
	signBack(crewTrim, "CREW CLASSES  ›")
	local _, shopTrim =
		sign(town, "Shop Wayfinding", "TRAIN SHOP  ›", Vector3.new(12, 3.6, 16.5), 8.3, 2, true)
	signBack(shopTrim, "‹  TRAIN SHOP")
	-- Records row west of the walk and the donation spot east of it, both in front of the lodge and facing it, so
	-- they are read on the way out; the Leaderboard and Donation Walks run along their fronts.
	local _, recordsTrim =
		sign(town, "Leaderboard Sign", "RESCUE RECORDS", Vector3.new(-35.5, 7.7, 34), 24, 2.3)
	signBack(recordsTrim, "RESCUE RECORDS")
	for _, side in { -1, 1 } do
		part(
			town,
			"Banner Post",
			Vector3.new(0.42, 9, 0.42),
			Vector3.new(-35.5 + side * 12.4, 4.5, 34 - 0.53),
			darkWood,
			Enum.Material.Wood
		)
	end
	local donationGoalLabel = buildDonationSpot(town)
	local gate, pads = buildStation(town)
	buildScenery(town)
	buildBaseLobbyExtras(town)
	buildPlazaDressing(town)
	buildSnowfall(town)
	buildSurroundings(town)

	-- Santa's sleigh swoops in when the run vehicle is the sleigh (ExpressConfig.Vehicle.Kind); otherwise the train.
	local train: Model, horn: Sound?, beam: SpotLight, arrived: CFrame
	if ExpressConfig.Vehicle.Kind == "Sleigh" then
		train, horn, beam, arrived = buildSleigh(town)
	else
		train, horn, beam, arrived = buildTrain(town)
	end
	local parked = train:GetPivot()
	local closedGate = gate.CFrame
	local pivot: CFrameValue? = nil
	local motion: RBXScriptConnection? = nil
	local glide: Tween? = nil
	local opening: Tween? = nil

	local function resetArrival()
		if motion then
			motion:Disconnect()
			motion = nil
		end
		if glide then
			glide:Destroy()
			glide = nil
		end
		if opening then
			opening:Destroy()
			opening = nil
		end
		if pivot then
			pivot:Destroy()
			pivot = nil
		end
		if horn then
			horn:Stop()
		end
		beam.Enabled = false
		gate.CFrame = closedGate
		gate.CanCollide = true
		train:PivotTo(parked)
	end

	return {
		Model = town,
		Spawn = spawn,
		Pads = pads,
		DonationGoalLabel = donationGoalLabel,
		ResetArrival = resetArrival,
		Arrival = function()
			resetArrival()
			beam.Enabled = true
			if horn then
				horn:Play()
			end
			local approach = GameConfig.ArrivalSeconds * 0.75
			local position = Instance.new("CFrameValue")
			position.Value = parked
			pivot = position
			motion = position.Changed:Connect(function(value)
				train:PivotTo(value)
			end)
			local moving = TweenService:Create(
				position,
				TweenInfo.new(approach, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Value = arrived }
			)
			glide = moving
			moving:Play()
			task.wait(approach)
			moving:Cancel()
			train:PivotTo(arrived)
			gate.CanCollide = false
			local gateTween = TweenService:Create(
				gate,
				TweenInfo.new(GameConfig.ArrivalSeconds - approach, Enum.EasingStyle.Sine),
				{ CFrame = closedGate + Vector3.new(0, 5.8, 0) }
			)
			opening = gateTween
			gateTween:Play()
			task.wait(GameConfig.ArrivalSeconds - approach)
		end,
	}
end

function LobbyBuilder.Board(parent: Model, name: string, offset: Vector3, text: string): TextLabel
	local board = part(parent, name, Vector3.new(8.6, 5.6, 0.5), offset, darkWood, Enum.Material.Wood)
	for _, side in { -1, 1 } do
		part(
			parent,
			"Leaderboard Post",
			Vector3.new(0.45, 7.4, 0.58),
			offset + Vector3.new(side * 4.15, -0.76, -0.54), -- behind the board
			darkWood,
			Enum.Material.Wood
		)
	end
	return LobbyBuilder.Sign(board, text)
end

export type Lobby = typeof(LobbyBuilder.Build())
return table.freeze(LobbyBuilder)
