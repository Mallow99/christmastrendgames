--!strict

export type Reward = { Ornaments: number?, ReviveTokens: number? }

local rewards: { Reward } = {
	{ Ornaments = 10 },
	{ Ornaments = 15 },
	{ ReviveTokens = 1 },
	{ Ornaments = 20 },
	{ Ornaments = 25 },
	{ Ornaments = 35 },
	{ Ornaments = 50 },
}
for _, reward in rewards do
	table.freeze(reward)
end

local DailyRewardConfig = { Rewards = table.freeze(rewards) }

function DailyRewardConfig.Day(now: number): number
	return math.floor(now / 86400)
end

function DailyRewardConfig.Next(lastDay: number, streak: number, today: number): number
	if lastDay == today or lastDay + 1 == today then
		return streak % #rewards + 1
	end
	return 1
end

return table.freeze(DailyRewardConfig)
