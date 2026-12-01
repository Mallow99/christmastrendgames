--!strict

local Holiday = require("./HolidayConfig")

local Config = require("./MonetizationConfig")

local PromoCodes = {
	ById = Config.PublicCodes,
	Order = Config.PublicCodeOrder,
	Update = "22 elf classes · Field Journal · New train cars",
}

function PromoCodes.RewardFor(code: string): Config.CodeReward?
	return Config.PublicCodes[code] or Config.CreatorCodes[code]
end

function PromoCodes.IsActive(code: string, now: number): boolean
	local reward = PromoCodes.RewardFor(code)
	return reward ~= nil and (not reward.holidayOnly or Holiday.IsOpen(now))
end

return table.freeze(PromoCodes)
