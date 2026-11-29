--!strict

type CustomFields = { [string]: string }

export type Transport<PlayerType> = {
	LogOnboardingFunnelStepEvent: (PlayerType, number, string, CustomFields) -> (),
	LogCustomEvent: (PlayerType, string, number, CustomFields) -> (),
}

local maxOnboardingStep = 100
local Logger = {}

function Logger.New<PlayerType>(transport: Transport<PlayerType>?, buildField: string, buildVersion: string)
	local fields: CustomFields = table.freeze({ [buildField] = buildVersion })

	return table.freeze({
		BuildVersion = buildVersion,
		Step = function(_self: unknown, player: PlayerType, index: number, name: string): boolean
			if transport == nil or index < 1 or index > maxOnboardingStep or index % 1 ~= 0 or name == "" then
				return false
			end

			local ok = pcall(transport.LogOnboardingFunnelStepEvent, player, index, name, fields)
			return ok
		end,
		Event = function(_self: unknown, player: PlayerType, name: string, value: number?): boolean
			local eventValue = value or 1
			if transport == nil or name == "" or not (eventValue > -math.huge and eventValue < math.huge) then
				return false
			end

			local ok = pcall(transport.LogCustomEvent, player, name, eventValue, fields)
			return ok
		end,
	})
end

return Logger
