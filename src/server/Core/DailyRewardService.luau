--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DevClock = require(ReplicatedStorage.Utils.DevClock)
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
		local action, date = request.action, request.date
		if
			(action ~= "Claim" and action ~= "UseTicket")
			or type(date) ~= "string"
			or #date ~= 10
			or player:GetAttribute("ExpressRunId") ~= nil
		then
			return
		end
		local claimed, message = DataService.Edit(player, function(data)
			return Advent.Claim(data, DevClock.Epoch(), date, action == "UseTicket")
		end)
		if claimed then
			task.spawn(DataService.SaveUntil, player, function(snapshot: Types.Profile)
				return snapshot.CalendarClaims ~= nil and snapshot.CalendarClaims[date] == true
			end)
		end
		remote:FireClient(player, { kind = "Message", text = message })
	end)
end

return table.freeze(DailyRewardService)
