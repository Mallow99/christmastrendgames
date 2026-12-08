--!strict
-- Feel layer for the North Pole Express (presentation only):
--   * Train rattle & sway on the camera (Humanoid.CameraOffset) plus a slight speed FOV while riding.
--   * Weapon recoil kick and a little screen shake from WeaponClient's fire hook.
--   * Directional damage vignette: the screen edge facing the attacker flashes red.
--   * Blizzard screen particles and frosted screen edges at night / in a whiteout.
--   * A soft volumetric beam in front of the locomotive headlight, stronger in fog.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ClientRun = require(script.Parent.ClientRun)
local NpcAnimator = require(script.Parent.NpcAnimator)
local TrainEffectsClient = require(script.Parent.TrainEffectsClient)
local WeaponClient = require(script.Parent.WeaponClient)

local CameraJuiceClient = {}

local localPlayer = Players.LocalPlayer
local started = false
local rng = Random.new()

local RECOIL: { [string]: number } = {
	CandyCaneRifle = 0.85,
	IcicleShotgun = 3.6,
	PeppermintRevolver = 1.6,
	FrostbiteCarbine = 0.9,
	SnowShovel = 0.4,
	PresentBomb = 0.6,
}
local SHAKE: { [string]: number } = {
	IcicleShotgun = 0.42,
	CandyCaneRifle = 0.08,
	PeppermintRevolver = 0.14,
	FurnaceFlamer = 0.14,
	TinselGatling = 0.12,
}

local recoilPitch = 0 -- degrees still to apply
local shake = 0
local downedTilt = 0
local baseFov: number? = nil
local gui: ScreenGui? = nil
local edges: { [string]: Frame } = {}
local frostEdges: { Frame } = {}
local flakes: { { frame: Frame, velocity: Vector2 } } = {}
local headlightBeam: Beam? = nil
local beamOwner: BasePart? = nil

local EDGE_DIRECTIONS: { [string]: Vector2 } = {
	Top = Vector2.new(0, -1),
	Bottom = Vector2.new(0, 1),
	Left = Vector2.new(-1, 0),
	Right = Vector2.new(1, 0),
}

local function makeEdge(parent: Instance, name: string, color: Color3, depth: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 1
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new(0, 1)
	if name == "Top" then
		frame.Size = UDim2.fromScale(1, depth)
		gradient.Rotation = 90
	elseif name == "Bottom" then
		frame.Size = UDim2.fromScale(1, depth)
		frame.Position = UDim2.fromScale(0, 1 - depth)
		gradient.Rotation = -90
	elseif name == "Left" then
		frame.Size = UDim2.fromScale(depth, 1)
		gradient.Rotation = 0
	else
		frame.Size = UDim2.fromScale(depth, 1)
		frame.Position = UDim2.fromScale(1 - depth, 0)
		gradient.Rotation = 180
	end
	gradient.Parent = frame
	frame.Parent = parent
	return frame
end

local function ensureGui(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "ExpressJuice"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 3
	for name in EDGE_DIRECTIONS do
		edges[name] = makeEdge(screen, name, Color3.fromRGB(210, 20, 30), 0.22)
		local frost = makeEdge(screen, name, Color3.fromRGB(225, 240, 255), 0.12)
		frost.Name = `Frost{name}`
		table.insert(frostEdges, frost)
	end
	local flakeLayer = Instance.new("Frame")
	flakeLayer.Name = "Flakes"
	flakeLayer.Size = UDim2.fromScale(1, 1)
	flakeLayer.BackgroundTransparency = 1
	flakeLayer.Parent = screen
	for _ = 1, 48 do
		local flake = Instance.new("Frame")
		flake.BorderSizePixel = 0
		flake.BackgroundColor3 = Color3.new(1, 1, 1)
		flake.BackgroundTransparency = 1
		local size = rng:NextInteger(2, 5)
		flake.Size = UDim2.fromOffset(size, size)
		flake.Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber())
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = flake
		flake.Parent = flakeLayer
		table.insert(
			flakes,
			{ frame = flake, velocity = Vector2.new(rng:NextNumber(-0.25, -0.08), rng:NextNumber(0.12, 0.3)) }
		)
	end
	screen.Parent = localPlayer:WaitForChild("PlayerGui")
	gui = screen
	return screen
end

-- Damage indicator: light the screen edges facing the source.
local function onDamage(payload: { [string]: any })
	ensureGui()
	local from = payload.from
	local amount = if type(payload.amount) == "number" then payload.amount else 10
	local strength = math.clamp(amount / 40, 0.25, 0.85)
	local _, _, root = ClientRun.GetCharacterParts()
	local camera = workspace.CurrentCamera
	local screenDir = Vector2.new(0, 0)
	if typeof(from) == "Vector3" and root then
		local offset = camera.CFrame:VectorToObjectSpace((from :: Vector3) - root.Position)
		screenDir = Vector2.new(offset.X, offset.Z) -- camera space: +X right, +Z behind
		if screenDir.Magnitude > 0.01 then
			screenDir = screenDir.Unit
		end
	end
	for name, frame in edges do
		local facing = if screenDir.Magnitude > 0.01
			then math.max(0, screenDir:Dot(EDGE_DIRECTIONS[name]))
			else 0.6
		local alpha = strength * facing
		if alpha > 0.05 then
			frame.BackgroundTransparency = 1 - alpha
			TweenService:Create(frame, TweenInfo.new(0.7), { BackgroundTransparency = 1 }):Play()
		end
	end
	shake = math.max(shake, strength * 0.3)
end

-- A brief rattle from outside (giant footsteps, impacts); strength 0..1 before distance falloff.
function CameraJuiceClient.Shake(strength: number)
	shake = math.max(shake, strength)
end

local function onFired(weaponId: string, _kind: string, _origin: Vector3, _hit: Vector3)
	recoilPitch += RECOIL[weaponId] or 0.5
	shake = math.max(shake, SHAKE[weaponId] or 0)
end

local function standingOnTrain(train: Instance, root: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { train }
	return workspace:Raycast(root.Position, Vector3.new(0, -6, 0), params) ~= nil
end

local function updateHeadlightBeam(folder: Folder)
	local train = folder:FindFirstChild("Train")
	local loco = train and train:FindFirstChild("Locomotive")
	local headlight = loco and loco:FindFirstChild("Headlight")
	if not headlight or not headlight:IsA("BasePart") then
		return
	end
	if beamOwner ~= headlight then
		if headlightBeam then
			headlightBeam:Destroy()
		end
		local a0 = Instance.new("Attachment")
		a0.Name = "ExpressBeamStart"
		a0.Position = Vector3.new(0, 0, 0.4)
		a0.Parent = headlight
		local a1 = Instance.new("Attachment")
		a1.Name = "ExpressBeamEnd"
		a1.Position = Vector3.new(0, -2.5, 55) -- local +Z is the direction of travel
		a1.Parent = headlight
		local beam = Instance.new("Beam")
		beam.Name = "ExpressHeadlightBeam"
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 225, 170))
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.FaceCamera = true
		beam.Segments = 12
		beam.Width0 = 2
		beam.Width1 = 22
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.6, 0.85),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.Parent = headlight
		headlightBeam = beam
		beamOwner = headlight
	end
	local beam = headlightBeam
	if beam then
		local on = folder:GetAttribute("Headlight") ~= false
		local visibility = folder:GetAttribute("Visibility")
		local isNight = folder:GetAttribute("IsNight") == true
		local fog = (if isNight then 0.5 else 0)
			+ (1 - (if type(visibility) == "number" then visibility else 1))
		beam.Enabled = on and fog > 0.05
		beam.Brightness = 0.6 + fog * 1.6
	end
end

local function step(dt: number)
	local folder = ClientRun.GetRunFolder()
	local camera = workspace.CurrentCamera
	local _, humanoid, root = ClientRun.GetCharacterParts()
	local shakeEnabled = localPlayer:GetAttribute("ScreenShakeEnabled") ~= false

	-- Rattle, sway, sprint head-bob and downed collapse camera while in a run.
	local downed = ClientRun.IsDowned()
	downedTilt += ((if downed then 1 else 0) - downedTilt) * math.clamp(dt * 6, 0, 1)
	local riding = false
	local ridingMount = false
	local sprinting = false
	local speed = 0
	if folder and humanoid and root then
		local train = folder:FindFirstChild("Train")
		local trainSpeed = folder:GetAttribute("TrainSpeed")
		speed = if type(trainSpeed) == "number" then math.abs(trainSpeed) else 0
		riding = train ~= nil and speed > 1 and standingOnTrain(train, root)
		local seat = humanoid.SeatPart
		ridingMount = seat ~= nil
			and (seat.Name == "ReindeerSeat" or seat:GetAttribute("ReindeerMount") == true)
	end
	if humanoid then
		local moveDir = humanoid.MoveDirection
		local moving = typeof(moveDir) == "Vector3" and moveDir.Magnitude > 0.1
		sprinting = not downed and not riding and not ridingMount and moving and humanoid.WalkSpeed > 20
		if downed then
			-- A small dip sells the fall; the old -1.65 put a first-person view inside the floor (playtest).
			humanoid.CameraOffset =
				humanoid.CameraOffset:Lerp(Vector3.new(0, -0.6, 0), math.clamp(dt * 8, 0, 1))
		elseif ridingMount and shakeEnabled then
			local t = os.clock()
			local seatVel = if humanoid.SeatPart
					and typeof(humanoid.SeatPart.AssemblyLinearVelocity) == "Vector3"
				then humanoid.SeatPart.AssemblyLinearVelocity.Magnitude
				else 0
			local gallop = math.clamp(seatVel / 60, 0, 1)
			local stride = Vector3.new(math.sin(t * 7) * 0.06, math.abs(math.cos(t * 14)) * 0.11, 0) * gallop
			humanoid.CameraOffset = humanoid.CameraOffset:Lerp(stride, math.clamp(dt * 12, 0, 1))
		elseif riding and shakeEnabled then
			local t = os.clock()
			local intensity = math.clamp(speed / 55, 0, 1)
			local rattle = (
				math.noise(t * 14, 0.3) * 0.07 + (if math.sin(t * speed * 0.35) > 0.97 then 0.05 else 0)
			) * intensity
			local sway = math.sin(t * 1.4) * 0.12 * intensity
			humanoid.CameraOffset = Vector3.new(sway, rattle, 0)
		elseif Players.LocalPlayer:GetAttribute("Crouching") == true then
			humanoid.CameraOffset =
				humanoid.CameraOffset:Lerp(Vector3.new(0, -1.2, 0), math.clamp(dt * 10, 0, 1))
		elseif sprinting and shakeEnabled then
			local t = os.clock()
			local bob = Vector3.new(math.cos(t * 9) * 0.06, math.abs(math.sin(t * 9)) * 0.08, 0)
			humanoid.CameraOffset = humanoid.CameraOffset:Lerp(bob, math.clamp(dt * 12, 0, 1))
		elseif humanoid.CameraOffset.Magnitude > 0 then
			humanoid.CameraOffset = humanoid.CameraOffset:Lerp(Vector3.zero, math.clamp(dt * 8, 0, 1))
			if humanoid.CameraOffset.Magnitude < 0.01 then
				humanoid.CameraOffset = Vector3.zero
			end
		end
	end
	baseFov = baseFov or camera.FieldOfView
	local fovBoost = if not shakeEnabled
		then 0
		elseif riding then math.clamp(speed / 55, 0, 1) * 5
		elseif sprinting then 4.5
		else 0
	local targetFov = (baseFov :: number) + fovBoost
	camera.FieldOfView += (targetFov - camera.FieldOfView) * math.clamp(dt * 3, 0, 1)

	-- Blizzard flakes and frost edges.
	if folder then
		ensureGui()
		local isNight = folder:GetAttribute("IsNight") == true
		local visibility = folder:GetAttribute("Visibility")
		local storm = math.clamp(
			(if isNight then 0.55 else 0) + (1 - (if type(visibility) == "number" then visibility else 1)),
			0,
			1
		)
		for _, flake in flakes do
			local frame = flake.frame
			if storm > 0.05 then
				local position = frame.Position
				local x = position.X.Scale + flake.velocity.X * dt * (0.6 + storm)
				local y = position.Y.Scale + flake.velocity.Y * dt * (0.6 + storm)
				if y > 1.05 or x < -0.05 then
					x, y = rng:NextNumber(0.1, 1.1), -0.05
				end
				frame.Position = UDim2.fromScale(x, y)
				frame.BackgroundTransparency = 1 - 0.65 * storm
			else
				frame.BackgroundTransparency = 1
			end
		end
		-- Aboard the train the frost edges ease off (playtest: the screen looked frozen on the sleigh, where the crew
		-- is sheltered).
		local train = folder:FindFirstChild("Train")
		local sheltered = train ~= nil and root ~= nil and standingOnTrain(train, root)
		local frostStrength = 0.45 * storm * (if sheltered then 0.3 else 1)
		for _, frost in frostEdges do
			frost.BackgroundTransparency = 1 - frostStrength
		end
		updateHeadlightBeam(folder)
	elseif gui then
		for _, flake in flakes do
			flake.frame.BackgroundTransparency = 1
		end
		for _, frost in frostEdges do
			frost.BackgroundTransparency = 1
		end
	end
end

-- Recoil and shake are applied after the default camera so they never fight its input handling.
local function applyCameraKick(dt: number)
	if localPlayer:GetAttribute("ScreenShakeEnabled") == false then
		recoilPitch = 0
		shake = 0
		return
	end
	local camera = workspace.CurrentCamera
	if downedTilt > 0.01 then
		camera.CFrame *= CFrame.Angles(math.rad(28 * downedTilt), 0, math.rad(-16 * downedTilt))
	end
	if math.abs(recoilPitch) > 0.01 then
		local applied = recoilPitch * math.clamp(dt * 18, 0, 1)
		recoilPitch -= applied
		camera.CFrame *= CFrame.Angles(math.rad(applied), 0, 0)
	end
	if shake > 0.005 then
		camera.CFrame *= CFrame.new(rng:NextNumber(-shake, shake), rng:NextNumber(-shake, shake), 0)
		shake *= math.clamp(1 - dt * 10, 0, 1)
	end
end

function CameraJuiceClient.Start()
	if started then
		return
	end
	started = true
	WeaponClient.OnFired = onFired
	TrainEffectsClient.FxHandlers.Damage = onDamage
	TrainEffectsClient.FxHandlers.Brake = function()
		shake = math.max(shake, 0.28)
		recoilPitch -= 1.2
	end
	TrainEffectsClient.FxHandlers.Lightning = function()
		shake = math.max(shake, 0.35)
	end
	TrainEffectsClient.FxHandlers.Explosion = function(payload)
		local position = payload.position
		local camera = workspace.CurrentCamera
		if typeof(position) == "Vector3" then
			local distance = ((position :: Vector3) - camera.CFrame.Position).Magnitude
			shake = math.max(shake, math.clamp(1 - distance / 80, 0, 1) * 0.6)
		end
	end
	table.insert(NpcAnimator.StompListeners, function(_model: Model, position: Vector3, strength: number)
		local distance = (position - workspace.CurrentCamera.CFrame.Position).Magnitude
		shake = math.max(shake, strength * 0.5 * math.clamp(1 - distance / 140, 0, 1))
	end)
	RunService.RenderStepped:Connect(step)
	RunService:BindToRenderStep("ExpressCameraKick", Enum.RenderPriority.Camera.Value + 1, applyCameraKick)
end

return CameraJuiceClient
