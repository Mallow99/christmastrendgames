--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local ShopButton = require("./ShopButton")
local Ui = require("./Ui")

local rewards = Config.Advent.Rewards
local DailyRewardUiClient = {}

function DailyRewardUiClient.Start(screen: Ui.Screen)
	local player = Players.LocalPlayer
	local remote = Remotes.Get().DailyRewardAction
	local autoOpened = false
	local countdown: TextLabel? = nil

	local function secondsLeft(): number
		return math.max(0, math.ceil(ClientState.Get().adventAvailableAt - workspace:GetServerTimeNow()))
	end

	local function countdownText(remaining: number): string
		return string.format(
			"Next free claim in %dh %02dm %02ds",
			math.floor(remaining / 3600),
			math.floor(remaining / 60) % 60,
			remaining % 60
		)
	end

	local function open()
		autoOpened = true
		screen.Open("Daily", "12-Day Advent", function(body)
			local data = ClientState.Get()
			local day = data.adventClaimed + 1
			local remaining = secondsLeft()
			countdown = nil
			local function claim(action: string)
				remote:FireServer({ action = action, day = day })
			end
			if day > #rewards then
				Ui.Label(body, "Calendar complete", 36, 17, Ui.Color.Gold)
			elseif data.status ~= "Ready" then
				Ui.Label(body, "Claiming requires a writable save.", 40, 15, Ui.Color.Muted)
			elseif remaining == 0 then
				Ui.Button(body, string.format("Claim Day %d", day), function()
					claim("Claim")
				end, true)
			else
				countdown = Ui.Label(body, countdownText(remaining), 35, 16, Ui.Color.Gold)
				if data.adventEarlyUnlocks > 0 then
					Ui.Button(body, "Use an Early Unlock", function()
						claim("UseEarlyUnlock")
					end, true)
				elseif ShopButton.IsAvailable("BuyProduct", "AdventEarly") then
					ShopButton.Create(body, "BuyProduct", "AdventEarly", "Buy an Early Unlock")
					local text = Ui.Label(
						body,
						string.format(
							"Each unused Early Unlock becomes %d Ornaments when the calendar ends.",
							Config.Advent.CompletionOrnamentsPerCredit
						),
						0,
						14,
						Ui.Color.Muted
					)
					text.AutomaticSize = Enum.AutomaticSize.Y
				end
			end
			for index, reward in rewards do
				local status = if index < day
					then "Claimed"
					elseif index == #rewards then "Grand Prize"
					elseif index == 7 then "Milestone"
					elseif index == day then "Next"
					else ""
				local detail = string.format(
					"Day %d%s\n%s",
					index,
					if status == "" then "" else " · " .. status,
					Config.Advent.Describe(reward)
				)
				Ui.Label(
					body,
					detail,
					43,
					15,
					if index == day or index == 7 or index == #rewards then Ui.Color.Gold else Ui.Color.Ink
				)
			end
		end)
	end

	local function maybeOpen()
		local data = ClientState.Get()
		if
			not autoOpened
			and data.onboardingSeen
			and data.status == "Ready"
			and data.adventClaimed < #rewards
			and secondsLeft() == 0
			and screen.Active() == nil
			and player:GetAttribute("ExpressRunId") == nil
		then
			open()
		end
	end
	screen.Changed:Connect(maybeOpen)
	ClientState.Changed:Connect(function()
		if screen.Active() == "Daily" then
			open()
		else
			maybeOpen()
		end
	end)
	player:GetAttributeChangedSignal("ExpressRunId"):Connect(function()
		if player:GetAttribute("ExpressRunId") ~= nil and screen.Active() == "Daily" then
			screen.Close()
		end
	end)
	task.spawn(function()
		while screen.Gui.Parent do
			task.wait(1)
			if screen.Active() == "Daily" and countdown then
				local remaining = secondsLeft()
				if remaining == 0 then
					open()
				else
					countdown.Text = countdownText(remaining)
				end
			end
		end
	end)
	remote.OnClientEvent:Connect(function(payload)
		if payload.kind == "Message" and type(payload.text) == "string" then
			screen.Notice(payload.text)
		end
	end)
	return open
end

return table.freeze(DailyRewardUiClient)
