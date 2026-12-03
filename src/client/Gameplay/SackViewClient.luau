--!strict
-- Camera-only copy of the authored Sack. The actual tool stays on the character for everyone else.
local SackView = {}

type Piece = { source: BasePart, display: BasePart, offset: CFrame, size: Vector3 }
local pieces: { Piece } = {}
local currentTool: Tool? = nil
local currentCamera: Camera? = nil
local model: Model? = nil
local restGrip = CFrame.new()

local function clear()
	for _, piece in pieces do
		if piece.source.Parent then
			piece.source.LocalTransparencyModifier = 0
		end
	end
	table.clear(pieces)
	if model then
		model:Destroy()
		model = nil
	end
end

local function build(tool: Tool, camera: Camera)
	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	local container = Instance.new("Model")
	container.Name = "SackView"
	restGrip = tool.Grip
	for _, source in tool:GetDescendants() do
		if source:IsA("BasePart") and source.Archivable and source.Transparency < 1 then
			local display = source:Clone()
			for _, child in display:GetChildren() do
				if
					not child:IsA("SurfaceAppearance")
					and not child:IsA("Decal")
					and not child:IsA("Texture")
				then
					child:Destroy()
				end
			end
			display.Anchored = true
			display.CanCollide = false
			display.CanTouch = false
			display.CanQuery = false
			display.CastShadow = false
			display.LocalTransparencyModifier = 0
			display.Parent = container
			table.insert(pieces, {
				source = source,
				display = display,
				offset = handle.CFrame:ToObjectSpace(source.CFrame),
				size = source.Size,
			})
		end
	end
	if #pieces > 0 then
		model = container
		container.Parent = camera
	else
		container:Destroy()
	end
end

function SackView.Step(tool: Tool?, camera: Camera?)
	if currentTool ~= tool or currentCamera ~= camera then
		clear()
		currentTool, currentCamera = tool, camera
	end
	if not tool or not camera then
		return
	end
	if not model then
		build(tool, camera)
	end
	if not model then
		return
	end
	local viewport = camera.ViewportSize
	local aspect = viewport.X / math.max(viewport.Y, 1)
	local scale = if aspect < 1 then 0.62 else 0.78
	local count = (tool:GetAttribute("SackCount") :: number?) or 0
	local capacity = math.max(1, (tool:GetAttribute("SackCapacity") :: number?) or 10)
	local fill = math.clamp(count / capacity, 0, 1)
	local pose = camera.CFrame
		* CFrame.new(math.clamp(aspect * 0.63, 0.4, 1.16), -1, -2.8)
		* CFrame.Angles(math.rad(-7), math.rad(12), math.rad(8))
		* restGrip:ToObjectSpace(tool.Grip)
	for _, piece in pieces do
		if piece.source.Parent then
			piece.source.LocalTransparencyModifier = 1
		end
		local offset = piece.offset
		piece.display.CFrame = pose * (offset - offset.Position + offset.Position * scale)
		local fullness = if piece.source.Name == "SackBelly"
			then Vector3.new(1 + 0.18 * fill, 1, 1 + 0.1 * fill)
			else Vector3.one
		piece.display.Size = piece.size * scale * fullness
	end
end

return SackView
