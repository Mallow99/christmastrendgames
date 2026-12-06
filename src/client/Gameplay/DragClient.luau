--!strict
-- Grab, carry, drop, weld and physically fuel loot.
--   Mouse: hold Left Click on loot (no weapon equipped) to carry it, release to drop, scroll wheel to adjust reach.
--   Touch: tap loot to pick it up, then use Drop / Throw / Weld controls.
--   Flick: swing the mouse and let go mid-swing to throw (presents down chimneys!). T throws straight ahead.
--   Keys: Z welds the carried (or pointed-at) item to the sleigh; put fuel directly into the Magic Stove to burn.
--   Gamepad: R2 grabs/drops what is in the centre of the screen, B throws, Y welds.
-- The server owns validation; this module only moves the AlignPosition target of the item the server handed us.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ClientRun = require(script.Parent.ClientRun)
local WeaponClient = require(script.Parent.WeaponClient)
local PixelStyle = require(script.Parent.Parent.UI.PixelStyle)
local pixelColor = PixelStyle.Color

local DragClient = {}

local localPlayer = Players.LocalPlayer
local started = false
local hovered: BasePart? = nil
local held: BasePart? = nil
local highlight: Highlight? = nil
local furnaceHighlight: Highlight? = nil
local holdDistance = 7
local dragRemote: RemoteEvent? = nil
local mouseGrabRequested = false
local carryButtonsBound = false

local GRAB_RANGE = 14
local ACTION_DROP = "ExpressDrop"
local ACTION_WELD = "ExpressWeld"
local ACTION_STORE = "ExpressStore"
local ACTION_GRAB_PAD = "ExpressGrabPad"
local ACTION_THROW = "ExpressThrow"
local FLICK_WINDOW = 0.12 -- seconds of carry motion used to measure a flick
local STRAIGHT_THROW_SPEED = 55

local tooltipLabel: TextLabel? = nil

-- Recent carry targets, newest last, for measuring how fast the item was swinging at release.
local samples: { { t: number, p: Vector3 } } = {}

local function send(action: string, target: Instance?, throw: Vector3?)
	local remote = dragRemote
	if remote then
		remote:FireServer({ action = action, target = target, throw = throw })
	end
end

local function flickVelocity(): Vector3?
	local newest = samples[#samples]
	if not newest then
		return nil
	end
	local oldest = newest
	for index = #samples, 1, -1 do
		if newest.t - samples[index].t > FLICK_WINDOW then
			break
		end
		oldest = samples[index]
	end
	local dt = newest.t - oldest.t
	if dt < 1 / 120 then
		return nil
	end
	return (newest.p - oldest.p) / dt
end

local function throwStraight()
	local camera = workspace.CurrentCamera
	send("Drop", nil, camera.CFrame.LookVector * STRAIGHT_THROW_SPEED)
end

function DragClient.GetHeld(): BasePart?
	return held
end

local function itemsFolder(): Instance?
	return ClientRun.GetChild("Items")
end

local function raycastItem(screenPosition: Vector2?): BasePart?
	local folder = itemsFolder()
	if not folder then
		return nil
	end
	local ray = ClientRun.PointerRay(screenPosition)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	local result = workspace:Raycast(ray.Origin, ray.Direction * 60, params)
	if not result then
		return nil
	end
	local part: Instance? = result.Instance
	while part and part.Parent ~= folder do
		part = part.Parent
	end
	if part and part:IsA("BasePart") and part:GetAttribute("Draggable") then
		local _, _, root = ClientRun.GetCharacterParts()
		if root and (root.Position - part.Position).Magnitude <= GRAB_RANGE then
			return part
		end
	end
	return nil
end

local function ensureTooltip(): TextLabel?
	if tooltipLabel and tooltipLabel.Parent then
		return tooltipLabel
	end
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "ExpressDragTooltip"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.DisplayOrder = 11
	local label = Instance.new("TextLabel")
	label.Name = "Tip"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.fromScale(0.5, 0.57)
	label.Size = UDim2.new(0.8, 0, 0, 48)
	local bounds = Instance.new("UISizeConstraint")
	bounds.MaxSize = Vector2.new(300, 48)
	bounds.Parent = label
	label.BackgroundColor3 = pixelColor.Night
	label.BackgroundTransparency = 0
	label.TextColor3 = pixelColor.Ink
	label.TextStrokeTransparency = 1
	label.Font = Enum.Font.Code
	label.TextSize = 13
	label.TextWrapped = true
	label.Visible = false
	PixelStyle.Outline(label, pixelColor.Gold)
	PixelStyle.Bezel(label, pixelColor.Edge)
	label.Parent = screen
	screen.Parent = playerGui
	tooltipLabel = label
	return label
end

function DragClient.DescribeItem(target: BasePart, carrying: boolean, hasSack: boolean): string
	local title = target:GetAttribute("DisplayName")
	local titleText = if type(title) == "string" and title ~= "" then title else target.Name
	local tags = {}
	local fuel = target:GetAttribute("FuelValue")
	local sell = target:GetAttribute("SellValue")
	local deliver = target:GetAttribute("DeliverValue")
	local weight = target:GetAttribute("Weight")
	if type(deliver) == "number" and deliver > 0 then
		table.insert(tags, "Deliver")
	end
	if type(fuel) == "number" and fuel > 0 then
		table.insert(tags, `+{fuel} Fuel`)
	end
	if type(sell) == "number" and sell > 0 then
		table.insert(tags, `${sell} JB`)
	end
	if type(weight) == "number" and weight > 0 then
		table.insert(tags, `{weight} lb`)
	end
	if target:GetAttribute("Welded") == true then
		table.insert(tags, "WELDED")
	end
	local hasUse = target:FindFirstChild("UsePrompt") ~= nil
	local isFuel = type(fuel) == "number" and fuel > 0
	local actionHint = if carrying
		then (if isFuel
			then "[LMB] Drop  ·  Put in Magic Stove to Fuel  ·  [T] Throw  ·  [Z] Weld"
			else "[LMB] Place / Drop  ·  [T] Throw  ·  [Z] Weld to Sleigh")
		elseif hasSack then "[F] Pack in Sack  ·  [LMB] Grab / Unpack"
		elseif hasUse then "[LMB] Grab & Carry  ·  [F] Use/Take  ·  [Z] Weld"
		else "[LMB] Grab & Carry  ·  [Z] Weld"
	local tagText = if #tags > 0 then " (" .. table.concat(tags, " · ") .. ")" else ""
	return `{titleText}{tagText}\n{actionHint}`
end

local function updateTooltip(target: BasePart?, carrying: boolean)
	local label = ensureTooltip()
	if not label then
		return
	end
	if
		not target
		or PixelStyle.ModalOpen(localPlayer:FindFirstChildOfClass("PlayerGui"))
		or ClientRun.IsDowned()
	then
		label.Visible = false
		return
	end
	local equipped = ClientRun.EquippedTool()
	local hasSack = equipped ~= nil and equipped:GetAttribute("WeaponId") == "Sack"
	label.Text = DragClient.DescribeItem(target, carrying, hasSack)
	label.Visible = true
end

local function setHighlight(target: BasePart?)
	if not highlight then
		local created = Instance.new("Highlight")
		created.Name = "ExpressDragHighlight"
		created.FillTransparency = 0.75
		created.OutlineColor = pixelColor.Gold
		created.FillColor = pixelColor.Gold
		created.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight = created
	end
	local h = highlight :: Highlight
	h.Adornee = target
	h.Parent = if target then target else nil
	updateTooltip(target, false)
end

local TOUCH_BUTTONS = {
	{ name = ACTION_DROP, title = "Drop", action = "Drop", position = UDim2.new(1, -170, 1, -210) },
	{ name = "ExpressThrowTouch", title = "Throw", action = "Throw", position = UDim2.new(1, -100, 1, -250) },
	{ name = "ExpressWeldTouch", title = "Weld", action = "Weld", position = UDim2.new(1, -240, 1, -150) },
}

local function updateFurnaceHighlight(carrying: BasePart?)
	local mouth: BasePart? = nil
	local fuel = if carrying then carrying:GetAttribute("FuelValue") else nil
	if type(fuel) == "number" and fuel > 0 then
		local runFolder = ClientRun.GetRunFolder()
		local train = runFolder and runFolder:FindFirstChild("Train")
		local loco = train and train:FindFirstChild("Locomotive")
		local candidate = loco and loco:FindFirstChild("FurnaceMouth")
		if candidate and candidate:IsA("BasePart") then
			mouth = candidate
		end
	end
	if not mouth and not furnaceHighlight then
		return
	end
	if not furnaceHighlight then
		local created = Instance.new("Highlight")
		created.Name = "ExpressFurnaceHighlight"
		created.FillTransparency = 0.55
		created.OutlineColor = Color3.fromRGB(255, 190, 70)
		created.FillColor = Color3.fromRGB(255, 130, 40)
		created.DepthMode = Enum.HighlightDepthMode.Occluded
		furnaceHighlight = created
	end
	local h = furnaceHighlight :: Highlight
	h.Adornee = mouth
	h.Parent = mouth
end

-- On-screen buttons for touch players, shown only while carrying something.
local function bindCarryButtons(enable: boolean)
	if carryButtonsBound == enable then
		return
	end
	carryButtonsBound = enable
	for _, button in TOUCH_BUTTONS do
		if enable then
			ContextActionService:BindAction(button.name, function(_, state)
				if state == Enum.UserInputState.Begin then
					if button.action == "Throw" then
						throwStraight()
					else
						send(button.action, if button.action == "Drop" then nil else held)
					end
				end
				return Enum.ContextActionResult.Sink
			end, true)
			ContextActionService:SetTitle(button.name, button.title)
			ContextActionService:SetPosition(button.name, button.position)
		else
			ContextActionService:UnbindAction(button.name)
		end
	end
end

local function tryGrab(screenPosition: Vector2?): boolean
	if ClientRun.EquippedTool() or ClientRun.IsDowned() then
		return false
	end
	local target = raycastItem(screenPosition)
	if not target then
		return false
	end
	local _, _, root = ClientRun.GetCharacterParts()
	if root then
		holdDistance = math.clamp((target.Position - root.Position).Magnitude, 5, 9)
	end
	send("Grab", target)
	return true
end

local function isSackEquipped(): boolean
	local tool = ClientRun.EquippedTool()
	return tool ~= nil and tool:GetAttribute("WeaponId") == "Sack"
end

local function onInputBegan(input: InputObject, processed: boolean)
	if processed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if not held then
			if tryGrab(nil) then
				mouseGrabRequested = true
				table.clear(samples)
			elseif isSackEquipped() and not ClientRun.IsDowned() then
				send("Unstore", nil)
				WeaponClient.PlayToss(ClientRun.EquippedTool())
			end
		end
	end
end

-- Touch grabs use taps only, so swiping the camera across loot never picks it up.
local function onTouchTap(positions: { Vector2 }, processed: boolean)
	if processed or held or #positions == 0 then
		return
	end
	tryGrab(positions[1])
end

-- The shared touch panel owns carry buttons whenever it is visible.
local function canShowFallbackCarryButtons(): boolean
	if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch or ClientRun.IsDowned() then
		return false
	end
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local panel = playerGui and playerGui:FindFirstChild("TouchControls", true)
	return not (panel and panel:IsA("GuiObject") and panel.Visible) and not PixelStyle.ModalOpen(playerGui)
end

local function releaseMouseGrab(velocity: Vector3?)
	if held or mouseGrabRequested then
		-- Grab and Drop share one ordered remote. Release even before HeldBy has replicated back.
		send("Drop", nil, velocity)
		table.clear(samples)
	end
	mouseGrabRequested = false
end

local function onInputEnded(input: InputObject, _processed: boolean)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		releaseMouseGrab(flickVelocity())
	end
end

local function update()
	local folder = itemsFolder()
	if not folder then
		mouseGrabRequested = false
	end
	local myId = localPlayer.UserId
	-- Find the item the server says we are holding.
	local current = held
	if current and (current.Parent ~= folder or current:GetAttribute("HeldBy") ~= myId) then
		held = nil
	end
	if not held and folder then
		for _, child in folder:GetChildren() do
			if child:IsA("BasePart") and child:GetAttribute("HeldBy") == myId then
				held = child
				break
			end
		end
	end

	local carrying = held
	bindCarryButtons(carrying ~= nil and canShowFallbackCarryButtons())
	updateFurnaceHighlight(carrying)
	if carrying then
		if hovered then
			hovered = nil
		end
		setHighlight(nil)
		updateTooltip(carrying, true)
		local _, _, root = ClientRun.GetCharacterParts()
		local align = carrying:FindFirstChild("DragAlign")
		local orient = carrying:FindFirstChild("DragOrient")
		if root and align and align:IsA("AlignPosition") then
			local ray = ClientRun.PointerRay(nil)
			local head = root.Position + Vector3.new(0, 1.5, 0)
			local camera = workspace.CurrentCamera
			local toHead = (head - camera.CFrame.Position).Magnitude
			local point = ray.Origin + ray.Direction * (toHead + holdDistance)
			local offset = point - head
			if offset.Magnitude > 10 then
				point = head + offset.Unit * 10
				offset = point - head
			end
			-- Clamp against solid walls/floors so carried objects never phase through geometry.
			if offset.Magnitude > 0.2 then
				local clampParams = RaycastParams.new()
				clampParams.FilterType = Enum.RaycastFilterType.Exclude
				local ignore: { Instance } = { carrying }
				if localPlayer.Character then
					table.insert(ignore, localPlayer.Character)
				end
				clampParams.FilterDescendantsInstances = ignore
				local hit = workspace:Raycast(head, offset, clampParams)
				if hit then
					local halfRadius = math.max(carrying.Size.X, carrying.Size.Y, carrying.Size.Z) * 0.55
					local safeDist = math.max(1.5, hit.Distance - halfRadius)
					point = head + offset.Unit * safeDist
				end
			end
			point = Vector3.new(point.X, math.max(point.Y, root.Position.Y - 2), point.Z)
			align.Position = point
			table.insert(samples, { t = os.clock(), p = point })
			if #samples > 24 then
				table.remove(samples, 1)
			end
			if orient and orient:IsA("AlignOrientation") then
				local _, yaw = camera.CFrame:ToOrientation()
				orient.CFrame = CFrame.Angles(0, yaw, 0)
			end
		end
	elseif UserInputService.MouseEnabled and (not ClientRun.EquippedTool() or isSackEquipped()) then
		local target = raycastItem(nil)
		if target ~= hovered then
			hovered = target
			setHighlight(target)
		else
			updateTooltip(hovered, false)
		end
	elseif hovered then
		hovered = nil
		setHighlight(nil)
	else
		updateTooltip(nil, false)
	end
end

local function actionTarget(): Instance?
	return held or hovered or raycastItem(nil)
end

function DragClient.Start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		dragRemote = ClientRun.GetRemote("DragAction")
	end)
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.TouchTap:Connect(onTouchTap)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.WindowFocusReleased:Connect(function()
		if mouseGrabRequested then
			releaseMouseGrab(nil)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
		if not processed and held and input.UserInputType == Enum.UserInputType.MouseWheel then
			holdDistance = math.clamp(holdDistance + input.Position.Z * 0.75, 4, 10)
		end
	end)
	RunService.RenderStepped:Connect(update)

	ContextActionService:BindAction(ACTION_WELD, function(_, state)
		if state == Enum.UserInputState.Begin and ClientRun.GetRunId() then
			local target = actionTarget()
			if target then
				send("Weld", target)
				return Enum.ContextActionResult.Sink
			end
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Z, Enum.KeyCode.ButtonY)
	ContextActionService:BindAction(ACTION_STORE, function(_, state)
		if state ~= Enum.UserInputState.Begin or not ClientRun.GetRunId() or not isSackEquipped() then
			return Enum.ContextActionResult.Pass
		end
		if held then
			send("Store", held)
			return Enum.ContextActionResult.Sink
		end
		local target = hovered or raycastItem(nil)
		if target then
			if target:FindFirstChild("UsePrompt") then
				return Enum.ContextActionResult.Pass
			end
			send("Store", target)
			return Enum.ContextActionResult.Sink
		end
		send("Unstore", nil)
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.F)
	ContextActionService:BindAction(ACTION_THROW, function(_, state)
		if state == Enum.UserInputState.Begin and held then
			throwStraight()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.T, Enum.KeyCode.ButtonB)
	ContextActionService:BindAction(ACTION_GRAB_PAD, function(_, state)
		if state ~= Enum.UserInputState.Begin or not ClientRun.GetRunId() then
			return Enum.ContextActionResult.Pass
		end
		if held then
			send("Drop", nil)
			return Enum.ContextActionResult.Sink
		end
		local camera = workspace.CurrentCamera
		return if tryGrab(camera.ViewportSize / 2)
			then Enum.ContextActionResult.Sink
			else Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.ButtonR2)
end

return DragClient
