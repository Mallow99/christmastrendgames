--!strict

type CustomFields = { [string]: string }

export type Transport<PlayerType> = {
	LogOnboardingFunnelStepEvent: (PlayerType, number, string, CustomFields) -> (),
	LogCustomEvent: (PlayerType, string, number, CustomFields) -> (),
}

export type ExpressStep =
	"JoinedLobby"
	| "BoardedCrew"
	| "DepartedDepot"
	| "FirstGiftOrCoal"
	| "FirstSafeStop"
	| "FirstRunSettled"

local maxOnboardingStep = 100
local expressSteps = table.freeze({
	"Joined Lobby",
	"Boarded Crew",
	"Departed Depot",
	"First Gift/Coal Action",
	"First Safe Stop Reached",
	"First Run Settled",
})
local expressIndices: { [ExpressStep]: number } = table.freeze({
	JoinedLobby = 1,
	BoardedCrew = 2,
	DepartedDepot = 3,
	FirstGiftOrCoal = 4,
	FirstSafeStop = 5,
	FirstRunSettled = 6,
})

local Logger = {}

local function stepBit(index: number): number
	return bit32.lshift(1, index - 1)
end

function Logger.MarkExpressStep(observed: number, step: ExpressStep): number
	return bit32.bor(observed, stepBit(expressIndices[step]))
end

function Logger.New<PlayerType>(transport: Transport<PlayerType>?, buildField: string, buildVersion: string)
	local fields: CustomFields = table.freeze({ [buildField] = buildVersion })

	local function step(_self: unknown, player: PlayerType, index: number, name: string): boolean
		if transport == nil or index < 1 or index > maxOnboardingStep or index % 1 ~= 0 or name == "" then
			return false
		end
		local ok = pcall(transport.LogOnboardingFunnelStepEvent, player, index, name, fields)
		return ok
	end

	return table.freeze({
		BuildVersion = buildVersion,
		Step = step,
		MarkExpressStep = Logger.MarkExpressStep,
		FlushExpress = function(_self: unknown, player: PlayerType, observed: number, logged: number): number
			-- Roblox backfills skipped steps. Report only the contiguous prefix actually completed.
			for index = logged + 1, #expressSteps do
				if
					bit32.band(observed, stepBit(index)) == 0
					or not step(nil, player, index, expressSteps[index])
				then
					break
				end
				logged = index
			end
			return logged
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
