--!strict
-- Additive payout stacking from docs/DESIGN.md. Every amount comes from Tuning. Pure: no Roblox services.
--
--   Manual normal order: base + base (2x Cash) + floor(base * 25%) (Master Wrapper)
--                        + floor(base * 10%) (New Season) + 15 (one Extra Tips charge)
--   Auto-wrap or Apprentice: base + base (2x Cash)
--   Rush: base only

local Tuning = require("../Config/Tuning")

export type Mode = "Manual" | "Auto" | "Rush"
export type Boosts = {
	DoubleCash: boolean,
	MasterWrapper: boolean,
	NewSeason: boolean,
	-- True only when a charge exists; the caller consumes it in the same save transaction.
	Tip: boolean,
}
export type Breakdown = {
	Base: number,
	Double: number,
	Master: number,
	Season: number,
	Tip: number,
	Total: number,
	UsesTip: boolean,
}

local Payout = {}

function Payout.Compute(base: number, mode: Mode, boosts: Boosts): Breakdown
	local commerce = Tuning.Commerce
	local result: Breakdown =
		{ Base = base, Double = 0, Master = 0, Season = 0, Tip = 0, Total = 0, UsesTip = false }
	if mode ~= "Rush" and boosts.DoubleCash then
		result.Double = base * commerce.DoubleCashBonus
	end
	if mode == "Manual" then
		if boosts.MasterWrapper then
			result.Master = math.floor(base * commerce.MasterBonus)
		end
		if boosts.NewSeason then
			result.Season = math.floor(base * Tuning.NewSeason.ManualBonus)
		end
		if boosts.Tip then
			result.Tip = commerce.TipBonus
			result.UsesTip = true
		end
	end
	result.Total = result.Base + result.Double + result.Master + result.Season + result.Tip
	return result
end

return table.freeze(Payout)
