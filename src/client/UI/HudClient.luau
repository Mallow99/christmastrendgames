--!strict

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local Summary = require("./RunSummaryUiClient")
local Ui = require("./Ui")
local PixelStyle = require("./PixelStyle")
local UserInputService = game:GetService("UserInputService")

local HudClient = {}

function HudClient.Start(screen: Ui.Screen, openTrainShop: () -> (), openJournal: () -> ())
	local events = Remotes.Get()
	local panel = Ui.Frame(screen.Gui, "RunDashboard", UDim2.fromOffset(296, 102))
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -10, 0, 8)
	panel.BackgroundColor3 = Ui.Color.Night
	panel.BackgroundTransparency = 0
	panel.Visible = false
	Ui.Trim(panel, 10)
	Ui.Outline(panel, Ui.Color.Edge)
	local bounds = Instance.new("UISizeConstraint")
	bounds.MinSize = Vector2.new(0, 102)
	bounds.MaxSize = Vector2.new(296, 102)
	bounds.Parent = panel
	Ui.Pad(panel, 6)
	Ui.Stack(panel, nil, 4)

	local top = Ui.Row(panel, "Motion", 20)
	local route = Ui.Label(top, "", 20, 14, Ui.Color.Gold)
	route.Size = UDim2.new(0.42, -4, 1, 0)
	route.Font = Enum.Font.Code
	local speed = Ui.Label(top, "", 20, 12)
	speed.Size = UDim2.new(0.24, -4, 1, 0)
	local time = Ui.Label(top, "", 20, 12, Ui.Color.Ice)
	time.Size = UDim2.new(0.34, -4, 1, 0)
	time.TextXAlignment = Enum.TextXAlignment.Right

	local fuelTrack = Ui.Frame(panel, "FuelTrack", UDim2.new(1, 0, 0, 16))
	fuelTrack.BackgroundTransparency = 0
	fuelTrack.BackgroundColor3 = Ui.Color.Panel
	fuelTrack.ClipsDescendants = true
	Ui.Trim(fuelTrack, 6)
	local fuelStroke = Ui.Outline(fuelTrack, Ui.Color.Red)
	fuelStroke.Thickness = 2
	fuelStroke.Transparency = 1
	local gauge = Ui.Frame(fuelTrack, "Fuel", UDim2.fromScale(1, 1))
	gauge.BackgroundTransparency = 0
	gauge.BackgroundColor3 = Ui.Color.Pine
	-- No outline on the variable-width fill.
	local fuel = Ui.Label(fuelTrack, "", 16, 12)
	fuel.TextXAlignment = Enum.TextXAlignment.Center
	fuel.ZIndex = gauge.ZIndex + 1

	local lower = Ui.Row(panel, "PassengersAndCash", 44)
	-- Reserve two fixed touch targets and the three gaps before dividing up the remaining width.
	local reservedWidth = 58 + 46 + 3 * 8
	local capacity = Ui.Label(lower, "", 44, 12)
	capacity.Size = UDim2.new(0.42, -0.42 * reservedWidth, 1, 0)
	local buy = Ui.Button(lower, "Shop", openTrainShop)
	buy.Size = UDim2.new(0.58, -0.58 * reservedWidth, 1, 0)
	local journal = Ui.Button(lower, "Log", openJournal)
	journal.Size = UDim2.fromOffset(58, 44)

	-- Mid-left Dead Rails-style currency readout so it never crowds top-center or top-right.
	local bucks = Ui.Label(screen.Gui, "", 32, 20, Ui.Color.Gold)
	bucks.Name = "RunCurrency"
	bucks.AnchorPoint = Vector2.new(0, 0.5)
	bucks.Position = UDim2.new(0, 14, 0.5, 0)
	bucks.Size = UDim2.fromOffset(152, 32)
	bucks.Font = Enum.Font.Arcade
	bucks.TextStrokeColor3 = Color3.new(0, 0, 0)
	bucks.TextStrokeTransparency = 1
	bucks.BackgroundColor3 = Ui.Color.Night
	bucks.BackgroundTransparency = 0
	Ui.Outline(bucks, Ui.Color.Gold)
	PixelStyle.Bezel(bucks, Ui.Color.Edge)
	bucks.TextXAlignment = Enum.TextXAlignment.Center
	bucks.Visible = false

	local badges = Ui.Label(screen.Gui, "", 0, 12, Ui.Color.Ice)
	badges.Name = "RunBadges"
	badges.AnchorPoint = Vector2.new(0, 0)
	badges.Position = UDim2.new(0, 14, 0.5, 22)
	badges.Size = UDim2.fromOffset(152, 0)
	badges.AutomaticSize = Enum.AutomaticSize.Y
	badges.TextWrapped = true
	badges.Font = Enum.Font.Arcade
	badges.TextStrokeColor3 = Color3.new(0, 0, 0)
	badges.TextStrokeTransparency = 1
	badges.BackgroundColor3 = Ui.Color.Night
	badges.BackgroundTransparency = 0
	Ui.Outline(badges, Ui.Color.Edge)
	badges.TextXAlignment = Enum.TextXAlignment.Center
	badges.Visible = false

	local function refreshBadges()
		local localPlayer = Players.LocalPlayer
		local rows: { string } = {}
		local armorPct = (if localPlayer:GetAttribute("KnitHelmet") then 12 else 0)
			+ (if localPlayer:GetAttribute("PaddedCoat") then 23 else 0)
			+ (if localPlayer:GetAttribute("FrostChestplate") then 20 else 0)
		if armorPct > 0 then
			table.insert(rows, `ARMOR {armorPct}%`)
		end
		local runId = localPlayer:GetAttribute("ExpressRunId")
		local runsFolder = workspace:FindFirstChild("ExpressRuns")
		local runFolder = if type(runId) == "string" and runsFolder
			then runsFolder:FindFirstChild(runId)
			else nil
		local bonds = if runFolder then runFolder:GetAttribute("CandyBonds") else nil
		if type(bonds) == "number" and bonds > 0 then
			table.insert(rows, `BONDS x{bonds}`)
		end
		local weight = localPlayer:GetAttribute("CargoWeight")
		if type(weight) == "number" and weight >= 10 then
			table.insert(rows, `HEAVY {weight} lb`)
		end
		local character = localPlayer.Character
		local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local seat = if hum then hum.SeatPart else nil
		if seat and (seat.Name == "ReindeerSeat" or seat:GetAttribute("ReindeerMount") == true) then
			table.insert(rows, "MOUNTED")
		end
		badges.Visible = panel.Visible and #rows > 0
		if #rows > 0 then
			badges.Text = table.concat(rows, "\n")
		end
	end
	-- Leaving forfeits this run's Ornaments, so it asks first (kids tap everything).
	local leave = Ui.Button(lower, "Leave", function()
		screen.Open("LeaveRun", "Leave the train?", function(body)
			local warning = Ui.Label(
				body,
				"You'll go back to the lodge and won't earn this run's Ornaments. Your crew keeps riding.",
				0,
				15
			)
			warning.AutomaticSize = Enum.AutomaticSize.Y
			Ui.Button(body, "Keep riding", screen.Close, true)
			Ui.Button(body, "Back to the lodge", function()
				screen.Close()
				events.PartyAction:FireServer({ action = "LeaveRun" })
			end)
		end)
	end)
	leave.Size = UDim2.fromOffset(46, 44)

	local subtitle = Ui.Frame(screen.Gui, "RunSubtitle", UDim2.new(0.7, 0, 0, 52))
	local subtitleText = Ui.Label(subtitle, "", 44, 14, Ui.Color.Ink)
	subtitleText.TextXAlignment = Enum.TextXAlignment.Center
	subtitle.AnchorPoint = Vector2.new(0.5, 1)
	subtitle.Position = UDim2.new(0.5, 0, 1, -110)
	subtitle.BackgroundTransparency = 0
	subtitle.BackgroundColor3 = Ui.Color.Night
	subtitle.Visible = false
	Ui.Trim(subtitle, 8)
	Ui.Outline(subtitle, Ui.Color.Edge)
	local subtitleBounds = Instance.new("UISizeConstraint")
	subtitleBounds.MaxSize = Vector2.new(560, 44)
	subtitleBounds.Parent = subtitle
	local skip = Ui.Button(subtitle, "Skip", function()
		subtitle.Visible = false
	end)
	skip.AnchorPoint = Vector2.new(1, 0.5)
	skip.Position = UDim2.new(1, -3, 0.5, 0)
	skip.Size = UDim2.fromOffset(54, 44)
	skip.Visible = false
	local textPadding = Instance.new("UIPadding")
	textPadding.PaddingLeft = UDim.new(0, 7)
	textPadding.Parent = subtitleText
	local compactSubtitle = false
	local function refreshVisibility()
		bucks.Visible = panel.Visible and not (compactSubtitle and subtitle.Visible)
		screen.Gui:SetAttribute("CompactSubtitle", compactSubtitle and subtitle.Visible)
	end
	subtitle:GetPropertyChangedSignal("Visible"):Connect(refreshVisibility)
	local function refreshLayout()
		local viewport = screen.Gui.AbsoluteSize
		if viewport.X <= 0 or viewport.Y <= 0 then
			return
		end
		local layout = PixelStyle.Layout(
			viewport.X,
			viewport.Y,
			UserInputService.PreferredInput == Enum.PreferredInput.Touch
		)
		compactSubtitle = layout.CompactSubtitle
		PixelStyle.Place(bucks, layout.Currency)
		PixelStyle.Place(panel, layout.Dashboard)
		PixelStyle.Place(subtitle, layout.Subtitle)
		refreshVisibility()
	end
	screen.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshLayout)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshLayout)
	refreshLayout()
	local cueId = 0
	local function cue(text: string, seconds: number, skippable: boolean?)
		cueId += 1
		local id = cueId
		subtitle.Visible = true
		subtitleText.Text = text
		subtitleText.Size = UDim2.new(1, if skippable then -60 else -7, 0, 44)
		skip.Visible = skippable == true
		task.delay(seconds, function()
			if cueId == id then
				subtitle.Visible = false
			end
		end)
	end

	local lowFuel = false
	local night = false
	local nightPulse: Tween? = nil
	local fuelPulse: Tween? = nil
	local function clearAlerts()
		if fuelPulse then
			fuelPulse:Cancel()
			fuelPulse = nil
		end
		if nightPulse then
			nightPulse:Cancel()
			nightPulse = nil
		end
		lowFuel = false
		night = false
		fuelStroke.Transparency = 1
		time.TextColor3 = Ui.Color.Ice
	end
	local function updateAlerts(percent: number, isNight: boolean)
		local low = percent <= 20
		if low ~= lowFuel then
			lowFuel = low
			if fuelPulse then
				fuelPulse:Cancel()
				fuelPulse = nil
			end
			fuelStroke.Transparency = if low then 0.09 else 1
			if low and not GuiService.ReducedMotionEnabled then
				local pulse = TweenService:Create(
					fuelStroke,
					TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Transparency = 0.78 }
				)
				fuelPulse = pulse
				pulse:Play()
			end
		end
		if isNight ~= night then
			night = isNight
			if nightPulse then
				nightPulse:Cancel()
				nightPulse = nil
			end
			time.TextColor3 = if isNight then Ui.Color.Gold else Ui.Color.Ice
			if isNight and not GuiService.ReducedMotionEnabled then
				local pulse = TweenService:Create(
					time,
					TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 2, true),
					{ TextColor3 = Ui.Color.Ink }
				)
				nightPulse = pulse
				pulse:Play()
			end
		end
	end

	events.RunHudUpdate.OnClientEvent:Connect(function(update: Types.RunHudUpdate)
		panel.Visible = true
		refreshVisibility()
		route.Text = string.format(
			"%.1f / %g km",
			update.distanceKm,
			update.routeDistanceKm or GameConfig.RouteDistanceKm
		)
		speed.Text = string.format("%d spd", math.round(update.speed))
		local seconds = math.max(0, math.ceil(update.timeRemaining))
		time.Text = string.format(
			"%s %d:%02d",
			if update.isNight then "Night" else "Day",
			math.floor(seconds / 60),
			seconds % 60
		)
		local percent = math.clamp(update.fuelPct, 0, 102)
		gauge.Size = UDim2.fromScale(percent / 100, 1)
		gauge.BackgroundColor3 = if percent <= 20 then Ui.Color.Red else Ui.Color.Pine
		updateAlerts(percent, update.isNight)
		fuel.Text = string.format("%s %d%%", if lowFuel then "Low fuel" else "Fuel", math.round(percent))
		capacity.Text = string.format("Kids %d/%d", update.passengersOnboard, update.maxSeats)
		bucks.Text = string.format("$%d JB", update.jingleBucks)
		local full = update.maxSeats > 0 and update.passengersOnboard >= update.maxSeats
		buy.Text = if full then "Car +" else "Shop"
		buy.BackgroundColor3 = if full then Ui.Color.Pine else Ui.Color.Panel
		refreshBadges()
	end)

	local function clearRunHud()
		panel.Visible = false
		bucks.Visible = false
		badges.Visible = false
		subtitle.Visible = false
		clearAlerts()
	end
	events.RunEnded.OnClientEvent:Connect(clearRunHud)
	events.ShopAction.OnClientEvent:Connect(function(payload)
		if payload.kind ~= "RunResult" then
			return
		end
		clearRunHud()
		Summary.Render(screen, payload.result, payload.rewardRecorded == true, payload.starterOffer == true)
	end)

	Players.LocalPlayer:GetAttributeChangedSignal("ExpressRunId"):Connect(function()
		if Players.LocalPlayer:GetAttribute("ExpressRunId") == nil then
			if screen.Active() == "LeaveRun" then
				screen.Close()
			end
			panel.Visible = false
			bucks.Visible = false
			badges.Visible = false
			subtitle.Visible = false
			clearAlerts()
		end
	end)
	return cue
end

return table.freeze(HudClient)
