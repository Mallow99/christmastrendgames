--!strict
-- Run camera (free zoom, third person by default: scroll in for first person), sprint + stamina bar, and the
-- contextual keybind legend. Presentation/input only: server remains authoritative over movement & actions.
-- Playtest: the camera used to be forced into first person every frame, and LeftAlt toggled it (so Alt+Tab flipped
-- it at random). Players now choose their own zoom.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ClientRun = require(script.Parent.ClientRun)
local SackViewClient = require(script.Parent.SackViewClient)
local PixelStyle = require(script.Parent.Parent.UI.PixelStyle)
local pixelColor = PixelStyle.Color

local FirstPersonClient = {}

local localPlayer = Players.LocalPlayer
local started = false
local zoomApplied = false
local sprinting = false
local exhausted = false
local stamina = 100
local lastSprintAt = -math.huge
local baseWalkSpeed: number? = nil
local lastCharacter: Model? = nil
local displaySack: Tool? = nil

local MAX_STAMINA = 100
local DRAIN_RATE = 24
local REGEN_RATE = 18
local REGEN_DELAY = 0.8
local RECOVER_THRESHOLD = 10
local SPRINT_MULTIPLIER = 1.45
local RUN_DEFAULT_ZOOM = 10 -- studs; where the camera starts on a run (third person)
local CROUCH_SPEED = 0.5
local FIRST_PERSON_DISTANCE = 1 -- camera closer than this to its focus counts as first person

local gui: ScreenGui? = nil
local staminaBack: Frame? = nil
local staminaFill: Frame? = nil
local legendFrame: Frame? = nil
local legendLabel: TextLabel? = nil
local sackLabel: TextLabel? = nil
local starterLabel: TextLabel? = nil
local frostLabel: TextLabel? = nil
local lastLegendText = ""

local function modalOpen(): boolean
	return PixelStyle.ModalOpen(localPlayer:FindFirstChildOfClass("PlayerGui"))
end

local function holdingDraggable(): boolean
	local folder = ClientRun.GetChild("Items")
	if not folder then
		return false
	end
	local myId = localPlayer.UserId
	for _, child in folder:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("HeldBy") == myId then
			return true
		end
	end
	return false
end

local function drivingTrain(humanoid: Humanoid?): boolean
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and seat.Name == "DriverSeat"
end

local function ensureGui()
	if gui and gui.Parent then
		return
	end
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui") or localPlayer:WaitForChild("PlayerGui")
	local screen = Instance.new("ScreenGui")
	screen.Name = "ExpressFirstPerson"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.DisplayOrder = 12

	local back = Instance.new("Frame")
	back.Name = "StaminaBar"
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, -86)
	back.Size = UDim2.fromOffset(180, 8)
	back.BackgroundColor3 = pixelColor.Night
	back.BackgroundTransparency = 0
	back.BorderSizePixel = 0
	back.Visible = false
	PixelStyle.Outline(back, pixelColor.Edge)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = pixelColor.Ice
	fill.BorderSizePixel = 0
	-- Flat fill stays inside the bordered track.
	fill.Parent = back
	back.Parent = screen

	local legend = Instance.new("Frame")
	legend.Name = "KeybindLegend"
	legend.AnchorPoint = Vector2.new(1, 1)
	legend.Position = UDim2.new(1, -12, 1, -12)
	legend.Size = UDim2.fromOffset(220, 96)
	legend.BackgroundColor3 = pixelColor.Night
	legend.BackgroundTransparency = 0
	legend.BorderSizePixel = 0
	legend.Visible = false
	PixelStyle.Outline(legend, pixelColor.Edge)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = legend

	local text = Instance.new("TextLabel")
	text.Name = "Lines"
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.Code
	text.TextSize = 13
	text.TextColor3 = pixelColor.Ink
	text.TextStrokeTransparency = 1
	text.TextXAlignment = Enum.TextXAlignment.Right
	text.TextYAlignment = Enum.TextYAlignment.Bottom
	text.TextWrapped = true
	text.Text = ""
	text.Parent = legend
	legend.Parent = screen

	local sack = Instance.new("TextLabel")
	sack.Name = "SackCount"
	sack.AnchorPoint = Vector2.new(1, 0.5)
	sack.Position = UDim2.new(1, -12, 0.5, 0)
	sack.Size = UDim2.fromOffset(156, 0)
	sack.AutomaticSize = Enum.AutomaticSize.Y
	sack.TextWrapped = true
	sack.BackgroundTransparency = 0
	sack.BackgroundColor3 = pixelColor.Night
	PixelStyle.Outline(sack, pixelColor.Gold)
	sack.Font = Enum.Font.Arcade
	sack.TextSize = 14
	sack.TextColor3 = pixelColor.Gold
	sack.TextStrokeTransparency = 1
	sack.TextXAlignment = Enum.TextXAlignment.Center
	sack.Text = "SACK 0/10"
	sack.Visible = false
	sack.Parent = screen

	local starter = Instance.new("TextLabel")
	starter.Name = "StarterObjective"
	starter.AnchorPoint = Vector2.new(0.5, 0)
	starter.Position = UDim2.new(0.5, 0, 0, 10)
	starter.Size = UDim2.fromOffset(250, 0)
	starter.AutomaticSize = Enum.AutomaticSize.Y
	starter.BackgroundColor3 = pixelColor.Night
	starter.BackgroundTransparency = 0
	starter.TextWrapped = true
	PixelStyle.Outline(starter, pixelColor.Gold)
	starter.Font = Enum.Font.Arcade
	starter.TextSize = 13
	starter.TextColor3 = pixelColor.Gold
	starter.TextStrokeTransparency = 1
	starter.TextXAlignment = Enum.TextXAlignment.Center
	starter.Text = ""
	starter.Visible = false
	starter.Parent = screen

	-- Playtest: players were slowed by frost with no idea why or what to do about it.
	local frost = Instance.new("TextLabel")
	frost.Name = "FrostStatus"
	frost.AnchorPoint = Vector2.new(0.5, 1)
	frost.Position = UDim2.new(0.5, 0, 1, -84)
	frost.Size = UDim2.fromOffset(300, 0)
	frost.AutomaticSize = Enum.AutomaticSize.Y
	frost.BackgroundColor3 = pixelColor.Night
	frost.BackgroundTransparency = 0
	frost.TextWrapped = true
	PixelStyle.Outline(frost, pixelColor.Ice)
	frost.Font = Enum.Font.Arcade
	frost.TextSize = 13
	frost.TextColor3 = pixelColor.Ice
	frost.TextStrokeTransparency = 1
	frost.Text = "FROSTED · slowed, no sprint\nWarm up at the Magic Stove or drink Hot Cocoa"
	frost.Visible = false
	frost.Parent = screen
	frostLabel = frost

	local function refreshLayout()
		local viewport = screen.AbsoluteSize
		if typeof(viewport) ~= "Vector2" or viewport.X <= 0 then
			return
		end
		local layout = PixelStyle.Layout(viewport.X, viewport.Y, UserInputService.TouchEnabled)
		local lane = layout.Boss
		starter.Position = UDim2.fromOffset(lane.X + lane.Width / 2, lane.Y)
		starter.Size = UDim2.fromOffset(math.min(lane.Width, 330), 0)
		-- Stamina sits just above the hotbar / touch controls.
		back.Position = UDim2.new(
			0.5,
			0,
			1,
			if UserInputService.TouchEnabled then (if viewport.Y > viewport.X then -164 else -114) else -58
		)
	end
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshLayout)
	screen.Parent = playerGui
	refreshLayout()
	gui, staminaBack, staminaFill, legendFrame, legendLabel, sackLabel, starterLabel =
		screen, back, fill, legend, text, sack, starter
end

local function nounFor(attr: string, fallback: string): string
	local folder = ClientRun.GetRunFolder()
	local value = if folder then folder:GetAttribute(attr) else nil
	return if type(value) == "string" and value ~= "" then value else fallback
end

local function updateStarterObjective(inRun: boolean)
	if not starterLabel then
		return
	end
	local folder = ClientRun.GetRunFolder()
	local step = if folder then folder:GetAttribute("StarterStep") else nil
	local boss = if folder then folder:GetAttribute("BossName") else nil
	if
		not inRun
		or not step
		or (type(boss) == "string" and boss ~= "")
		or modalOpen()
		or ClientRun.IsDowned()
	then
		starterLabel.Visible = false
		return
	end
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local vehicleNoun = nounFor("VehicleNoun", "Sleigh")
	local fuelNoun = nounFor("FuelNoun", "Magic Stove")
	local instruction = if step == "Load"
		then (if touch
			then `Tap a present & drop it onto the {vehicleNoun}`
			else `Hold [LMB] to carry a present. Release over the {vehicleNoun}.`)
		elseif step == "Fuel" or step == "Burn" then `Buy coal at the Coal Bin, then put it in the {fuelNoun}`
		elseif step == "Drive" then (if touch
			then `Sit in the driver's seat, then tap Faster`
			else `Sit in the {vehicleNoun}'s driver seat · hold [W]`)
		else nil
	starterLabel.Visible = instruction ~= nil
	if instruction and starterLabel.Text ~= instruction then
		starterLabel.Text = instruction
	end
end

local function updateLegend(inRun: boolean, humanoid: Humanoid?)
	if not legendFrame or not legendLabel then
		return
	end
	local viewport = if gui then gui.AbsoluteSize else nil
	local compact = typeof(viewport) == "Vector2"
		and not PixelStyle.Layout(viewport.X, viewport.Y, false).ShowLegend
	local show = inRun and not UserInputService.TouchEnabled and not modalOpen() and not compact
	legendFrame.Visible = show
	if not show then
		return
	end
	local vehicleNoun = nounFor("VehicleNoun", "Sleigh")
	local fuelNoun = nounFor("FuelNoun", "Magic Stove")
	local text: string
	local seat = humanoid and humanoid.SeatPart
	if seat and seat.Name == "TurretSeat" then
		text = `[Hold LMB] Fire the turret\n[Space] Leave the gun`
	elseif drivingTrain(humanoid) then
		text =
			`[W] Faster  [S] Slower / Brake\n[Hold S at a stop] Reverse\n[H] Horn  [L] Headlight\n[Space] Exit Seat`
	elseif holdingDraggable() then
		text = `[LMB] Place / Drop\n[T] Throw\n[Z] Weld to {vehicleNoun}\nPut coal in {fuelNoun}`
	else
		text =
			`[Shift] Sprint\n[LMB] Grab & Carry\n[Z] Weld to {vehicleNoun}\n[F] Use Item\n[C] Crouch  [\] Hide HUD`
	end
	if text ~= lastLegendText then
		lastLegendText = text
		legendLabel.Text = text
	end
end

local function keepClassicCamera()
	if localPlayer.CameraMode ~= Enum.CameraMode.Classic then
		pcall(function()
			localPlayer.CameraMode = Enum.CameraMode.Classic
		end)
	end
end

-- Start each run (and each life on a run) in third person. Pinning the minimum zoom for a frame moves the camera
-- out; releasing it next frame hands the scroll wheel back to the player.
local function applyRunZoom()
	local minimum = localPlayer.CameraMinZoomDistance
	local maximum = localPlayer.CameraMaxZoomDistance
	if type(minimum) ~= "number" or type(maximum) ~= "number" or maximum < minimum then
		return
	end
	local target = math.clamp(RUN_DEFAULT_ZOOM, minimum, maximum)
	pcall(function()
		localPlayer.CameraMinZoomDistance = target
	end)
	task.defer(function()
		pcall(function()
			localPlayer.CameraMinZoomDistance = minimum
		end)
	end)
end

local function cameraIsFirstPerson(): boolean
	local camera = workspace.CurrentCamera
	if not camera or typeof(camera.CFrame) ~= "CFrame" or typeof(camera.Focus) ~= "CFrame" then
		return false
	end
	return (camera.CFrame.Position - camera.Focus.Position).Magnitude < FIRST_PERSON_DISTANCE
end

local function keepHeldToolVisible(tool: Tool?, visible: boolean)
	if not tool or not visible then
		return
	end
	for _, descendant in tool:GetDescendants() do
		if descendant:IsA("BasePart") then
			pcall(function()
				descendant.LocalTransparencyModifier = 0
			end)
		end
	end
end

local function step(dt: number)
	ensureGui()
	local inRun = ClientRun.GetRunId() ~= nil
	local character, humanoid = ClientRun.GetCharacterParts()
	if character ~= lastCharacter then
		lastCharacter = character
		baseWalkSpeed = nil
		zoomApplied = false
		if localPlayer:GetAttribute("Crouching") == true then
			task.spawn(function()
				-- A new life starts standing.
				ClientRun.GetRemote("TrainControl"):FireServer({ action = "Crouch", value = false })
			end)
		end
	end
	keepClassicCamera()
	if gui then
		gui.Enabled = localPlayer:GetAttribute("ExpressHudHidden") ~= true
	end
	if not inRun then
		displaySack = nil
		zoomApplied = false
		sprinting = false
		stamina = MAX_STAMINA
		if staminaBack then
			staminaBack.Visible = false
		end
		if sackLabel then
			sackLabel.Visible = false
		end
		updateStarterObjective(false)
		updateLegend(false, nil)
		return
	end
	updateStarterObjective(true)

	local equippedTool = ClientRun.EquippedTool()
	if sackLabel then
		local holdingSack = equippedTool ~= nil
			and equippedTool:GetAttribute("WeaponId") == "Sack"
			and not modalOpen()
		sackLabel.Visible = holdingSack
		if holdingSack then
			local count = (equippedTool :: Tool):GetAttribute("SackCount")
				or localPlayer:GetAttribute("SackCount")
				or 0
			local cap = (equippedTool :: Tool):GetAttribute("SackCapacity") or 10
			local contents = localPlayer:GetAttribute("SackContents")
			local weight = localPlayer:GetAttribute("CargoWeight") or 0
			local numCount = if type(count) == "number" then count else 0
			local numCap = if type(cap) == "number" and cap > 0 then cap else 10
			local filled = math.clamp(math.round((numCount / numCap) * 10), 0, 10)
			local bar = string.rep("#", filled) .. string.rep("-", 10 - filled)
			sackLabel.Text = `SACK {count}/{cap} · {weight} lb\n[{bar}]`
				.. (if type(contents) == "string" and contents ~= "" then "\n" .. contents else "")
				.. (if UserInputService.TouchEnabled then "" else "\n[B] open")
		end
	end

	if character and not zoomApplied then
		zoomApplied = true
		applyRunZoom()
	end
	local down = ClientRun.IsDowned() or not humanoid or humanoid.Health <= 0
	local firstPerson = cameraIsFirstPerson() and not modalOpen() and not down
	displaySack = if firstPerson
			and equippedTool
			and equippedTool:GetAttribute("WeaponId") == "Sack"
		then equippedTool
		else nil
	keepHeldToolVisible(equippedTool, firstPerson and displaySack == nil)

	if frostLabel then
		frostLabel.Visible = localPlayer:GetAttribute("Frosted") == true and not down and not modalOpen()
	end
	if humanoid and not down then
		local frosted = localPlayer:GetAttribute("Frosted") == true
		if not baseWalkSpeed then
			-- Capture unboosted class walkspeed before applying sprint multiplier.
			local current = humanoid.WalkSpeed
			baseWalkSpeed = if frosted and current > 0 then current / 0.6 else current
		end
		local base = ((localPlayer:GetAttribute("TrailWalkSpeed") :: number?) or baseWalkSpeed :: number)
			* ((localPlayer:GetAttribute("CarrySpeedFactor") :: number?) or 1)
		local boosted = localPlayer:GetAttribute("CatchUpBoost") == true
		local crouched = localPlayer:GetAttribute("Crouching") == true
		local speed = base
			* (if frosted then 0.6 elseif boosted then 1.35 else 1)
			* (if crouched then CROUCH_SPEED else 1)
		local moveDir = humanoid.MoveDirection
		local moving = (typeof(moveDir) == "Vector3" and moveDir.Magnitude > 0.1)
			and not drivingTrain(humanoid)
		local wantsSprint = sprinting and moving and not frosted and not crouched
		if exhausted and stamina >= RECOVER_THRESHOLD then
			exhausted = false
		end
		if wantsSprint and not exhausted and stamina > 0 then
			stamina = math.max(0, stamina - DRAIN_RATE * dt)
			lastSprintAt = os.clock()
			if stamina <= 0 then
				exhausted = true
			end
			humanoid.WalkSpeed = speed * SPRINT_MULTIPLIER
		else
			if os.clock() - lastSprintAt >= REGEN_DELAY then
				stamina = math.min(MAX_STAMINA, stamina + REGEN_RATE * dt)
			end
			humanoid.WalkSpeed = speed
		end
	else
		sprinting = false
	end

	if staminaBack and staminaFill then
		local showBar = stamina < MAX_STAMINA - 0.5 and not down and not modalOpen()
		staminaBack.Visible = showBar
		if showBar then
			staminaFill.Size = UDim2.fromScale(math.clamp(stamina / MAX_STAMINA, 0, 1), 1)
			staminaFill.BackgroundColor3 = if exhausted then pixelColor.Red else pixelColor.Ice
		end
	end
	updateLegend(true, humanoid)
end

-- Crouch: the server owns the state (Crouching attribute, lower hip height) so everyone sees it.
function FirstPersonClient.ToggleCrouch()
	if ClientRun.GetRunId() == nil then
		return
	end
	local want = localPlayer:GetAttribute("Crouching") ~= true
	task.spawn(function()
		ClientRun.GetRemote("TrainControl"):FireServer({ action = "Crouch", value = want })
	end)
end

-- Knees bent on every crouching R15 character, on every client (the Animator rewrites joints each frame, so this
-- runs after it, just before the frame renders).
local CROUCH_POSE: { [string]: CFrame } = {
	LeftHip = CFrame.Angles(math.rad(55), 0, 0),
	RightHip = CFrame.Angles(math.rad(55), 0, 0),
	LeftKnee = CFrame.Angles(math.rad(-95), 0, 0),
	RightKnee = CFrame.Angles(math.rad(-95), 0, 0),
	LeftAnkle = CFrame.Angles(math.rad(40), 0, 0),
	RightAnkle = CFrame.Angles(math.rad(40), 0, 0),
	Waist = CFrame.Angles(math.rad(-18), 0, 0),
}

local function poseCrouchers()
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character and other:GetAttribute("Crouching") == true then
			for jointName, pose in CROUCH_POSE do
				local joint = character:FindFirstChild(jointName, true)
				if joint and joint:IsA("Motor6D") then
					joint.Transform = pose
				end
			end
		end
	end
end

function FirstPersonClient.Start()
	if started then
		return
	end
	started = true
	ensureGui()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.LeftShift then
			sprinting = true
		elseif input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl then
			FirstPersonClient.ToggleCrouch()
		elseif input.KeyCode == Enum.KeyCode.BackSlash then
			-- Hide HUD (playtest 1: there was no way to put the GUI away). Toasts and panels stay.
			localPlayer:SetAttribute("ExpressHudHidden", localPlayer:GetAttribute("ExpressHudHidden") ~= true)
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.LeftShift then
			sprinting = false
		end
	end)
	RunService.RenderStepped:Connect(step)
	RunService:BindToRenderStep("ExpressCrouchPose", Enum.RenderPriority.Character.Value + 1, poseCrouchers)
	RunService:BindToRenderStep("ExpressSackView", Enum.RenderPriority.Last.Value + 2, function()
		SackViewClient.Step(displaySack, workspace.CurrentCamera)
	end)
end

return FirstPersonClient
