--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage.Contracts.Types)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Advent = require("./AdventProgress")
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
		local action, day = request.action, request.day
		if
			(action ~= "Claim" and action ~= "UseEarlyUnlock")
			or type(day) ~= "number"
			or player:GetAttribute("ExpressRunId") ~= nil
		then
			return
		end
		local claimed, message = DataService.Edit(player, function(data)
			return Advent.Claim(data, os.time(), day, action == "UseEarlyUnlock")
		end)
		if claimed then
			task.spawn(DataService.SaveUntil, player, function(snapshot: Types.Profile)
				return snapshot.Advent ~= nil and snapshot.Advent.claimed >= day
			end)
		end
		remote:FireClient(player, { kind = "Message", text = message })
	end)
end

return table.freeze(DailyRewardService)
