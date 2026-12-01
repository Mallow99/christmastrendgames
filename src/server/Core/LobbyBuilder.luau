--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)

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
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(600, 270)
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

local function buildTrain(parent: Model): (Model, Sound?, SpotLight, CFrame)
	local model = Instance.new("Model")
	model.Name = "Midnight Arrival Train"
	model:SetAttribute("Placeholder", true)
	model.Parent = parent
	local base =
		part(model, "Locomotive", Vector3.new(15, 3.3, 6), Vector3.new(0, 2.5, -26), red, Enum.Material.Metal)
	model.PrimaryPart = base
	part(model, "Cab", Vector3.new(5.4, 5, 5.8), Vector3.new(-4.7, 4.8, -26), iron, Enum.Material.Metal)
	part(model, "Roof", Vector3.new(6.1, 0.45, 6.5), Vector3.new(-4.7, 7.38, -26), snow)
	part(model, "Boiler", Vector3.new(9, 3.4, 4.6), Vector3.new(2, 4.15, -26), iron, Enum.Material.Metal)
	part(
		model,
		"Smokestack",
		Vector3.new(1.3, 2.4, 1.3),
		Vector3.new(4.7, 6.3, -26),
		iron,
		Enum.Material.Metal
	)
	for _, x in { -5.4, 0, 5.1 } do
		for _, z in { -28.75, -23.25 } do
			local wheel = part(
				model,
				"Wheel",
				Vector3.new(0.5, 2.8, 2.8),
				Vector3.new(x, 1.65, z),
				iron,
				Enum.Material.Metal
			)
			wheel.Shape = Enum.PartType.Cylinder
			wheel.CFrame *= CFrame.Angles(0, math.pi / 2, 0)
		end
	end
	local lamp =
		part(model, "Headlight", Vector3.new(1, 1, 0.75), Vector3.new(6.7, 5, -23), gold, Enum.Material.Neon)
	local beam = Instance.new("SpotLight")
	beam.Face = Enum.NormalId.Back
	beam.Color = Color3.fromRGB(255, 218, 145)
	beam.Angle = 80
	beam.Range = 42
	beam.Brightness = 8
	beam.Enabled = false
	beam.Parent = lamp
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
		end
	end
	local arrival = base.CFrame + Vector3.new(0, 0, -29)
	model:PivotTo(arrival + Vector3.new(-106, 0, 0))
	return model, horn, beam, arrival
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

local function sign(
	parent: Instance,
	name: string,
	text: string,
	position: Vector3,
	width: number,
	height: number
): Part
	local board = decor(part(parent, name, Vector3.new(width, height, 0.45), position, iron))
	decor(
		part(
			parent,
			"Sign Brass Trim",
			Vector3.new(width + 0.32, height + 0.28, 0.2),
			position - Vector3.new(0, 0, 0.22),
			gold,
			Enum.Material.Metal
		)
	)
	LobbyBuilder.Sign(board, text)
	return board
end

local function roof(parent: Instance, center: Vector3, width: number, depth: number)
	local angle = math.rad(22)
	local length = width / (2 * math.cos(angle))
	for _, side in { -1, 1 } do
		local position = center + Vector3.new(side * width / 4, 0, 0)
		local rotation = CFrame.Angles(0, 0, -side * angle)
		local panel =
			part(parent, "Slate Roof", Vector3.new(length, 0.75, depth), position, slate, Enum.Material.Slate)
		panel.CFrame *= rotation
		local cap = decor(
			part(
				parent,
				"Snow on Roof",
				Vector3.new(length + 0.35, 0.38, depth + 0.35),
				position + Vector3.new(0, 0.52, 0),
				snow,
				Enum.Material.Snow
			)
		)
		cap.CFrame *= rotation
	end
end

local function window(parent: Instance, position: Vector3)
	decor(part(parent, "Window Frame", Vector3.new(5.1, 4.4, 0.5), position, darkWood, Enum.Material.Wood))
	decor(
		part(
			parent,
			"Window Glow",
			Vector3.new(4.32, 3.65, 0.52),
			position + Vector3.new(0, 0, 0.1),
			gold,
			Enum.Material.Neon
		)
	)
	for _, size in { Vector3.new(0.19, 3.75, 0.22), Vector3.new(4.45, 0.19, 0.22) } do
		decor(part(parent, "Window Lattice", size, position + Vector3.new(0, 0, 0.43), darkWood))
	end
	decor(
		part(
			parent,
			"Frosted Sill",
			Vector3.new(5.32, 0.26, 1.35),
			position + Vector3.new(0, -2.05, 0.41),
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
		Vector3.new(24, 9, 0.65),
		center + Vector3.new(0, 4.5, -8.2),
		color,
		Enum.Material.WoodPlanks
	)
	for _, side in { -1, 1 } do
		part(
			shop,
			"Side Wall",
			Vector3.new(0.65, 9, 17),
			center + Vector3.new(side * 11.7, 4.5, 0),
			color,
			Enum.Material.WoodPlanks
		)
		part(
			shop,
			"Front Window Wall",
			Vector3.new(8.3, 9, 0.65),
			center + Vector3.new(side * 7.8, 4.5, 8.2),
			color,
			Enum.Material.WoodPlanks
		)
		window(shop, center + Vector3.new(side * 7.8, 4.4, 8.64))
		lamp(shop, center + Vector3.new(side * 4, 6.9, 9.05), 11)
	end
	part(
		shop,
		"Door Header",
		Vector3.new(7.5, 2.4, 0.7),
		center + Vector3.new(0, 7.8, 8.2),
		darkWood,
		Enum.Material.Wood
	)
	part(shop, "Shop Step", Vector3.new(8, 0.26, 3), center + Vector3.new(0, 0.05, 9.5), slate)
	roof(shop, center + Vector3.new(0, 10.5, 0), 27, 19.5)
	sign(shop, "Storefront Sign", string.upper(stock), center + Vector3.new(0, 8.55, 8.95), 13.5, 2.65)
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
	local shaft, radius, thickness = 11 * scale, 2.7 * scale, 1.05 * scale
	local shaftSegments, arcSegments = 9, 9
	for step = 1, shaftSegments do
		table.insert(points, foot + Vector3.new(0, shaft * step / shaftSegments, 0))
	end
	for step = 1, arcSegments do
		local angle = math.pi * step / arcSegments
		table.insert(
			points,
			foot + Vector3.new(hookSide * radius * (1 - math.cos(angle)), shaft + radius * math.sin(angle), 0)
		)
	end
	for index = 2, #points do
		local first, second = points[index - 1], points[index]
		local delta = second - first
		local stripe = if index % 2 == 0 then red else cream
		local cylinder = decor(
			part(
				group,
				"Peppermint Stripe",
				Vector3.new(delta.Magnitude + 0.08, thickness, thickness),
				(first + second) / 2,
				stripe,
				Enum.Material.SmoothPlastic
			)
		)
		cylinder.Shape = Enum.PartType.Cylinder
		cylinder.CFrame *= CFrame.Angles(0, 0, math.atan2(delta.Y, delta.X))
		if index > shaftSegments + 1 then
			local joint = decor(
				part(
					group,
					"Rounded Peppermint Joint",
					Vector3.one * thickness,
					second,
					stripe,
					Enum.Material.SmoothPlastic
				)
			)
			joint.Shape = Enum.PartType.Ball
		end
	end
end

local function fir(parent: Instance, position: Vector3, height: number, festive: boolean?)
	local group = model(parent, if festive then "Lantern Tree" else "Snow Fir")
	decor(
		part(
			group,
			"Trunk",
			Vector3.new(1.1, height * 0.6, 1.1),
			position + Vector3.new(0, height * 0.3, 0),
			darkWood,
			Enum.Material.Wood
		)
	)
	for tier = 1, 4 do
		local width = height * (0.83 - 0.15 * tier)
		local center = position + Vector3.new(0, height * (0.13 + 0.16 * tier), 0)
		local branches = decor(
			part(
				group,
				"Fir Tier",
				Vector3.new(width, height * 0.28, width),
				center,
				if tier % 2 == 0 then pine else Color3.fromRGB(28, 59, 74)
			)
		)
		branches.Shape = Enum.PartType.Ball
		local cap = decor(
			part(
				group,
				"Fir Snow",
				Vector3.new(width * 0.82, height * 0.13, width * 0.82),
				center + Vector3.new(0, height * 0.08, 0),
				snow,
				Enum.Material.Snow
			)
		)
		cap.Shape = Enum.PartType.Ball
		if festive then
			for index = 1, 6 do
				local angle = index * math.pi / 3 + tier * 0.33
				local offset = Vector3.new(
					math.cos(angle) * width * 0.44,
					-height * 0.02,
					math.sin(angle) * width * 0.44
				)
				local bauble = decor(
					part(
						group,
						"Tree Light",
						Vector3.one * 0.48,
						center + offset,
						if index % 2 == 0 then gold else Color3.fromRGB(244, 118, 126),
						Enum.Material.Neon
					)
				)
				bauble.Shape = Enum.PartType.Ball
			end
		end
	end
	if festive then
		local tip = decor(
			part(
				group,
				"Crown Lantern",
				Vector3.one * 1.24,
				position + Vector3.new(0, height * 0.97, 0),
				gold,
				Enum.Material.Neon
			)
		)
		tip.CFrame *= CFrame.Angles(0, 0, math.rad(45))
		lamp(group, position + Vector3.new(0, height * 0.79, 0), 17)
	end
end

local function buildLodge(town: Model): SpawnLocation
	local lodge = model(town, "Warming Lodge")
	part(
		lodge,
		"Lodge Floor",
		Vector3.new(34, 0.5, 19),
		Vector3.new(0, 0.04, 44),
		wood,
		Enum.Material.WoodPlanks
	)
	part(
		lodge,
		"Lodge Back",
		Vector3.new(34, 9.5, 0.6),
		Vector3.new(0, 4.75, 53.3),
		darkWood,
		Enum.Material.WoodPlanks
	)
	for _, side in { -1, 1 } do
		part(
			lodge,
			"Lodge Side",
			Vector3.new(0.6, 9.5, 19),
			Vector3.new(side * 16.75, 4.75, 44),
			wood,
			Enum.Material.WoodPlanks
		)
		part(
			lodge,
			"Canopy Post",
			Vector3.new(0.88, 9.8, 0.88),
			Vector3.new(side * 13.7, 4.9, 34.7),
			wood,
			Enum.Material.Wood
		)
		lamp(lodge, Vector3.new(side * 13.7, 5.7, 34.1), 17)
	end
	part(
		lodge,
		"Lodge Eave",
		Vector3.new(33.9, 1.45, 0.8),
		Vector3.new(0, 8.85, 34.5),
		wood,
		Enum.Material.Wood
	)
	roof(lodge, Vector3.new(0, 10.75, 44.3), 37, 21)
	part(
		lodge,
		"Lodge Runner",
		Vector3.new(8.25, 0.1, 17),
		Vector3.new(0, 0.34, 44),
		burgundy,
		Enum.Material.Fabric
	)
	part(lodge, "Lodge Step", Vector3.new(16, 0.25, 3.4), Vector3.new(0, 0.1, 33.7), slate)
	sign(lodge, "Warming Lodge Sign", "WARMING LODGE", Vector3.new(0, 9.4, 35.1), 13, 2.3)
	local hearth = part(
		lodge,
		"Hearth",
		Vector3.new(5.6, 0.55, 3.3),
		Vector3.new(-10.2, 0.5, 50.5),
		slate,
		Enum.Material.Brick
	)
	part(
		lodge,
		"Hearth Mantel",
		Vector3.new(6.4, 0.7, 2),
		Vector3.new(-10.2, 3.1, 51.8),
		wood,
		Enum.Material.Wood
	)
	for _, x in { -12.55, -7.85 } do
		part(
			lodge,
			"Hearth Stone",
			Vector3.new(0.9, 2.8, 1.1),
			Vector3.new(x, 1.6, 51.8),
			slate,
			Enum.Material.Brick
		)
	end
	local fire = Instance.new("Fire")
	fire.Size = 3
	fire.Heat = 5
	fire.Parent = hearth
	lamp(lodge, Vector3.new(-10.2, 2.4, 51), 14)
	local guide =
		sign(lodge, "Travel Guide", "FIRST TRIP?\nRead the travel guide", Vector3.new(9.6, 3.7, 45), 7, 3.25)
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
	spawn.CFrame = CFrame.new(origin + Vector3.new(0, 0.85, 44.5))
	spawn.Parent = lodge
	return spawn
end

local function buildStation(town: Model): Part
	local station = model(town, "Boarding Station")
	part(
		station,
		"Boarding Platform",
		Vector3.new(61, 0.7, 12),
		Vector3.new(0, 0.23, -45.5),
		wood,
		Enum.Material.WoodPlanks
	)
	part(station, "Platform Step", Vector3.new(59, 0.28, 3), Vector3.new(0, 0.1, -39), slate)
	decor(part(station, "Platform Edge", Vector3.new(60.6, 0.14, 0.45), Vector3.new(0, 0.63, -50.25), gold))
	for _, x in { -28, -12, 12, 28 } do
		part(station, "Canopy Column", Vector3.new(1, 9, 1), Vector3.new(x, 4.85, -42.1), iron)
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
	local ticket = sign(
		station,
		"Crew Queue Sign",
		"CREW QUEUE\nCreate or join a crew",
		Vector3.new(8.1, 3.8, -33.9),
		7.2,
		3.2
	)
	prompt(ticket, "ExpressBoarding", "Open boarding", "Crew Queue")
	local platformMarker =
		decor(part(station, "Platform Prompt", Vector3.one, Vector3.new(0, 2.2, -46.8), gold))
	platformMarker.Transparency = 1
	platformMarker.CanQuery = false
	prompt(platformMarker, "ExpressPlatform", "Open boarding", "Track 01")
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
		Vector3.new(0.6, 6.2, 0.62),
		Vector3.new(-5.8, 3.32, -40),
		iron,
		Enum.Material.Metal
	)
	part(
		station,
		"Gate Post",
		Vector3.new(0.6, 6.2, 0.62),
		Vector3.new(5.8, 3.32, -40),
		iron,
		Enum.Material.Metal
	)
	LobbyBuilder.Sign(gate, "TRACK 01")
	for _, x in { -20, 20 } do
		part(
			station,
			"Platform Fence",
			Vector3.new(26, 2.45, 0.48),
			Vector3.new(x, 1.42, -40),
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
	return gate
end

local function buildScenery(town: Model)
	local scenery = model(town, "Town Scenery")
	for _, side in { -1, 1 } do
		for _, z in { 26, -9, -30 } do
			candyCane(
				scenery,
				Vector3.new(side * (if z == -9 then 14 else 12), 0, z),
				if z == -30 then 1.12 else 0.85,
				-side
			)
		end
		for _, z in { 39, 0, -19, -37, -67 } do
			fir(
				scenery,
				Vector3.new(side * (if z == -67 then 51 else 67), 0, z),
				if z % 2 == 0 then 12 else 16
			)
		end
		for _, z in { 20, -16 } do
			local position = Vector3.new(side * 7.4, 0, z)
			part(
				scenery,
				"Path Lantern Post",
				Vector3.new(0.26, 5.5, 0.26),
				position + Vector3.new(0, 2.75, 0),
				iron,
				Enum.Material.Metal
			)
			lamp(scenery, position + Vector3.new(0, 5.6, 0), 12)
		end
		for i = 1, 4 do
			local drift = decor(
				part(
					scenery,
					"Snowdrift",
					Vector3.new(8 + i, 1.75, 6 + i),
					Vector3.new(side * (60 + i * 3.4), 0.2, -38 + 21 * i),
					snow,
					Enum.Material.Snow
				)
			)
			drift.Shape = Enum.PartType.Ball
		end
	end
	fir(scenery, Vector3.new(-21.5, 0, -22), 14, true)
	fir(scenery, Vector3.new(22.5, 0, -23.5), 11, true)

	local skyline = model(town, "Dream Skyline")
	local random = Random.new(414)
	for index = 1, 44 do
		local size = random:NextNumber(0.19, 0.59)
		local position = Vector3.new(
			random:NextNumber(-112, 112),
			random:NextNumber(16, 88),
			random:NextNumber(-154, -101)
		)
		local color = if index % 4 == 0 then Color3.fromRGB(175, 208, 244) else cream
		local star = decor(part(skyline, "Star", Vector3.one * size, position, color, Enum.Material.Neon))
		star.CFrame *= CFrame.Angles(0, 0, math.rad(45))
		star.CastShadow = false
		star.CanQuery = false
	end
	local moon = decor(
		part(
			skyline,
			"Winter Moon",
			Vector3.one * 8,
			Vector3.new(32, 36, -126),
			Color3.fromRGB(213, 230, 254),
			Enum.Material.Neon
		)
	)
	moon.Shape = Enum.PartType.Ball
	moon.CastShadow = false
	moon.CanQuery = false
end

function LobbyBuilder.Build()
	local town = model(workspace, "Midnight Dream Town")
	part(town, "Snowfield", Vector3.new(166, 1, 142), Vector3.new(0, -0.53, -11), snow, Enum.Material.Snow)
	local walk = Color3.fromRGB(132, 149, 175)
	decor(
		part(
			town,
			"Station Walk",
			Vector3.new(11.6, 0.09, 74),
			Vector3.new(0, 0.02, -3),
			walk,
			Enum.Material.Cobblestone
		)
	)
	decor(
		part(
			town,
			"Shop Walk",
			Vector3.new(88, 0.09, 8.4),
			Vector3.new(0, 0.03, 13),
			walk,
			Enum.Material.Cobblestone
		)
	)
	decor(
		part(
			town,
			"Leaderboard Walk",
			Vector3.new(45, 0.09, 5),
			Vector3.new(-27, 0.03, 42),
			walk,
			Enum.Material.Cobblestone
		)
	)
	for _, side in { -1, 1 } do
		local edge =
			part(town, "Town Boundary", Vector3.new(1, 8, 142), Vector3.new(side * 82.7, 3.5, -11), snow)
		edge.Transparency = 1
		edge.CanQuery = false
		edge.CanTouch = false
	end
	for _, z in { -81.7, 59.7 } do
		local edge = part(town, "Town Boundary", Vector3.new(166, 8, 1), Vector3.new(0, 3.5, z), snow)
		edge.Transparency = 1
		edge.CanQuery = false
		edge.CanTouch = false
	end

	local spawn = buildLodge(town)
	storefront(town, Vector3.new(-36, 0, 2), "Crew Classes", pine, "Classes")
	storefront(town, Vector3.new(36, 0, 2), "Train Shop", burgundy, "TrainShop")
	sign(town, "Crew Wayfinding", "‹  CREW CLASSES", Vector3.new(-12, 3.6, 16.5), 8.3, 2)
	sign(town, "Shop Wayfinding", "TRAIN SHOP  ›", Vector3.new(12, 3.6, 16.5), 8.3, 2)
	sign(town, "Leaderboard Sign", "RESCUE RECORDS", Vector3.new(-39.5, 7.7, 38.2), 24, 2.3)
	local gate = buildStation(town)
	buildScenery(town)

	local train, horn, beam, arrived = buildTrain(town)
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
			offset + Vector3.new(side * 4.15, -0.76, -0.23),
			darkWood,
			Enum.Material.Wood
		)
	end
	return LobbyBuilder.Sign(board, text)
end

export type Lobby = typeof(LobbyBuilder.Build())
return table.freeze(LobbyBuilder)
