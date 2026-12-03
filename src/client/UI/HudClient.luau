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

local HudClient = {}

function HudClient.Start(screen: Ui.Screen, openTrainShop: () -> (), openJournal: () -> ())
	local events = Remotes.Get()
	local panel = Ui.Frame(screen.Gui, "RunDashboard", UDim2.new(0.94, 0, 0, 131))
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0, 8)
	panel.BackgroundColor3 = Ui.Color.Night
	panel.BackgroundTransparency = 0.07
	panel.Visible = false
	Ui.Trim(panel, 12)
	Ui.Outline(panel, Ui.Color.Edge)
	local bounds = Instance.new("UISizeConstraint")
	bounds.MaxSize = Vector2.new(630, 131)
	bounds.Parent = panel
	Ui.Pad(panel, 9)
	Ui.Stack(panel, nil, 5)

	local top = Ui.Row(panel, "Motion", 28)
	local route = Ui.Label(top, "", 28, 16, Ui.Color.Gold)
	route.Size = UDim2.new(0.42, -5, 1, 0)
	route.Font = Enum.Font.GothamBlack
	local speed = Ui.Label(top, "", 28, 13)
	speed.Size = UDim2.new(0.23, -5, 1, 0)
	local time = Ui.Label(top, "", 28, 13, Ui.Color.Ice)
	time.Size = UDim2.new(0.35, -6, 1, 0)
	time.TextXAlignment = Enum.TextXAlignment.Right

	local fuelTrack = Ui.Frame(panel, "FuelTrack", UDim2.new(1, 0, 0, 22))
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
	Ui.Trim(gauge, 6)
	local fuel = Ui.Label(fuelTrack, "", 22, 13)
	fuel.TextXAlignment = Enum.TextXAlignment.Center
	fuel.ZIndex = gauge.ZIndex + 1

	local lower = Ui.Row(panel, "PassengersAndCash", 44)
	-- Reserve two fixed touch targets and the four gaps before dividing up the remaining width.
	local reservedWidth = 58 + 46 + 4 * 8
	local capacity = Ui.Label(lower, "", 44, 13)
	capacity.Size = UDim2.new(0.3, -0.3 * reservedWidth, 1, 0)
	local bucks = Ui.Label(lower, "", 44, 13, Ui.Color.Gold)
	bucks.Size = UDim2.new(0.35, -0.35 * reservedWidth, 1, 0)
	local buy = Ui.Button(lower, "Buy Extra Car", openTrainShop)
	buy.Size = UDim2.new(0.35, -0.35 * reservedWidth, 1, 0)
	local journal = Ui.Button(lower, "Journal", openJournal)
	journal.Size = UDim2.fromOffset(58, 44)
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

	local subtitle = Ui.Frame(screen.Gui, "RunSubtitle", UDim2.new(0.88, 0, 0, 58))
	local subtitleText = Ui.Label(subtitle, "", 58, 14, Ui.Color.Gold)
	subtitleText.TextXAlignment = Enum.TextXAlignment.Center
	subtitle.AnchorPoint = Vector2.new(0.5, 0)
	subtitle.Position = UDim2.new(0.5, 0, 0, 145)
	subtitle.BackgroundTransparency = 0.12
	subtitle.BackgroundColor3 = Ui.Color.Night
	subtitle.Visible = false
	Ui.Trim(subtitle, 8)
	local subtitleBounds = Instance.new("UISizeConstraint")
	subtitleBounds.MaxSize = Vector2.new(590, 58)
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
	local cueId = 0
	local function cue(text: string, seconds: number, skippable: boolean?)
		cueId += 1
		local id = cueId
		subtitle.Visible = true
		subtitleText.Text = text
		subtitleText.Size = UDim2.new(1, if skippable then -60 else -7, 0, 58)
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
		route.Text = string.format(
			"%.1f / %g km",
			update.distanceKm,
			update.routeDistanceKm or GameConfig.RouteDistanceKm
		)
		speed.Text = string.format("Speed %d", math.round(update.speed))
		local seconds = math.max(0, math.ceil(update.timeRemaining))
		time.Text = string.format(
			"%s  %d:%02d",
			if update.isNight then "Night" else "Day",
			math.floor(seconds / 60),
			seconds % 60
		)
		local percent = math.clamp(update.fuelPct, 0, 100)
		gauge.Size = UDim2.fromScale(percent / 100, 1)
		gauge.BackgroundColor3 = if percent <= 20 then Ui.Color.Red else Ui.Color.Pine
		updateAlerts(percent, update.isNight)
		fuel.Text = string.format("%s  %d%%", if lowFuel then "Low fuel" else "Fuel", math.round(percent))
		capacity.Text = string.format("Kids  %d / %d", update.passengersOnboard, update.maxSeats)
		bucks.Text = string.format("%d Jingle Bucks", update.jingleBucks)
		local full = update.maxSeats > 0 and update.passengersOnboard >= update.maxSeats
		buy.Text = if full then "Buy Extra Car!" else "Train Shop"
		buy.BackgroundColor3 = if full then Ui.Color.Pine else Ui.Color.Panel
	end)

	local function clearRunHud()
		panel.Visible = false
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
			subtitle.Visible = false
			clearAlerts()
		end
	end)
	return cue
end

return table.freeze(HudClient)
