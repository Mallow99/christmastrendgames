--!strict

local Holiday = require("./HolidayConfig")

export type Reward = { ornaments: number?, reviveTokens: number?, holidayOnly: boolean? }

local codes: { [string]: Reward } = {
	NORTHPOLE = table.freeze({ ornaments = 20 }),
	RESCUE = table.freeze({ ornaments = 15 }),
	SANTA2026 = table.freeze({ reviveTokens = 1, holidayOnly = true }),
}

local PromoCodes = {
	ById = table.freeze(codes),
	Order = table.freeze({ "NORTHPOLE", "RESCUE", "SANTA2026" }),
	Update = "22 elf classes · Field Journal · New train cars",
}

function PromoCodes.IsActive(code: string, now: number): boolean
	local reward = codes[code]
	return reward ~= nil and (not reward.holidayOnly or Holiday.IsOpen(now))
end

return table.freeze(PromoCodes)
