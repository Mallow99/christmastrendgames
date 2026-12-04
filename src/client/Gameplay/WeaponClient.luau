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
local PixelStyle = require(script.Parent.Parent.UI.PixelStyle)
local pixelColor = PixelStyle.Color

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
local spyglassLabel: TextLabel? = nil
local restGrips = setmetatable({} :: { [Tool]: CFrame }, { __mode = "k" })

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
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 5
	local label = Instance.new("TextLabel")
	label.Name = "Ammo"
	label.AnchorPoint = Vector2.new(1, 0.5)
	label.Position = UDim2.new(1, -12, 0.5, 0)
	label.Size = UDim2.fromOffset(176, 32)
	label.BackgroundTransparency = 0
	label.BackgroundColor3 = pixelColor.Night
	PixelStyle.Outline(label, pixelColor.Gold)
	label.TextColor3 = pixelColor.Ink
	label.TextStrokeTransparency = 1
	label.TextSize = 18
	label.TextScaled = false
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.Font = Enum.Font.Arcade
	label.Text = ""
	label.Parent = gui
	local function refreshLayout()
		local viewport = gui.AbsoluteSize
		if typeof(viewport) ~= "Vector2" or viewport.X <= 0 then
			local camera = workspace.CurrentCamera
			viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		end
		PixelStyle.Place(label, PixelStyle.Layout(viewport.X, viewport.Y, false).Ammo)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshLayout)
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	refreshLayout()
	ammoLabel = label
	return label
end

local function ensureSpyglassLabel(): TextLabel
	if spyglassLabel and spyglassLabel.Parent then
		return spyglassLabel
	end
	local ammo = ensureAmmoLabel()
	local label = Instance.new("TextLabel")
	label.Name = "SpyglassReadout"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.fromScale(0.5, 0.72)
	label.Size = UDim2.fromOffset(260, 26)
	label.BackgroundTransparency = 0
	label.BackgroundColor3 = pixelColor.Night
	PixelStyle.Outline(label, pixelColor.Ice)
	label.TextColor3 = pixelColor.Ice
	label.TextStrokeTransparency = 1
	label.TextSize = 14
	label.TextScaled = false
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.Font = Enum.Font.Arcade
	label.Text = ""
	label.Visible = false
	label.Parent = ammo.Parent
	spyglassLabel = label
	return label
end

local function updateSpyglass()
	if not zoomCamera then
		if spyglassLabel then
			spyglassLabel.Visible = false
		end
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local label = ensureSpyglassLabel()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = {}
	if localPlayer.Character then
		table.insert(exclude, localPlayer.Character)
	end
	params.FilterDescendantsInstances = exclude
	local camCF = camera.CFrame
	local result = workspace:Raycast(camCF.Position, camCF.LookVector * 600, params)
	if result and result.Instance then
		local dist = math.round((result.Position - camCF.Position).Magnitude)
		local targetName = "TERRAIN"
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		if model and model.Name ~= "" then
			local kind = model:GetAttribute("Kind")
			targetName = if type(kind) == "string" and kind ~= "" then kind else model.Name
		end
		label.Text = string.format("SPYGLASS · %dm · %s", dist, targetName)
	else
		label.Text = "SPYGLASS · >600m · CLEAR"
	end
	label.Visible = true
end

local function updateAmmo()
	local tool = equipped
	local label = ensureAmmoLabel()
	label.Visible = tool ~= nil
		and (tool:GetAttribute("Magazine") ~= nil or type(tool:GetAttribute("Uses")) == "number")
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

function WeaponClient.MuzzleFlash(position: Vector3)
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

local function drawSlashArc(origin: Vector3, unit: Vector3)
	local arc = Instance.new("Part")
	arc.Name = "ExpressSlashArc"
	arc.Anchored = true
	arc.CanCollide = false
	arc.CanQuery = false
	arc.CanTouch = false
	arc.CastShadow = false
	arc.Material = Enum.Material.Neon
	arc.Color = Color3.fromRGB(220, 240, 255)
	arc.Transparency = 0.35
	arc.Size = Vector3.new(3.2, 0.14, 1.4)
	arc.CFrame = CFrame.lookAt(origin + unit * 2.4, origin + unit * 5) * CFrame.Angles(0, 0, math.rad(-22))
	arc.Parent = workspace.CurrentCamera
	task.delay(0.07, function()
		arc.Transparency = 0.7
	end)
	task.delay(0.14, function()
		arc:Destroy()
	end)
end

local function playMeleeSwing(tool: Tool, aimOrigin: Vector3, unit: Vector3)
	local okGrip, currentGrip = pcall(function()
		return tool.Grip
	end)
	if not okGrip or typeof(currentGrip) ~= "CFrame" then
		drawSlashArc(aimOrigin, unit)
		return
	end
	local baseGrip = restGrips[tool] or currentGrip
	restGrips[tool] = baseGrip
	local swingToken = (tool:GetAttribute("SwingToken") :: number? or 0) + 1
	tool:SetAttribute("SwingToken", swingToken)
	local startedAt = os.clock()
	local slashed = false
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		if tool:GetAttribute("SwingToken") ~= swingToken or not tool.Parent then
			conn:Disconnect()
			return
		end
		local alpha = math.clamp((os.clock() - startedAt) / 0.28, 0, 1)
		if alpha >= 0.22 and not slashed then
			slashed = true
			drawSlashArc(aimOrigin, unit)
		end
		local pitch: number
		local roll: number
		if alpha < 0.22 then
			local windup = alpha / 0.22
			pitch, roll = math.rad(18 * windup), math.rad(12 * windup)
		elseif alpha < 0.55 then
			local strike = (alpha - 0.22) / 0.33
			pitch, roll = math.rad(18 - 108 * strike), math.rad(12 - 42 * strike)
		else
			local recovery = (alpha - 0.55) / 0.45
			local ease = 1 - (1 - recovery) ^ 2
			pitch, roll = math.rad(-90 * (1 - ease)), math.rad(-30 * (1 - ease))
		end
		tool.Grip = baseGrip * CFrame.Angles(pitch, 0, roll)
		if alpha >= 1 then
			tool.Grip = baseGrip
			conn:Disconnect()
		end
	end)
end

local function animateGrip(tool: Tool, duration: number, offsetAt: (alpha: number) -> CFrame)
	local okGrip, currentGrip = pcall(function()
		return tool.Grip
	end)
	if not okGrip or typeof(currentGrip) ~= "CFrame" then
		return
	end
	local baseGrip = restGrips[tool] or currentGrip
	restGrips[tool] = baseGrip
	local token = (tool:GetAttribute("SwingToken") :: number? or 0) + 1
	tool:SetAttribute("SwingToken", token)
	local startedAt = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		if tool:GetAttribute("SwingToken") ~= token or not tool.Parent then
			conn:Disconnect()
			return
		end
		local alpha = math.clamp((os.clock() - startedAt) / duration, 0, 1)
		tool.Grip = baseGrip * offsetAt(alpha)
		if alpha >= 1 then
			tool.Grip = baseGrip
			conn:Disconnect()
		end
	end)
end

local function playEquipRaise(tool: Tool)
	animateGrip(tool, 0.16, function(alpha)
		local rem = (1 - alpha) ^ 2
		return CFrame.new(0, -0.32 * rem, 0.14 * rem) * CFrame.Angles(math.rad(-32 * rem), 0, 0)
	end)
end

local function playThrowFlick(tool: Tool)
	animateGrip(tool, 0.22, function(alpha)
		local arc = math.sin(alpha * math.pi)
		return CFrame.new(0, 0.12 * arc, -0.45 * arc) * CFrame.Angles(math.rad(-28 * arc), 0, 0)
	end)
end

function WeaponClient.PlayToss(tool: Tool?)
	if tool and tool:IsA("Tool") then
		playThrowFlick(tool)
	end
end

-- Gun kick: the held weapon snaps up and back, then settles (shotguns kick harder and rack forward again).
local function playGunKick(tool: Tool, strength: number)
	animateGrip(tool, 0.12 + strength * 0.1, function(alpha)
		local k = if alpha < 0.25 then alpha / 0.25 else (1 - (alpha - 0.25) / 0.75) ^ 2
		return CFrame.new(0, 0, 0.35 * strength * k) * CFrame.Angles(math.rad(-14 * strength * k), 0, 0)
	end)
end

-- A brass casing (or red shotgun shell) tossed out to the right of the gun.
local function ejectShell(origin: Vector3, unit: Vector3, shotgun: boolean)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local right = unit:Cross(Vector3.yAxis)
	right = if right.Magnitude > 1e-3 then right.Unit else Vector3.xAxis
	local shell = Instance.new("Part")
	shell.Name = "ExpressShell"
	shell.Anchored = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CastShadow = false
	shell.Material = Enum.Material.Metal
	shell.Color = if shotgun then Color3.fromRGB(196, 32, 44) else Color3.fromRGB(214, 172, 82)
	shell.Size = if shotgun then Vector3.new(0.18, 0.18, 0.4) else Vector3.new(0.1, 0.1, 0.26)
	local start = origin - unit * 1.2 + Vector3.new(0, 0.2, 0)
	shell.CFrame = CFrame.new(start)
	shell.Parent = camera
	local startedAt = os.clock()
	local velocity = right * (6 + rng:NextNumber(0, 3))
		+ Vector3.new(0, 7 + rng:NextNumber(0, 2), 0)
		- unit * 1.5
	local spin = Vector3.new(rng:NextNumber(10, 20), rng:NextNumber(10, 20), 0)
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - startedAt
		if t > 0.7 or not shell.Parent then
			conn:Disconnect()
			shell:Destroy()
			return
		end
		local position = start + velocity * t + Vector3.new(0, -24 * t * t, 0)
		shell.CFrame = CFrame.new(position) * CFrame.Angles(spin.X * t, spin.Y * t, 0)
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
	if spyglassLabel then
		spyglassLabel.Visible = false
	end
end

local function fireOnce(tool: Tool)
	local weaponId = tool:GetAttribute("WeaponId")
	local kind = tool:GetAttribute("Kind")
	local cooldown = tool:GetAttribute("Cooldown")
	if type(weaponId) ~= "string" or type(kind) ~= "string" then
		return
	end
	if kind == "Sack" then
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
		playMeleeSwing(tool, aimOrigin, unit)
	end
	local hit = origin + unit * 4
	if kind == "Hitscan" then
		local range = tool:GetAttribute("Range")
		local reach = if type(range) == "number" then range else 300
		local pellets = tool:GetAttribute("Pellets")
		local spread = tool:GetAttribute("Spread")
		local color = TRACER_COLORS[weaponId] or Color3.fromRGB(255, 240, 200)
		WeaponClient.MuzzleFlash(origin)
		local shotgun = type(pellets) == "number" and pellets > 1
		playGunKick(tool, if shotgun then 1.6 elseif weaponId == "TinselGatling" then 0.4 else 1)
		ejectShell(origin, unit, shotgun)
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
	elseif kind == "Throwable" then
		playThrowFlick(tool)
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

local function playReload(tool: Tool)
	if tool:GetAttribute("Reloading") ~= true then
		return
	end
	local endsAt = tool:GetAttribute("ReloadEndsAt")
	local remaining = if type(endsAt) == "number" then endsAt - workspace:GetServerTimeNow() else 0.45
	if remaining <= 0.04 then
		return
	end
	local shotgun = tool:GetAttribute("WeaponId") == "IcicleShotgun"
	animateGrip(tool, remaining, function(progress)
		local dip = math.sin(math.pi * progress)
		if shotgun then
			local pump = math.sin(math.pi * math.clamp((progress - 0.45) / 0.45, 0, 1))
			return CFrame.new(0, -0.25 * dip, 0.48 * pump)
				* CFrame.Angles(math.rad(-34 * dip + 15 * pump), 0, -0.4 * dip)
		end
		local eased = progress * progress * (3 - 2 * progress)
		return CFrame.Angles(math.rad(-28 * dip), 0, 2 * math.pi * eased)
	end)
end

local function bindTool(tool: Tool)
	if not tool:GetAttribute("ExpressWeapon") then
		return
	end
	tool.Equipped:Connect(function()
		equipped = tool
		if tool:GetAttribute("Reloading") == true then
			playReload(tool)
		else
			playEquipRaise(tool)
		end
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
	tool.AttributeChanged:Connect(function(attrName)
		if equipped == tool then
			if attrName == "Reloading" then
				playReload(tool)
			end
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
				updateSpyglass()
			end
		elseif spyglassLabel then
			spyglassLabel.Visible = false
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
		if ammoLabel then
			local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
			local main = playerGui and playerGui:FindFirstChild("NorthPoleExpress")
			local modal = main and main:FindFirstChild("ModalLayer")
			ammoLabel.Visible = ammoLabel.Text ~= ""
				and ClientRun.GetRunId() ~= nil
				and not (main and main:GetAttribute("CompactSubtitle") == true)
				and not (modal and modal:IsA("GuiObject") and modal.Visible)
		end
		local tool = equipped
		if triggerHeld and tool and tool.Parent == localPlayer.Character and isAutomatic(tool) then
			fireOnce(tool)
		end
	end)
end

return WeaponClient
