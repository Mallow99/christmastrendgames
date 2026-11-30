--!strict

local SoundCues = require("../src/shared/Shop/SoundCues")
local Sounds = require("../src/shared/Config/Sounds")

local first = { Seq = 0 }
local paper = { Seq = 1, Kind = "Paper" }
assert(#SoundCues.Between(nil, paper) == 0, "a first sync does not replay the latest action")
assert(#SoundCues.Between(paper, nil) == 0, "losing the profile is silent")
assert(#SoundCues.Between(paper, paper) == 0, "republishing a snapshot is silent")
assert(#SoundCues.Between(paper, first) == 0, "a sequence never replays an older cue")
assert(#SoundCues.Between(first, { Seq = 1, Kind = "Unknown" }) == 0, "unknown actions stay silent")

local actions = {
	Paper = { "Wrap" },
	Wrong = { "Wrong" },
	Sale = { "BowSnap", "Register" },
	HolidaySale = { "BowSnap", "Register", "HolidaySting" },
	StaffSale = { "AutoPayout" },
	Upgrade = { "Fixture" },
	Product = { "Unlock" },
	Delivery = { "Delivery" },
	HolidayDelivery = { "Delivery", "HolidaySting" },
}
for kind, expected in actions do
	local cues = SoundCues.Between(first, { Seq = 1, Kind = kind })
	assert(#cues == #expected, `{kind}: unexpected number of cues`)
	for index, cue in cues do
		assert(cue.Name == expected[index], `{kind}: unexpected cue {cue.Name}`)
		assert(Sounds.Cues[cue.Name], `{cue.Name}: missing audio config`)
		assert(cue.Delay == (index - 1) * Sounds.StaggerSeconds, `{kind}: wrong cue spacing`)
	end
end

print("Walkable sound cues: silent first sync, duplicate filtering, cue mappings and timing passed")
