--!strict
-- Presentation for the North Pole Express: per-run lighting (twilight -> blizzard night), falling snow, the
-- train's camera rattle, procedural NPC animation, the ExpressFx channel (tracers, explosions, telegraphs,
-- toasts, hit markers, damage flashes), a boss health bar, and a spectator camera that follows the train while
-- the local player waits to respawn. Nothing here is authoritative.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ClientRun = require(script.Parent.ClientRun)
local PixelStyle = require(script.Parent.Parent.UI.PixelStyle)
local pixelColor = PixelStyle.Color
local NpcAnimator = require(script.Parent.NpcAnimator)

local BiomeLighting = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("BiomeLighting"))
local ParticleBudget = require(ReplicatedStorage:WaitForChild("Utils"):WaitForChild("ParticleBudget"))
local GaugeDial = require(ReplicatedStorage:WaitForChild("Utils"):WaitForChild("GaugeDial"))
local RunningGear = require(script.Parent.TrainRunningGearClient)
local WeaponClient = require(script.Parent.WeaponClient)

local AssetIds: { Sounds: { [string]: number } } = { Sounds = {} }
do
	local contracts = ReplicatedStorage:FindFirstChild("Contracts")
	local assetMod = contracts and contracts:FindFirstChild("AssetIds")
	if assetMod and assetMod:IsA("ModuleScript") then
		local ok, loaded = pcall(require, assetMod)
		if ok and type(loaded) == "table" and type(loaded.Sounds) == "table" then
			AssetIds = loaded
		end
	end
end

local function playSound(id: number?, volume: number?, pitch: number?, duration: number?)
	if type(id) ~= "number" or id <= 0 then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	pcall(function()
		local sound = Instance.new("Sound")
		sound.SoundId = `rbxassetid://{id}`
		sound.Volume = volume or 0.5
		sound.PlaybackSpeed = pitch or 1
		sound.Parent = camera
		sound:Play()
		Debris:AddItem(sound, duration or 3.5)
	end)
end

local TrainEffectsClient = {}

local localPlayer = Players.LocalPlayer
local started = false

-- Hooks for the juice module (camera recoil, damage vignette, extra screen effects).
TrainEffectsClient.FxHandlers = {} :: { [string]: (payload: { [string]: any }) -> () }

local TONE_COLORS: { [string]: Color3 } = {
	Info = pixelColor.Ink,
	Good = pixelColor.Ice,
	Warning = pixelColor.Gold,
	Danger = pixelColor.Red,
	Tip = pixelColor.Ice,
}

local gui: ScreenGui? = nil
local toastHolder: Frame? = nil
local bossFrame: Frame? = nil
local bossFill: Frame? = nil
local bossLabel: TextLabel? = nil
local flashFrame: Frame? = nil
local hitmarker: TextLabel? = nil
local snowPart: BasePart? = nil
local snowEmitter: ParticleEmitter? = nil
local flakeEmitter: ParticleEmitter? = nil
local savedLighting: { [string]: any }? = nil
local atmosphere: Atmosphere? = nil

local function makeGui(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "ExpressEffects"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.DisplayOrder = 15

	local flash = Instance.new("Frame")
	flash.Name = "DamageFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(200, 20, 20)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Parent = screen
	flashFrame = flash

	local holder = Instance.new("Frame")
	holder.Name = "Toasts"
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 84)
	holder.Size = UDim2.new(0.48, 0, 0, 200)
	holder.BackgroundTransparency = 1
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = holder
	holder.Parent = screen
	toastHolder = holder

	local boss = Instance.new("Frame")
	boss.Name = "BossBar"
	boss.AnchorPoint = Vector2.new(0.5, 0)
	boss.Position = UDim2.new(0.5, 0, 0, 18)
	boss.Size = UDim2.new(0.46, 0, 0, 22)
	boss.BackgroundColor3 = pixelColor.Night
	boss.BorderSizePixel = 0
	boss.Visible = false
	PixelStyle.Outline(boss, pixelColor.Edge)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = pixelColor.Red
	fill.BorderSizePixel = 0
	-- Flat boss fill is bounded by the track border.
	fill.Parent = boss
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = pixelColor.Ink
	label.TextStrokeTransparency = 1
	label.Font = Enum.Font.Arcade
	label.TextScaled = true
	label.Parent = boss
	boss.Parent = screen
	bossFrame, bossFill, bossLabel = boss, fill, label

	local marker = Instance.new("TextLabel")
	marker.Name = "Hitmarker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Position = UDim2.fromScale(0.5, 0.5)
	marker.Size = UDim2.fromOffset(40, 40)
	marker.BackgroundTransparency = 1
	marker.Text = "x"
	marker.TextColor3 = Color3.new(1, 1, 1)
	marker.TextTransparency = 1
	marker.TextScaled = true
	marker.Font = Enum.Font.Arcade
	marker.Parent = screen
	hitmarker = marker

	screen.Parent = localPlayer:WaitForChild("PlayerGui")
	gui = screen
	return screen
end

function TrainEffectsClient.Toast(text: string, tone: string?)
	makeGui()
	local holder = toastHolder
	if not holder then
		return
	end
	local count = 0
	for _, child in holder:GetChildren() do
		if child:IsA("TextLabel") then
			count += 1
		end
	end
	if count >= 2 then
		for _, child in holder:GetChildren() do
			if child:IsA("TextLabel") then
				child:Destroy()
				break
			end
		end
	end
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -4, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundColor3 = pixelColor.Night
	label.BackgroundTransparency = 0
	label.TextColor3 = TONE_COLORS[tone or "Info"] or TONE_COLORS.Info
	label.TextStrokeTransparency = 1
	label.Font = Enum.Font.Code
	label.TextWrapped = true
	label.TextScaled = false
	label.TextSize = 14
	label.Text = text
	label.LayoutOrder = math.floor(os.clock() * 100)
	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(0, 30)
	sizeConstraint.MaxSize = Vector2.new(999, 64)
	sizeConstraint.Parent = label
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = label
	PixelStyle.Outline(label, pixelColor.Edge)
	label.Parent = holder
	task.delay(3.6, function()
		label:Destroy()
	end)
end

local function effectPart(name: string, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.CFrame = cf
	if shape then
		part.Shape = shape
	end
	part.Parent = workspace.CurrentCamera
	return part
end

local function burst(position: Vector3, color: Color3, size: number, duration: number)
	local ball =
		effectPart("ExpressBurst", Vector3.one * size * 0.3, CFrame.new(position), color, Enum.PartType.Ball)
	ball.Transparency = 0.2
	TweenService:Create(ball, TweenInfo.new(duration, Enum.EasingStyle.Quad), {
		Size = Vector3.one * size,
		Transparency = 1,
	}):Play()
	Debris:AddItem(ball, duration + 0.1)
end

local function animateHeal(origin: Vector3, userId: number, cocoa: boolean)
	local player = Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	local head = character and character:FindFirstChild("Head")
	local camera = workspace.CurrentCamera
	if
		not head
		or not head:IsA("BasePart")
		or not camera
		or (head.Position - camera.CFrame.Position).Magnitude > 70
	then
		return
	end
	local facing = if player == localPlayer then camera.CFrame else head.CFrame
	local target = CFrame.new(head.Position)
		* facing.Rotation
		* CFrame.new(0.32, if cocoa then -0.43 else -0.85, -0.8)
	local from = if (origin - target.Position).Magnitude < 4 then origin else target.Position - Vector3.yAxis
	local color = if cocoa then Color3.fromRGB(194, 108, 66) else Color3.fromRGB(245, 240, 224)
	local shape = if cocoa then Enum.PartType.Cylinder else Enum.PartType.Block
	local size = if cocoa then Vector3.new(0.55, 0.45, 0.45) else Vector3.new(0.7, 0.23, 0.55)
	local prop = effectPart("HealUse", size, CFrame.new(from), color, shape)
	prop.Material = Enum.Material.SmoothPlastic
	local pose = if cocoa
		then target * CFrame.Angles(0, 0, math.rad(68))
		else target * CFrame.Angles(0, 0, -0.35)
	TweenService
		:Create(prop, TweenInfo.new(0.32, Enum.EasingStyle.Quad), { CFrame = pose, Transparency = 0.05 })
		:Play()
	task.delay(0.34, function()
		if prop.Parent then
			TweenService:Create(prop, TweenInfo.new(0.17), { Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(prop, 0.53)
end

local function telegraph(
	position: Vector3,
	radius: number,
	duration: number,
	color: Color3,
	anchor: BasePart?,
	offset: Vector3?
)
	local where = if anchor and offset then anchor.CFrame:PointToWorldSpace(offset) else position
	local ring = effectPart(
		"ExpressTelegraph",
		Vector3.new(0.2, radius * 2, radius * 2),
		CFrame.new(where.X, where.Y + 0.15, where.Z) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		Enum.PartType.Cylinder
	)
	if anchor and offset then
		-- Ride along with the moving car so the warning stays under the target's feet.
		ring.Anchored = false
		ring.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = anchor
		weld.Part1 = ring
		weld.Parent = ring
	end
	ring.Transparency = 0.55
	TweenService:Create(ring, TweenInfo.new(duration), { Transparency = 0.15 }):Play()
	Debris:AddItem(ring, duration)
end
TrainEffectsClient.Telegraph = telegraph
TrainEffectsClient.Burst = burst

local activePopups: { Part } = {}
local MAX_POPUPS = 12

local function popupText(position: Vector3, text: string, color: Color3)
	while #activePopups >= MAX_POPUPS do
		local oldest = table.remove(activePopups, 1)
		if oldest and oldest.Parent then
			oldest:Destroy()
		end
	end
	local anchor = effectPart("ExpressPopup", Vector3.one * 0.2, CFrame.new(position), color)
	anchor.Transparency = 1
	table.insert(activePopups, anchor)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(200, 40)
	billboard.AlwaysOnTop = true
	billboard.StudsOffset = Vector3.new(0, 2, 0)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.TextScaled = true
	label.Font = Enum.Font.Arcade
	label.Text = text
	label.Parent = billboard
	billboard.Parent = anchor
	TweenService:Create(
		anchor,
		TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = CFrame.new(position + Vector3.new(0, 3.6, 0)) }
	):Play()
	TweenService:Create(label, TweenInfo.new(0.85), { TextTransparency = 1, TextStrokeTransparency = 1 })
		:Play()
	Debris:AddItem(anchor, 0.9)
	anchor.Destroying:Once(function()
		local idx = table.find(activePopups, anchor)
		if idx then
			table.remove(activePopups, idx)
		end
	end)
end

local function flashScreen(color: Color3, strength: number)
	makeGui()
	local frame = flashFrame
	if not frame then
		return
	end
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 1 - strength
	TweenService:Create(frame, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
end

local function showHitmarker(killed: boolean, crit: boolean?)
	makeGui()
	local marker = hitmarker
	if not marker then
		return
	end
	marker.TextColor3 = if killed
		then Color3.fromRGB(255, 90, 90)
		elseif crit then Color3.fromRGB(255, 220, 75)
		else Color3.new(1, 1, 1)
	marker.TextTransparency = 0
	TweenService:Create(marker, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
end

local function asVector(value: any): Vector3?
	return if typeof(value) == "Vector3" then value else nil
end

-- /help (server DebugCommands): one chat system message per topic, commands in gold. Falls back to the Output window
-- when the experience runs the legacy chat.
local function escapeRich(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

local function showDevHelp(sections: { any })
	local channel: any = nil
	local ok, textChat = pcall(function()
		return game:GetService("TextChatService")
	end)
	if ok and textChat then
		local channels = textChat:FindFirstChild("TextChannels")
		channel = channels and (channels:FindFirstChild("RBXSystem") or channels:FindFirstChild("RBXGeneral"))
	end
	for _, section in sections do
		if type(section) == "table" and type(section.title) == "string" and type(section.rows) == "table" then
			local lines = { `<b>{escapeRich(section.title)}</b>` }
			local plain = { section.title }
			for _, row in section.rows do
				if type(row) == "table" and type(row[1]) == "string" then
					local text = if type(row[2]) == "string" then row[2] else ""
					table.insert(
						lines,
						`<font color="#FFD54A">{escapeRich(row[1])}</font>  {escapeRich(text)}`
					)
					table.insert(plain, `  {row[1]}  -  {text}`)
				end
			end
			if channel then
				channel:DisplaySystemMessage(table.concat(lines, "\n"))
			else
				print(table.concat(plain, "\n"))
			end
		end
	end
end

local function onFx(payload: any)
	if type(payload) ~= "table" or type(payload.kind) ~= "string" then
		return
	end
	local kind = payload.kind
	local position = asVector(payload.position)
	if kind == "Toast" and type(payload.text) == "string" then
		TrainEffectsClient.Toast(payload.text, if type(payload.tone) == "string" then payload.tone else nil)
	elseif kind == "DevHelp" and type(payload.sections) == "table" then
		showDevHelp(payload.sections)
	elseif kind == "Tracer" then
		local from, to = asVector(payload.from), asVector(payload.to)
		if from and to then
			local isSnow = payload.weaponId == "SnowballTurret"
			WeaponClient.DrawTracer(
				from,
				to,
				if isSnow
					then Color3.fromRGB(235, 245, 255)
					elseif payload.weaponId == "Musket" then Color3.fromRGB(255, 160, 60)
					else Color3.fromRGB(255, 90, 90),
				if isSnow then 0.45 else 0.12
			)
			if isSnow then
				burst(to, Color3.fromRGB(240, 248, 255), 2.5, 0.25)
			end
		end
	elseif kind == "Shots" then
		local from = asVector(payload.from)
		if from and type(payload.points) == "table" then
			for _, point in payload.points do
				if typeof(point) == "Vector3" then
					WeaponClient.DrawTracer(from, point, Color3.fromRGB(255, 90, 90), 0.1)
				end
			end
		end
	elseif kind == "Explosion" and position then
		local radius = if type(payload.radius) == "number" then payload.radius else 10
		local explosion = Instance.new("Explosion")
		explosion.Position = position
		explosion.BlastRadius = radius
		explosion.BlastPressure = 0
		explosion.DestroyJointRadiusPercent = 0
		explosion.Parent = workspace.CurrentCamera
		burst(position, Color3.fromRGB(255, 170, 80), radius * 1.6, 0.4)
	elseif kind == "Freeze" and position then
		-- Snow Globe: the glass bursts into a frosty dome that hangs for the freeze, then thaws away.
		local radius = if type(payload.radius) == "number" then payload.radius else 12
		local hold = if type(payload.duration) == "number" then payload.duration else 3
		local dome = effectPart(
			"ExpressFreeze",
			Vector3.one,
			CFrame.new(position),
			Color3.fromRGB(190, 235, 255),
			Enum.PartType.Ball
		)
		dome.Material = Enum.Material.Ice
		dome.Transparency = 0.35
		TweenService:Create(dome, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = Vector3.one * radius * 2,
		}):Play()
		task.delay(0.25 + hold * 0.7, function()
			TweenService:Create(dome, TweenInfo.new(hold * 0.3), { Transparency = 1 }):Play()
		end)
		Debris:AddItem(dome, hold + 0.5)
		burst(position, Color3.fromRGB(235, 248, 255), radius * 1.2, 0.5)
	elseif kind == "Telegraph" and position then
		local color = if payload.color == "Blue"
			then Color3.fromRGB(80, 160, 255)
			else Color3.fromRGB(255, 60, 60)
		local anchor = payload.anchor
		telegraph(
			position,
			if type(payload.radius) == "number" then payload.radius else 6,
			if type(payload.duration) == "number" then payload.duration else 1,
			color,
			if typeof(anchor) == "Instance" and anchor:IsA("BasePart") then anchor else nil,
			if typeof(payload.offset) == "Vector3" then payload.offset else nil
		)
	elseif kind == "Damage" then
		local amount = if type(payload.amount) == "number" then payload.amount else 10
		flashScreen(Color3.fromRGB(200, 20, 20), math.clamp(amount / 120, 0.08, 0.3))
	elseif kind == "Hitmarker" then
		local crit = payload.crit == true
		showHitmarker(payload.killed == true, crit)
		if position then
			burst(position, Color3.fromRGB(255, 200, 90), if crit then 3.8 else 2.5, 0.22)
			burst(
				position + Vector3.new(0, 0.4, 0),
				Color3.fromRGB(235, 246, 255),
				if payload.killed then 4.2 elseif crit then 3.2 else 2.4,
				0.28
			)
		end
		if position and type(payload.amount) == "number" then
			local labelText = if crit then `CRIT {payload.amount}!` else tostring(payload.amount)
			local textColor = if payload.killed
				then Color3.fromRGB(255, 90, 90)
				elseif crit then Color3.fromRGB(255, 220, 75)
				else Color3.new(1, 1, 1)
			popupText(position, labelText, textColor)
		end
	elseif kind == "Horn" and position then
		burst(position + Vector3.new(0, 8, 0), Color3.new(1, 1, 1), 8, 0.6)
	elseif (kind == "Mutate" or kind == "Poof") and position then
		burst(position, Color3.fromRGB(120, 40, 140), 9, 0.6)
	elseif kind == "Burn" and position then
		burst(position, Color3.fromRGB(255, 140, 40), 5, 0.4)
	elseif kind == "Heal" and position then
		if
			type(payload.userId) == "number" and (payload.itemId == "Bandage" or payload.itemId == "HotCocoa")
		then
			animateHeal(position, payload.userId, payload.itemId == "HotCocoa")
		end
		burst(position, Color3.fromRGB(120, 255, 140), 5, 0.5)
	elseif kind == "Weld" and position then
		burst(position, Color3.fromRGB(120, 200, 255), 3, 0.3)
	elseif kind == "Sold" and position then
		popupText(position, `+{payload.amount or 0} JB`, Color3.fromRGB(120, 235, 150))
	elseif kind == "Delivered" and position and type(payload.method) == "string" then
		-- A present reached a house.
		popupText(position, `+{payload.amount or 0} JB`, Color3.fromRGB(255, 215, 90))
		burst(position, Color3.fromRGB(255, 80, 80), 6, 0.5)
		burst(position, Color3.fromRGB(255, 215, 90), 10, 0.7)
	elseif kind == "Delivered" and position then
		popupText(position, `{payload.amount or 0} delivered!`, Color3.fromRGB(255, 215, 90))
		burst(position, Color3.fromRGB(255, 215, 90), 14, 0.8)
	elseif kind == "PresentArc" then
		local from, to = asVector(payload.from), asVector(payload.to)
		local duration = if type(payload.duration) == "number"
			then math.clamp(payload.duration, 0.1, 3)
			else 1
		if from and to then
			local gift = effectPart(
				"ExpressPresentArc",
				Vector3.new(1.6, 1.6, 1.6),
				CFrame.new(from),
				Color3.fromRGB(200, 40, 50)
			)
			gift.Material = Enum.Material.SmoothPlastic
			local gravity = Vector3.new(0, -workspace.Gravity * 0.35, 0)
			local velocity = (to - from) / duration - gravity * duration / 2
			local launchedAt = os.clock()
			local connection: RBXScriptConnection? = nil
			connection = RunService.RenderStepped:Connect(function()
				local t = math.min(os.clock() - launchedAt, duration)
				gift.CFrame = CFrame.new(from + velocity * t + gravity * (t * t / 2))
					* CFrame.Angles(t * 6, t * 4, 0)
				if t >= duration then
					gift:Destroy()
					if connection then
						connection:Disconnect()
					end
				end
			end)
		end
	elseif kind == "Caught" and position then
		burst(position, Color3.fromRGB(255, 245, 220), 16, 0.6)
		if payload.player == Players.LocalPlayer then
			flashScreen(Color3.fromRGB(255, 240, 200), 0.5)
		end
	elseif kind == "Throw" and position then
		burst(position, Color3.fromRGB(235, 240, 250), 2, 0.25)
	elseif kind == "CarCoupled" and position then
		burst(position, Color3.fromRGB(255, 215, 90), 16, 0.6)
	elseif kind == "Leap" and position then
		burst(position, Color3.fromRGB(150, 220, 255), 6, 0.35)
	elseif kind == "CarHit" and position then
		burst(position, Color3.fromRGB(255, 120, 60), 2.5, 0.2)
	elseif kind == "Boulder" then
		local from, to = asVector(payload.from), asVector(payload.to)
		local duration = if type(payload.duration) == "number" then payload.duration else 1.2
		if from and to then
			local ball = effectPart(
				"ExpressBoulder",
				Vector3.one * 5,
				CFrame.new(from),
				Color3.fromRGB(235, 242, 255),
				Enum.PartType.Ball
			)
			ball.Material = Enum.Material.Snow
			local launchedAt = os.clock()
			local connection
			connection = RunService.RenderStepped:Connect(function()
				local t = math.clamp((os.clock() - launchedAt) / duration, 0, 1)
				local flat = from:Lerp(to, t)
				local arc = math.sin(t * math.pi) * 28
				ball.CFrame = CFrame.new(flat + Vector3.new(0, arc + 2.5, 0)) * CFrame.Angles(t * 8, t * 5, 0)
				if t >= 1 then
					connection:Disconnect()
					ball:Destroy()
					burst(to, Color3.fromRGB(240, 248, 255), 16, 0.5)
				end
			end)
		end
	elseif kind == "Bell" and position then
		burst(position + Vector3.new(0, 6, 0), Color3.fromRGB(255, 210, 90), 24, 0.7)
		telegraph(position, 14, 0.6, Color3.fromRGB(255, 210, 90))
	elseif kind == "Stun" and position then
		local duration = if type(payload.duration) == "number" then payload.duration else 3
		popupText(position + Vector3.new(0, 10, 0), "★ STUNNED ★", Color3.fromRGB(255, 230, 120))
		burst(position + Vector3.new(0, 8, 0), Color3.fromRGB(255, 230, 120), 10, math.min(duration, 1))
	elseif kind == "Unwrap" and position then
		-- A present being opened: a stand-in box shakes harder and harder, then the lid flies off in a burst
		-- of confetti and the prize's name pops up (the server drops the real prize when this ends).
		local duration = if type(payload.duration) == "number"
			then math.clamp(payload.duration, 0.2, 2)
			else 0.75
		local size = if type(payload.size) == "number" then math.clamp(payload.size, 1, 4) else 2
		local cf = if typeof(payload.cframe) == "CFrame"
			then payload.cframe :: CFrame
			else CFrame.new(position)
		local golden = payload.golden == true
		local boxColor = if golden then Color3.fromRGB(240, 190, 60) else Color3.fromRGB(196, 32, 44)
		local ribbonColor = if golden then Color3.fromRGB(118, 18, 26) else Color3.fromRGB(240, 190, 60)
		local box = effectPart("UnwrapBox", Vector3.one * size, cf, boxColor)
		box.Material = if golden then Enum.Material.Foil else Enum.Material.SmoothPlastic
		local lid = effectPart(
			"UnwrapLid",
			Vector3.new(size + 0.15, size * 0.18, size + 0.15),
			cf * CFrame.new(0, size * 0.45, 0),
			boxColor:Lerp(Color3.new(0, 0, 0), 0.2)
		)
		lid.Material = box.Material
		local ribbon = effectPart("UnwrapRibbon", Vector3.new(size + 0.2, size + 0.1, 0.3), cf, ribbonColor)
		ribbon.Material = Enum.Material.SmoothPlastic
		local startedAt = os.clock()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.clamp((os.clock() - startedAt) / duration, 0, 1)
			local shake = t * t * 0.35
			local wobble = CFrame.new(
				math.sin(os.clock() * 55) * shake,
				math.abs(math.sin(os.clock() * 31)) * shake,
				math.cos(os.clock() * 47) * shake
			) * CFrame.Angles(0, 0, math.sin(os.clock() * 40) * shake * 0.6)
			box.CFrame = cf * wobble
			ribbon.CFrame = box.CFrame
			lid.CFrame = box.CFrame * CFrame.new(0, size * 0.45, 0)
			if t >= 1 then
				connection:Disconnect()
				box:Destroy()
				ribbon:Destroy()
				-- Lid pops up and tumbles away; confetti sprays out.
				local popTo = cf
					* CFrame.new(math.random() * 2 - 1, size * 2.6, math.random() * 2 - 1)
					* CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
				TweenService:Create(lid, TweenInfo.new(0.6, Enum.EasingStyle.Quad), {
					CFrame = popTo,
					Transparency = 1,
				}):Play()
				Debris:AddItem(lid, 0.7)
				for index = 1, 14 do
					local colors =
						{ boxColor, ribbonColor, Color3.new(1, 1, 1), Color3.fromRGB(80, 220, 120) }
					local bit = effectPart(
						"UnwrapConfetti",
						Vector3.new(0.25, 0.25, 0.08),
						cf * CFrame.new(0, size * 0.4, 0),
						colors[index % #colors + 1]
					)
					local angle = index / 14 * math.pi * 2
					local out = Vector3.new(math.cos(angle), 1.2 + math.random(), math.sin(angle))
						* (2 + size)
					TweenService
						:Create(bit, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							CFrame = CFrame.new(cf.Position + out)
								* CFrame.Angles(math.random() * 6, math.random() * 6, 0),
							Transparency = 1,
						})
						:Play()
					Debris:AddItem(bit, 1)
				end
				burst(
					cf.Position,
					if golden then Color3.fromRGB(255, 215, 90) else Color3.new(1, 1, 1),
					6,
					0.45
				)
				if type(payload.label) == "string" then
					popupText(
						cf.Position + Vector3.new(0, size, 0),
						`🎁 {payload.label}!`,
						Color3.fromRGB(255, 230, 140)
					)
				end
				if type(payload.lost) == "number" and payload.lost > 0 then
					popupText(cf.Position, `-{payload.lost} JB`, Color3.fromRGB(255, 110, 110))
				end
			end
		end)
	elseif kind == "BossIntro" and type(payload.name) == "string" then
		TrainEffectsClient.Toast(`⚠ {payload.name} ⚠`, "Danger")
	elseif kind == "StationArrival" then
		playSound(AssetIds.Sounds.StationBell, 0.55, 1, 4)
		local folder = ClientRun.GetRunFolder()
		local train = folder and folder:FindFirstChild("Train")
		local stack = train and train:FindFirstChild("StackTop", true)
		local steam = stack and stack:FindFirstChildOfClass("ParticleEmitter")
		if steam then
			steam:Emit(20)
		end
		if position then
			burst(position, Color3.fromRGB(255, 236, 175), 14, 0.7)
			burst(position + Vector3.new(-14, 5, 0), Color3.fromRGB(255, 224, 145), 9, 0.85)
			burst(position + Vector3.new(14, 5, 0), Color3.fromRGB(255, 224, 145), 9, 0.85)
		end
		if type(payload.name) == "string" then
			TrainEffectsClient.Toast(`★ SAFE ZONE · {payload.name} ★`, "Good")
		end
	elseif kind == "Brake" then
		playSound(AssetIds.Sounds.BrakeSqueal, 0.42, 1, 2.5)
		if position then
			for index = 1, 6 do
				local angle = index * math.pi / 3
				local spark = effectPart(
					"BrakeSpark",
					Vector3.new(0.28, 0.18, 0.55),
					CFrame.new(position),
					Color3.fromRGB(255, 170, 60)
				)
				TweenService:Create(spark, TweenInfo.new(0.32), {
					CFrame = CFrame.new(
						position + Vector3.new(math.cos(angle) * 5, 1.8, math.sin(angle) * 5)
					),
					Transparency = 1,
				}):Play()
				Debris:AddItem(spark, 0.35)
			end
		end
	elseif kind == "Lightning" then
		playSound(AssetIds.Sounds.ThunderCrack, 0.65, 1, 4)
		flashScreen(Color3.fromRGB(210, 235, 255), 0.28)
		if position then
			burst(position, Color3.fromRGB(165, 230, 255), 14, 0.45)
		end
	elseif kind == "SiegeAlarm" then
		playSound(AssetIds.Sounds.SiegeAlarm, 0.6, 1, 4)
	elseif kind == "FieldNote" and type(payload.title) == "string" and type(payload.text) == "string" then
		local screen = makeGui()
		local prev = screen:FindFirstChild("FieldNoteCard")
		if prev then
			prev:Destroy()
		end
		local card = Instance.new("ScrollingFrame")
		card.Name = "FieldNoteCard"
		card.BackgroundColor3 = pixelColor.Paper
		card.BorderSizePixel = 0
		card.CanvasSize = UDim2.fromOffset(0, 0)
		card.AutomaticCanvasSize = Enum.AutomaticSize.Y
		card.ScrollingDirection = Enum.ScrollingDirection.Y
		card.ScrollBarThickness = 3
		card.ScrollBarImageColor3 = pixelColor.Night
		PixelStyle.Outline(card, pixelColor.Gold)
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 10)
		pad.PaddingBottom = UDim.new(0, 10)
		pad.PaddingLeft = UDim.new(0, 12)
		pad.PaddingRight = UDim.new(0, 12)
		pad.Parent = card
		local stack = Instance.new("UIListLayout")
		stack.Padding = UDim.new(0, 8)
		stack.SortOrder = Enum.SortOrder.LayoutOrder
		stack.Parent = card
		local title = Instance.new("TextLabel")
		title.Name = "NoteTitle"
		title.Size = UDim2.fromScale(1, 0)
		title.AutomaticSize = Enum.AutomaticSize.Y
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.Arcade
		title.TextSize = 16
		title.TextColor3 = pixelColor.Night
		title.TextWrapped = true
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Text = payload.title
		title.Parent = card
		local body = Instance.new("TextLabel")
		body.Size = UDim2.fromScale(1, 0)
		body.AutomaticSize = Enum.AutomaticSize.Y
		body.BackgroundTransparency = 1
		body.Font = Enum.Font.Code
		body.TextSize = 14
		body.TextWrapped = true
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextColor3 = pixelColor.Night
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.Text = payload.text
		body.LayoutOrder = 1
		body.Parent = card
		card.Parent = screen
		Debris:AddItem(card, 7)
	end
	local extra = TrainEffectsClient.FxHandlers[kind]
	if extra then
		extra(payload)
	end
end

-- Lighting ------------------------------------------------------------------------------------------

-- Run servers have no Atmosphere (only the lobby builds one), so runs fell back to legacy fog, which never tints
-- the sky: at night the fog painted far trees and roofs pale while the sky stayed black, a black jagged "ceiling"
-- across the top of the screen (playtest 1). Runs get their own Atmosphere, removed when the run ends.
local createdAtmosphere: Atmosphere? = nil

local function captureLighting()
	if savedLighting then
		return
	end
	local found = Lighting:FindFirstChildOfClass("Atmosphere")
	if not found then
		local atmo = Instance.new("Atmosphere")
		atmo.Name = "ExpressRunAtmosphere"
		atmo.Density = 0.3
		atmo.Offset = 0.2
		atmo.Color = Color3.fromRGB(190, 200, 222)
		atmo.Decay = Color3.fromRGB(96, 110, 140)
		atmo.Glare = 0.2
		atmo.Haze = 1.4
		atmo.Parent = Lighting
		createdAtmosphere = atmo
		found = atmo
	end
	atmosphere = found
	savedLighting = {
		ClockTime = Lighting.ClockTime,
		Brightness = Lighting.Brightness,
		FogEnd = Lighting.FogEnd,
		FogColor = Lighting.FogColor,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		Ambient = Lighting.Ambient,
		ColorShift_Top = Lighting.ColorShift_Top,
		AtmosphereDensity = if found then found.Density else nil,
		AtmosphereHaze = if found then found.Haze else nil,
		AtmosphereColor = if found then found.Color else nil,
		AtmosphereDecay = if found then found.Decay else nil,
	}
end

local function restoreLighting()
	local saved = savedLighting
	if not saved then
		return
	end
	savedLighting = nil
	Lighting.ClockTime = saved.ClockTime
	Lighting.Brightness = saved.Brightness
	Lighting.FogEnd = saved.FogEnd
	Lighting.FogColor = saved.FogColor
	Lighting.OutdoorAmbient = saved.OutdoorAmbient
	Lighting.Ambient = saved.Ambient
	Lighting.ColorShift_Top = saved.ColorShift_Top
	local atmo = atmosphere
	if atmo and atmo == createdAtmosphere then
		atmo:Destroy()
		createdAtmosphere, atmosphere = nil, nil
	elseif atmo and saved.AtmosphereDensity then
		atmo.Density = saved.AtmosphereDensity
		atmo.Haze = saved.AtmosphereHaze
		atmo.Color = saved.AtmosphereColor
		atmo.Decay = saved.AtmosphereDecay
	end
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function updateLighting(folder: Folder, dt: number)
	captureLighting()
	local isNight = folder:GetAttribute("IsNight") == true
	local endsAt = folder:GetAttribute("PhaseEndsAt")
	local duration = folder:GetAttribute("PhaseDuration")
	local progress = 0
	if type(endsAt) == "number" and type(duration) == "number" and duration > 0 then
		progress = math.clamp(1 - (endsAt - workspace:GetServerTimeNow()) / duration, 0, 1)
	end
	local visibility = folder:GetAttribute("Visibility")
	local vis = if type(visibility) == "number" then visibility else 1
	local clock, brightness, fogEnd, density
	if isNight then
		clock = 0.5
		brightness = BiomeLighting.Night.Brightness
		fogEnd = 260 * vis
		density = 0.5 + (1 - vis) * 0.3
	else
		-- Twilight slides from late afternoon into dusk as night approaches.
		clock = lerp(16.4, 18.6, progress)
		brightness = lerp(1.4, 1.0, progress) -- playtest 1: "it's very bright" (was 2.0 -> 1.1)
		fogEnd = lerp(1400, 700, progress) * vis
		density = lerp(0.28, 0.38, progress) + (1 - vis) * 0.4
	end
	local alpha = math.clamp(dt * 1.5, 0, 1)
	-- ClockTime wraps; snap when crossing midnight instead of sweeping through the day.
	if math.abs(Lighting.ClockTime - clock) > 6 then
		Lighting.ClockTime = clock
	else
		Lighting.ClockTime = lerp(Lighting.ClockTime, clock, alpha)
	end
	-- Biome tint (BiomeLighting): colours drift over ~4 s so a new leg washes in; night mixes toward cold blue.
	local biome = BiomeLighting.Get(folder:GetAttribute("RouteBiome") :: string?)
	local night = BiomeLighting.Night
	local mix = if isNight then night.Mix else 0
	local tint = math.clamp(dt * 0.35, 0, 1)
	Lighting.Ambient = Lighting.Ambient:Lerp(biome.Ambient:Lerp(night.Ambient, mix), tint)
	Lighting.OutdoorAmbient = Lighting.OutdoorAmbient:Lerp(biome.Outdoor:Lerp(night.Outdoor, mix), tint)
	Lighting.ColorShift_Top = Lighting.ColorShift_Top:Lerp(biome.Shift:Lerp(night.Shift, mix), tint)
	brightness *= biome.Brightness
	density += biome.Density
	Lighting.Brightness = lerp(Lighting.Brightness, brightness, alpha)
	Lighting.FogEnd = lerp(Lighting.FogEnd, fogEnd, alpha)
	Lighting.FogColor = if isNight then Color3.fromRGB(150, 160, 190) else Color3.fromRGB(200, 190, 210)
	local atmo = atmosphere
	if atmo then
		atmo.Density = lerp(atmo.Density, density, alpha)
		atmo.Haze = lerp(atmo.Haze, if isNight then 2.5 else 1.4, alpha)
		atmo.Color = atmo.Color:Lerp(biome.Haze:Lerp(night.Haze, mix), tint)
		atmo.Decay = atmo.Decay:Lerp(biome.Decay:Lerp(night.Decay, mix), tint)
	end
	-- Wind gusts: a slow swell plus a faster flutter lean the snow sideways; nights blow much harder.
	local t = os.clock()
	local gust = 0.6 + 0.4 * math.sin(t * 0.35) + 0.25 * math.sin(t * 1.7)
	local wind = if isNight then Vector3.new(-14, 0, -10) else Vector3.new(-3, 0, -2)
	local qualityScale = ParticleBudget.ScaleCount(100) / 100
	local emitter = snowEmitter
	if emitter then
		emitter.Rate = (if isNight then 260 else 50) * (1 + (1 - vis) * 2) * qualityScale
		emitter.Acceleration = wind * gust + Vector3.new(0, if isNight then -6 else -3, 0)
	end
	local flakes = flakeEmitter
	if flakes then
		flakes.Rate = (if isNight then 90 else 22) * (1 + (1 - vis)) * qualityScale
		flakes.Acceleration = wind * gust * 0.8 + Vector3.new(0, -2, 0)
	end
end

local function ensureSnow()
	if snowPart and snowPart.Parent then
		return
	end
	local part = Instance.new("Part")
	part.Name = "ExpressSnowfall"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(120, 1, 120)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Snow"
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
	emitter.LightEmission = 0.3
	emitter.Size = NumberSequence.new(0.25, 0.15)
	emitter.Lifetime = NumberRange.new(4, 6)
	emitter.Speed = NumberRange.new(4, 8)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.SpreadAngle = Vector2.new(15, 15)
	emitter.Rate = 50
	emitter.Parent = part
	-- Near layer: soft, bigger flakes that tumble slowly past the camera (built-in engine texture, no upload).
	local flakes = Instance.new("ParticleEmitter")
	flakes.Name = "SnowFlakes"
	flakes.Texture = "rbxasset://textures/particles/smoke_main.dds"
	flakes.Color = ColorSequence.new(Color3.fromRGB(245, 248, 255))
	flakes.LightEmission = 0.15
	flakes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.15),
		NumberSequenceKeypoint.new(0.85, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	flakes.Size = NumberSequence.new(0.45, 0.3)
	flakes.Lifetime = NumberRange.new(3, 5)
	flakes.Speed = NumberRange.new(2, 5)
	flakes.Rotation = NumberRange.new(0, 360)
	flakes.RotSpeed = NumberRange.new(-90, 90)
	flakes.EmissionDirection = Enum.NormalId.Bottom
	flakes.SpreadAngle = Vector2.new(25, 25)
	flakes.Rate = 22
	flakes.Parent = part
	part.Parent = workspace.CurrentCamera
	snowPart, snowEmitter, flakeEmitter = part, emitter, flakes
end

-- Main loop -----------------------------------------------------------------------------------------

local lastBossVisible = false
local deadSince: number? = nil

local function updateBossBar(folder: Folder)
	makeGui()
	local name = folder:GetAttribute("BossName")
	local health = folder:GetAttribute("BossHealth")
	local maxHealth = folder:GetAttribute("BossMaxHealth")
	local visible = type(name) == "string"
		and type(health) == "number"
		and type(maxHealth) == "number"
		and maxHealth > 0
	local frame, fill, label = bossFrame, bossFill, bossLabel
	if frame and fill and label then
		frame.Visible = visible
		if visible then
			fill.Size = UDim2.fromScale(math.clamp((health :: number) / (maxHealth :: number), 0, 1), 1)
			local phase = folder:GetAttribute("BossPhase")
			label.Text = if type(phase) == "number" and phase > 1
				then `{name} — PHASE {phase}`
				else name :: string
		end
	end
	lastBossVisible = visible
end

-- Spectating after elimination. Playtest: the camera used to pin to the locomotive's floor (inside the sleigh's
-- geometry), which read as a dead screen. Now it follows a living crewmate (Q/E or tap the banner to switch) and
-- says when the player gets back in; the locomotive is only the fallback when nobody is left standing.
local spectateIndex = 1
local spectateBanner: TextButton? = nil

local function livingCrew(): { Player }
	local runId = ClientRun.GetRunId()
	local list = {}
	if runId == nil then
		return list
	end
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			other ~= localPlayer
			and other:GetAttribute("ExpressRunId") == runId
			and humanoid
			and humanoid.Health > 0
		then
			table.insert(list, other)
		end
	end
	table.sort(list, function(a, b)
		return a.UserId < b.UserId
	end)
	return list
end

local function cycleSpectate(step: number)
	if deadSince == nil then
		return
	end
	spectateIndex += step
end

local function ensureSpectateBanner(): TextButton
	if spectateBanner and spectateBanner.Parent then
		return spectateBanner
	end
	local banner = Instance.new("TextButton")
	banner.Name = "SpectateBanner"
	banner.AnchorPoint = Vector2.new(0.5, 1)
	banner.Position = UDim2.new(0.5, 0, 1, -24)
	banner.Size = UDim2.fromOffset(420, 52)
	banner.BackgroundColor3 = pixelColor.Night
	banner.BackgroundTransparency = 0.1
	banner.TextColor3 = pixelColor.Ink
	banner.TextScaled = true
	banner.Font = Enum.Font.Arcade
	banner.AutoButtonColor = false
	banner.Visible = false
	PixelStyle.Outline(banner, pixelColor.Gold)
	banner.Activated:Connect(function()
		cycleSpectate(1)
	end)
	banner.Parent = makeGui()
	spectateBanner = banner
	return banner
end

local function updateSpectator(folder: Folder)
	local _, humanoid = ClientRun.GetCharacterParts()
	local alive = humanoid ~= nil and humanoid.Health > 0
	if alive then
		if deadSince ~= nil and humanoid then
			local camera = workspace.CurrentCamera
			if camera and camera.CameraSubject ~= humanoid then
				camera.CameraSubject = humanoid
			end
		end
		deadSince = nil
		if spectateBanner then
			spectateBanner.Visible = false
		end
		return
	end
	local now = os.clock()
	deadSince = deadSince or now
	if now - (deadSince :: number) < 2 then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local crew = livingCrew()
	local subject: Instance? = nil
	local watching = ""
	if #crew > 0 then
		spectateIndex = (spectateIndex - 1) % #crew + 1
		local target = crew[spectateIndex]
		subject = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
		watching = `Watching {target.DisplayName}`
			.. (if #crew > 1 then "  ·  [Q/E] or tap to switch" else "")
	else
		local train = folder:FindFirstChild("Train")
		local firstCar = train and train:FindFirstChild("Locomotive")
		subject = firstCar and firstCar:FindFirstChild("Chassis")
		watching = "Watching the sleigh"
	end
	if subject and camera.CameraSubject ~= subject then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = subject :: any
	end
	local banner = ensureSpectateBanner()
	banner.Visible = true
	banner.Text = `{watching}\nYou rejoin the crew at the next Safe Stop.`
end

-- "Being noticed" meter: fills while a house's night owl has you in sight; full = caught.
local noticeLabel: TextLabel? = nil
local function updateNotice()
	local value = Players.LocalPlayer:GetAttribute("Noticed")
	local amount = if type(value) == "number" then value else 0
	if amount <= 0 then
		if noticeLabel then
			noticeLabel.Visible = false
		end
		return
	end
	if not noticeLabel then
		local label = Instance.new("TextLabel")
		label.Name = "Noticed"
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.new(0.5, 0, 0, 50)
		label.Size = UDim2.fromOffset(260, 32)
		label.BackgroundColor3 = pixelColor.Night
		label.BackgroundTransparency = 0
		label.TextColor3 = pixelColor.Ink
		label.TextStrokeTransparency = 1
		label.TextScaled = true
		label.Font = Enum.Font.Arcade
		PixelStyle.Outline(label, pixelColor.Red)
		label.Parent = makeGui()
		noticeLabel = label
	end
	local label = noticeLabel :: TextLabel
	label.Visible = true
	local bars = math.clamp(math.ceil(amount * 10), 1, 10)
	label.Text = `{if amount > 0.5 then "!!" else "?"} {string.rep("|", bars)}{string.rep(".", 10 - bars)}`
	label.TextColor3 = if amount > 0.65 then pixelColor.Gold else pixelColor.Ink
end

local function layoutOverlays()
	local screen = makeGui()
	screen.Enabled = not PixelStyle.ModalOpen(localPlayer:FindFirstChildOfClass("PlayerGui"))
	local viewport = screen.AbsoluteSize
	if typeof(viewport) ~= "Vector2" or viewport.X <= 0 then
		local camera = workspace.CurrentCamera
		viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	end
	local input = game:GetService("UserInputService")
	local touch = input.PreferredInput == Enum.PreferredInput.Touch
	local layout = PixelStyle.Layout(viewport.X, viewport.Y, touch)
	local card = screen:FindFirstChild("FieldNoteCard")
	local hasCard = card ~= nil and card:IsA("ScrollingFrame")
	if hasCard then
		PixelStyle.Place(card :: GuiObject, layout.FieldNote)
	end
	if bossFrame then
		PixelStyle.Place(bossFrame, layout.Boss)
		if hasCard and layout.CompactNote then
			bossFrame.Visible = false
		end
	end
	if noticeLabel then
		PixelStyle.Place(noticeLabel, layout.Noticed)
		if hasCard and layout.CompactNote then
			noticeLabel.Visible = false
		end
	end
	if toastHolder then
		local rect = layout.Toasts
		-- On short landscape screens a transient toast takes the noticed slot, below any active boss.
		if rect.Height < 34 and not hasCard and toastHolder:FindFirstChildOfClass("TextLabel") then
			if noticeLabel then
				noticeLabel.Visible = false
			end
			local top = layout.Boss.Y + (if bossFrame and bossFrame.Visible then 32 else 0)
			rect = {
				X = rect.X,
				Y = top,
				Width = rect.Width,
				Height = math.max(0, math.min(76, layout.FieldNote.Y + layout.FieldNote.Height - top)),
			}
		end
		PixelStyle.Place(toastHolder, rect)
		local labels: { TextLabel } = {}
		for _, child in toastHolder:GetChildren() do
			if child:IsA("TextLabel") then
				table.insert(labels, child)
			end
		end
		local limit = if rect.Height >= 72 then 2 else 1
		for index, child in labels do
			child.Visible = index > #labels - limit
		end
		toastHolder.Visible = not hasCard and rect.Height >= 34
	end
end

local cowcatcherSpray: ParticleEmitter? = nil

local function updateCowcatcher(loco: Instance?, speed: number)
	local front = loco and loco:FindFirstChild("Cowcatcher")
	local spray = cowcatcherSpray
	if spray and (not spray.Parent or spray.Parent.Parent ~= front) then
		local anchor = spray.Parent
		if anchor then
			anchor:Destroy()
		end
		cowcatcherSpray = nil
		spray = nil
	end
	if not front or not front:IsA("BasePart") then
		return
	end
	if not spray then
		local anchor = Instance.new("Attachment")
		anchor.Name = "CowcatcherSpray"
		anchor.Position = Vector3.new(0, -front.Size.Y * 0.25, 0)
		anchor.Parent = front
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(222, 238, 255), Color3.new(1, 1, 1))
		emitter.LightInfluence = 0
		emitter.Transparency = NumberSequence.new(0.38, 1)
		emitter.Size = NumberSequence.new(0.5, 2.6)
		emitter.Speed = NumberRange.new(6, 18)
		emitter.Lifetime = NumberRange.new(0.2, 0.55)
		emitter.SpreadAngle = Vector2.new(80, 70)
		emitter.Acceleration = Vector3.new(0, -11, -12)
		emitter.Parent = anchor
		cowcatcherSpray = emitter
		spray = emitter
	end
	local camera = workspace.CurrentCamera
	local active = spray :: ParticleEmitter
	local qualityScale = ParticleBudget.ScaleCount(100) / 100
	local absSpeed = math.abs(speed)
	active.Rate = if camera and (front.Position - camera.CFrame.Position).Magnitude <= 200
		then math.clamp((absSpeed - 2) * 0.62, 0, 30) * qualityScale
		else 0
end
local lastStackAt = 0
local lastStepAt = 0
local travelSound: Sound? = nil
local travelSoundId = 0

local function stopTravelSound()
	if travelSound then
		pcall(function()
			travelSound:Stop()
			travelSound:Destroy()
		end)
		travelSound = nil
		travelSoundId = 0
	end
end

local function updateMotionFeel(folder: Folder)
	local trainSpeed = folder:GetAttribute("TrainSpeed")
	local speed = if type(trainSpeed) == "number" then math.abs(trainSpeed) else 0
	local kind = folder:GetAttribute("VehicleKind")
	local desiredId = if kind == "Sleigh" then AssetIds.Sounds.SleighBells else AssetIds.Sounds.SteamChuff
	if type(desiredId) == "number" and desiredId > 0 and speed > 2 then
		local camera = workspace.CurrentCamera
		if camera then
			if not travelSound or travelSoundId ~= desiredId or not travelSound.Parent then
				stopTravelSound()
				local ok, created = pcall(function()
					local s = Instance.new("Sound")
					s.Name = "ExpressTravelLoop"
					s.SoundId = `rbxassetid://{desiredId}`
					s.Looped = true
					s.Parent = camera
					s:Play()
					return s
				end)
				if ok then
					travelSound = created
					travelSoundId = desiredId
				end
			end
			local activeSound = travelSound
			if activeSound then
				pcall(function()
					local factor = math.clamp(speed / 55, 0, 1)
					activeSound.Volume = 0.08 + factor * 0.22
					activeSound.PlaybackSpeed = 0.65 + factor * 0.9
				end)
			end
		end
	elseif travelSound then
		stopTravelSound()
	end

	local now = os.clock()
	local trainModel = folder:FindFirstChild("Train")
	local loco = trainModel and trainModel:FindFirstChild("Locomotive")
	updateCowcatcher(loco, if type(trainSpeed) == "number" then trainSpeed else 0)

	local stackCadence = math.clamp(0.55 - (speed / 55) * 0.35, 0.16, 0.55)
	if speed > 4 and now - lastStackAt >= stackCadence then
		lastStackAt = now
		local stackPos: Vector3? = nil
		local stackPart = if loco
			then loco:FindFirstChild("Smokestack") or loco:FindFirstChild("Chimney")
			else nil
		if stackPart and stackPart:IsA("BasePart") then
			stackPos = stackPart.Position + Vector3.new(0, stackPart.Size.Y * 0.5 + 0.5, 0)
		else
			local frontZ = folder:GetAttribute("TrainZ")
			local laneX = folder:GetAttribute("LaneX")
			if type(frontZ) == "number" and type(laneX) == "number" then
				stackPos = Vector3.new(laneX, 11.5, frontZ - 5)
			end
		end
		if stackPos then
			local puffColor = if kind == "Sleigh"
				then Color3.fromRGB(255, 238, 195)
				else Color3.fromRGB(238, 244, 252)
			burst(stackPos, puffColor, 2.2 + (speed / 55) * 2.2, 0.55)
		end
	end

	local _, humanoid, root = ClientRun.GetCharacterParts()
	if humanoid and root and not ClientRun.IsDowned() and not localPlayer:GetAttribute("MountedReindeer") then
		local moveDir = humanoid.MoveDirection
		if typeof(moveDir) == "Vector3" and moveDir.Magnitude > 0.1 then
			local interval = if humanoid.WalkSpeed > 20 then 0.26 else 0.4
			if now - lastStepAt >= interval then
				lastStepAt = now
				playSound(AssetIds.Sounds.SnowCrunch, 0.22, 0.92 + math.random() * 0.16, 0.6)
			end
		end
	end
end

-- Analog gauges: the sleigh's dash dials (built by the server) and, for whoever sits in the driver's seat, an
-- on-screen speedometer with the throttle position. Needles ease toward their targets so they never jump.
local SPEED_DIAL_MAX_KMH = 220 -- 1 stud is 1 m on the route, so FULL (55 studs/s) reads about 198 km/h
local NEEDLE_EASE = 6
local needleState: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local driverGauge: Frame? = nil
local driverLever: TextLabel? = nil

local function easeDial(dial: Instance, fraction: number, text: string, dt: number)
	local arm = dial:FindFirstChild("NeedleArm")
	if not arm or not arm:IsA("GuiObject") then
		return
	end
	local target = GaugeDial.Rotation(fraction)
	local current = needleState[dial] or target
	current += (target - current) * math.clamp(dt * NEEDLE_EASE, 0, 1)
	needleState[dial] = current
	arm.Rotation = current
	local readout = dial:FindFirstChild("Readout")
	if readout and readout:IsA("TextLabel") and readout.Text ~= text then
		readout.Text = text
	end
end

local function dashDial(loco: Instance?, name: string): Instance?
	local plate = loco and loco:FindFirstChild(name, true)
	local surface = plate and plate:FindFirstChild("DialGui")
	return surface and surface:FindFirstChild("Dial")
end

local function ensureDriverGauge(): Frame
	if driverGauge and driverGauge.Parent then
		return driverGauge
	end
	local holder = Instance.new("Frame")
	holder.Name = "DriverGauge"
	holder.AnchorPoint = Vector2.new(0, 1)
	holder.Position = UDim2.new(0, 16, 1, -24)
	holder.Size = UDim2.fromOffset(132, 160)
	holder.BackgroundTransparency = 1
	holder.Visible = false
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Size = UDim2.fromOffset(132, 132)
	face.BackgroundTransparency = 1
	face.Parent = holder
	GaugeDial.Build(face, "KM/H")
	local lever = Instance.new("TextLabel")
	lever.Name = "Lever"
	lever.AnchorPoint = Vector2.new(0.5, 1)
	lever.Position = UDim2.fromScale(0.5, 1)
	lever.Size = UDim2.fromOffset(132, 22)
	lever.BackgroundColor3 = pixelColor.Night
	lever.BackgroundTransparency = 0.1
	lever.Font = Enum.Font.Arcade
	lever.TextScaled = true
	lever.TextColor3 = pixelColor.Gold
	lever.Text = ""
	PixelStyle.Outline(lever, pixelColor.Edge)
	lever.Parent = holder
	holder.Parent = makeGui()
	driverGauge, driverLever = holder, lever
	return holder
end

local function updateGauges(folder: Folder, dt: number)
	local train = folder:FindFirstChild("Train")
	local loco = train and train:FindFirstChild("Locomotive")
	local speedValue = folder:GetAttribute("TrainSpeed")
	local fuelValue = folder:GetAttribute("Fuel")
	local leverValue = folder:GetAttribute("Lever")
	local kmh = math.abs(if type(speedValue) == "number" then speedValue else 0) * 3.6
	local fuel = if type(fuelValue) == "number" then fuelValue else 0
	local lever = if type(leverValue) == "number" then leverValue else 0
	local speedFraction = kmh / SPEED_DIAL_MAX_KMH
	local speedText = tostring(math.round(kmh))
	local speedDial = dashDial(loco, "SpeedGauge")
	if speedDial then
		easeDial(speedDial, speedFraction, speedText, dt)
	end
	local fuelDial = dashDial(loco, "FuelGauge")
	if fuelDial then
		easeDial(fuelDial, fuel / 100, `{math.floor(fuel + 0.5)}%`, dt)
	end

	local _, humanoid = ClientRun.GetCharacterParts()
	local seat = humanoid and humanoid.SeatPart
	local driving = seat ~= nil and seat.Name == "DriverSeat" and train ~= nil and seat:IsDescendantOf(train)
	if not driving then
		if driverGauge then
			driverGauge.Visible = false
		end
		return
	end
	local holder = ensureDriverGauge()
	holder.Visible = true
	local face = holder:FindFirstChild("Face")
	local dial = face and face:FindFirstChild("Dial")
	if dial then
		easeDial(dial, speedFraction, speedText, dt)
	end
	if driverLever then
		driverLever.Text = if lever < -0.01
			then "REVERSE"
			elseif lever < 0.01 then (if kmh > 3 then "COASTING" else "STOPPED")
			else `THROTTLE {math.round(lever * 100)}%`
	end
end

local function step(dt: number)
	if gui then
		gui.Enabled = not PixelStyle.ModalOpen(localPlayer:FindFirstChildOfClass("PlayerGui"))
	end
	updateNotice()
	local folder = ClientRun.GetRunFolder()
	RunningGear.Step(folder, dt)
	if not folder then
		stopTravelSound()
		updateCowcatcher(nil, 0)
		local note = gui and gui:FindFirstChild("FieldNoteCard")
		if note then
			note:Destroy()
		end
		if savedLighting then
			restoreLighting()
		end
		if snowPart then
			snowPart:Destroy()
			snowPart, snowEmitter, flakeEmitter = nil, nil, nil
		end
		if lastBossVisible and bossFrame then
			bossFrame.Visible = false
			lastBossVisible = false
		end
		if driverGauge then
			driverGauge.Visible = false
		end
		return
	end
	ensureSnow()
	local camera = workspace.CurrentCamera
	local part = snowPart
	if part then
		part.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 30, 0))
	end
	updateLighting(folder, dt)
	updateBossBar(folder)
	updateMotionFeel(folder)
	layoutOverlays()
	updateSpectator(folder)
	updateGauges(folder, dt)
	local serverNow = workspace:GetServerTimeNow()
	NpcAnimator.Step(folder:FindFirstChild("Passengers"), dt, camera.CFrame.Position, serverNow)
	NpcAnimator.Step(folder:FindFirstChild("Enemies"), dt, camera.CFrame.Position, serverNow)
end

function TrainEffectsClient.Start()
	if started then
		return
	end
	started = true
	makeGui()
	task.spawn(function()
		ClientRun.GetFxRemote().OnClientEvent:Connect(onFx)
	end)
	-- Giant footsteps and heavy hits kick up a puff of snow.
	table.insert(NpcAnimator.StompListeners, function(_model: Model, position: Vector3, strength: number)
		burst(position, Color3.fromRGB(236, 242, 250), 6 + strength * 10, 0.5 + strength * 0.4)
	end)
	RunService.RenderStepped:Connect(step)
	game:GetService("UserInputService").InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			cycleSpectate(-1)
		elseif input.KeyCode == Enum.KeyCode.E then
			cycleSpectate(1)
		end
	end)
end

return TrainEffectsClient
