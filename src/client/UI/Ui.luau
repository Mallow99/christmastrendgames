--!strict

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
local Ui = {}

local theme = require(ReplicatedStorage.Config.Theme).Express
Ui.Color = theme

local sounds: { [number]: Sound } = {}
local lastHover = -math.huge

local function playSound(id: number)
	if id <= 0 then
		return
	end
	local existing = sounds[id]
	if existing then
		SoundService:PlayLocalSound(existing)
		return
	end
	local audio = Instance.new("Sound")
	audio.Name = "ExpressUiCue"
	audio.SoundId = "rbxassetid://" .. id
	audio.Volume = 0.28
	audio.Parent = SoundService
	sounds[id] = audio
	SoundService:PlayLocalSound(audio)
end

function Ui.Trim(object: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = object
end

function Ui.Outline(object: GuiObject, color: Color3): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Thickness = 1
	stroke.Parent = object
	return stroke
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
	label.Font = Enum.Font.GothamMedium
	label.Text = text
	label.TextColor3 = color or Ui.Color.Ink
	label.TextSize = size or 15
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

-- Small stationary lights keep the holiday trim readable even with reduced motion.
function Ui.ChristmasLights(parent: GuiObject, count: number): Frame
	local strand = Ui.Frame(parent, "ChristmasLights", UDim2.new(1, 0, 0, 10))
	local wire = Ui.Frame(strand, "Wire", UDim2.new(1, -14, 0, 2))
	wire.Position = UDim2.fromOffset(7, 1)
	wire.BackgroundTransparency = 0
	wire.BackgroundColor3 = theme.Edge
	local colors = { theme.BulbRed, theme.Gold, theme.BulbMint, theme.BulbBlue }
	for index = 1, count do
		local color = colors[(index - 1) % #colors + 1]
		local halo = Ui.Frame(strand, "Glow", UDim2.fromOffset(15, 13))
		halo.AnchorPoint = Vector2.new(0.5, 0.5)
		halo.Position = UDim2.new((index - 0.5) / count, 0, 0, 5)
		halo.BackgroundColor3 = color
		halo.BackgroundTransparency = 0.78
		Ui.Trim(halo, 8)
		local bulb = Ui.Frame(halo, "Bulb", UDim2.fromOffset(7, 9))
		bulb.Position = UDim2.fromOffset(4, 2)
		bulb.BackgroundTransparency = 0
		bulb.BackgroundColor3 = color
		Ui.Trim(bulb, 5)
		local glint = Ui.Frame(bulb, "Reflection", UDim2.fromOffset(2, 3))
		glint.Position = UDim2.fromOffset(1, 1)
		glint.BackgroundColor3 = theme.Ink
		glint.BackgroundTransparency = 0.08
		Ui.Trim(glint, 2)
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
	button.BackgroundColor3 = if bright then Ui.Color.Pine else Ui.Color.Red
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = text
	button.TextColor3 = Ui.Color.Ink
	button.TextSize = 16
	button.TextWrapped = true
	button.Font = theme.DisplayFont
	button.TextStrokeColor3 = Ui.Color.Night
	button.TextStrokeTransparency = 0.55
	button.Parent = parent
	Ui.Trim(button, 16)
	local outline = Ui.Outline(button, if bright then Ui.Color.Gold else Ui.Color.Ink)
	outline.Thickness = 2
	outline.Transparency = 0.18
	if enabled == false then
		button.Interactable = false
		button.Selectable = false
		button.BackgroundColor3 = Ui.Color.Panel
		button.TextColor3 = Ui.Color.Muted
		outline.Transparency = 0.72
		return button
	end
	-- A separate translucent surface puts most of the reflection at the edges of the lettering.
	local enamel = Ui.Frame(button, "Enamel", UDim2.fromScale(1, 1))
	enamel.BackgroundColor3 = Color3.new(1, 1, 1)
	enamel.BackgroundTransparency = 0
	Ui.Trim(enamel, 16)
	local glass = Instance.new("UIGradient")
	glass.Rotation = 90
	glass.Color = ColorSequence.new(theme.Ink, theme.Night)
	glass.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.16, 0.73),
		NumberSequenceKeypoint.new(0.45, 0.90),
		NumberSequenceKeypoint.new(0.49, 1),
		NumberSequenceKeypoint.new(0.78, 1),
		NumberSequenceKeypoint.new(1, 0.50),
	})
	glass.Parent = enamel
	local shine = Ui.Frame(button, "SugarGlaze", UDim2.new(0.2, 0, 0, 3))
	shine.Position = UDim2.fromOffset(12, 4)
	shine.BackgroundColor3 = Ui.Color.Ink
	shine.BackgroundTransparency = 0.17
	Ui.Trim(shine, 2)
	local shineBounds = Instance.new("UISizeConstraint")
	shineBounds.MaxSize = Vector2.new(32, 3)
	shineBounds.Parent = shine

	local tween: Tween? = nil
	local restingTextSize = button.TextSize
	local textTween: Tween? = nil
	local pressed = false
	local hovered = false
	local selected = false
	local function highlight()
		if tween then
			tween:Cancel()
		end
		local opacity = if pressed then 0 else if hovered or selected then 0.04 else 0.18
		outline.Thickness = if pressed then 4 else 2
		if GuiService.ReducedMotionEnabled then
			outline.Transparency = opacity
		else
			local nextTween = TweenService:Create(outline, TweenInfo.new(0.12), { Transparency = opacity })
			tween = nextTween
			nextTween:Play()
		end
	end
	-- React on contact, including taps that are released outside the button.
	-- Animate the label so the touch target and surrounding layout stay still.
	button:GetPropertyChangedSignal("GuiState"):Connect(function()
		local isPressed = button.GuiState == Enum.GuiState.Press
		if pressed == isPressed then
			return
		end
		pressed = isPressed
		highlight()
		if textTween then
			textTween:Cancel()
		end
		if GuiService.ReducedMotionEnabled then
			button.TextSize = restingTextSize
			return
		end
		local reaction = TweenService:Create(
			button,
			TweenInfo.new(
				if pressed then 0.1 else 0.18,
				if pressed then Enum.EasingStyle.Quad else Enum.EasingStyle.Back,
				Enum.EasingDirection.Out
			),
			{ TextSize = if pressed then restingTextSize * 0.92 else restingTextSize }
		)
		textTween = reaction
		reaction:Play()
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
			child:Destroy()
		end
	end
end

function Ui.Create()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "NorthPoleExpress"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 20
	gui.Parent = player:WaitForChild("PlayerGui")

	local veil = Ui.Frame(gui, "ModalLayer", UDim2.fromScale(1, 1))
	veil.Visible = false
	veil.BackgroundTransparency = 0.34
	veil.BackgroundColor3 = Ui.Color.Night
	veil.Active = true
	veil.ZIndex = 10

	local panel = Ui.Frame(veil, "DispatchPanel", UDim2.fromScale(0.94, 0.86))
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.BackgroundTransparency = 0
	panel.BackgroundColor3 = Ui.Color.Night
	Ui.Trim(panel, 20)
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
	ornament.BackgroundColor3 = theme.Red
	Ui.Trim(ornament, 15)
	Ui.Outline(ornament, theme.Gold).Thickness = 2
	local cap = Ui.Frame(ornament, "GoldCap", UDim2.fromOffset(11, 5))
	cap.Position = UDim2.fromOffset(9, -5)
	cap.BackgroundColor3 = theme.Gold
	cap.BackgroundTransparency = 0
	Ui.Trim(cap, 2)
	local star = Ui.Label(ornament, "✦", 29, 20, theme.Ink)
	star.TextXAlignment = Enum.TextXAlignment.Center

	local heading = Ui.Label(panel, "", 54, 24, Ui.Color.Gold)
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
		stripe.Rotation = 35
	end

	local body = Instance.new("ScrollingFrame")
	body.Name = "Content"
	body.Position = UDim2.fromOffset(0, 62)
	body.Size = UDim2.new(1, 0, 1, -64)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.CanvasSize = UDim2.fromOffset(0, 0)
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.ScrollingDirection = Enum.ScrollingDirection.Y
	body.ScrollBarThickness = 4
	body.ScrollBarImageColor3 = Ui.Color.Ice
	body.Parent = panel
	Ui.Pad(body, 16)
	Ui.Stack(body)

	local toast = Ui.Label(gui, "", 58, 15)
	toast.Name = "Notice"
	toast.TextXAlignment = Enum.TextXAlignment.Center
	toast.AnchorPoint = Vector2.new(0.5, 1)
	toast.Position = UDim2.new(0.5, 0, 1, -8)
	toast.Size = UDim2.new(0.86, 0, 0, 58)
	toast.BackgroundColor3 = Ui.Color.Night
	toast.BackgroundTransparency = 0.08
	toast.Visible = false
	toast.ZIndex = 40
	Ui.Outline(toast, Ui.Color.Edge)
	Ui.Trim(toast, 10)
	Ui.Pad(toast, 8)
	local toastBounds = Instance.new("UISizeConstraint")
	toastBounds.MaxSize = Vector2.new(460, 58)
	toastBounds.Parent = toast

	local centered = UDim2.fromScale(0.5, 0.5)
	local lowered = UDim2.new(0.5, 0, 0.5, 18)
	local panelTween: Tween? = nil
	local veilTween: Tween? = nil
	local function animate(show: boolean)
		if panelTween then
			panelTween:Cancel()
		end
		if veilTween then
			veilTween:Cancel()
		end
		if GuiService.ReducedMotionEnabled then
			panel.Position = centered
			veil.BackgroundTransparency = 0.34
			veil.Visible = show
			return
		end
		if show and not veil.Visible then
			panel.Position = lowered
			veil.BackgroundTransparency = 1
		end
		veil.Visible = true
		local animation = TweenInfo.new(0.17, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local slide = TweenService:Create(panel, animation, { Position = if show then centered else lowered })
		local fade =
			TweenService:Create(veil, animation, { BackgroundTransparency = if show then 0.34 else 1 })
		panelTween = slide
		veilTween = fade
		fade.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and veilTween == fade and not show then
				veil.Visible = false
			end
		end)
		slide:Play()
		fade:Play()
	end

	local active: string? = nil
	local noticeId = 0
	local changed = Instance.new("BindableEvent")
	local function close()
		if not active then
			return
		end
		active = nil
		animate(false)
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(panel) then
			GuiService.SelectedObject = nil
		end
		changed:Fire()
	end
	local dismiss = Ui.Button(panel, "✕", close)
	dismiss.Position = UDim2.new(1, -53, 0, 8)
	dismiss.Size = UDim2.fromOffset(44, 44)
	local square = Instance.new("UIAspectRatioConstraint")
	square.AspectRatio = 1
	square.Parent = dismiss
	UserInputService.InputBegan:Connect(function(input, processed)
		if active and not processed and input.KeyCode == Enum.KeyCode.ButtonB then
			close()
		end
	end)
	return {
		Gui = gui,
		Body = body,
		Changed = changed.Event,
		Close = close,
		Active = function(): string?
			return active
		end,
		Open = function(key: string, title: string, render: (ScrollingFrame) -> ())
			if active ~= key then
				body.CanvasPosition = Vector2.zero
			end
			local comingFromLobby = active == nil
			active = key
			ornament.Visible = key == "Boarding"
			local inset = if ornament.Visible then 55 else 18
			heading.Position = UDim2.fromOffset(inset, 4)
			heading.Size = UDim2.new(1, -60 - inset, 0, 54)
			heading.Text = title
			Ui.Clear(body)
			render(body)
			if comingFromLobby then
				animate(true)
			end
			changed:Fire()
		end,
		Notice = function(message: string)
			noticeId += 1
			local current = noticeId
			local aboveTouchControls = active == nil
				and player:GetAttribute("ExpressRunId") ~= nil
				and UserInputService.PreferredInput == Enum.PreferredInput.Touch
			local portrait = gui.AbsoluteSize.Y > gui.AbsoluteSize.X
			toast.Position =
				UDim2.new(0.5, 0, 1, if aboveTouchControls then (if portrait then -168 else -115) else -8)
			toast.Text = message
			toast.Visible = true
			task.delay(4, function()
				if current == noticeId then
					toast.Visible = false
				end
			end)
		end,
	}
end

export type Screen = typeof(Ui.Create())

return table.freeze(Ui)
