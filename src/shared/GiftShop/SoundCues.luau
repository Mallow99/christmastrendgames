--!strict
-- Decides which sound cues a Gift Shop snapshot change deserves. Pure, so Lune tests drive it with real
-- loop snapshots; the client's SoundController plays the result. Cue names are keys of Config/Sounds.
-- Every cue follows a server-confirmed change (a payout, a rejection, a purchase), never a local guess.

local Recipes = require("../Config/Recipes")
local Sounds = require("../Config/Sounds")

export type Snapshot = { [string]: any }
export type Cue = { Name: string, Delay: number }

local HOLIDAY_UNLOCK = "Holiday"

local SoundCues = {}

local function seq(block: any): number
	return if type(block) == "table" and type(block.Seq) == "number" then block.Seq else 0
end

local function count(map: any): number
	local total = 0
	if type(map) == "table" then
		for _, owned in map do
			if owned == true then
				total += 1
			end
		end
	end
	return total
end

-- Cues for the change from previous to current. Nothing plays on the first snapshot after connecting
-- (previous nil), so joining or reconnecting is silent.
function SoundCues.Between(previous: Snapshot?, current: Snapshot?): { Cue }
	local cues: { Cue } = {}
	if not previous or not current then
		return cues
	end
	local function add(name: string, delay: number?)
		table.insert(cues, { Name = name, Delay = delay or 0 })
	end

	if previous.Rush == nil and current.Rush ~= nil then
		add("RushStart")
	end

	local payout = current.Payout
	if seq(payout) > seq(previous.Payout) then
		if payout.Auto then
			add("AutoPayout")
		else
			local landing = if payout.Rush then current.RushWrapSeconds else current.WrapSeconds
			local seconds = if type(landing) == "number" then landing else 0
			add("Wrap")
			add("BowSnap", seconds)
			add("Register", seconds)
		end
		local recipe = Recipes.ByKey[payout.Recipe]
		if recipe and recipe.Unlock == HOLIDAY_UNLOCK then
			add("HolidaySting", if payout.Auto then 0 else current.WrapSeconds or 0)
		end
	end

	if seq(current.Feedback) > seq(previous.Feedback) then
		add("Wrong")
	end
	if count(current.Fixtures) > count(previous.Fixtures) then
		add("Fixture")
	end
	local result = current.RushResult
	if seq(result) > seq(previous.RushResult) then
		add(if result.SilverBow then "SilverBow" else "RushEnd")
	end

	if seq(current.Unlocked) > seq(previous.Unlocked) then
		local after = -1
		for _, cue in cues do
			after = math.max(after, cue.Delay)
		end
		add("Unlock", if after >= 0 then after + Sounds.StaggerSeconds else 0)
	end
	return cues
end

return table.freeze(SoundCues)
