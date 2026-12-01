--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local DataService = require("./DataService")
local QuestService = require("./QuestService")
local GroupBonusService = require("./GroupBonusService")

local RunSettlement = {}
local returnToLobby: ((Player) -> ())? = nil
local lastNights: { [Player]: { runId: string, number: number } } = {}

function RunSettlement.SetLobbyReturn(callback: (Player) -> ())
	returnToLobby = callback
	Players.PlayerRemoving:Connect(function(player)
		lastNights[player] = nil
	end)
end

local function finite(value: number): boolean
	return type(value) == "number" and value >= 0 and value < math.huge
end

function RunSettlement.RecordNight(player: Player, runId: string, nightNumber: number): boolean
	if
		player.Parent ~= Players
		or player:GetAttribute("ExpressRunId") ~= runId
		or not finite(nightNumber)
		or nightNumber < 1
		or nightNumber % 1 ~= 0
	then
		return false
	end
	local previous = lastNights[player]
	if previous and previous.runId == runId and nightNumber <= previous.number then
		return false
	end
	local recorded = DataService.EditEarned(player, function(data)
		data.Stats.nightsSurvived += 1
		QuestService.Record(data, "nightsSurvived", 1)
		return true
	end)
	if recorded then
		lastNights[player] = { runId = runId, number = nightNumber }
	end
	return recorded
end

function RunSettlement.Finish(player: Player, runId: string, result: Types.RunEnded): boolean
	if player.Parent ~= Players or player:GetAttribute("ExpressRunId") ~= runId or not returnToLobby then
		return false
	end
	if
		type(result) ~= "table"
		or not finite(result.distanceKm)
		or not finite(result.kidsRescued)
		or not finite(result.ornamentsEarned)
		or type(result.victory) ~= "boolean"
	then
		return false
	end
	local distance = math.min(result.distanceKm, GameConfig.RouteDistanceKm)
	local kids = math.floor(result.kidsRescued)
	local payout = 0
	local accepted = DataService.EditEarned(player, function(data)
		if data.ProcessedRuns[runId] then
			return false
		end
		payout = math.floor(
			result.ornamentsEarned
					* (if data.Entitlements.DoubleOrnaments then 2 else 1)
					* GroupBonusService.Multiplier(player)
				+ 1e-9
		)
		data.ProcessedRuns[runId] = true
		data.Ornaments += payout
		data.Stats.kidsRescued += kids
		data.Stats.farthestKm = math.max(distance, data.Stats.farthestKm)
		if result.victory then
			data.Stats.sanctuaryWins += 1
		end
		QuestService.Record(data, "kidsRescued", kids)
		QuestService.Record(data, "farthestKm", distance)
		return true
	end)
	if not accepted then
		return false
	end
	lastNights[player] = nil
	Remotes.Get().RunEnded:FireClient(player, {
		victory = result.victory,
		distanceKm = distance,
		kidsRescued = kids,
		ornamentsEarned = payout,
	})
	returnToLobby(player)
	return true
end

return table.freeze(RunSettlement)
