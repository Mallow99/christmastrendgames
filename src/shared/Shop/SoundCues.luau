--!strict
-- Walkable shop sounds from server-confirmed actions. Each viewer has their own sequence.

local Sounds = require("../Config/Sounds")

export type Stamp = { Seq: number, Kind: string? }
export type Cue = { Name: string, Delay: number }

local byAction: { [string]: { Cue } } = {
	Paper = { { Name = "Wrap", Delay = 0 } },
	Wrong = { { Name = "Wrong", Delay = 0 } },
	Sale = { { Name = "BowSnap", Delay = 0 }, { Name = "Register", Delay = Sounds.StaggerSeconds } },
	HolidaySale = {
		{ Name = "BowSnap", Delay = 0 },
		{ Name = "Register", Delay = Sounds.StaggerSeconds },
		{ Name = "HolidaySting", Delay = 2 * Sounds.StaggerSeconds },
	},
	StaffSale = { { Name = "AutoPayout", Delay = 0 } },
	Upgrade = { { Name = "Fixture", Delay = 0 } },
	Product = { { Name = "Unlock", Delay = 0 } },
	Delivery = { { Name = "Delivery", Delay = 0 } },
	HolidayDelivery = {
		{ Name = "Delivery", Delay = 0 },
		{ Name = "HolidaySting", Delay = Sounds.StaggerSeconds },
	},
}

local SoundCues = {}

function SoundCues.Between(previous: Stamp?, current: Stamp?): { Cue }
	if previous and current and current.Seq > previous.Seq and current.Kind then
		return byAction[current.Kind] or {}
	end
	return {}
end

return table.freeze(SoundCues)
