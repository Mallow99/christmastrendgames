--!strict
-- Log palisade shared by the Snow Towns (TownService) and the Safe Stops (SafeStopBuilder): log panels between
-- posts, a snow cap on each panel, and a capped post at the start of every bay (so every corner gets one).
--
-- Built in `origin`'s frame: points are (x, z) on the ground plane, y = 0 is the ground.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)

local Palette = BuildUtil.Palette

local Palisade = {}

export type Spec = {
	height: number, -- panel height (posts stand 2.5 taller)
	thick: number, -- panel thickness
	post: number, -- post width
	bay: number, -- longest panel between two posts
}

export type Options = {
	-- Something else stands on the first point (a gate post, an arch footing, a tower): no post there, and the
	-- first panel stops this far short of it.
	startInset: number?,
	-- The same for the last point. Without it the run ends in a post of its own.
	endInset: number?,
	log: Color3?,
	trim: Color3?,
}

Palisade.LogColor = Color3.fromRGB(92, 64, 42)
Palisade.TrimColor = Color3.fromRGB(60, 40, 28)

local DECO = table.freeze({ CanCollide = false, CanQuery = false })

local function post(model: Instance, origin: CFrame, spec: Spec, at: Vector2, trim: Color3)
	BuildUtil.Static(
		model,
		"WallPost",
		Vector3.new(spec.post, spec.height + 2.5, spec.post),
		origin * CFrame.new(at.X, (spec.height + 2.5) / 2, at.Y),
		trim,
		Enum.Material.Wood
	)
	BuildUtil.Static(
		model,
		"WallPostCap",
		Vector3.new(spec.post + 0.4, 0.8, spec.post + 0.4),
		origin * CFrame.new(at.X, spec.height + 2.9, at.Y),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
end

-- One wall run through `points` (axis-aligned legs). Returns the number of panels built.
function Palisade.Run(
	model: Instance,
	origin: CFrame,
	points: { Vector2 },
	spec: Spec,
	options: Options?
): number
	local opts: Options = options or {}
	local log = opts.log or Palisade.LogColor
	local trim = opts.trim or Palisade.TrimColor
	local panels = 0
	for leg = 1, #points - 1 do
		local a, b = points[leg], points[leg + 1]
		local length = (b - a).Magnitude
		local dir = (b - a).Unit
		local bays = math.ceil(length / spec.bay)
		local step = length / bays
		for k = 0, bays - 1 do
			local first = leg == 1 and k == 0
			local last = leg == #points - 1 and k == bays - 1
			local p0 = a + dir * (k * step)
			local p1 = a + dir * ((k + 1) * step)
			if not (first and opts.startInset) then
				post(model, origin, spec, p0, trim)
			end
			local startInset = if first and opts.startInset then opts.startInset else spec.post / 2
			local endInset = if last and opts.endInset then opts.endInset else spec.post / 2
			local s0 = p0 + dir * startInset
			local s1 = p1 - dir * endInset
			local mid = (s0 + s1) / 2
			local span = (s1 - s0).Magnitude
			local along = math.abs(dir.X) > 0.5
			local function sized(across: number, height: number): Vector3
				return if along then Vector3.new(span, height, across) else Vector3.new(across, height, span)
			end
			BuildUtil.Static(
				model,
				"WallPanel",
				sized(spec.thick, spec.height),
				origin * CFrame.new(mid.X, spec.height / 2, mid.Y),
				log,
				Enum.Material.WoodPlanks
			)
			BuildUtil.Static(
				model,
				"WallSnow",
				sized(spec.thick + 0.4, 0.5),
				origin * CFrame.new(mid.X, spec.height + 0.25, mid.Y),
				Palette.Snow,
				Enum.Material.Snow,
				DECO
			)
			panels += 1
		end
	end
	if not opts.endInset and #points > 1 then
		post(model, origin, spec, points[#points], trim)
	end
	return panels
end

return Palisade
