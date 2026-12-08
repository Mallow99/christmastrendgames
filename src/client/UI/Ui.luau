--!strict

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
local Ui = {}

local PixelStyle = require("./PixelStyle")
local theme = PixelStyle.Color
Ui.Color = theme

local sounds: { [number]: Sound } = {}
local lastHover = -math.huge

local function playSound(id: number)
	if id <= 0 then
		return
	end
	local SoundService = game:GetService("SoundService")
	local existing: Sound? = sounds[id]
	local audio = existing or Instance.new("Sound")
	if not existing then
		audio.Name = "ExpressUiCue"
		audio.SoundId = "rbxassetid://" .. id
		audio.Volume = 0.28
		audio.Parent = SoundService
		sounds[id] = audio
	end
	local group = SoundService:FindFirstChild("UI")
	if group and group:IsA("SoundGroup") then
		audio.SoundGroup = group
	end
	SoundService:PlayLocalSound(audio)
end

-- Radius stays in the public signature for existing callers; all edges are now square.
function Ui.Trim(object: GuiObject, _radius: number)
	PixelStyle.Outline(object, theme.Edge)
end

function Ui.Outline(object: GuiObject, color: Color3): UIStroke
	return PixelStyle.Outline(object, color)
end

function Ui.Pad(object: GuiObject, amount: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, amount)
	padding.PaddingBottom = UDim.new(0, amount)
	padding.PaddingLeft = UDim.new(0, amount)
	padding.PaddingRight = UDim.new(0, amount)
	padding.Parent = object
end

function Ui.Stack(parent: GuiObject, direction: Enum.FillDirection?, gap: number?): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction or Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap or 8)
	layout.Parent = parent
	return layout
end

Ui.BindCanvas = PixelStyle.BindCanvas

function Ui.Frame(parent: Instance, name: string, size: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

function Ui.Label(parent: Instance, text: string, height: number, size: number?, color: Color3?): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Code
	label.Text = text
	label.TextColor3 = color or Ui.Color.Ink
	label.TextSize = size or 15
	if (size or 15) >= 20 then
		label.Font = Enum.Font.Arcade
	end
	label.TextWrapped = true
	local layout = parent:FindFirstChildOfClass("UIListLayout")
	if parent:IsA("ScrollingFrame") or (layout and layout.FillDirection == Enum.FillDirection.Vertical) then
		-- Keep the requested height as a minimum; narrow menus can wrap without clipping their copy.
		label.AutomaticSize = Enum.AutomaticSize.Y
	end
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

-- Nine-pixel stamps are drawn from solid UI primitives; no uploaded assets or font fallback glyphs.
local stamps: { [string]: { string } } = {
	Gift = {
		"  GG GG  ",
		"  GGGGG  ",
		" RRRGRRR ",
		" GGGGGGG ",
		" RRRGRRR ",
		" RRRGRRR ",
		" RRRGRRR ",
		" RRRGRRR ",
		"         ",
	},
	Train = {
		" G       ",
		" GRR     ",
		" PRP GGG ",
		" PPPPPPP ",
		"PPPPPPPPP",
		"IIIIIIIII",
		" PP   PP ",
		" GG   GG ",
		"         ",
	},
	Ticket = {
		"GGGGGGGGG",
		"G   G   G",
		"GG  G  GG",
		" G  G  G ",
		"GG  G  GG",
		"G   G   G",
		"GGGGGGGGG",
		"         ",
		"         ",
	},
	Pine = {
		"    P    ",
		"   PPP   ",
		"  PPPPP  ",
		"   PPP   ",
		"  PPPPP  ",
		" PPPPPPP ",
		"PPPPPPPPP",
		"   GGG   ",
		"   GGG   ",
	},
}

function Ui.Icon(parent: Instance, kind: string, pixelSize: number): Frame
	local unit = math.max(1, math.floor(pixelSize))
	local icon = Ui.Frame(parent, "Pixel" .. kind, UDim2.fromOffset(9 * unit, 9 * unit))
	local colors = { R = Ui.Color.Red, G = Ui.Color.Gold, P = Ui.Color.Pine, I = Ui.Color.Ice }
	for y, line in stamps[kind] or stamps.Gift do
		for x = 1, #line do
			local color = colors[string.sub(line, x, x)]
			if color then
				local pixel = Ui.Frame(icon, "Pixel", UDim2.fromOffset(unit, unit))
				pixel.Position = UDim2.fromOffset((x - 1) * unit, (y - 1) * unit)
				pixel.BackgroundTransparency = 0
				pixel.BackgroundColor3 = color
			end
		end
	end
	return icon
end

-- Discrete two-pixel lanterns: no halos, gradients, or fractional rotations.
function Ui.ChristmasLights(parent: GuiObject, count: number): Frame
	local strand = Ui.Frame(parent, "ChristmasLights", UDim2.new(1, 0, 0, 10))
	local wire = Ui.Frame(strand, "Wire", UDim2.new(1, -8, 0, 2))
	wire.Position = UDim2.fromOffset(4, 1)
	wire.BackgroundTransparency = 0
	wire.BackgroundColor3 = theme.Edge
	local colors = { theme.Red, theme.Gold, theme.Pine, theme.Ice }
	for index = 1, count do
		local bulb = Ui.Frame(strand, "PixelLantern", UDim2.fromOffset(4, 6))
		bulb.Position = UDim2.new((index - 0.5) / count, -2, 0, 2)
		bulb.BackgroundTransparency = 0
		bulb.BackgroundColor3 = colors[(index - 1) % #colors + 1]
	end
	return strand
end

function Ui.Button(
	parent: Instance,
	text: string,
	callback: () -> (),
	bright: boolean?,
	enabled: boolean?
): TextButton
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, 0, 0, 44)
	button.BackgroundColor3 = if bright then Ui.Color.Pine else Ui.Color.Panel
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = text
	button.TextColor3 = Ui.Color.Ink
	button.TextSize = 14
	button.TextWrapped = true
	button.Font = theme.BodyFont
	button.TextStrokeColor3 = Ui.Color.Night
	button.TextStrokeTransparency = 1
	button.Parent = parent
	Ui.Trim(button, 16)
	local outline = Ui.Outline(button, if bright then Ui.Color.Gold else Ui.Color.Ink)
	outline.Thickness = 1
	outline.Transparency = 0
	if enabled == false then
		button.Interactable = false
		button.Selectable = false
		button.BackgroundColor3 = Ui.Color.Panel
		button.TextColor3 = Ui.Color.Muted
		outline.Transparency = 0.72
		return button
	end
	PixelStyle.Bezel(button, Ui.Color.Edge)
	PixelStyle.PressFeedback(button)
	local pressed = false
	local hovered = false
	local selected = false
	local restingColor = button.BackgroundColor3
	local restingOutline = outline.Color
	local function highlight()
		outline.Color = if pressed or hovered or selected then Ui.Color.Gold else restingOutline
		outline.Transparency = 0
		for _, name in { "PixelShadowBottom", "PixelShadowRight" } do
			local shadow = button:FindFirstChild(name)
			if shadow and shadow:IsA("GuiObject") then
				shadow.Visible = not pressed
			end
		end
	end
	-- Instant, integer-pixel feedback keeps both text and touch targets still.
	button:GetPropertyChangedSignal("GuiState"):Connect(function()
		local isPressed = button.GuiState == Enum.GuiState.Press
		if isPressed and not pressed then
			restingColor = button.BackgroundColor3
			button.BackgroundColor3 = Ui.Color.Night
		elseif pressed and not isPressed then
			button.BackgroundColor3 = restingColor
		end
		pressed = isPressed
		highlight()
	end)
	button.MouseEnter:Connect(function()
		hovered = true
		highlight()
		if os.clock() - lastHover >= 0.09 then
			lastHover = os.clock()
			playSound(AssetIds.UiHover)
		end
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		highlight()
	end)
	button.SelectionGained:Connect(function()
		selected = true
		highlight()
	end)
	button.SelectionLost:Connect(function()
		selected = false
		highlight()
	end)
	button.Activated:Connect(function()
		if button.Parent == nil or button.Interactable == false then
			return
		end
		playSound(AssetIds.UiClick)
		callback()
	end)
	return button
end

function Ui.Row(parent: Instance, name: string, height: number): Frame
	local row = Ui.Frame(parent, name, UDim2.new(1, 0, 0, height))
	Ui.Stack(row, Enum.FillDirection.Horizontal, 8)
	return row
end

function Ui.Split(button: TextButton, columns: number)
	button.Size = UDim2.new(1 / columns, -8 * (columns - 1) / columns, 1, 0)
end

function Ui.Clear(parent: GuiObject)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child.Parent = nil
			child:Destroy()
		end
	end
end

function Ui.Create()
	local GuiService = game:GetService("GuiService")
	local TextService = game:GetService("TextService")
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "NorthPoleExpress"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = player:WaitForChild("PlayerGui")

	local veil = Ui.Frame(gui, "ModalLayer", UDim2.fromScale(1, 1))
	veil.Visible = false
	veil.BackgroundTransparency = 0.34
	veil.BackgroundColor3 = Ui.Color.Night
	veil.Active = true
	veil.ZIndex = 30

	-- Releases first-person / mouse lock automatically whenever any modal is open.
	local cursorUnlock = Instance.new("TextButton")
	cursorUnlock.Name = "CursorUnlock"
	cursorUnlock.Size = UDim2.fromScale(1, 1)
	cursorUnlock.BackgroundTransparency = 1
	cursorUnlock.Text = ""
	cursorUnlock.Font = theme.BodyFont
	cursorUnlock.AutoButtonColor = false
	cursorUnlock.Modal = true
	cursorUnlock.ZIndex = 1
	cursorUnlock.Parent = veil

	local panel = Ui.Frame(veil, "DispatchPanel", UDim2.fromScale(0.94, 0.86))
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.BackgroundTransparency = 0
	panel.BackgroundColor3 = Ui.Color.Night
	Ui.Trim(panel, 0)
	PixelStyle.Bezel(panel, Ui.Color.Edge)
	Ui.Outline(panel, Ui.Color.Gold).Thickness = 3
	local bounds = Instance.new("UISizeConstraint")
	bounds.MaxSize = Vector2.new(520, 620)
	bounds.Parent = panel

	local lights = Ui.ChristmasLights(panel, 12)
	lights.Position = UDim2.fromOffset(18, 0)
	lights.Size = UDim2.new(1, -36, 0, 10)

	local ornament = Ui.Frame(panel, "StationBauble", UDim2.fromOffset(29, 29))
	ornament.Position = UDim2.fromOffset(17, 20)
	ornament.BackgroundTransparency = 0
	ornament.BackgroundColor3 = theme.Night
	Ui.Trim(ornament, 15)
	Ui.Outline(ornament, theme.Gold).Thickness = 2
	local stamp = Ui.Icon(ornament, "Gift", 3)
	stamp.Position = UDim2.fromOffset(1, 1)

	local heading = Ui.Label(panel, "", 54, 20, Ui.Color.Gold)
	heading.TextScaled = true
	local headingTextBounds = Instance.new("UITextSizeConstraint")
	headingTextBounds.MinTextSize = 14
	headingTextBounds.MaxTextSize = 20
	headingTextBounds.Parent = heading
	heading.Font = theme.DisplayFont
	heading.Position = UDim2.fromOffset(18, 4)
	heading.Size = UDim2.new(1, -78, 0, 54)
	local divider = Ui.Frame(panel, "PeppermintRibbon", UDim2.new(1, -36, 0, 5))
	divider.Position = UDim2.fromOffset(18, 56)
	divider.BackgroundColor3 = Ui.Color.Ink
	divider.BackgroundTransparency = 0
	divider.ClipsDescendants = true
	for i = 0, 24 do
		local stripe = Ui.Frame(divider, "Stripe", UDim2.new(0.018, 0, 0, 24))
		stripe.AnchorPoint = Vector2.new(0.5, 0.5)
		stripe.Position = UDim2.fromScale(i / 24, 0.5)
		stripe.BackgroundColor3 = Ui.Color.Red
		stripe.BackgroundTransparency = 0
		stripe.Rotation = 0
		stripe.Size = UDim2.fromOffset(6, 5)
	end

	local body = Instance.new("ScrollingFrame")
	body.Name = "Content"
	body.Position = UDim2.fromOffset(0, 62)
	body.Size = UDim2.new(1, 0, 1, -64)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.CanvasSize = UDim2.fromOffset(0, 0)
	body.VerticalScrollBarInset = Enum.ScrollBarInset.Always
	body.ScrollingDirection = Enum.ScrollingDirection.Y
	body.ScrollBarThickness = 4
	body.ScrollBarImageColor3 = Ui.Color.Ice
	body.Parent = panel
	Ui.Pad(body, 16)
	local resizeCanvas = Ui.BindCanvas(body, Ui.Stack(body), 32)

	local active: string? = nil
	local toast = Ui.Label(gui, "", 58, 15)
	toast.Name = "Notice"
	toast.TextXAlignment = Enum.TextXAlignment.Center
	toast.AnchorPoint = Vector2.new(0.5, 1)
	toast.Position = UDim2.new(0.5, 0, 1, -8)
	toast.Size = UDim2.new(0.86, 0, 0, 58)
	toast.BackgroundColor3 = Ui.Color.Night
	toast.BackgroundTransparency = 0
	PixelStyle.Bezel(toast, Ui.Color.Edge)
	toast.Visible = false
	toast.ZIndex = 40
	Ui.Outline(toast, Ui.Color.Edge)
	Ui.Trim(toast, 10)
	Ui.Pad(toast, 8)
	local toastBounds = Instance.new("UISizeConstraint")
	toastBounds.MaxSize = Vector2.new(460, 116)
	toastBounds.Parent = toast
	local noticeTextSize = Instance.new("UITextSizeConstraint")
	noticeTextSize.MinTextSize = 11
	noticeTextSize.MaxTextSize = 15
	noticeTextSize.Parent = toast
	local function resizeNotice()
		local inRunLane = active == nil and player:GetAttribute("ExpressRunId") ~= nil
		toast.TextScaled = inRunLane
		if inRunLane then
			return
		end
		local actual = toast.AbsoluteSize
		local viewport = gui.AbsoluteSize
		local width = if typeof(actual) == "Vector2" and actual.X > 0
			then actual.X
			elseif typeof(viewport) == "Vector2" then math.min(460, viewport.X * 0.86)
			else 460
		-- TextBounds can omit clipped lines. Measure against an unconstrained height before sizing the card.
		local measured = TextService:GetTextSize(
			toast.Text,
			toast.TextSize,
			toast.Font,
			Vector2.new(math.max(1, width - 20), 10000)
		)
		local height = math.clamp(math.ceil(measured.Y) + 20, 58, 116)
		toast.Size = UDim2.new(0.86, 0, 0, height)
	end
	toast:GetPropertyChangedSignal("Text"):Connect(resizeNotice)
	toast:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizeNotice)

	local destroyed = false
	local noticeId = 0
	local changed = Instance.new("BindableEvent")
	local connections: { RBXScriptConnection } = {}
	local closing: { [string]: () -> () } = {}
	local cleanup: { () -> () } = {}
	local function track(connection: RBXScriptConnection)
		table.insert(connections, connection)
	end
	local function clearBody()
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(panel) then
			GuiService.SelectedObject = nil
		end
		Ui.Clear(body)
	end
	local function close()
		local previous = active
		if not previous then
			return
		end
		active = nil
		veil.Visible = false
		local reset = closing[previous]
		if reset then
			reset()
		end
		clearBody()
		changed:Fire()
	end
	local function refreshLayout()
		local size = gui.AbsoluteSize
		if typeof(size) ~= "Vector2" or size.X <= 0 or size.Y <= 0 then
			return
		end
		local inRun = player:GetAttribute("ExpressRunId") ~= nil
		local layout =
			PixelStyle.Layout(size.X, size.Y, UserInputService.PreferredInput == Enum.PreferredInput.Touch)
		if inRun and active ~= "Results" then
			PixelStyle.Place(panel, layout.RunModal)
			veil.BackgroundTransparency = 1
			-- Playtest: during a run the panel sits at the side and the world stays playable, so the veil must not
			-- swallow camera drag and zoom. A 1-pixel modal button still frees a first-person mouse for the panel.
			veil.Active = false
			cursorUnlock.Size = UDim2.fromOffset(1, 1)
		else
			panel.AnchorPoint = Vector2.new(0.5, 0.5)
			panel.Position = UDim2.fromScale(0.5, 0.5)
			panel.Size = UDim2.fromScale(0.94, 0.86)
			veil.BackgroundTransparency = 0.34
			veil.Active = true
			cursorUnlock.Size = UDim2.fromScale(1, 1)
		end
		if inRun and not active then
			local lane = layout.Subtitle
			toast.Position = UDim2.fromOffset(lane.X + lane.Width / 2, lane.Y + lane.Height)
			toast.Size = UDim2.fromOffset(math.min(460, lane.Width), lane.Height)
		else
			toast.Position = UDim2.new(0.5, 0, 1, -8)
		end
		resizeNotice()
	end
	local function hideNotice()
		noticeId += 1
		toast.Visible = false
		gui:SetAttribute("RunNoticeVisible", false)
	end
	local function resetRun()
		hideNotice()
		if active ~= "Results" or player:GetAttribute("ExpressRunId") ~= nil then
			close()
		end
		refreshLayout()
	end
	local dismiss = Ui.Button(panel, "X", close)
	dismiss.Position = UDim2.new(1, -53, 0, 8)
	dismiss.Size = UDim2.fromOffset(44, 44)
	track(UserInputService.InputBegan:Connect(function(input, processed)
		if active and not processed and input.KeyCode == Enum.KeyCode.ButtonB then
			close()
		end
	end))
	track(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshLayout))
	track(UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshLayout))
	track(player:GetAttributeChangedSignal("ExpressRunId"):Connect(resetRun))
	track(player:GetAttributeChangedSignal("Downed"):Connect(function()
		if player:GetAttribute("Downed") == true and active ~= "Revive" and active ~= "Results" then
			close()
		end
	end))
	local deathConnection: RBXScriptConnection? = nil
	local characterChild: RBXScriptConnection? = nil
	local function detachCharacter()
		if deathConnection then
			deathConnection:Disconnect()
			deathConnection = nil
		end
		if characterChild then
			characterChild:Disconnect()
			characterChild = nil
		end
	end
	local function closeOnDeath()
		if active ~= "Revive" and active ~= "Results" then
			close()
		end
	end
	local function watchCharacter(character: Model)
		detachCharacter()
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			deathConnection = humanoid.Died:Connect(closeOnDeath)
		else
			characterChild = character.ChildAdded:Connect(function(child)
				if child:IsA("Humanoid") then
					detachCharacter()
					deathConnection = child.Died:Connect(closeOnDeath)
				end
			end)
		end
	end
	track(player.CharacterAdded:Connect(watchCharacter))
	track(player.CharacterRemoving:Connect(function()
		detachCharacter()
		closeOnDeath()
	end))
	if player.Character then
		watchCharacter(player.Character)
	end
	track(changed.Event:Connect(refreshLayout))
	local function destroy()
		if destroyed then
			return
		end
		destroyed = true
		for _, connection in connections do
			connection:Disconnect()
		end
		close()
		hideNotice()
		detachCharacter()
		for _, finish in cleanup do
			finish()
		end
		table.clear(closing)
		table.clear(cleanup)
		table.clear(connections)
		changed:Destroy()
	end
	gui.Destroying:Once(destroy)
	return {
		Gui = gui,
		Body = body,
		Changed = changed.Event,
		Close = close,
		Track = track,
		OnClose = function(key: string, reset: () -> ())
			closing[key] = reset
		end,
		OnDestroy = function(finish: () -> ())
			table.insert(cleanup, finish)
		end,
		Destroy = function()
			if not destroyed then
				destroy()
				gui:Destroy()
			end
		end,
		Active = function(): string?
			return active
		end,
		Open = function(key: string, title: string, render: (ScrollingFrame) -> ())
			local interruptsRevive = active == "Revive" and key ~= "Revive" and key ~= "Results"
			-- The holiday calendar waits until the run report is closed (playtest 1: it opened on top of it).
			local interruptsResults = active == "Results" and key == "Daily"
			if destroyed or interruptsRevive or interruptsResults then
				return
			end
			local previous = active
			active = key
			if previous ~= key then
				body.CanvasPosition = Vector2.zero
				local reset = if previous then closing[previous] else nil
				if reset then
					reset()
				end
			end
			ornament.Visible = key == "Boarding"
			local inset = if ornament.Visible then 55 else 18
			heading.Position = UDim2.fromOffset(inset, 4)
			heading.Size = UDim2.new(1, -60 - inset, 0, 54)
			heading.Text = title
			local scroll = body.CanvasPosition
			clearBody()
			render(body)
			resizeCanvas()
			body.CanvasPosition = scroll
			veil.Visible = true
			changed:Fire()
		end,
		Notice = function(message: string)
			if destroyed then
				return
			end
			noticeId += 1
			local current = noticeId
			refreshLayout()
			toast.Text = message
			resizeNotice()
			toast.Visible = true
			gui:SetAttribute("RunNoticeVisible", true)
			task.delay(4, function()
				if current == noticeId then
					hideNotice()
				end
			end)
		end,
	}
end

export type Screen = typeof(Ui.Create())

return table.freeze(Ui)
