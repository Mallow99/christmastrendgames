--!strict

type Palette = { Base: Color3, Shade: Color3, Ink: Color3, Accent: Color3, Pattern: string }

local palettes: { [string]: Palette } = {
	Christmas = {
		Base = Color3.fromRGB(16, 56, 45),
		Shade = Color3.fromRGB(4, 23, 25),
		Ink = Color3.fromRGB(255, 246, 218),
		Accent = Color3.fromRGB(223, 174, 91),
		Pattern = "Frost",
	},
	NewYear = {
		Base = Color3.fromRGB(46, 28, 81),
		Shade = Color3.fromRGB(11, 14, 49),
		Ink = Color3.fromRGB(255, 241, 220),
		Accent = Color3.fromRGB(217, 189, 255),
		Pattern = "Starburst",
	},
}

local function rectangle(
	parent: Instance,
	color: Color3,
	position: UDim2,
	size: UDim2,
	transparency: number,
	zIndex: number
): Frame
	local part = Instance.new("Frame")
	part.BorderSizePixel = 0
	part.BackgroundColor3 = color
	part.BackgroundTransparency = transparency
	part.Position = position
	part.Size = size
	part.ZIndex = zIndex
	part.Parent = parent
	return part
end

local function pinstripe(parent: Instance, trim: Color3)
	for _, y in { 0.1, 0.87 } do
		rectangle(parent, trim, UDim2.fromScale(0.055, y), UDim2.fromScale(0.89, 0.012), 0.12, 2)
		rectangle(parent, trim, UDim2.fromScale(0.09, y + 0.026), UDim2.fromScale(0.82, 0.006), 0.6, 2)
	end
end

local function motif(parent: Instance, accent: Color3, x: number, y: number, radius: number, frost: boolean)
	local mount = Instance.new("Frame")
	mount.BackgroundTransparency = 1
	mount.Position = UDim2.fromScale(x, y)
	mount.Size = UDim2.fromOffset(radius * 2, radius * 2)
	mount.AnchorPoint = Vector2.new(0.5, 0.5)
	mount.Parent = parent
	local rays = if frost then 3 else 4
	for index = 0, rays - 1 do
		local arm = rectangle(mount, accent, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.035, 0.88), 0.36, 2)
		arm.AnchorPoint = Vector2.new(0.5, 0.5)
		arm.Rotation = index * 180 / rays
	end
	local core = rectangle(mount, accent, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.12, 0.12), 0.25, 3)
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Rotation = 45
end

local SeasonalArt = { Palettes = table.freeze(palettes) }

function SeasonalArt.Paint(
	parent: Instance,
	base: Color3,
	shade: Color3,
	accent: Color3,
	pattern: string
): Frame
	local field = rectangle(parent, Color3.new(1, 1, 1), UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 0, 1)
	field.Name = "EnamelArtwork"
	field.ClipsDescendants = true
	local enamel = Instance.new("UIGradient")
	enamel.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, shade),
		ColorSequenceKeypoint.new(0.44, base),
		ColorSequenceKeypoint.new(0.58, base:Lerp(accent, 0.15)),
		ColorSequenceKeypoint.new(1, shade),
	})
	enamel.Rotation = -12
	enamel.Parent = field

	pinstripe(field, accent)
	for _, side in { -1, 1 } do
		local x = 0.5 + side * 0.37
		if pattern == "Gilt" then
			local ornament =
				rectangle(field, accent, UDim2.fromScale(x, 0.5), UDim2.fromOffset(15, 15), 0.24, 3)
			ornament.AnchorPoint = Vector2.new(0.5, 0.5)
			ornament.Rotation = 45
		else
			motif(field, accent, x, 0.49, 19, pattern == "Frost")
			motif(field, accent, x - side * 0.055, 0.7, 8, pattern == "Frost")
		end
	end
	return field
end

return table.freeze(SeasonalArt)
