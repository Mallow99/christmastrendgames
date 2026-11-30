--!strict
-- Sound cues. Id 0 is silent: every cue is a placeholder until the owner picks sounds (docs/ASSETS.md,
-- "Sounds"). Swapping one is a one-number change here; no code knows which sound is used.
-- Volume is 0 to 1. DESIGN.md: soft paper sound, stronger bow snap, small register bell; sound only
-- reinforces what the screen already shows.

export type Cue = { Id: number, Volume: number }

local cues: { [string]: Cue } = {
	Wrap = { Id = 0, Volume = 0.45 }, -- paper rustle as a hand wrap starts
	BowSnap = { Id = 0, Volume = 0.6 }, -- the ribbon snaps as the wrap finishes
	Register = { Id = 0, Volume = 0.5 }, -- small bell as the payout lands
	AutoPayout = { Id = 0, Volume = 0.2 }, -- Auto-wrap or Apprentice delivery (quiet; it repeats)
	Wrong = { Id = 0, Volume = 0.5 }, -- wrong paper or ribbon
	Fixture = { Id = 0, Volume = 0.6 }, -- a fixture bought
	Unlock = { Id = 0, Volume = 0.55 }, -- a cosmetic or showcase piece earned
	RushStart = { Id = 0, Volume = 0.6 },
	RushEnd = { Id = 0, Volume = 0.6 },
	SilverBow = { Id = 0, Volume = 0.7 }, -- six of six in Rush
	Delivery = { Id = 0, Volume = 0.45 }, -- supplier truck at the loading door
	HolidaySting = { Id = 0, Volume = 0.7 }, -- short music sting on a holiday delivery (H1)
}

return table.freeze({
	Cues = table.freeze(cues),
	-- Space between cues that follow the same action.
	StaggerSeconds = 0.5,
})
