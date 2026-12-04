--!strict
-- Stepped voxel gable roofs for the route's buildings (houses, cabins). A roof is a stack of solid shingle
-- layers narrowing to the ridge, so it is always visibly closed: no wedges (whose slope direction is easy to get
-- backwards) and no pale slab that disappears into the snow. Every step carries a strip of snow on its tread,
-- the top layer a full snow cap, and each gable end a stepped wall-coloured board, which draws the classic
-- pitched-roof outline in blocks.
--
-- Built in the building's frame: the ridge runs along local Z, the wall box is `width` wide (local X) and
-- `depth` deep, and the roof starts on top of the walls at `base`.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)

local Palette = BuildUtil.Palette

local VoxelRoof = {}

export type Options = {
	width: number, -- wall box width across the ridge
	depth: number, -- wall box depth along the ridge
	base: number, -- y of the wall tops (roof underside)
	rise: number, -- ridge height above base
	steps: number?, -- layers (default: one per stud of rise, at least 3)
	overhang: number?, -- eaves past the side walls (default 1)
	gableOverhang: number?, -- roof past the gable walls (default 1)
	shingle: Color3,
	shingleMaterial: Enum.Material?,
	gable: Color3?, -- stepped gable boards; nil leaves the shingle ends showing
	snow: Color3?,
	collide: boolean?, -- shingle layers collide (default true) so players can climb the roof
}

local DECO = table.freeze({ CanCollide = false, CanQuery = false })

local function stepsOf(opts: Options): number
	return opts.steps or math.max(3, math.floor(opts.rise + 0.5))
end

-- Half-width of layer k (0 = bottom), from the eave line in to the ridge.
local function halfWidth(opts: Options, k: number): number
	local n = stepsOf(opts)
	local eave = opts.width / 2 + (opts.overhang or 1)
	return eave * (1 - k / n)
end

-- Height of the roof's walkable top above local x (0 off the roof).
function VoxelRoof.SurfaceY(opts: Options, x: number): number
	local n = stepsOf(opts)
	local h = opts.rise / n
	local top = opts.base
	for k = 0, n - 1 do
		if math.abs(x) <= halfWidth(opts, k) then
			top = opts.base + (k + 1) * h
		end
	end
	return top
end

function VoxelRoof.Build(model: Model, origin: CFrame, opts: Options): { BasePart }
	local n = stepsOf(opts)
	local h = opts.rise / n
	local length = opts.depth + 2 * (opts.gableOverhang or 1)
	local snow = opts.snow or Palette.Snow
	local material = opts.shingleMaterial or Enum.Material.Slate
	local collide = opts.collide ~= false
	local layers: { BasePart } = {}
	for k = 0, n - 1 do
		local hw = halfWidth(opts, k)
		local y = opts.base + (k + 0.5) * h
		-- Alternate two close shades so the courses read as shingles.
		local shade = if k % 2 == 0 then opts.shingle else opts.shingle:Lerp(Color3.new(0, 0, 0), 0.18)
		local layer = BuildUtil.Static(
			model,
			"Roof",
			Vector3.new(hw * 2, h, length),
			origin * CFrame.new(0, y, 0),
			shade,
			material,
			{ CanCollide = collide }
		)
		table.insert(layers, layer)
		local inner = if k < n - 1 then halfWidth(opts, k + 1) else 0
		local top = opts.base + (k + 1) * h
		if k < n - 1 then
			-- A drift of snow against the riser on this step's tread (both sides); the outer part of the tread stays
			-- shingle, so the roof keeps its colour from above.
			local drift = (hw - inner) * 0.45
			for _, side in { -1, 1 } do
				BuildUtil.Static(
					model,
					"RoofSnow",
					Vector3.new(drift, 0.3, length + 0.1),
					origin * CFrame.new(side * (inner + drift / 2), top + 0.1, 0),
					snow,
					Enum.Material.Snow,
					DECO
				)
			end
		else
			-- Ridge: the top course wears a full snow cap.
			BuildUtil.Static(
				model,
				"RidgeSnow",
				Vector3.new(hw * 2 + 0.3, 0.45, length + 0.3),
				origin * CFrame.new(0, top + 0.17, 0),
				snow,
				Enum.Material.Snow,
				DECO
			)
		end
		-- Stepped gable boards just proud of each roof end, leaving a shingle rim round the outline.
		local gable = opts.gable
		local boardW = hw * 2 - 1.2
		if gable and boardW > 0.4 then
			for _, endSide in { -1, 1 } do
				BuildUtil.Static(
					model,
					"GableBoard",
					Vector3.new(boardW, h, 0.3),
					origin * CFrame.new(0, y, endSide * (length / 2 + 0.15)),
					gable,
					Enum.Material.WoodPlanks,
					DECO
				)
			end
		end
	end
	return layers
end

return VoxelRoof
