--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Types = require(ReplicatedStorage.Contracts.Types)

local AdventProgress = {}

function AdventProgress.AddEarlyUnlock(data: Types.Profile)
	if data.Advent.claimed >= #Config.Advent.Rewards then
		data.Ornaments += Config.Advent.CompletionOrnamentsPerCredit
	else
		data.Advent.earlyUnlocks += 1
	end
end

function AdventProgress.Claim(
	data: Types.Profile,
	now: number,
	expectedDay: number,
	useCredit: boolean
): (boolean, string?)
	local progress = data.Advent
	local day = progress.claimed + 1
	local reward = Config.Advent.Rewards[day]
	if not reward then
		return false, "You finished the Advent calendar."
	elseif day ~= expectedDay then
		return false, "The calendar changed. Check the current reward."
	end
	if now < progress.availableAt then
		if not useCredit or progress.earlyUnlocks < 1 then
			return false, "This reward is still counting down."
		end
		progress.earlyUnlocks -= 1
	end

	data.Ornaments += reward.Ornaments or 0
	data.ReviveTokens += reward.Revives or 0
	data.ExtraCarCredits += reward.Cars or 0
	if reward.ClassId then
		data.OwnedClasses[reward.ClassId] = true
	end
	if reward.Livery then
		data.OwnedTrainLiveries[reward.Livery] = true
	end

	progress.claimed = day
	progress.availableAt = now + Config.Advent.WaitSeconds
	if day == #Config.Advent.Rewards then
		data.Ornaments += progress.earlyUnlocks * Config.Advent.CompletionOrnamentsPerCredit
		progress.earlyUnlocks = 0
		progress.availableAt = 0
	end
	return true, string.format("Advent Day %d claimed.", day)
end

return table.freeze(AdventProgress)
