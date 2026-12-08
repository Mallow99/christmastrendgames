--!strict
-- Geometry helpers for procedurally built placeholder art (train cars, POIs, NPCs, items).
-- Every model built with these is tagged `Placeholder = true` so the owner's art pass can swap it later.

local BuildUtil = {}

export type PartSpec = {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3?,
	Material: Enum.Material?,
	Parent: Instance?,
	Anchored: boolean?,
	CanCollide: boolean?,
	CanQuery: boolean?,
	CanTouch: boolean?,
	Transparency: number?,
	Shape: Enum.PartType?,
	CastShadow: boolean?,
	Massless: boolean?,
	Reflectance: number?,
	ClassName: string?, -- "Part" (default), "WedgePart", "CornerWedgePart", "Seat"
}

BuildUtil.Palette = table.freeze({
	Snow = Color3.fromRGB(236, 242, 250),
	Ice = Color3.fromRGB(170, 214, 240),
	Wood = Color3.fromRGB(105, 70, 45),
	DarkWood = Color3.fromRGB(70, 45, 30),
	Iron = Color3.fromRGB(55, 58, 64),
	Steel = Color3.fromRGB(120, 126, 136),
	Brass = Color3.fromRGB(196, 158, 72),
	Red = Color3.fromRGB(176, 28, 36),
	Crimson = Color3.fromRGB(168, 28, 36),
	DeepRed = Color3.fromRGB(118, 18, 26),
	Green = Color3.fromRGB(28, 104, 58),
	DeepGreen = Color3.fromRGB(18, 66, 40),
	Pine = Color3.fromRGB(30, 74, 52),
	Gold = Color3.fromRGB(240, 190, 60),
	Warm = Color3.fromRGB(255, 196, 120),
	Flare = Color3.fromRGB(255, 60, 40),
	Stone = Color3.fromRGB(110, 112, 118),
	Slate = Color3.fromRGB(92, 98, 108),
	Timber = Color3.fromRGB(105, 70, 45),
	Coal = Color3.fromRGB(32, 32, 36),
	White = Color3.fromRGB(250, 250, 250),
	Black = Color3.fromRGB(16, 16, 18),
	Skin = Color3.fromRGB(234, 192, 160),
})

function BuildUtil.Part(spec: PartSpec): BasePart
	local part = Instance.new((spec.ClassName or "Part") :: any) :: BasePart
	part.Name = spec.Name or "Part"
	part.Size = spec.Size
	part.CFrame = spec.CFrame
	part.Anchored = if spec.Anchored == nil then true else spec.Anchored
	part.CanCollide = if spec.CanCollide == nil then true else spec.CanCollide
	if spec.CanQuery ~= nil then
		part.CanQuery = spec.CanQuery
	end
	part.CanTouch = if spec.CanTouch == nil then false else spec.CanTouch
	part.Color = spec.Color or BuildUtil.Palette.Stone
	part.Material = spec.Material or Enum.Material.SmoothPlastic
	part.Transparency = spec.Transparency or 0
	part.Reflectance = spec.Reflectance or 0
	part.CastShadow = if spec.CastShadow == nil then true else spec.CastShadow
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if spec.Shape and part:IsA("Part") then
		part.Shape = spec.Shape
	end
	if spec.Massless then
		part.Massless = true
	end
	if spec.Parent then
		part.Parent = spec.Parent
	end
	return part
end

function BuildUtil.Weld(part0: BasePart, part1: BasePart, name: string?): WeldConstraint
	local weld = Instance.new("WeldConstraint")
	weld.Name = name or "BuildWeld"
	weld.Part0 = part0
	weld.Part1 = part1
	weld.Parent = part1
	return weld
end

-- Creates an unanchored, massless part at `root.CFrame * offset`, welded to `root`, parented to `parent`.
-- Used for multi-part assemblies (cars, NPCs, items) that move as one by moving the root.
function BuildUtil.Child(
	root: BasePart,
	parent: Instance,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	local opts: { [string]: any } = options or {}
	local part = BuildUtil.Part({
		Name = name,
		Size = size,
		CFrame = root.CFrame * offset,
		Color = color,
		Material = material,
		Anchored = false,
		CanCollide = if opts.CanCollide == nil then true else opts.CanCollide,
		CanQuery = opts.CanQuery,
		Transparency = opts.Transparency,
		Shape = opts.Shape,
		CastShadow = opts.CastShadow,
		ClassName = opts.ClassName,
		Massless = true,
		Parent = parent,
	})
	BuildUtil.Weld(root, part)
	return part
end

-- Anchored static part relative to an origin CFrame (for world props).
function BuildUtil.Static(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	local opts: { [string]: any } = options or {}
	return BuildUtil.Part({
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color,
		Material = material,
		Anchored = true,
		CanCollide = if opts.CanCollide == nil then true else opts.CanCollide,
		CanQuery = opts.CanQuery,
		Transparency = opts.Transparency,
		Shape = opts.Shape,
		CastShadow = opts.CastShadow,
		ClassName = opts.ClassName,
		Parent = parent,
	})
end

function BuildUtil.Model(name: string, parent: Instance?): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Placeholder", true)
	if parent then
		model.Parent = parent
	end
	return model
end

function BuildUtil.Sign(
	part: BasePart,
	text: string,
	face: Enum.NormalId,
	textColor: Color3?,
	background: Color3?
)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Sign"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.4
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = if background then 0 else 1
	label.BackgroundColor3 = background or Color3.new(0, 0, 0)
	label.TextColor3 = textColor or BuildUtil.Palette.White
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.Parent = gui
	gui.Parent = part
	return gui
end

BuildUtil.LabelRangeCap = 45

function BuildUtil.Billboard(
	adornee: BasePart,
	text: string,
	offsetY: number,
	color: Color3?,
	maxDistance: number?
)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromOffset(220, 46)
	gui.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = false
	-- Playtest 1: "too many signs, can't read it". Ordinary labels only show up close (45 studs at most); a caller
	-- that asks for more than 100 studs is a waypoint (a POI name, a death pile, a house's delivery post) and keeps it.
	gui.MaxDistance = if maxDistance and maxDistance > 100
		then maxDistance
		else math.min(maxDistance or 35, BuildUtil.LabelRangeCap)
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = color or BuildUtil.Palette.White
	label.TextStrokeTransparency = 0.3
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.Parent = gui
	gui.Parent = adornee
	return gui
end

-- A marked floor area (delivery zone, sell mat, platform edge): matte paint with a small, soft light instead of
-- a glowing Neon slab (playtest 1: "the neon pads look fake"). `lightRange` 0 adds no light.
function BuildUtil.Marker(part: BasePart, lightRange: number?)
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = 0
	part.CastShadow = false
	local range = lightRange or 10
	if range > 0 then
		local light = Instance.new("PointLight")
		light.Color = part.Color
		light.Brightness = 0.5
		light.Range = range
		light.Shadows = false
		light.Parent = part
	end
end

function BuildUtil.PointLight(parent: Instance, color: Color3, brightness: number, range: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Parent = parent
	return light
end

function BuildUtil.Prompt(
	parent: Instance,
	actionText: string,
	objectText: string,
	hold: number?,
	key: Enum.KeyCode?,
	distance: number?
): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = hold or 0
	prompt.KeyboardKeyCode = key or Enum.KeyCode.E
	prompt.MaxActivationDistance = distance or 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

function BuildUtil.SetCollisions(model: Instance, canCollide: boolean)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = canCollide
		end
	end
end

function BuildUtil.FadeAndDestroy(model: Instance, seconds: number)
	task.spawn(function()
		local steps = 8
		for step = 1, steps do
			if not model.Parent then
				return
			end
			for _, descendant in model:GetDescendants() do
				if descendant:IsA("BasePart") then
					descendant.Transparency = math.max(descendant.Transparency, step / steps)
				end
			end
			task.wait(seconds / steps)
		end
		model:Destroy()
	end)
end

return BuildUtil
