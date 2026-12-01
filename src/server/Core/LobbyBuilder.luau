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
local glass = Color3.fromRGB(153, 207, 239)
local iron = Color3.fromRGB(34, 47, 57)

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
	interaction.MaxActivationDistance = 11
	interaction.RequiresLineOfSight = false
	interaction.Parent = parent
end

function LobbyBuilder.Sign(parent: BasePart, message: string, face: Enum.NormalId?): TextLabel
	local surface = Instance.new("SurfaceGui")
	surface.Face = face or Enum.NormalId.Front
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

local function buildWindows(house: Model)
	for _, x in { -9, 9 } do
		local frame = part(
			house,
			"Window Frame",
			Vector3.new(6.2, 4.3, 0.45),
			Vector3.new(x, 5.45, -11),
			darkWood,
			Enum.Material.Wood
		)
		local pane = part(
			house,
			"Frosted Window",
			Vector3.new(5.7, 3.8, 0.5),
			Vector3.new(x, 5.45, -11),
			glass,
			Enum.Material.Glass
		)
		pane.Transparency = 0.28
		pane.CanCollide = false
		frame.CanCollide = false
		part(house, "Window Mullion", Vector3.new(0.2, 3.9, 0.62), Vector3.new(x, 5.45, -10.94), darkWood)
		part(house, "Window Crossbar", Vector3.new(5.85, 0.2, 0.62), Vector3.new(x, 5.45, -10.94), darkWood)
		part(
			house,
			"Snow on Sill",
			Vector3.new(6.45, 0.22, 1.1),
			Vector3.new(x, 3.4, -11.36),
			snow,
			Enum.Material.Snow
		)
	end
end

local function buildTree(house: Model)
	part(
		house,
		"Tree Trunk",
		Vector3.new(0.8, 2.5, 0.8),
		Vector3.new(-12, 1.4, 6.6),
		darkWood,
		Enum.Material.Wood
	)
	for i = 1, 4 do
		local width = 6.3 - i * 1.1
		local tier = part(
			house,
			"Fir Boughs",
			Vector3.new(width, 0.9, width),
			Vector3.new(-12, 1.35 + i * 0.9, 6.6),
			Color3.fromRGB(25, 76 + i * 9, 62),
			Enum.Material.Grass
		)
		tier.CFrame *= CFrame.Angles(0, i * 0.65, 0)
		for j = 1, 4 do
			local angle = (j + i * 0.3) * math.pi / 2
			local bulb = part(
				house,
				"Ornament",
				Vector3.one * 0.34,
				Vector3.new(
					-12 + math.sin(angle) * width * 0.48,
					1.34 + i * 0.9,
					6.6 + math.cos(angle) * width * 0.48
				),
				if j % 2 == 0 then red else gold,
				Enum.Material.Neon
			)
			bulb.Shape = Enum.PartType.Ball
			bulb.CanCollide = false
		end
	end
	local topper =
		part(house, "Tree Topper", Vector3.one * 0.64, Vector3.new(-12, 5.65, 6.6), gold, Enum.Material.Neon)
	topper.CFrame *= CFrame.Angles(0, 0, math.rad(45))
	for i = 1, 3 do
		local x = -14 + i * 1.5
		part(
			house,
			"Present",
			Vector3.new(1.2, 0.8, 1.15),
			Vector3.new(x, 0.72, 4.4),
			if i % 2 == 0 then red else Color3.fromRGB(40, 106, 107)
		)
		part(house, "Ribbon", Vector3.new(0.2, 0.82, 1.17), Vector3.new(x, 0.73, 4.4), gold)
	end
end

local function buildFireplace(house: Model)
	local brick = Color3.fromRGB(106, 65, 62)
	part(house, "Chimney", Vector3.new(5.5, 9.1, 1), Vector3.new(11, 4.6, 10.1), brick, Enum.Material.Brick)
	for _, x in { 8.3, 13.7 } do
		part(
			house,
			"Hearth Pillar",
			Vector3.new(1.2, 3.5, 2),
			Vector3.new(x, 1.8, 9.6),
			brick,
			Enum.Material.Brick
		)
	end
	part(house, "Mantel", Vector3.new(7, 0.45, 2.5), Vector3.new(11, 3.7, 9.5), darkWood, Enum.Material.Wood)
	local hearth = part(
		house,
		"Hearth",
		Vector3.new(6.9, 0.42, 3.4),
		Vector3.new(11, 0.45, 9.15),
		iron,
		Enum.Material.Slate
	)
	local fire = Instance.new("Fire")
	fire.Size = 4.2
	fire.Heat = 5
	fire.Parent = hearth
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 151, 70)
	glow.Brightness = 2.6
	glow.Range = 23
	glow.Parent = hearth
end

local function buildTrain(parent: Model): (Model, Sound?, SpotLight)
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
	model:PivotTo(base.CFrame + Vector3.new(-106, 0, 0))
	return model, horn, beam
end

function LobbyBuilder.Build()
	local house = Instance.new("Model")
	house.Name = "Midnight Rescue Lodge"
	house:SetAttribute("Placeholder", true)
	part(house, "Snowfield", Vector3.new(168, 1, 88), Vector3.new(0, -0.65, -15), snow, Enum.Material.Snow)
	part(house, "Pine Floor", Vector3.new(34, 0.6, 22), Vector3.new(0, 0, 0), wood, Enum.Material.WoodPlanks)
	part(
		house,
		"Back Wall",
		Vector3.new(34, 9.5, 0.65),
		Vector3.new(0, 4.75, 11),
		wood,
		Enum.Material.WoodPlanks
	)
	for _, x in { -17, 17 } do
		part(
			house,
			"Side Wall",
			Vector3.new(0.65, 9.5, 22),
			Vector3.new(x, 4.75, 0),
			wood,
			Enum.Material.WoodPlanks
		)
	end
	for _, x in { -15.25, 15.25, -4.9, 4.9 } do
		part(
			house,
			"Front Column",
			Vector3.new(if math.abs(x) > 10 then 3.5 else 2.1, 9.5, 0.65),
			Vector3.new(x, 4.75, -11),
			wood,
			Enum.Material.WoodPlanks
		)
	end
	part(
		house,
		"Front Wall Top",
		Vector3.new(34, 2.1, 0.65),
		Vector3.new(0, 8.55, -11),
		wood,
		Enum.Material.WoodPlanks
	)
	for _, x in { -9.75, 9.75 } do
		part(
			house,
			"Below Window",
			Vector3.new(7.9, 3.35, 0.65),
			Vector3.new(x, 1.67, -11),
			wood,
			Enum.Material.WoodPlanks
		)
	end
	part(
		house,
		"Snowbound Roof",
		Vector3.new(37, 0.85, 24.5),
		Vector3.new(0, 9.9, 0),
		snow,
		Enum.Material.Snow
	)
	part(
		house,
		"Woven Runner",
		Vector3.new(4.4, 0.08, 15),
		Vector3.new(0, 0.35, 0),
		red,
		Enum.Material.Fabric
	)
	local door = part(
		house,
		"Front Door",
		Vector3.new(7.8, 7.25, 0.6),
		Vector3.new(0, 3.95, -11.02),
		darkWood,
		Enum.Material.Wood
	)
	local doorway = door.CFrame
	local hinge = doorway * CFrame.new(-3.9, 0, 0)
	local open = hinge * CFrame.Angles(0, math.rad(100), 0) * CFrame.new(3.9, 0, 0)
	buildWindows(house)
	buildTree(house)
	buildFireplace(house)

	local board =
		part(house, "Class Board", Vector3.new(10, 4.4, 0.3), Vector3.new(-3.3, 4.5, 10.62), darkWood)
	LobbyBuilder.Sign(board, "CREW CLASSES\nChoose your role")
	prompt(board, "ExpressClasses", "Browse Classes", "Crew Board")
	local boarding = part(
		house,
		"Boarding Zone",
		Vector3.new(8, 0.15, 4.5),
		Vector3.new(0, 0.38, -7.4),
		Color3.fromRGB(38, 89, 77),
		Enum.Material.Fabric
	)
	prompt(boarding, "ExpressBoarding", "Open Boarding", "Midnight Departure")
	local platform = part(
		house,
		"Boarding Platform",
		Vector3.new(62, 0.5, 9),
		Vector3.new(0, 0.04, -17.2),
		wood,
		Enum.Material.WoodPlanks
	)
	prompt(platform, "ExpressPlatform", "Open Boarding", "Track 01")
	for _, z in { -24.2, -27.8 } do
		part(house, "Rail", Vector3.new(154, 0.29, 0.26), Vector3.new(0, 0.15, z), iron, Enum.Material.Metal)
	end
	for x = -75, 75, 5 do
		part(
			house,
			"Sleeper",
			Vector3.new(1.15, 0.22, 5.1),
			Vector3.new(x, 0, -26),
			darkWood,
			Enum.Material.Wood
		)
	end
	for _, x in { -21, 21 } do
		part(
			house,
			"Lamp Post",
			Vector3.new(0.42, 6, 0.42),
			Vector3.new(x, 3.1, -19),
			iron,
			Enum.Material.Metal
		)
		local lantern = part(
			house,
			"Platform Lantern",
			Vector3.new(1.2, 1.25, 1.2),
			Vector3.new(x, 6.2, -19),
			gold,
			Enum.Material.Neon
		)
		local light = Instance.new("PointLight")
		light.Color = gold
		light.Range = 17
		light.Brightness = 2
		light.Parent = lantern
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Express Lobby Spawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Size = Vector3.new(6, 0.8, 4)
	spawn.Position = origin + Vector3.new(0, 0.75, 5.5)
	spawn.Parent = house

	local train, horn, beam = buildTrain(house)
	local start = train:GetPivot()
	local arrived = start + Vector3.new(106, 0, 0)
	house.Parent = workspace
	return {
		Model = house,
		Spawn = spawn,
		Arrival = function()
			door.CFrame = doorway
			door.CanCollide = true
			train:PivotTo(start)
			beam.Enabled = true
			if horn then
				horn:Play()
			end
			local position = Instance.new("CFrameValue")
			position.Value = start
			local motion = position.Changed:Connect(function(value)
				train:PivotTo(value)
			end)
			local glide = TweenService:Create(
				position,
				TweenInfo.new(3.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Value = arrived }
			)
			glide:Play()
			task.wait(3.75)
			glide:Cancel()
			motion:Disconnect()
			position:Destroy()
			train:PivotTo(arrived)
			door.CanCollide = false
			local opening =
				TweenService:Create(door, TweenInfo.new(1.25, Enum.EasingStyle.Sine), { CFrame = open })
			opening:Play()
			task.wait(GameConfig.ArrivalSeconds - 3.75)
			opening:Cancel()
			door.CFrame = open
			beam.Enabled = false
		end,
	}
end

function LobbyBuilder.Board(parent: Model, name: string, offset: Vector3, text: string): TextLabel
	local board = part(parent, name, Vector3.new(4.85, 4.6, 0.36), offset, darkWood, Enum.Material.Wood)
	board.CFrame *= CFrame.Angles(0, math.rad(90), 0)
	return LobbyBuilder.Sign(board, text)
end

export type Lobby = typeof(LobbyBuilder.Build())
return table.freeze(LobbyBuilder)
