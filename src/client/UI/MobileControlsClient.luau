--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Ui = require("./Ui")
local MobileControlsClient = {}

function MobileControlsClient.Start(screen: Ui.Screen)
	local player = Players.LocalPlayer
	local events = Remotes.Get()
	local throttle = 0
	local panel = Ui.Frame(screen.Gui, "TouchControls", UDim2.new(0.78, 0, 0, 98))
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -12)
	panel.Visible = false
	Ui.Stack(panel)
	local bounds = Instance.new("UISizeConstraint")
	bounds.MaxSize = Vector2.new(460, 98)
	bounds.MinSize = Vector2.new(252, 98)
	bounds.Parent = panel

	local function updateVisibility()
		local active = player:GetAttribute("ExpressRunId") ~= nil
		panel.Visible = active
			and screen.Active() == nil
			and UserInputService.PreferredInput == Enum.PreferredInput.Touch
		if not active then
			throttle = 0
		end
	end

	local function aim(): (Ray?, RaycastResult?)
		local camera = workspace.CurrentCamera
		local character = player.Character
		if not camera or not character then
			return nil, nil
		end
		local center = camera.ViewportSize / 2
		local ray = camera:ViewportPointToRay(center.X, center.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		return ray, workspace:Raycast(ray.Origin, ray.Direction * 450, params)
	end

	local dragging = Ui.Row(panel, "Interact", 44)
	Ui.Split(
		Ui.Button(dragging, "Grab", function()
			local _, hit = aim()
			if hit then
				events.DragAction:FireServer({ action = "Grab", target = hit.Instance })
			end
		end),
		5
	)
	for _, action in { "Drop", "Weld", "Fuel" } do
		Ui.Split(
			Ui.Button(dragging, action, function()
				events.DragAction:FireServer({ action = action })
			end),
			5
		)
	end
	Ui.Split(
		Ui.Button(dragging, "Board kid", function()
			local _, hit = aim()
			local npc = hit and hit.Instance:FindFirstAncestorOfClass("Model")
			if npc then
				events.RescueAction:FireServer({ action = "BoardPassenger", npc = npc })
			end
		end),
		5
	)

	local train = Ui.Row(panel, "Train", 44)
	local function changeThrottle(delta: number)
		throttle = math.clamp(throttle + delta, 0, 1)
		events.TrainControl:FireServer({ action = "Throttle", value = throttle })
	end
	Ui.Split(
		Ui.Button(train, "Brake", function()
			changeThrottle(-0.25)
		end),
		4
	)
	Ui.Split(
		Ui.Button(train, "Throttle", function()
			changeThrottle(0.25)
		end, true),
		4
	)
	Ui.Split(
		Ui.Button(train, "Horn", function()
			events.TrainControl:FireServer({ action = "Horn" })
		end),
		4
	)
	Ui.Split(
		Ui.Button(train, "Fire", function()
			local character = player.Character
			local tool = character and character:FindFirstChildOfClass("Tool")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local ray, hit = aim()
			if not tool or not root or not root:IsA("BasePart") or not ray then
				return
			end
			local id = tool:GetAttribute("WeaponId")
			local handle = tool:FindFirstChild("Handle")
			local origin = if handle and handle:IsA("BasePart") then handle.Position else root.Position
			local direction = (if hit then hit.Position else ray.Origin + ray.Direction * 450) - origin
			if direction.Magnitude > 0.001 then
				events.WeaponFire:FireServer({
					origin = origin,
					direction = direction.Unit,
					weaponId = if type(id) == "string" then id else tool.Name,
				})
			end
		end),
		4
	)

	local reticle = Ui.Label(screen.Gui, "+", 22, 24, Ui.Color.Ice)
	reticle.AnchorPoint = Vector2.new(0.5, 0.5)
	reticle.Position = UDim2.fromScale(0.5, 0.5)
	reticle.Size = UDim2.fromOffset(22, 22)
	reticle.TextXAlignment = Enum.TextXAlignment.Center
	reticle.Visible = false
	local function refresh()
		local viewport = screen.Gui.AbsoluteSize
		local portrait = viewport.Y > viewport.X
		panel.Position = UDim2.new(0.5, 0, 1, if portrait then -61 else -12)
		updateVisibility()
		reticle.Visible = panel.Visible
	end
	player:GetAttributeChangedSignal("ExpressRunId"):Connect(refresh)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	screen.Changed:Connect(refresh)
	screen.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
	refresh()
end

return table.freeze(MobileControlsClient)
