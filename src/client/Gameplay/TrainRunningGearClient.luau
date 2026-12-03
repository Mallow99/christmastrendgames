--!strict
-- Animate only the visible running gear. Keep the server's welded parts in the train assembly.
local RunningGear = {}
local MAX_DISTANCE = 140

type Axle = { center: Vector3, radius: number }
type Piece = {
	source: BasePart,
	visual: BasePart,
	transparencyModifier: number,
	axle: Axle?,
	crankRadius: number?,
}
type CarGear = { root: BasePart, pieces: { Piece } }

local activeTrain: Instance? = nil
local activeCamera: Camera? = nil
local visuals: Folder? = nil
local gears: { CarGear } = {}
local added: RBXScriptConnection? = nil
local dirty = false
local examined = false
local travel = 0
local clock = 0

local function clearVisuals()
	for _, gear in gears do
		for _, piece in gear.pieces do
			if piece.source.Parent then
				piece.source.LocalTransparencyModifier = piece.transparencyModifier
			end
		end
	end
	table.clear(gears)
	if visuals then
		visuals:Destroy()
		visuals = nil
	end
end

local function meshName(name: string): string
	return (string.gsub(string.lower(name), "[%W%d_]", ""))
end

local function nearestAxle(axles: { Axle }, position: Vector3): Axle?
	local closest: Axle? = nil
	local distance = 3
	for _, axle in axles do
		local gap = (axle.center - position).Magnitude
		if gap < distance then
			distance = gap
			closest = axle
		end
	end
	return closest
end

local function clonePiece(part: BasePart, parent: Instance): BasePart?
	if not part.Archivable then
		return nil
	end
	local clone = part:Clone()
	clone:ClearAllChildren()
	clone.Anchored = true
	clone.CanCollide = false
	clone.CanTouch = false
	clone.CanQuery = false
	clone.CastShadow = false
	clone.LocalTransparencyModifier = 1
	clone.Parent = parent
	return clone
end

local function rebuild(train: Instance, camera: Camera)
	clearVisuals()
	dirty = false
	examined = true
	local container = Instance.new("Folder")
	container.Name = "TrainRunningGear"
	container.Parent = camera
	visuals = container
	for _, car in train:GetChildren() do
		if not car:IsA("Model") or not car.PrimaryPart then
			continue
		end
		local root = car.PrimaryPart
		local mesh = car:FindFirstChild("MeshBody")
		local parts: { Instance } = if mesh then mesh:GetDescendants() else car:GetChildren()
		local axles: { Axle } = {}
		local drivers: { Axle } = {}
		for _, part in parts do
			if not part:IsA("BasePart") or part.Transparency >= 1 then
				continue
			end
			local name = meshName(part.Name)
			if name == "wheel" or name == "drivertire" or name == "ponywheeltire" then
				local radius = math.max(part.Size.X, part.Size.Y, part.Size.Z) / 2
				local axle = { center = root.CFrame:PointToObjectSpace(part.Position), radius = radius }
				table.insert(axles, axle)
				if name ~= "ponywheeltire" then
					table.insert(drivers, axle)
				end
			end
		end
		local pieces: { Piece } = {}
		for _, part in parts do
			if not part:IsA("BasePart") or part.Transparency >= 1 or part.CanCollide then
				continue
			end
			local name = meshName(part.Name)
			local at = root.CFrame:PointToObjectSpace(part.Position)
			local axle: Axle? = nil
			local crankRadius: number? = nil
			if name == "wheelhub" or name == "driverspoke" or name == "ponywheelspoke" then
				axle = nearestAxle(axles, at)
			elseif name == "couplingrod" then
				for _, driver in drivers do
					if math.sign(driver.center.X) == math.sign(at.X) then
						crankRadius = driver.radius
						break
					end
				end
			end
			if axle or crankRadius then
				local clone = clonePiece(part, container)
				if clone then
					table.insert(pieces, {
						source = part,
						visual = clone,
						transparencyModifier = part.LocalTransparencyModifier,
						axle = axle,
						crankRadius = crankRadius,
					})
				end
			end
		end
		if #pieces > 0 then
			table.insert(gears, { root = root, pieces = pieces })
		end
	end
end

function RunningGear.Step(folder: Folder?, dt: number)
	local train = if folder and folder:GetAttribute("VehicleKind") == "Train"
		then folder:FindFirstChild("Train")
		else nil
	local camera = workspace.CurrentCamera
	if train ~= activeTrain or camera ~= activeCamera then
		clearVisuals()
		if added then
			added:Disconnect()
			added = nil
		end
		activeTrain, activeCamera = train, camera
		travel, clock = 0, 0
		dirty, examined = true, false
		if train then
			added = train.DescendantAdded:Connect(function()
				dirty = true
			end)
		end
	end
	if not train or not folder or not camera then
		return
	end
	local speed = folder:GetAttribute("TrainSpeed")
	travel += (if type(speed) == "number" then speed else 0) * dt
	clock += dt
	if dirty and (not examined or clock >= 0.3) then
		rebuild(train, camera)
		clock = 0
	end
	for _, gear in gears do
		local root = gear.root
		local near = root.Parent ~= nil and (root.Position - camera.CFrame.Position).Magnitude <= MAX_DISTANCE
		for _, piece in gear.pieces do
			local source = piece.source
			local visible = near and source.Parent ~= nil
			if source.Parent then
				source.LocalTransparencyModifier = if visible then 1 else piece.transparencyModifier
			end
			piece.visual.LocalTransparencyModifier = if visible then piece.transparencyModifier else 1
			if not visible then
				continue
			end
			local axle = piece.axle
			if axle then
				local pivot = root.CFrame * CFrame.new(axle.center)
				piece.visual.CFrame = pivot
					* CFrame.Angles(-travel / math.max(0.2, axle.radius), 0, 0)
					* pivot:ToObjectSpace(source.CFrame)
			elseif piece.crankRadius then
				local angle = -travel / math.max(0.2, piece.crankRadius)
				piece.visual.CFrame = source.CFrame
					+ root.CFrame:VectorToWorldSpace(
						Vector3.new(0, 1 - math.cos(angle), -math.sin(angle)) * 0.5
					)
			end
		end
	end
end

return RunningGear
