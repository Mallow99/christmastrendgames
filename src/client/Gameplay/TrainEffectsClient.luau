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
local NpcAnimator = require(script.Parent.NpcAnimator)

local BiomeLighting = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("BiomeLighting"))
local WeaponClient = require(script.Parent.WeaponClient)

local TrainEffectsClient = {}

local localPlayer = Players.LocalPlayer
local started = false

-- Hooks for the juice module (camera recoil, damage vignette, extra screen effects).
TrainEffectsClient.FxHandlers = {} :: { [string]: (payload: { [string]: any }) -> () }

local TONE_COLORS: { [string]: Color3 } = {
	Info = Color3.fromRGB(235, 240, 250),
	Good = Color3.fromRGB(120, 235, 150),
	Warning = Color3.fromRGB(255, 210, 90),
	Danger = Color3.fromRGB(255, 95, 95),
	Tip = Color3.fromRGB(150, 210, 255),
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
local savedLighting: { [string]: any }? = nil
local atmosphere: Atmosphere? = nil

local function makeGui(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "ExpressEffects"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 4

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
	holder.Position = UDim2.new(0.5, 0, 0, 120)
	holder.Size = UDim2.new(0.9, 0, 0, 200)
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
	boss.Position = UDim2.new(0.5, 0, 0, 70)
	boss.Size = UDim2.new(0.5, 0, 0, 22)
	boss.BackgroundColor3 = Color3.fromRGB(30, 10, 14)
	boss.BorderSizePixel = 0
	boss.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = boss
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(210, 40, 50)
	fill.BorderSizePixel = 0
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 8)
	fillCorner.Parent = fill
	fill.Parent = boss
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.FredokaOne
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
	marker.Text = "✕"
	marker.TextColor3 = Color3.new(1, 1, 1)
	marker.TextTransparency = 1
	marker.TextScaled = true
	marker.Font = Enum.Font.GothamBold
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
	if count >= 4 then
		for _, child in holder:GetChildren() do
			if child:IsA("TextLabel") then
				child:Destroy()
				break
			end
		end
	end
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 34)
	label.BackgroundColor3 = Color3.fromRGB(14, 18, 30)
	label.BackgroundTransparency = 0.35
	label.TextColor3 = TONE_COLORS[tone or "Info"] or TONE_COLORS.Info
	label.TextStrokeTransparency = 0.6
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = text
	label.LayoutOrder = math.floor(os.clock() * 100)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = label
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 24
	constraint.Parent = label
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label
	label.Parent = holder
	task.delay(3.6, function()
		if label.Parent then
			local tween = TweenService:Create(
				label,
				TweenInfo.new(0.4),
				{ TextTransparency = 1, BackgroundTransparency = 1 }
			)
			tween:Play()
			tween.Completed:Wait()
			label:Destroy()
		end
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

local function telegraph(position: Vector3, radius: number, duration: number, color: Color3)
	local ring = effectPart(
		"ExpressTelegraph",
		Vector3.new(0.2, radius * 2, radius * 2),
		CFrame.new(position.X, position.Y + 0.15, position.Z) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		Enum.PartType.Cylinder
	)
	ring.Transparency = 0.55
	TweenService:Create(ring, TweenInfo.new(duration), { Transparency = 0.15 }):Play()
	Debris:AddItem(ring, duration)
end
TrainEffectsClient.Telegraph = telegraph
TrainEffectsClient.Burst = burst

local function popupText(position: Vector3, text: string, color: Color3)
	local anchor = effectPart("ExpressPopup", Vector3.one * 0.2, CFrame.new(position), color)
	anchor.Transparency = 1
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(200, 40)
	billboard.AlwaysOnTop = true
	billboard.StudsOffset = Vector3.new(0, 2, 0)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.Parent = billboard
	billboard.Parent = anchor
	TweenService:Create(anchor, TweenInfo.new(1.4), { CFrame = CFrame.new(position + Vector3.new(0, 5, 0)) })
		:Play()
	TweenService:Create(label, TweenInfo.new(1.4), { TextTransparency = 1, TextStrokeTransparency = 1 })
		:Play()
	Debris:AddItem(anchor, 1.5)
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

local function showHitmarker(killed: boolean)
	makeGui()
	local marker = hitmarker
	if not marker then
		return
	end
	marker.TextColor3 = if killed then Color3.fromRGB(255, 90, 90) else Color3.new(1, 1, 1)
	marker.TextTransparency = 0
	TweenService:Create(marker, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
end

local function asVector(value: any): Vector3?
	return if typeof(value) == "Vector3" then value else nil
end

local function onFx(payload: any)
	if type(payload) ~= "table" or type(payload.kind) ~= "string" then
		return
	end
	local kind = payload.kind
	local position = asVector(payload.position)
	if kind == "Toast" and type(payload.text) == "string" then
		TrainEffectsClient.Toast(payload.text, if type(payload.tone) == "string" then payload.tone else nil)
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
		telegraph(
			position,
			if type(payload.radius) == "number" then payload.radius else 6,
			if type(payload.duration) == "number" then payload.duration else 1,
			color
		)
	elseif kind == "Damage" then
		local amount = if type(payload.amount) == "number" then payload.amount else 10
		flashScreen(Color3.fromRGB(200, 20, 20), math.clamp(amount / 120, 0.08, 0.3))
	elseif kind == "Hitmarker" then
		showHitmarker(payload.killed == true)
		if position and type(payload.amount) == "number" then
			popupText(
				position,
				tostring(payload.amount),
				if payload.killed then Color3.fromRGB(255, 90, 90) else Color3.new(1, 1, 1)
			)
		end
	elseif kind == "Horn" and position then
		burst(position + Vector3.new(0, 8, 0), Color3.new(1, 1, 1), 8, 0.6)
	elseif (kind == "Mutate" or kind == "Poof") and position then
		burst(position, Color3.fromRGB(120, 40, 140), 9, 0.6)
	elseif kind == "Burn" and position then
		burst(position, Color3.fromRGB(255, 140, 40), 5, 0.4)
	elseif kind == "Heal" and position then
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
	elseif kind == "BossIntro" and type(payload.name) == "string" then
		TrainEffectsClient.Toast(`⚠ {payload.name} ⚠`, "Danger")
	end
	local extra = TrainEffectsClient.FxHandlers[kind]
	if extra then
		extra(payload)
	end
end

-- Lighting ------------------------------------------------------------------------------------------

local function captureLighting()
	if savedLighting then
		return
	end
	local found = Lighting:FindFirstChildOfClass("Atmosphere")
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
	if atmo and saved.AtmosphereDensity then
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
		brightness = lerp(2, 1.1, progress)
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
	local emitter = snowEmitter
	if emitter then
		emitter.Rate = (if isNight then 260 else 50) * (1 + (1 - vis) * 2)
		emitter.Acceleration = if isNight then Vector3.new(-14, -6, -10) else Vector3.new(-3, -3, -2)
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
	part.Parent = workspace.CurrentCamera
	snowPart, snowEmitter = part, emitter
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

local function updateSpectator(folder: Folder)
	local _, humanoid = ClientRun.GetCharacterParts()
	local alive = humanoid ~= nil and humanoid.Health > 0
	if alive then
		deadSince = nil
		return
	end
	local now = os.clock()
	deadSince = deadSince or now
	if now - (deadSince :: number) < 2 then
		return
	end
	local train = folder:FindFirstChild("Train")
	local firstCar = train and train:FindFirstChild("Locomotive")
	local chassis = firstCar and firstCar:FindFirstChild("Chassis")
	local camera = workspace.CurrentCamera
	if chassis and chassis:IsA("BasePart") and camera.CameraSubject ~= chassis then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = chassis
	end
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
		label.Position = UDim2.new(0.5, 0, 0, 96)
		label.Size = UDim2.fromOffset(260, 36)
		label.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
		label.BackgroundTransparency = 0.35
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.4
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.Parent = makeGui()
		noticeLabel = label
	end
	local label = noticeLabel :: TextLabel
	label.Visible = true
	local bars = math.clamp(math.ceil(amount * 10), 1, 10)
	label.Text = `{if amount > 0.5 then "!!" else "?"} {string.rep("|", bars)}{string.rep(".", 10 - bars)}`
	label.TextColor3 = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 80, 80), amount)
end

local function step(dt: number)
	updateNotice()
	local folder = ClientRun.GetRunFolder()
	if not folder then
		if savedLighting then
			restoreLighting()
		end
		if snowPart then
			snowPart:Destroy()
			snowPart, snowEmitter = nil, nil
		end
		if lastBossVisible and bossFrame then
			bossFrame.Visible = false
			lastBossVisible = false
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
	updateSpectator(folder)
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
end

return TrainEffectsClient
