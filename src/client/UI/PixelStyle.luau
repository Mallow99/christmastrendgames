--!strict
-- Client-only visual tokens. Shared/server contracts are deliberately independent of presentation.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HudLayout = require(ReplicatedStorage.Utils.HudLayout)
local PixelStyle = {}

PixelStyle.Color = table.freeze({
	Night = Color3.fromRGB(20, 25, 38), -- #141926
	Panel = Color3.fromRGB(32, 40, 55),
	Ink = Color3.fromRGB(239, 227, 200), -- #EFE3C8
	Paper = Color3.fromRGB(239, 227, 200),
	Muted = Color3.fromRGB(178, 181, 178),
	Edge = Color3.fromRGB(100, 117, 128),
	Shadow = Color3.fromRGB(8, 11, 18),
	Pine = Color3.fromRGB(45, 110, 78), -- #2D6E4E
	Red = Color3.fromRGB(184, 50, 58), -- #B8323A
	Gold = Color3.fromRGB(229, 179, 74), -- #E5B34A
	Ice = Color3.fromRGB(142, 214, 245), -- #8ED6F5
	BulbRed = Color3.fromRGB(184, 50, 58),
	BulbMint = Color3.fromRGB(45, 110, 78),
	BulbBlue = Color3.fromRGB(142, 214, 245),
	DisplayFont = Enum.Font.Arcade,
	BodyFont = Enum.Font.Code,
})

export type Rect = { X: number, Y: number, Width: number, Height: number }

-- A native inset border plus an outside stroke gives stacked/auto-sized containers a double pixel edge
-- without inserting decorative GuiObjects into their UIListLayout.
function PixelStyle.Trim(object: GuiObject)
	object.BorderMode = Enum.BorderMode.Inset
	object.BorderSizePixel = 1
	object.BorderColor3 = PixelStyle.Color.Shadow
end

function PixelStyle.Outline(object: GuiObject, color: Color3): UIStroke
	PixelStyle.Trim(object)
	local existing = object:FindFirstChild("PixelOutline")
	local stroke = if existing and existing:IsA("UIStroke") then existing else Instance.new("UIStroke")
	stroke.Name = "PixelOutline"
	stroke.Color = color
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.Thickness = 1
	stroke.Parent = object
	return stroke
end

-- Use on fixed, manually positioned surfaces, never a UIListLayout host. Two solid strips draw the visible
-- portion of a +3,+3 shadow without covering the surface or blocking its input.
function PixelStyle.Bezel(object: GuiObject, color: Color3)
	if object:FindFirstChild("PixelBezel") then
		return
	end
	local bezel = Instance.new("Frame")
	bezel.Name = "PixelBezel"
	bezel.Position = UDim2.fromOffset(3, 3)
	bezel.Size = UDim2.new(1, -6, 1, -6)
	bezel.BackgroundTransparency = 1
	bezel.BorderSizePixel = 0
	bezel.Active = false
	bezel.ZIndex = object.ZIndex
	PixelStyle.Outline(bezel, color)
	bezel.Parent = object
	for _, bottom in { true, false } do
		local shadow = Instance.new("Frame")
		shadow.Name = if bottom then "PixelShadowBottom" else "PixelShadowRight"
		shadow.Position = if bottom then UDim2.new(0, 3, 1, 0) else UDim2.new(1, 0, 0, 3)
		shadow.Size = if bottom then UDim2.new(1, 0, 0, 3) else UDim2.new(0, 3, 1, -2)
		shadow.BackgroundColor3 = PixelStyle.Color.Shadow
		shadow.BackgroundTransparency = 0
		shadow.BorderSizePixel = 0
		shadow.Active = false
		shadow.ZIndex = object.ZIndex
		shadow.Parent = object
	end
end

function PixelStyle.ModalOpen(playerGui: Instance?): boolean
	local main = playerGui and playerGui:FindFirstChild("NorthPoleExpress")
	local modal = main and main:FindFirstChild("ModalLayer")
	return modal ~= nil and modal:IsA("GuiObject") and modal.Visible
end

function PixelStyle.Place(object: GuiObject, rect: Rect)
	object.AnchorPoint = Vector2.zero
	object.Position = UDim2.fromOffset(rect.X, rect.Y)
	object.Size = UDim2.fromOffset(rect.Width, rect.Height)
end

-- Safe-area coordinates shared by the run dashboard and every gameplay overlay.
-- AbsoluteContentSize is measured on screen. Canvas offsets and padding are in local pixels.
function PixelStyle.BindCanvas(
	scroll: ScrollingFrame,
	layout: UIListLayout,
	padding: number,
	scale: UIScale?
): () -> ()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	local function resize()
		local measured = layout.AbsoluteContentSize
		local factor = if scale then math.max(scale.Scale, 0.001) else 1
		local height = if typeof(measured) == "Vector2" then math.ceil(measured.Y / factor) else 0
		scroll.CanvasSize = UDim2.fromOffset(0, height + padding)
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(resize)
	if scale then
		local connection = scale:GetPropertyChangedSignal("Scale"):Connect(resize)
		scroll.Destroying:Once(function()
			connection:Disconnect()
		end)
	end
	resize()
	return resize
end

function PixelStyle.PressFeedback(button: GuiButton)
	local bezel = button:FindFirstChild("PixelBezel")
	local reaction = Instance.new("UIScale")
	reaction.Name = "PressScale"
	reaction.Scale = 1
	reaction.Parent = bezel
	local pressTween: Tween? = nil
	local function squish(pressed: boolean)
		if pressTween then
			pressTween:Cancel()
			pressTween = nil
		end
		if game:GetService("GuiService").ReducedMotionEnabled then
			reaction.Scale = 1
			return
		end
		-- Scale the decoration only. The button continues receiving input at its full size.
		local TweenService = game:GetService("TweenService")
		local motion = TweenService:Create(
			reaction,
			TweenInfo.new(if pressed then 0.10 else 0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = if pressed then 0.92 else 1.05 }
		)
		pressTween = motion
		if not pressed then
			motion.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and pressTween == motion then
					local settle = TweenService:Create(reaction, TweenInfo.new(0.10), { Scale = 1 })
					pressTween = settle
					settle:Play()
				end
			end)
		end
		motion:Play()
	end
	button.Destroying:Once(function()
		if pressTween then
			pressTween:Cancel()
		end
	end)
	local pressed = false
	button:GetPropertyChangedSignal("GuiState"):Connect(function()
		local isPressed = button.GuiState == Enum.GuiState.Press
		if pressed ~= isPressed then
			pressed = isPressed
			squish(isPressed)
		end
	end)
end

PixelStyle.Layout = HudLayout.Express

return table.freeze(PixelStyle)
