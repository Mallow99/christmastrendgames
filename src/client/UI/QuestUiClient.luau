--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DevClock = require(ReplicatedStorage.Utils.DevClock)
local DailyRewardConfig = require(ReplicatedStorage.Contracts.DailyRewardConfig)
local QuestConfig = require(ReplicatedStorage.Contracts.QuestConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
local QuestUiClient = {}

function QuestUiClient.Start(screen: Ui.Screen)
	local shop = Remotes.Get().ShopAction
	local function open()
		screen.Open("Quests", "Quests & milestones", function(body)
			local data = ClientState.Get()
			local today = DailyRewardConfig.Day(DevClock.Epoch())
			Ui.Label(body, "Daily quests", 29, 18, Ui.Color.Gold)
			Ui.Label(
				body,
				"Rescues and route distance count when you finish a run. Quests rotate at midnight UTC.",
				45,
				14,
				Ui.Color.Muted
			)
			for _, quest in QuestConfig.ForDay(today) do
				local progress = if data.questDay == today then data.quests[quest.id] else nil
				local value = if progress then progress.value else 0
				Ui.Label(
					body,
					string.format("%s  ·  %g / %g", quest.text, math.floor(value * 10) / 10, quest.target),
					27,
					16
				)
				if progress and progress.claimed then
					Ui.Label(body, "Reward claimed", 24, 14, Ui.Color.Ice)
				elseif value >= quest.target and data.status == "Ready" then
					Ui.Button(body, string.format("Claim %d Ornaments", quest.ornaments), function()
						shop:FireServer({ action = "ClaimQuest", key = quest.id })
					end, true)
				else
					Ui.Label(
						body,
						string.format("Reward · %d Ornaments", quest.ornaments),
						22,
						14,
						Ui.Color.Muted
					)
				end
			end

			Ui.Label(body, "Lifetime milestones", 31, 18, Ui.Color.Gold)
			for _, milestone in QuestConfig.Milestones do
				local value = if data.stats then data.stats[milestone.metric] else 0
				local earned = data.milestones[milestone.id] == true
				Ui.Label(
					body,
					string.format(
						"%s  ·  %s",
						milestone.text,
						if earned
							then "Earned"
							else string.format("%g / %g", math.floor(value), milestone.target)
					),
					27,
					15
				)
				Ui.Label(
					body,
					string.format("%s  ·  %d Ornaments", milestone.title, milestone.ornaments),
					24,
					14,
					if earned then Ui.Color.Ice else Ui.Color.Muted
				)
			end
		end)
	end
	screen.Track(ClientState.Changed:Connect(function()
		if screen.Active() == "Quests" then
			open()
		end
	end))
	task.spawn(function()
		local lastDay = DailyRewardConfig.Day(DevClock.Epoch())
		while screen.Gui.Parent do
			task.wait(30)
			local today = DailyRewardConfig.Day(DevClock.Epoch())
			if today ~= lastDay then
				lastDay = today
				if screen.Active() == "Quests" then
					open()
				end
			end
		end
	end)
	return open
end

return table.freeze(QuestUiClient)
