--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DevClock = require(ReplicatedStorage.Utils.DevClock)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local ShopButton = require("./ShopButton")
local Ui = require("./Ui")

local Calendar = Config.Calendar
local DailyRewardUiClient = {}

local function countdownText(target: number, now: number): string
	local remaining = math.max(0, math.ceil(target - now))
	local days = math.floor(remaining / 86400)
	if days > 0 then
		return string.format(
			"%dd %02dh %02dm",
			days,
			math.floor(remaining / 3600) % 24,
			math.floor(remaining / 60) % 60
		)
	end
	return string.format(
		"%02d:%02d:%02d",
		math.floor(remaining / 3600),
		math.floor(remaining / 60) % 60,
		remaining % 60
	)
end

function DailyRewardUiClient.Start(screen: Ui.Screen)
	local player = Players.LocalPlayer
	local remote = Remotes.Get().DailyRewardAction
	local autoOpened = false
	local season = "Christmas"
	local renderedDay = 0
	local countdown: TextLabel? = nil

	local function draw()
		local now = DevClock.ServerNow()
		renderedDay = math.floor((now - Calendar.Midnight) / 86400)
		local isNewYear = season == "NewYear"
		local days = if isNewYear then Calendar.NewYear else Calendar.Christmas
		local palette = {
			Base = Ui.Color.Night,
			Shade = Ui.Color.Panel,
			Ink = Ui.Color.Ink,
			Accent = if isNewYear then Ui.Color.Ice else Ui.Color.Gold,
		}
		screen.Open("Daily", "Holiday calendar", function(body)
			local data = ClientState.Get()
			local options = Ui.Row(body, "Seasons", 44)
			for _, option in
				{ { id = "Christmas", title = "Christmas" }, { id = "NewYear", title = "New Year" } }
			do
				Ui.Split(
					Ui.Button(options, option.title, function()
						season = option.id
						body.CanvasPosition = Vector2.zero
						draw()
					end, season == option.id),
					2
				)
			end
			local banner = Ui.Frame(body, "CalendarArtwork", UDim2.new(1, 0, 0, 94))
			Ui.Trim(banner, 8)
			banner.ClipsDescendants = true
			banner.BackgroundColor3 = palette.Base
			banner.BackgroundTransparency = 0
			Ui.Outline(banner, palette.Accent)
			local trim = Ui.ChristmasLights(banner, 12)
			trim.Position = UDim2.fromOffset(0, 2)
			local title = Ui.Label(
				banner,
				if isNewYear then "Midnight Express · 2027" else "Christmas Advent",
				36,
				20,
				palette.Ink
			)
			title.Position = UDim2.fromOffset(0, 16)
			title.TextXAlignment = Enum.TextXAlignment.Center
			title.Font = Enum.Font.Arcade
			title.ZIndex = 4
			local dates = if isNewYear then "Dec 26 – Jan 1" else "Dec 14 – 25"
			local subtitle = Ui.Label(banner, dates .. " · Central Time", 31, 14, palette.Accent)
			subtitle.Position = UDim2.fromOffset(0, 48)
			subtitle.TextXAlignment = Enum.TextXAlignment.Center
			subtitle.ZIndex = 4

			countdown = nil
			if isNewYear and now < Calendar.Midnight then
				countdown = Ui.Label(
					body,
					"Until midnight  ·  " .. countdownText(Calendar.Midnight, now),
					34,
					17,
					palette.Accent
				)
			elseif isNewYear and now < days[#days].EndsAt then
				Ui.Label(
					body,
					"Happy New Year! Claim the Midnight 2027 livery today.",
					40,
					15,
					palette.Accent
				)
			end

			local missed = Calendar.HasMissedDay(data.calendarClaims, now)
			if data.status ~= "Ready" then
				Ui.Label(body, "Claiming requires a writable save.", 40, 15, Ui.Color.Muted)
			elseif data.calendarTickets > 0 then
				Ui.Label(
					body,
					string.format(
						"%d Missed Day Tickets · choose a missed date in either tab",
						data.calendarTickets
					),
					42,
					14,
					palette.Accent
				)
			elseif
				missed
				and now < Calendar.CatchupSalesEnd
				and ShopButton.IsAvailable("BuyProduct", "CalendarCatchup")
			then
				ShopButton.Create(screen, body, "BuyProduct", "CalendarCatchup", "Buy a Missed Day Ticket")
				local caption = Ui.Label(
					body,
					"One ticket opens one missed date and gives that date's reward.",
					0,
					14,
					Ui.Color.Muted
				)
				caption.AutomaticSize = Enum.AutomaticSize.Y
			end

			for index, day in days do
				local claimed = data.calendarClaims[day.Id]
				local today = now >= day.StartsAt and now < day.EndsAt
				local past = now >= day.EndsAt
				local card = Ui.Frame(body, day.Id, UDim2.fromScale(1, 0))
				card.AutomaticSize = Enum.AutomaticSize.Y
				card.LayoutOrder = if today then 10 else 100 + index
				card.BackgroundColor3 = palette.Shade
				card.BackgroundTransparency = 0
				Ui.Trim(card, 6)
				Ui.Pad(card, 7)
				Ui.Stack(card, nil, 3)
				if day.Milestone or today then
					Ui.Outline(card, palette.Accent).Transparency = if today then 0.15 else 0.55
				end
				local status = if claimed
					then "Claimed"
					elseif today then "Free today"
					elseif past then "Missed"
					else "Upcoming"
				Ui.Label(
					card,
					day.Label .. "  ·  " .. status,
					24,
					16,
					if today or day.Milestone then palette.Accent else Ui.Color.Ink
				)
				local detail = Ui.Label(card, Calendar.Describe(day.Reward), 0, 14, Ui.Color.Ink)
				detail.AutomaticSize = Enum.AutomaticSize.Y
				if
					data.status == "Ready"
					and not claimed
					and (today or (past and data.calendarTickets > 0))
				then
					Ui.Button(
						card,
						if today then "Claim " .. day.Label else "Use 1 ticket for " .. day.Label,
						function()
							remote:FireServer({
								action = if today then "Claim" else "UseTicket",
								date = day.Id,
							})
						end,
						today
					)
				end
			end
		end)
	end

	local function open()
		autoOpened = true
		season = if DevClock.ServerNow() >= Calendar.NewYearStartsAt then "NewYear" else "Christmas"
		draw()
	end
	local function maybeOpen()
		local data = ClientState.Get()
		if
			autoOpened
			or not data.onboardingSeen
			or data.status ~= "Ready"
			or screen.Active()
			or player:GetAttribute("ExpressRunId") ~= nil
		then
			return
		end
		local now = DevClock.ServerNow()
		local days = if now >= Calendar.NewYearStartsAt then Calendar.NewYear else Calendar.Christmas
		for _, day in days do
			if now >= day.StartsAt and now < day.EndsAt and not data.calendarClaims[day.Id] then
				open()
				break
			end
		end
	end
	screen.Track(screen.Changed:Connect(maybeOpen))
	screen.Track(ClientState.Changed:Connect(function()
		if screen.Active() == "Daily" then
			draw()
		else
			maybeOpen()
		end
	end))
	screen.Track(player:GetAttributeChangedSignal("ExpressRunId"):Connect(function()
		if player:GetAttribute("ExpressRunId") ~= nil and screen.Active() == "Daily" then
			screen.Close()
		end
	end))
	task.spawn(function()
		while screen.Gui.Parent do
			task.wait(1)
			if screen.Active() == "Daily" then
				local now = DevClock.ServerNow()
				if renderedDay ~= math.floor((now - Calendar.Midnight) / 86400) then
					draw()
				elseif countdown then
					countdown.Text = "Until midnight  ·  " .. countdownText(Calendar.Midnight, now)
				end
			end
		end
	end)
	screen.Track(remote.OnClientEvent:Connect(function(payload)
		if payload.kind == "Message" and type(payload.text) == "string" then
			screen.Notice(payload.text)
		end
	end))
	return open
end

return table.freeze(DailyRewardUiClient)
