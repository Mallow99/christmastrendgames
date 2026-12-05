--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Art = require(ReplicatedStorage.Contracts.SeasonalArt)
local ParticleBudget = require(ReplicatedStorage.Utils.ParticleBudget)
local Calendar = Config.Calendar

local SeasonalLobby = {}

function SeasonalLobby.BurstEmitter(parent: BasePart, accent: Color3): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = ParticleBudget.LobbyEmitterName
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(accent, Color3.fromRGB(255, 223, 147))
	emitter.LightEmission = 0.85
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(1.2, 2.7)
	emitter.Speed = NumberRange.new(15, 34)
	emitter.Acceleration = Vector3.new(0, -13, 0)
	emitter.Drag = 1.5
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-65, 65)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.8),
		NumberSequenceKeypoint.new(0.25, 0.9),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Parent = parent
	return emitter
end

function SeasonalLobby.Start(label: TextLabel, fireworks: { ParticleEmitter })
	local surface = label.Parent
	if not surface then
		return
	end
	label.Size = UDim2.fromScale(0.59, 0.76)
	label.Position = UDim2.fromScale(0.205, 0.12)
	label.ZIndex = 4
	local finalDayEnds = Calendar.NewYear[#Calendar.NewYear].EndsAt
	local field: Frame? = nil
	local lastSeason: string? = nil
	local celebrated = false
	local function update()
		local now = workspace:GetServerTimeNow()
		local isNewYear = now >= Calendar.NewYearStartsAt
		local season = if isNewYear then "NewYear" else "Christmas"
		local palette = Art.Palettes[season]
		if lastSeason ~= season then
			lastSeason = season
			if field then
				field:Destroy()
			end
			field = Art.Paint(surface, palette.Base, palette.Shade, palette.Accent, palette.Pattern)
			label.TextColor3 = palette.Ink
		end

		if not isNewYear then
			label.Text = "CHRISTMAS ADVENT\nDEC 14–25\nGOLDEN POLAR EXPRESS"
		elseif now < Calendar.Midnight then
			local remaining = math.ceil(Calendar.Midnight - now)
			label.Text = string.format(
				"MIDNIGHT EXPRESS\n%dd %02dh %02dm %02ds\nUNTIL 2027",
				math.floor(remaining / 86400),
				math.floor(remaining / 3600) % 24,
				math.floor(remaining / 60) % 60,
				remaining % 60
			)
		elseif now < finalDayEnds then
			label.Text = "HAPPY NEW YEAR!\nCLAIM MIDNIGHT 2027 TODAY"
		else
			label.Text = "HOLIDAY CALENDAR\nOPEN PAST REWARDS"
		end

		if not celebrated and now >= Calendar.Midnight and now < Calendar.Midnight + 15 then
			celebrated = true
			task.spawn(function()
				for _ = 1, 4 do
					for _, emitter in fireworks do
						if emitter.Parent then
							emitter:SetAttribute(
								ParticleBudget.LobbyBurstAtAttribute,
								workspace:GetServerTimeNow()
							)
						end
					end
					task.wait(2)
				end
			end)
		end
	end
	update()
	if workspace:GetServerTimeNow() < finalDayEnds then
		task.spawn(function()
			while surface.Parent do
				task.wait(1)
				if not surface.Parent then
					break
				end
				update()
				if workspace:GetServerTimeNow() >= finalDayEnds then
					break
				end
			end
		end)
	end
end

return table.freeze(SeasonalLobby)
