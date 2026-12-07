--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Types = require(ReplicatedStorage.Contracts.Types)

local AdventProgress = {}

function AdventProgress.Claim(
	data: Types.Profile,
	now: number,
	date: string,
	useTicket: boolean
): (boolean, string?)
	if data.CalendarStartAt == 0 then
		data.CalendarStartAt = Config.Calendar.DayStart(now)
	end
	local day = Config.Calendar.ForStart(data.CalendarStartAt).ByDate[date]
	if not day or now < day.StartsAt then
		return false, "That date has not opened yet."
	end
	if data.CalendarClaims[date] then
		return false, "You already opened this date."
	end
	if now >= day.EndsAt then
		if not useTicket or data.CalendarTickets < 1 then
			return false, "This date needs one Missed Day Ticket."
		end
		data.CalendarTickets -= 1
	elseif useTicket then
		return false, "Today's reward is free to claim."
	end

	local reward = day.Reward
	data.Ornaments += reward.Ornaments or 0
	data.ReviveTokens += reward.Revives or 0
	data.ExtraCarCredits += reward.Cars or 0
	if reward.ClassId then
		data.OwnedClasses[reward.ClassId] = true
	end
	if reward.Livery then
		data.OwnedTrainLiveries[reward.Livery] = true
	end
	data.CalendarClaims[date] = true
	return true, day.Label .. " reward opened."
end

return table.freeze(AdventProgress)
