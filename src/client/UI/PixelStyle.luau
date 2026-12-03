--!strict
-- Client-only visual tokens. Shared/server contracts are deliberately independent of presentation.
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
function PixelStyle.Layout(width: number, height: number, touch: boolean)
	local dashboardWidth = math.min(if width < 500 then 282 else 296, width - 24)
	local sideBySide = width >= 480
	local railWidth = if sideBySide then math.min(432, width - dashboardWidth - 48) else width - 24
	local railX = if sideBySide
		then math.min(math.floor((width - railWidth) / 2), width - dashboardWidth - railWidth - 24)
		else 12
	local railY = if sideBySide then 10 else 132
	local subtitleBottom = if touch then (if height > width then 174 else 122) else 70
	local showLegend = not touch and width >= 760 and height >= 400
	local subtitleWidth = math.min(560, width - (if showLegend then 488 else 24))
	local subtitleY = math.max(12, height - subtitleBottom - 44)
	local currencyY = math.floor(height / 2) - 16
	local currencyWidth = math.min(152, math.floor((width - 40) / 2))
	local ammoWidth = math.min(176, width - currencyWidth - 40)
	local railBottom = if railX < 170 then math.min(subtitleY - 12, currencyY - 12) else subtitleY - 12
	local available = math.max(0, railBottom - railY)
	local noteY = if available < 170 then railY else railY + 68
	local noteHeight = math.max(0, math.min(220, railBottom - noteY))
	return {
		Dashboard = { X = width - dashboardWidth - 12, Y = 10, Width = dashboardWidth, Height = 102 },
		Subtitle = {
			X = math.floor((width - subtitleWidth) / 2),
			Y = subtitleY,
			Width = subtitleWidth,
			Height = 44,
		},
		Boss = { X = railX, Y = railY, Width = railWidth, Height = 24 },
		Noticed = { X = railX, Y = railY + 32, Width = railWidth, Height = 28 },
		Toasts = {
			X = railX,
			Y = railY + 68,
			Width = railWidth,
			Height = math.max(0, math.min(76, available - 68)),
		},
		FieldNote = { X = railX, Y = noteY, Width = railWidth, Height = noteHeight },
		Currency = { X = 14, Y = currencyY, Width = currencyWidth, Height = 32 },
		Ammo = { X = width - ammoWidth - 12, Y = currencyY, Width = ammoWidth, Height = 32 },
		Legend = { X = width - 232, Y = height - 108, Width = 220, Height = 96 },
		ShowLegend = showLegend,
		CompactSubtitle = height < 360,
		CompactNote = available < 170,
	}
end

return table.freeze(PixelStyle)
