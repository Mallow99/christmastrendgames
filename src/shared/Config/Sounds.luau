--!strict
-- Sound cues. Id 0 is silent: every cue is a placeholder until the owner picks sounds (docs/ASSETS.md,
-- "Sounds"). Swapping one is a one-number change here; no code knows which sound is used.
-- Volume is 0 to 1. DESIGN.md: soft paper sound, stronger bow snap, small register bell; sound only
-- reinforces what the screen already shows.

export type Group = "Music" | "SFX" | "UI" | "Ambience"
export type Cue = { Id: number, Volume: number, Group: Group }

local groups = { "Music", "SFX", "UI", "Ambience" }
local muteSettings: { [string]: string } = table.freeze({
	Music = "MusicEnabled",
	SFX = "SfxEnabled",
	UI = "SfxEnabled",
	Ambience = "AmbienceEnabled",
})
local expressSoundGroups: { [string]: Group } = {
	ExpressLobbyMusic = "Music",
	ExpressUiCue = "UI",
	ExpressTravelLoop = "Ambience",
	["Sleigh Bells"] = "Ambience",
	Horn = "SFX",
}

local function getExpressGroup(name: string, parentClass: string?): Group?
	local group: Group? = expressSoundGroups[name]
	if group then
		return group
	end
	return if parentClass == "Camera" then "SFX" else nil
end

local cues: { [string]: Cue } = {
	Wrap = { Id = 0, Volume = 0.45, Group = "SFX" }, -- paper rustle as a hand wrap starts
	BowSnap = { Id = 0, Volume = 0.6, Group = "SFX" }, -- the ribbon snaps as the wrap finishes
	Register = { Id = 0, Volume = 0.5, Group = "SFX" }, -- small bell as the payout lands
	AutoPayout = { Id = 0, Volume = 0.2, Group = "SFX" }, -- Auto-wrap or Apprentice delivery (quiet; it repeats)
	Wrong = { Id = 0, Volume = 0.5, Group = "SFX" }, -- wrong paper or ribbon
	Fixture = { Id = 0, Volume = 0.6, Group = "SFX" }, -- a fixture bought
	Unlock = { Id = 0, Volume = 0.55, Group = "SFX" }, -- a cosmetic or showcase piece earned
	RushStart = { Id = 0, Volume = 0.6, Group = "SFX" },
	RushEnd = { Id = 0, Volume = 0.6, Group = "SFX" },
	SilverBow = { Id = 0, Volume = 0.7, Group = "SFX" }, -- six of six in Rush
	Delivery = { Id = 0, Volume = 0.45, Group = "SFX" }, -- supplier truck at the loading door
	HolidaySting = { Id = 0, Volume = 0.7, Group = "Music" }, -- short music sting on a holiday delivery (H1)
}

return table.freeze({
	Cues = table.freeze(cues),
	Groups = table.freeze(groups),
	MuteSettings = muteSettings,
	GetExpressGroup = getExpressGroup,
	-- Space between cues that follow the same action.
	StaggerSeconds = 0.5,
})
