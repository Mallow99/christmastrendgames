--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lore = require(ReplicatedStorage.Contracts.LoreConfig)
local DataService = require("./DataService")
local QuestService = require("./QuestService")

local function discover(player: Player, runId: string, noteId: string): boolean
	if player:GetAttribute("ExpressRunId") ~= runId or not Lore.ById[noteId] then
		return false
	end
	local profile = DataService.Get(player)
	if profile and profile.DiscoveredNotes[noteId] then
		return true
	end
	local accepted = DataService.EditEarned(player, function(data)
		if not data.DiscoveredNotes[noteId] then
			data.DiscoveredNotes[noteId] = true
			data.Stats.notesFound += 1
			QuestService.Record(data, "notesFound", 1)
		end
		return true
	end)
	if accepted then
		task.spawn(DataService.SaveUntil, player, function(snapshot)
			return snapshot.DiscoveredNotes ~= nil and snapshot.DiscoveredNotes[noteId] == true
		end)
	end
	return accepted
end

return table.freeze({ Discover = discover })
