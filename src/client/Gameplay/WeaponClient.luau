--!strict
-- Client side of the weapons: reads Express weapon Tools, sends `WeaponFire {origin, direction, weaponId}`,
-- and draws local feedback (muzzle flash, tracer, recoil, ammo readout). Holding the button keeps firing
-- automatic weapons. The server re-validates everything and resolves hits.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Arsenal = require(ReplicatedStorage.Contracts.ArsenalConfig)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ClientRun = require(script.Parent.ClientRun)

local WeaponClient = {}

local localPlayer = Players.LocalPlayer
local mouse = localPlayer:GetMouse()
local started = false
local fireRemote: RemoteEvent? = nil
local triggerHeld = false
local equipped: Tool? = nil
local nextFire = 0
local zoomFrom: number? = nil
local zoomCamera: Camera? = nil
local recoil = 0
local ammoLabel: TextLabel? = nil

-- Hooks so the juice module can add recoil/camera kick without a require cycle.
WeaponClient.OnFired = nil :: ((weaponId: string, kind: string, origin: Vector3, hit: Vector3) -> ())?

local rng = Random.new()

local TRACER_COLORS: { [string]: Color3 } = {
	CandyCaneRifle = Color3.fromRGB(255, 80, 90),
	IcicleShotgun = Color3.fromRGB(170, 225, 255),
	FrostbiteCarbine = Color3.fromRGB(156, 229, 255),
	FurnaceFlamer = Color3.fromRGB(255, 135, 62),
	SnowballTurret = Color3.fromRGB(230, 240, 255),
}

local function ensureAmmoLabel(): TextLabel
	if ammoLabel and ammoLabel.Parent then
		return ammoLabel
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "ExpressAmmo"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	local label = Instance.new("TextLabel")
	label.Name = "Ammo"
	label.AnchorPoint = Vector2.new(1, 1)
	label.Position = UDim2.new(1, -24, 1, -96)
	label.Size = UDim2.fromOffset(220, 44)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.Font = Enum.Font.FredokaOne
	label.Text = ""
	label.Parent = gui
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	ammoLabel = label
	return label
end

local function updateAmmo()
	local tool = equipped
	local label = ensureAmmoLabel()
	if not tool or tool:GetAttribute("Magazine") == nil then
		local uses = if tool then tool:GetAttribute("Uses") else nil
		label.Text = if type(uses) == "number" then `x{uses}` else ""
		return
	end
	if tool:GetAttribute("Reloading") then
		label.Text = "RELOADING…"
		return
	end
	label.Text = `{tool:GetAttribute("Ammo") or 0} / {tool:GetAttribute("Reserve") or 0}`
end

local function muzzlePosition(tool: Tool): Vector3
	local handle = tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle")
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	local character = localPlayer.Character
	local head = character and character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position
	end
	return workspace.CurrentCamera.CFrame.Position
end

local function aimPoint(): Vector3
	local character = localPlayer.Character
	mouse.TargetFilter = character
	if UserInputService.MouseEnabled or UserInputService.TouchEnabled then
		return mouse.Hit.Position
	end
	local camera = workspace.CurrentCamera
	return camera.CFrame.Position + camera.CFrame.LookVector * 200
end

function WeaponClient.DrawTracer(from: Vector3, to: Vector3, color: Color3, thickness: number?)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local beam = Instance.new("Part")
	beam.Name = "ExpressTracer"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = color
	local width = thickness or 0.12
	beam.Size = Vector3.new(width, width, length)
	beam.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -length / 2)
	beam.Parent = workspace.CurrentCamera
	task.delay(0.06, function()
		beam.Transparency = 0.5
	end)
	task.delay(0.12, function()
		beam:Destroy()
	end)
end

local function muzzleFlash(position: Vector3)
	local flash = Instance.new("Part")
	flash.Name = "ExpressMuzzleFlash"
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 220, 140)
	flash.Size = Vector3.new(0.8, 0.8, 0.8)
	flash.CFrame = CFrame.new(position)
	local light = Instance.new("PointLight")
	light.Color = flash.Color
	light.Brightness = 4
	light.Range = 10
	light.Parent = flash
	flash.Parent = workspace.CurrentCamera
	task.delay(0.05, function()
		flash:Destroy()
	end)
end

local function localTracerEnd(origin: Vector3, direction: Vector3, range: number): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { workspace.CurrentCamera }
	if localPlayer.Character then
		table.insert(exclude, localPlayer.Character)
	end
	local train = ClientRun.GetChild("Train")
	if train then
		table.insert(exclude, train)
	end
	local npcs = ClientRun.GetChild("Passengers")
	if npcs then
		table.insert(exclude, npcs)
	end
	params.FilterDescendantsInstances = exclude
	local result = workspace:Raycast(origin, direction * range, params)
	return if result then result.Position else origin + direction * range
end

local function clearZoom()
	if zoomCamera and zoomFrom then
		zoomCamera.FieldOfView = zoomFrom
	end
	zoomCamera, zoomFrom = nil, nil
end

local function fireOnce(tool: Tool)
	local weaponId = tool:GetAttribute("WeaponId")
	local kind = tool:GetAttribute("Kind")
	local cooldown = tool:GetAttribute("Cooldown")
	if type(weaponId) ~= "string" or type(kind) ~= "string" then
		return
	end
	local now = os.clock()
	if now < nextFire or ClientRun.IsDowned() then
		return
	end
	if tool:GetAttribute("Magazine") ~= nil then
		if tool:GetAttribute("Reloading") or ((tool:GetAttribute("Ammo") :: number?) or 0) <= 0 then
			return
		end
	end
	nextFire = now + (if type(cooldown) == "number" then cooldown else 0.3)
	if weaponId == "Spyglass" then
		if zoomCamera then
			clearZoom()
		elseif workspace.CurrentCamera then
			local camera = workspace.CurrentCamera
			zoomCamera = camera
			zoomFrom = camera.FieldOfView
			camera.FieldOfView = Arsenal.SpyglassFieldOfView
		end
		return
	end
	if weaponId == "TinselGatling" then
		recoil = math.min(recoil + 2, 5)
	end
	local origin = muzzlePosition(tool)
	local character = localPlayer.Character
	local head = character and character:FindFirstChild("Head")
	local aimOrigin = if Arsenal.ById[weaponId]
			and head
			and head:IsA("BasePart")
		then head.Position
		else origin
	local target = aimPoint()
	local direction = target - aimOrigin
	if direction.Magnitude < 0.05 then
		direction = workspace.CurrentCamera.CFrame.LookVector
	end
	local unit = direction.Unit
	local remote = fireRemote
	if remote then
		remote:FireServer({ origin = aimOrigin, direction = unit, weaponId = weaponId })
	end
	if kind == "Melee" then
		-- The default Animate script plays its built-in sword slash (R6 and R15) when a "toolanim" value appears
		-- in the equipped tool; it removes the value itself. Our own character's animation replicates.
		local cue = Instance.new("StringValue")
		cue.Name = "toolanim"
		cue.Value = "Slash"
		cue.Parent = tool
	end
	local hit = origin + unit * 4
	if kind == "Hitscan" then
		local range = tool:GetAttribute("Range")
		local reach = if type(range) == "number" then range else 300
		local pellets = tool:GetAttribute("Pellets")
		local spread = tool:GetAttribute("Spread")
		local color = TRACER_COLORS[weaponId] or Color3.fromRGB(255, 240, 200)
		muzzleFlash(origin)
		hit = localTracerEnd(aimOrigin, unit, reach)
		if type(pellets) == "number" and pellets > 1 then
			-- Presentation only: the server rolls its own spread for the real pellets.
			local angle = math.rad(if type(spread) == "number" then spread else 5)
			local aim = CFrame.lookAt(Vector3.zero, unit)
			for _ = 1, pellets do
				local dir = (aim * CFrame.Angles(
					rng:NextNumber(-angle, angle),
					rng:NextNumber(-angle, angle),
					0
				)).LookVector
				WeaponClient.DrawTracer(origin, localTracerEnd(origin, dir, reach), color, 0.08)
			end
		else
			WeaponClient.DrawTracer(origin, hit, color)
		end
	end
	local onFired = WeaponClient.OnFired
	if onFired then
		onFired(weaponId, kind, origin, hit)
	end
end

local function isAutomatic(tool: Tool): boolean
	local cooldown = tool:GetAttribute("Cooldown")
	return tool:GetAttribute("Kind") == "Hitscan" and type(cooldown) == "number" and cooldown <= 0.3
end

local function bindTool(tool: Tool)
	if not tool:GetAttribute("ExpressWeapon") then
		return
	end
	tool.Equipped:Connect(function()
		equipped = tool
		updateAmmo()
	end)
	tool.Unequipped:Connect(function()
		if equipped == tool then
			equipped = nil
			clearZoom()
		end
		triggerHeld = false
		updateAmmo()
	end)
	tool.Activated:Connect(function()
		triggerHeld = true
		fireOnce(tool)
	end)
	tool.Deactivated:Connect(function()
		triggerHeld = false
	end)
	tool.AttributeChanged:Connect(function()
		if equipped == tool then
			updateAmmo()
		end
	end)
end

local function watchContainer(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("Tool") then
			bindTool(child)
		end
	end
	container.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and not child:GetAttribute("_ExpressBound") then
			child:SetAttribute("_ExpressBound", true)
			bindTool(child)
		end
	end)
end

function WeaponClient.Start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		fireRemote = ClientRun.GetRemote("WeaponFire")
	end)
	local backpack = localPlayer:WaitForChild("Backpack")
	-- Tools arrive in the Backpack; mark them so the character's ChildAdded does not double-bind.
	for _, child in backpack:GetChildren() do
		if child:IsA("Tool") then
			child:SetAttribute("_ExpressBound", true)
		end
	end
	watchContainer(backpack)
	localPlayer.CharacterAdded:Connect(function()
		clearZoom()
		equipped = nil
		triggerHeld = false
		task.defer(function()
			local newBackpack = localPlayer:FindFirstChildOfClass("Backpack")
			if newBackpack and newBackpack ~= backpack then
				backpack = newBackpack
				watchContainer(newBackpack)
			end
			updateAmmo()
		end)
	end)
	RunService:BindToRenderStep("ExpressGearCamera", Enum.RenderPriority.Last.Value + 1, function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		if zoomCamera then
			if
				zoomCamera ~= camera
				or not equipped
				or equipped.Parent ~= localPlayer.Character
				or not ClientRun.GetRunId()
				or ClientRun.IsDowned()
			then
				clearZoom()
			else
				camera.FieldOfView = Arsenal.SpyglassFieldOfView
			end
		end
		if recoil > 0.01 then
			camera.CFrame *= CFrame.Angles(math.rad(recoil), 0, 0)
			recoil *= math.max(0, 1 - dt * 14)
		end
		local lantern = equipped ~= nil
			and equipped.Parent == localPlayer.Character
			and equipped:GetAttribute("WeaponId") == "WarmthLantern"
			and ClientRun.GetRunId() ~= nil
		if lantern then
			local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
			if atmosphere then
				atmosphere.Density = math.min(atmosphere.Density, 0.37)
			end
		end
	end)
	RunService.RenderStepped:Connect(function()
		local tool = equipped
		if triggerHeld and tool and tool.Parent == localPlayer.Character and isAutomatic(tool) then
			fireOnce(tool)
		end
	end)
end

return WeaponClient
