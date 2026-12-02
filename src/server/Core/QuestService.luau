--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DevClock = require(ReplicatedStorage.Utils.DevClock)
local DailyRewardConfig = require(ReplicatedStorage.Contracts.DailyRewardConfig)
local ClassConfig = require(ReplicatedStorage.Contracts.ClassConfig)
local QuestConfig = require(ReplicatedStorage.Contracts.QuestConfig)
local Types = require(ReplicatedStorage.Contracts.Types)
local DataService = require("./DataService")

local QuestService = {}

local function ensureDay(data: Types.Profile, day: number)
	if data.QuestDay < day then
		data.QuestDay = day
		data.Quests = {}
	end
end

function QuestService.Record(data: Types.Profile, metric: QuestConfig.Metric, value: number)
	local day = DailyRewardConfig.Day(DevClock.Epoch())
	ensureDay(data, day)
	if data.QuestDay == day then
		for _, quest in QuestConfig.ForDay(day) do
			if quest.metric == metric then
				local progress: Types.QuestProgress = data.Quests[quest.id] or { value = 0, claimed = false }
				if not progress.claimed then
					local updated = if metric == "farthestKm"
						then math.max(progress.value, value)
						else progress.value + value
					progress.value = math.min(updated, quest.target)
					data.Quests[quest.id] = progress
				end
			end
		end
	end

	local bestTitle = ""
	for _, milestone in QuestConfig.Milestones do
		if not data.Milestones[milestone.id] and data.Stats[milestone.metric] >= milestone.target then
			data.Milestones[milestone.id] = true
			data.Ornaments += milestone.ornaments
		end
		if data.Milestones[milestone.id] then
			bestTitle = milestone.title
		end
	end
	for key, class in ClassConfig.ById do
		if class.Milestone and data.Milestones[class.Milestone] then
			data.OwnedClasses[key] = true
		end
	end
	data.Title = bestTitle
end

function QuestService.Claim(player: Player, id: string): (boolean, string?)
	local day = DailyRewardConfig.Day(DevClock.Epoch())
	return DataService.Edit(player, function(data)
		if data.QuestDay == day then
			for _, quest in QuestConfig.ForDay(day) do
				if quest.id == id then
					local progress = data.Quests[id]
					if progress and not progress.claimed and progress.value >= quest.target then
						progress.claimed = true
						data.Ornaments += quest.ornaments
						return true, string.format("Quest complete. +%d Ornaments.", quest.ornaments)
					end
					break
				end
			end
		end
		return false, "This quest reward is unavailable."
	end)
end

return table.freeze(QuestService)
