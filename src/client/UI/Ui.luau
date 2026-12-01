--!strict

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Ui = {}

Ui.Color = table.freeze({
	Ink = Color3.fromRGB(243, 240, 226),
	Muted = Color3.fromRGB(175, 194, 205),
	Night = Color3.fromRGB(17, 30, 40),
	Panel = Color3.fromRGB(25, 44, 57),
	Edge = Color3.fromRGB(63, 91, 104),
	Pine = Color3.fromRGB(40, 101, 85),
	Red = Color3.fromRGB(153, 53, 59),
	Gold = Color3.fromRGB(255, 208, 129),
	Ice = Color3.fromRGB(123, 211, 232),
})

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

function Ui.Button(parent: Instance, text: string, callback: () -> (), bright: boolean?): TextButton
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, 0, 0, 44)
	button.BackgroundColor3 = if bright then Ui.Color.Pine else Ui.Color.Panel
	button.BorderSizePixel = 0
	button.Text = text
	button.TextColor3 = Ui.Color.Ink
	button.TextSize = 14
	button.TextWrapped = true
	button.Font = Enum.Font.GothamBold
	button.Parent = parent
	Ui.Trim(button, 8)
	Ui.Outline(button, Ui.Color.Edge)
	button.Activated:Connect(callback)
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
	Ui.Trim(panel, 14)
	Ui.Outline(panel, Ui.Color.Edge)
	local bounds = Instance.new("UISizeConstraint")
	bounds.MaxSize = Vector2.new(520, 620)
	bounds.Parent = panel

	local heading = Ui.Label(panel, "", 54, 24, Ui.Color.Gold)
	heading.Font = Enum.Font.GothamBlack
	heading.Position = UDim2.fromOffset(18, 4)
	heading.Size = UDim2.new(1, -78, 0, 54)
	local divider = Ui.Frame(panel, "Divider", UDim2.new(1, -36, 0, 1))
	divider.Position = UDim2.fromOffset(18, 59)
	divider.BackgroundColor3 = Ui.Color.Edge
	divider.BackgroundTransparency = 0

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

	local active: string? = nil
	local noticeId = 0
	local changed = Instance.new("BindableEvent")
	local function close()
		active = nil
		veil.Visible = false
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(panel) then
			GuiService.SelectedObject = nil
		end
		changed:Fire()
	end
	local dismiss = Ui.Button(panel, "✕", close)
	dismiss.Position = UDim2.new(1, -53, 0, 8)
	dismiss.Size = UDim2.fromOffset(44, 44)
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
			active = key
			heading.Text = title
			Ui.Clear(body)
			render(body)
			veil.Visible = true
			changed:Fire()
		end,
		Notice = function(message: string)
			noticeId += 1
			local current = noticeId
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
