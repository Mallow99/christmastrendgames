--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Ui = require("./Ui")
local DragClient = require(script.Parent.Parent.Gameplay.DragClient)
local MobileControlsClient = {}

function MobileControlsClient.Start(screen: Ui.Screen)
	local player = Players.LocalPlayer
	local events = Remotes.Get()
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

	local function isSackEquipped(): boolean
		local character = player.Character
		local tool = character and character:FindFirstChildOfClass("Tool")
		return tool ~= nil and tool:GetAttribute("WeaponId") == "Sack"
	end

	local dragging = Ui.Row(panel, "Interact", 44)
	local grab = Ui.Button(dragging, "Grab", function()
		local held = DragClient.GetHeld()
		if held then
			events.DragAction:FireServer({ action = "Store", target = held })
			return
		end
		local _, hit = aim()
		if hit then
			events.DragAction:FireServer({
				action = if isSackEquipped() then "Store" else "Grab",
				target = hit.Instance,
			})
		end
	end)
	Ui.Split(grab, 5)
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
	Ui.Split(
		Ui.Button(train, "Brake", function()
			events.TrainControl:FireServer({ action = "Throttle", value = "DOWN" })
		end),
		4
	)
	Ui.Split(
		Ui.Button(train, "Throttle", function()
			events.TrainControl:FireServer({ action = "Throttle", value = "UP" })
		end, true),
		4
	)
	Ui.Split(
		Ui.Button(train, "Horn", function()
			events.TrainControl:FireServer({ action = "Horn" })
		end),
		4
	)
	local fire = Ui.Button(train, "Fire", function()
		if isSackEquipped() then
			events.DragAction:FireServer({ action = "Unstore" })
			return
		end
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
	end)
	Ui.Split(fire, 4)

	local reticle = Ui.Frame(screen.Gui, "PixelReticle", UDim2.fromOffset(14, 14))
	for _, vertical in { false, true } do
		local shadow = Ui.Frame(
			reticle,
			"ReticleShadow",
			if vertical then UDim2.fromOffset(4, 14) else UDim2.fromOffset(14, 4)
		)
		shadow.Position = if vertical then UDim2.fromOffset(5, 0) else UDim2.fromOffset(0, 5)
		shadow.BackgroundColor3 = Ui.Color.Shadow
		shadow.BackgroundTransparency = 0
	end
	for _, vertical in { false, true } do
		local line = Ui.Frame(
			reticle,
			"ReticlePixel",
			if vertical then UDim2.fromOffset(2, 12) else UDim2.fromOffset(12, 2)
		)
		line.Position = if vertical then UDim2.fromOffset(6, 1) else UDim2.fromOffset(1, 6)
		line.BackgroundColor3 = Ui.Color.Ice
		line.BackgroundTransparency = 0
	end
	reticle.AnchorPoint = Vector2.new(0.5, 0.5)
	reticle.Position = UDim2.fromScale(0.5, 0.5)
	reticle.Size = UDim2.fromOffset(14, 14)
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
	RunService.Heartbeat:Connect(function()
		if panel.Visible then
			local sack = isSackEquipped()
			grab.Text = if sack or DragClient.GetHeld() then "Pack" else "Grab"
			fire.Text = if sack then "Unpack" else "Fire"
		end
	end)
	refresh()
end

return table.freeze(MobileControlsClient)
