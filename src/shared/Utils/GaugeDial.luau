--!strict
-- A round analog gauge (face, ticks, needle, readout) built from plain GUI frames, so it works on a SurfaceGui
-- (the sleigh's dashboard) and a ScreenGui (the driver's on-screen gauge) alike. Playtest 1: the dash used to be
-- four white bricks with "SPEED 0 · STOP" text. The needle sweeps SWEEP degrees, centred on straight up.

local GaugeDial = {}

local SWEEP = 240
local TICKS = 9

export type Colors = { face: Color3, rim: Color3, tick: Color3, needle: Color3, text: Color3 }

GaugeDial.DefaultColors = table.freeze({
	face = Color3.fromRGB(28, 24, 22),
	rim = Color3.fromRGB(214, 168, 72),
	tick = Color3.fromRGB(236, 226, 200),
	needle = Color3.fromRGB(232, 64, 48),
	text = Color3.fromRGB(246, 236, 210),
}) :: Colors

local function corner(parent: GuiObject)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = parent
end

-- Builds a gauge filling `parent` (kept square by an aspect ratio constraint). Returns its root frame.
function GaugeDial.Build(parent: Instance, caption: string, colors: Colors?): Frame
	local palette = colors or GaugeDial.DefaultColors
	local root = Instance.new("Frame")
	root.Name = "Dial"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = palette.face
	root.BorderSizePixel = 0
	corner(root)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = root
	local rim = Instance.new("UIStroke")
	rim.Color = palette.rim
	rim.Thickness = 3
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = root

	for index = 0, TICKS - 1 do
		local angle = -SWEEP / 2 + SWEEP * index / (TICKS - 1)
		local arm = Instance.new("Frame")
		arm.Name = "TickArm"
		arm.AnchorPoint = Vector2.new(0.5, 0.5)
		arm.Position = UDim2.fromScale(0.5, 0.5)
		arm.Size = UDim2.fromScale(0.04, 0.86)
		arm.BackgroundTransparency = 1
		arm.Rotation = angle
		arm.Parent = root
		local tick = Instance.new("Frame")
		tick.Name = "Tick"
		tick.Size = UDim2.fromScale(1, if index % 2 == 0 then 0.14 else 0.08)
		tick.BackgroundColor3 = if index == TICKS - 1 then palette.needle else palette.tick
		tick.BorderSizePixel = 0
		tick.Parent = arm
	end

	-- The needle hangs from an arm that spans the dial's diameter, so rotating the arm swings it about the centre.
	local needleArm = Instance.new("Frame")
	needleArm.Name = "NeedleArm"
	needleArm.AnchorPoint = Vector2.new(0.5, 0.5)
	needleArm.Position = UDim2.fromScale(0.5, 0.5)
	needleArm.Size = UDim2.fromScale(0.05, 0.78)
	needleArm.BackgroundTransparency = 1
	needleArm.Rotation = -SWEEP / 2
	needleArm.ZIndex = 3
	needleArm.Parent = root
	local needle = Instance.new("Frame")
	needle.Name = "Needle"
	needle.Size = UDim2.fromScale(1, 0.5)
	needle.BackgroundColor3 = palette.needle
	needle.BorderSizePixel = 0
	needle.ZIndex = 3
	needle.Parent = needleArm

	local cap = Instance.new("Frame")
	cap.Name = "Cap"
	cap.AnchorPoint = Vector2.new(0.5, 0.5)
	cap.Position = UDim2.fromScale(0.5, 0.5)
	cap.Size = UDim2.fromScale(0.12, 0.12)
	cap.BackgroundColor3 = palette.rim
	cap.BorderSizePixel = 0
	cap.ZIndex = 4
	corner(cap)
	cap.Parent = root

	local readout = Instance.new("TextLabel")
	readout.Name = "Readout"
	readout.AnchorPoint = Vector2.new(0.5, 0)
	readout.Position = UDim2.fromScale(0.5, 0.6)
	readout.Size = UDim2.fromScale(0.7, 0.2)
	readout.BackgroundTransparency = 1
	readout.Font = Enum.Font.GothamBold
	readout.TextScaled = true
	readout.TextColor3 = palette.text
	readout.Text = ""
	readout.ZIndex = 5
	readout.Parent = root

	local label = Instance.new("TextLabel")
	label.Name = "Caption"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.fromScale(0.5, 0.8)
	label.Size = UDim2.fromScale(0.5, 0.12)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = palette.rim
	label.Text = caption
	label.ZIndex = 5
	label.Parent = root

	root.Parent = parent
	return root
end

-- Points the needle at `fraction` (0..1 of the sweep) and sets the readout text.
function GaugeDial.Set(dial: Instance, fraction: number, text: string?)
	local arm = dial:FindFirstChild("NeedleArm")
	if arm and arm:IsA("GuiObject") then
		local clamped = math.clamp(if fraction == fraction then fraction else 0, 0, 1)
		arm.Rotation = -SWEEP / 2 + SWEEP * clamped
	end
	local readout = dial:FindFirstChild("Readout")
	if text and readout and readout:IsA("TextLabel") and readout.Text ~= text then
		readout.Text = text
	end
end

-- The rotation the needle shows for `fraction`, for smoothing on the client.
function GaugeDial.Rotation(fraction: number): number
	return -SWEEP / 2 + SWEEP * math.clamp(fraction, 0, 1)
end

return table.freeze(GaugeDial)
