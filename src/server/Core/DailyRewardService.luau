--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.DailyRewardConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local DataService = require("./DataService")
local RateLimiter = require("./RateLimiter")

local DailyRewardService = {}

function DailyRewardService.Start()
	local remote = Remotes.Get().DailyRewardAction
	local allow = RateLimiter.New(4, 1)
	remote.OnServerEvent:Connect(function(player, request)
		if not allow(player) or type(request) ~= "table" then
			return
		end
		if request.action == "Sync" then
			DataService.Publish(player)
		elseif request.action == "Claim" then
			local today = Config.Day(os.time())
			local rewardText = ""
			local ok, reason = DataService.Edit(player, function(data)
				if data.Daily.lastDay >= today then
					return false, "Today's reward is already claimed."
				end
				local day = Config.Next(data.Daily.lastDay, data.Daily.streak, today)
				local reward = Config.Rewards[day]
				data.Ornaments += reward.Ornaments or 0
				data.ReviveTokens += reward.ReviveTokens or 0
				data.Daily = { lastDay = today, streak = day }
				rewardText = if reward.ReviveTokens
					then "1 free revive token"
					else tostring(reward.Ornaments) .. " Ornaments"
				return true
			end)
			remote:FireClient(
				player,
				{ kind = "Message", text = if ok then "Claimed " .. rewardText .. "." else reason }
			)
		end
	end)
	-- Refresh claim availability for players present through midnight UTC.
	task.spawn(function()
		local observed = Config.Day(os.time())
		while true do
			task.wait(30)
			local current = Config.Day(os.time())
			if current ~= observed then
				observed = current
				for _, player in game:GetService("Players"):GetPlayers() do
					DataService.Publish(player)
				end
			end
		end
	end)
end

return table.freeze(DailyRewardService)
