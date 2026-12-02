--!strict
-- How the server tells clients to animate an NPC: replicated attributes on the model, read by the client
-- NpcAnimator. The server owns timing; clients only present.
--   AnimAction / AnimHitAt / AnimNonce: play a one-shot clip so its "hit" marker lands at server time AnimHitAt
--     (the nonce, written last, retriggers the same clip).
--   HitNonce: the NPC was damaged (hit flash, hitstop, flinch). Throttled.
--   Stunned: hold the Stunned loop.  Dead (set by EnemyService): play Death.

local NpcAnimSets = require(script.Parent.NpcAnimSets)

local AnimSignal = {}

AnimSignal.Attributes = table.freeze({
	Set = "AnimSet",
	Action = "AnimAction",
	HitAt = "AnimHitAt",
	Nonce = "AnimNonce",
	HitNonce = "HitNonce",
	Stunned = "Stunned",
	Dead = "Dead",
})

local HIT_THROTTLE = 0.12
local lastHit: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Plays `clip` on `model`; its hit marker lands `hitIn` seconds from now (0 or nil: the strike is happening now).
function AnimSignal.Play(model: Model, clip: string?, hitIn: number?)
	if not clip or not model.Parent then
		return
	end
	model:SetAttribute("AnimAction", clip)
	model:SetAttribute("AnimHitAt", now() + math.max(hitIn or 0, 0))
	model:SetAttribute("AnimNonce", ((model:GetAttribute("AnimNonce") :: number?) or 0) + 1)
end

-- Plays the model's set entry (e.g. "Attack", "Special"); does nothing if the set has none.
function AnimSignal.PlayRole(model: Model, role: string, hitIn: number?)
	local set = NpcAnimSets.Get(model:GetAttribute("AnimSet") :: string?) :: any
	AnimSignal.Play(model, set[role], hitIn)
end

function AnimSignal.Hit(model: Model)
	local t = os.clock()
	if t - (lastHit[model] or -math.huge) < HIT_THROTTLE then
		return
	end
	lastHit[model] = t
	model:SetAttribute("HitNonce", ((model:GetAttribute("HitNonce") :: number?) or 0) + 1)
end

function AnimSignal.SetStunned(model: Model, stunned: boolean)
	model:SetAttribute("Stunned", if stunned then true else nil)
end

return table.freeze(AnimSignal)
