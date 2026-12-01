--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.DailyRewardConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
local DailyRewardUiClient = {}

function DailyRewardUiClient.Start(screen: Ui.Screen)
	local remote = Remotes.Get().DailyRewardAction
	local function open()
		screen.Open("Daily", "Daily rewards", function(body)
			local data = ClientState.Get()
			for index, reward in Config.Rewards do
				local item = if reward.ReviveTokens
					then "1 free revive token"
					else string.format("%d Ornaments", reward.Ornaments or 0)
				local nextReward = index == data.dailyDay
				Ui.Label(
					body,
					string.format("Day %d  ·  %s%s", index, item, if nextReward then "  ·  Next" else ""),
					29,
					15,
					if nextReward then Ui.Color.Gold else Ui.Color.Ink
				)
			end
			if data.status ~= "Ready" then
				Ui.Label(body, "Daily rewards need a writable save.", 44, 14, Ui.Color.Muted)
			elseif data.dailyClaimed then
				Ui.Label(body, "Come back after midnight UTC for the next reward.", 48, 14, Ui.Color.Muted)
			else
				Ui.Button(body, "Claim today's reward", function()
					remote:FireServer({ action = "Claim" })
				end, true)
			end
		end)
	end
	ClientState.Changed:Connect(function()
		if screen.Active() == "Daily" then
			open()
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
