--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetRegistry = require(ReplicatedStorage.AssetRegistry)
local Ui = require("./Ui")

local function create(parent: Frame, key: string, title: string, view: Vector3)
	local tile = Ui.Frame(parent, key .. "Preview", UDim2.new(0.5, -4, 1, 0))
	tile.BackgroundTransparency = 0
	tile.BackgroundColor3 = Ui.Color.Panel
	Ui.Trim(tile, 8)
	Ui.Outline(tile, Ui.Color.Edge)

	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.new(1, 0, 1, -28)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Ui.Color.Muted
	viewport.LightColor = Ui.Color.Ink
	viewport.LightDirection = Vector3.new(-1, -2, -1)
	viewport.Parent = tile

	local caption = Ui.Label(tile, title, 28, 13)
	caption.Position = UDim2.new(0, 0, 1, -30)
	caption.TextXAlignment = Enum.TextXAlignment.Center

	local model = AssetRegistry.Clone("Cosmetics", key, 2)
	if not model then
		return
	end
	model.Parent = viewport
	local bounds, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 32
	local distance = math.max(size.X, size.Y, size.Z) * 2.1
	camera.CFrame = CFrame.lookAt(bounds.Position + view.Unit * distance, bounds.Position)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
end

return table.freeze({ Create = create })
