--!strict
-- Scenery props for the route's biomes (ExpressConfig.Biomes). WorldStreamer calls Dress once per chunk; each
-- PropSpec in the biome rolls its Count (or Chance) and builds that many props, kept off the track corridor and
-- out of feature footprints. All parts are placeholders built from Roblox materials.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)

local Track = ExpressConfig.Track
local Palette = BuildUtil.Palette

local BiomeProps = {}

export type Ctx = {
	folder: Folder,
	laneX: number,
	zMin: number,
	rng: Random,
	isFree: (xMin: number, xMax: number, zMin: number, zMax: number, padding: number) -> boolean,
}

type Builder = (Ctx, ExpressConfig.PropSpec) -> ()

local L = Track.ChunkLength
local HALF = Track.WorldHalfWidth

local function side(rng: Random): number
	return if rng:NextNumber() < 0.5 then -1 else 1
end

-- A random lane-relative spot off the track, biased towards the line when `bias` > 1.
local function spot(ctx: Ctx, inner: number, outer: number, bias: number?): (number, number)
	local x = side(ctx.rng) * (inner + ctx.rng:NextNumber() ^ (bias or 1) * (outer - inner))
	return x, ctx.zMin + ctx.rng:NextNumber(2, L - 2)
end

local function static(
	ctx: Ctx,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	return BuildUtil.Static(ctx.folder, name, size, cf, color, material, options)
end

local function each(ctx: Ctx, spec: ExpressConfig.PropSpec, build: (number) -> ())
	local count = 0
	if spec.Count then
		count = ctx.rng:NextInteger(spec.Count[1], spec.Count[2])
	elseif spec.Chance then
		count = if ctx.rng:NextNumber() < spec.Chance then 1 else 0
	end
	for index = 1, count do
		build(index)
	end
end

local BUILDERS: { [string]: Builder } = {}

BUILDERS.Mound = function(ctx, spec)
	each(ctx, spec, function()
		local x, z = spot(ctx, 40, HALF - 40)
		if ctx.isFree(x - 14, x + 14, z - 14, z + 14, 6) then
			workspace.Terrain:FillBall(
				Vector3.new(ctx.laneX + x, -4, z),
				ctx.rng:NextNumber(9, 16),
				Enum.Material.Snow
			)
		end
	end)
end

BUILDERS.Pine = function(ctx, spec)
	local color = spec.Color or Palette.Pine
	local scaleRange = spec.Scale or { 0.8, 1.7 }
	each(ctx, spec, function()
		local x, z = spot(ctx, 22, HALF - 18, 1.6)
		if not ctx.isFree(x - 5, x + 5, z - 5, z + 5, 4) then
			return
		end
		local scale = ctx.rng:NextNumber(scaleRange[1], scaleRange[2])
		local position = Vector3.new(ctx.laneX + x, 0, z)
		local trunkHeight = 3.5 * scale
		static(
			ctx,
			"PineTrunk",
			Vector3.new(1.2 * scale, trunkHeight, 1.2 * scale),
			CFrame.new(position + Vector3.new(0, trunkHeight / 2, 0)),
			Palette.DarkWood,
			Enum.Material.Wood
		)
		local y = trunkHeight * 0.7
		local yaw = ctx.rng:NextNumber(0, math.pi)
		for tier = 1, 3 do
			local width = (8.5 - tier * 2) * scale
			local height = 3.2 * scale
			static(
				ctx,
				"PineTier",
				Vector3.new(width, height, width),
				CFrame.new(position + Vector3.new(0, y + height / 2, 0))
					* CFrame.Angles(0, yaw + tier * math.pi / 4, 0),
				color,
				Enum.Material.Grass
			)
			y += height * 0.75
		end
		static(
			ctx,
			"PineSnow",
			Vector3.new(2.2 * scale, 0.8 * scale, 2.2 * scale),
			CFrame.new(position + Vector3.new(0, y + 0.3 * scale, 0)) * CFrame.Angles(0, yaw, 0),
			Palette.Snow,
			Enum.Material.Snow,
			{ CanCollide = false }
		)
	end)
end

BUILDERS.DeadTree = function(ctx, spec)
	local color = spec.Color or Color3.fromRGB(48, 42, 40)
	each(ctx, spec, function()
		local x, z = spot(ctx, 22, HALF - 18, 1.4)
		if not ctx.isFree(x - 4, x + 4, z - 4, z + 4, 3) then
			return
		end
		local height = ctx.rng:NextNumber(9, 16)
		local base = CFrame.new(ctx.laneX + x, 0, z)
			* CFrame.Angles(math.rad(ctx.rng:NextNumber(-6, 6)), ctx.rng:NextNumber(0, math.pi * 2), 0)
		static(
			ctx,
			"DeadTrunk",
			Vector3.new(1, height, 1),
			base * CFrame.new(0, height / 2, 0),
			color,
			Enum.Material.Wood
		)
		for branch = 1, 2 do
			local length = ctx.rng:NextNumber(3, 6)
			static(
				ctx,
				"DeadBranch",
				Vector3.new(0.45, length, 0.45),
				base
					* CFrame.new(0, height * (0.45 + branch * 0.2), 0)
					* CFrame.Angles(0, branch * math.pi * 0.8, math.rad(if branch == 1 then 50 else -40))
					* CFrame.new(0, length / 2, 0),
				color,
				Enum.Material.Wood,
				{ CanCollide = false }
			)
		end
	end)
end

BUILDERS.Rock = function(ctx, spec)
	local color = spec.Color or Palette.Stone
	each(ctx, spec, function()
		local x, z = spot(ctx, 16, HALF - 20)
		if ctx.isFree(x - 4, x + 4, z - 4, z + 4, 3) then
			-- Stepped voxel boulder: a wide base block planted 0.3 deep, a smaller offset block on top, and a
			-- snow cap. The yaw comes from the size so the rng stream is unchanged from the old single ball.
			local size = ctx.rng:NextNumber(2.5, 7)
			local yaw = (size * 7.3) % (math.pi / 2)
			local baseH = size * 0.55
			local cf = CFrame.new(ctx.laneX + x, 0, z) * CFrame.Angles(0, yaw, 0)
			static(
				ctx,
				"Rock",
				Vector3.new(size, baseH, size * 0.85),
				cf * CFrame.new(0, baseH / 2 - 0.3, 0),
				color,
				Enum.Material.Slate
			)
			local topH = size * 0.4
			static(
				ctx,
				"RockTop",
				Vector3.new(size * 0.6, topH, size * 0.55),
				cf * CFrame.new(size * 0.12, baseH - 0.3 + topH / 2, -size * 0.08),
				color:Lerp(Color3.new(1, 1, 1), 0.08),
				Enum.Material.Slate
			)
			static(
				ctx,
				"RockSnow",
				Vector3.new(size * 0.5, 0.3, size * 0.45),
				cf * CFrame.new(size * 0.12, baseH - 0.3 + topH + 0.15, -size * 0.08),
				Palette.Snow,
				Enum.Material.Snow,
				{ CanCollide = false, CanQuery = false }
			)
		end
	end)
end

BUILDERS.Pond = function(ctx, spec)
	local color = spec.Color or Palette.Ice
	each(ctx, spec, function()
		local width = ctx.rng:NextNumber(40, 90)
		local length = ctx.rng:NextNumber(50, 110)
		local x = side(ctx.rng) * ctx.rng:NextNumber(30 + width / 2, HALF - 20 - width / 2)
		local z = ctx.zMin + ctx.rng:NextNumber(length / 2, math.max(length / 2, L - length / 2))
		if ctx.isFree(x - width / 2, x + width / 2, z - length / 2, z + length / 2, 6) then
			static(
				ctx,
				"FrozenPond",
				Vector3.new(width, 0.4, length),
				CFrame.new(ctx.laneX + x, 0.2, z) * CFrame.Angles(0, math.rad(ctx.rng:NextNumber(-20, 20)), 0),
				color,
				Enum.Material.Ice
			)
		end
	end)
end

-- Canyon walls along both sides of the chunk. Segments overlap a little and never cross the chunk's end.
local function wall(
	ctx: Ctx,
	sides: { number },
	color: Color3,
	material: Enum.Material,
	heightRange: { number },
	name: string
)
	for _, s in sides do
		local z = ctx.zMin
		while z < ctx.zMin + L do
			local length = math.min(ctx.rng:NextNumber(45, 75), ctx.zMin + L - z)
			local depth = ctx.rng:NextNumber(30, 55)
			local height = ctx.rng:NextNumber(heightRange[1], heightRange[2])
			local inner = ctx.rng:NextNumber(150, 175)
			local zMid = z + length / 2
			local xMid = s * (inner + depth / 2)
			if ctx.isFree(xMid - depth / 2, xMid + depth / 2, zMid - length / 2, zMid + length / 2, 6) then
				local cf = CFrame.new(ctx.laneX + xMid, height / 2 - 4, zMid)
					* CFrame.Angles(0, math.rad(ctx.rng:NextNumber(-8, 8)), 0)
				static(ctx, name, Vector3.new(depth, height, length), cf, color, material)
				static(
					ctx,
					name .. "Snow",
					Vector3.new(depth + 1, 1.6, length + 1),
					cf * CFrame.new(0, height / 2 + 0.6, 0),
					Palette.Snow,
					Enum.Material.Snow,
					{ CanCollide = false }
				)
			end
			z += math.max(length * 0.8, 12)
		end
	end
end

BUILDERS.Cliffs = function(ctx, spec)
	wall(ctx, { -1, 1 }, spec.Color or Palette.Stone, Enum.Material.Slate, { 40, 85 }, "CliffRock")
end

BUILDERS.ShelfCliff = function(ctx, spec)
	wall(ctx, { 1 }, spec.Color or Palette.Ice, Enum.Material.Glacier, { 30, 60 }, "ShelfIce")
end

BUILDERS.Lantern = function(ctx, spec)
	local color = spec.Color or Color3.fromRGB(220, 40, 30)
	each(ctx, spec, function()
		local z = ctx.zMin + ctx.rng:NextNumber(10, L - 10)
		if ctx.isFree(10, 14, z - 2, z + 2, 2) then
			local position = Vector3.new(ctx.laneX + 12, 0, z)
			static(
				ctx,
				"LanternPost",
				Vector3.new(0.5, 7, 0.5),
				CFrame.new(position + Vector3.new(0, 3.5, 0)),
				Palette.DarkWood,
				Enum.Material.Wood
			)
			local lamp = static(
				ctx,
				"Lantern",
				Vector3.new(1.1, 1.4, 1.1),
				CFrame.new(position + Vector3.new(0, 7.5, 0)),
				color,
				Enum.Material.Neon,
				{
					CanCollide = false,
				}
			)
			BuildUtil.PointLight(lamp, color, 1.2, 16)
			static(
				ctx,
				"LanternCap",
				Vector3.new(1.6, 0.4, 1.6),
				CFrame.new(position + Vector3.new(0, 8.4, 0)),
				Palette.Iron,
				Enum.Material.Metal,
				{ CanCollide = false, CanQuery = false }
			)
		end
	end)
end

BUILDERS.CandyCane = function(ctx, spec)
	local red = spec.Color or Palette.Red
	local white = spec.Color2 or Palette.White
	each(ctx, spec, function()
		local x, z = spot(ctx, 20, HALF - 20, 1.5)
		if not ctx.isFree(x - 4, x + 4, z - 4, z + 4, 3) then
			return
		end
		local height = ctx.rng:NextNumber(8, 16)
		local base = CFrame.new(ctx.laneX + x, 0, z) * CFrame.Angles(0, ctx.rng:NextNumber(0, math.pi * 2), 0)
		local bands = math.floor(height / 2)
		for band = 0, bands - 1 do
			static(
				ctx,
				"CaneBand",
				Vector3.new(1.4, 2, 1.4),
				base * CFrame.new(0, band * 2 + 1, 0),
				if band % 2 == 0 then red else white,
				Enum.Material.SmoothPlastic
			)
		end
		static(
			ctx,
			"CaneHook",
			Vector3.new(4, 1.4, 1.4),
			base * CFrame.new(1.3, bands * 2 + 0.7, 0),
			red,
			Enum.Material.SmoothPlastic,
			{
				CanCollide = false,
			}
		)
		static(
			ctx,
			"CaneTip",
			Vector3.new(1.4, 1.6, 1.4),
			base * CFrame.new(2.6, bands * 2 - 0.8, 0),
			white,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false, CanQuery = false }
		)
	end)
end

local GUMDROPS = {
	Color3.fromRGB(230, 60, 80),
	Color3.fromRGB(80, 200, 110),
	Color3.fromRGB(250, 200, 60),
	Color3.fromRGB(150, 90, 230),
	Color3.fromRGB(80, 170, 250),
}

BUILDERS.Gumdrop = function(ctx, spec)
	each(ctx, spec, function()
		local x, z = spot(ctx, 24, HALF - 24)
		if ctx.isFree(x - 5, x + 5, z - 5, z + 5, 3) then
			local size = ctx.rng:NextNumber(3, 8)
			static(
				ctx,
				"Gumdrop",
				Vector3.new(size, size * 0.9, size),
				CFrame.new(ctx.laneX + x, size * 0.2, z),
				GUMDROPS[ctx.rng:NextInteger(1, #GUMDROPS)],
				Enum.Material.Glass,
				{ Shape = Enum.PartType.Ball, Transparency = 0.15 }
			)
		end
	end)
end

-- A string of coloured bulbs on posts along the +X verge.
BUILDERS.LightString = function(ctx, spec)
	local color = spec.Color or Palette.Warm
	each(ctx, spec, function()
		if not ctx.isFree(15, 19, ctx.zMin, ctx.zMin + L, 0) then
			return
		end
		for z = ctx.zMin + 10, ctx.zMin + L - 10, 45 do
			static(
				ctx,
				"LightPost",
				Vector3.new(0.4, 9, 0.4),
				CFrame.new(ctx.laneX + 17, 4.5, z),
				Palette.DarkWood,
				Enum.Material.Wood
			)
			for bulb = 1, 5 do
				local bz = z + bulb * 7.5
				if bz < ctx.zMin + L then
					static(
						ctx,
						"Bulb",
						Vector3.new(0.6, 0.8, 0.6),
						CFrame.new(ctx.laneX + 17, 8.4 - math.sin(bulb / 6 * math.pi) * 1.5, bz),
						if bulb % 2 == 0 then color else GUMDROPS[(bulb % #GUMDROPS) + 1],
						Enum.Material.Neon,
						{ CanCollide = false, CastShadow = false }
					)
				end
			end
		end
	end)
end

-- An ice arch over the line (caves).
BUILDERS.IceArch = function(ctx, spec)
	local color = spec.Color or Palette.Ice
	each(ctx, spec, function()
		local z = ctx.zMin + ctx.rng:NextNumber(30, L - 30)
		if not ctx.isFree(-24, 24, z - 6, z + 6, 0) then
			return
		end
		for _, s in { -1, 1 } do
			static(
				ctx,
				"ArchPillar",
				Vector3.new(6, 24, 8),
				CFrame.new(ctx.laneX + s * 20, 12, z),
				color,
				Enum.Material.Ice
			)
		end
		static(ctx, "ArchSpan", Vector3.new(46, 5, 8), CFrame.new(ctx.laneX, 25, z), color, Enum.Material.Ice)
		for index = -3, 3 do
			static(
				ctx,
				"Icicle",
				Vector3.new(1, ctx.rng:NextNumber(2, 4), 1),
				CFrame.new(ctx.laneX + index * 5, 21.5, z + ctx.rng:NextNumber(-3, 3)),
				Palette.Snow,
				Enum.Material.Ice,
				{ CanCollide = false }
			)
		end
	end)
end

BUILDERS.Crystal = function(ctx, spec)
	local color = spec.Color or Color3.fromRGB(110, 230, 255)
	each(ctx, spec, function(index)
		local x, z = spot(ctx, 22, HALF - 24)
		if not ctx.isFree(x - 4, x + 4, z - 4, z + 4, 2) then
			return
		end
		for shard = 1, 3 do
			local height = ctx.rng:NextNumber(4, 9)
			local crystal = static(
				ctx,
				"Crystal",
				Vector3.new(1.6, height, 1.6),
				CFrame.new(ctx.laneX + x + shard - 2, height * 0.42, z)
					* CFrame.Angles(ctx.rng:NextNumber(-0.4, 0.4), 0, ctx.rng:NextNumber(-0.4, 0.4)),
				color,
				Enum.Material.Neon,
				{ CanCollide = false, Transparency = 0.2 }
			)
			if index == 1 and shard == 2 then
				BuildUtil.PointLight(crystal, color, 1, 18)
			end
		end
	end)
end

-- Aurora: tall translucent ribbons far off to one side.
BUILDERS.Ribbon = function(ctx, spec)
	local colors =
		{ spec.Color or Color3.fromRGB(90, 255, 170), spec.Color2 or Color3.fromRGB(170, 110, 255) }
	each(ctx, spec, function()
		local s = side(ctx.rng)
		for index = 1, 3 do
			static(
				ctx,
				"Aurora",
				Vector3.new(0.4, ctx.rng:NextNumber(30, 50), 70),
				CFrame.new(
					ctx.laneX + s * (HALF - 30 - index * 6),
					95 + index * 6,
					ctx.zMin + L / 2 + index * 20
				) * CFrame.Angles(0, 0, math.rad(s * 12)),
				colors[(index % 2) + 1],
				Enum.Material.Neon,
				{ CanCollide = false, CanQuery = false, CastShadow = false, Transparency = 0.55 }
			)
		end
	end)
end

BUILDERS.Ruin = function(ctx, spec)
	local color = spec.Color or Color3.fromRGB(150, 92, 52)
	local trim = spec.Color2 or Palette.White
	each(ctx, spec, function()
		local x, z = spot(ctx, 30, HALF - 30)
		if not ctx.isFree(x - 10, x + 10, z - 10, z + 10, 4) then
			return
		end
		local yaw = CFrame.Angles(0, ctx.rng:NextNumber(0, math.pi * 2), 0)
		local base = CFrame.new(ctx.laneX + x, 0, z) * yaw
		for index = 1, ctx.rng:NextInteger(2, 4) do
			local height = ctx.rng:NextNumber(4, 11)
			local cf = base
				* CFrame.new((index - 2) * 5, height / 2, 0)
				* CFrame.Angles(0, 0, math.rad(ctx.rng:NextNumber(-8, 8)))
			static(ctx, "RuinWall", Vector3.new(5, height, 1.2), cf, color, Enum.Material.Wood)
			static(
				ctx,
				"RuinIcing",
				Vector3.new(5.2, 0.6, 1.4),
				cf * CFrame.new(0, height / 2, 0),
				trim,
				Enum.Material.SmoothPlastic,
				{
					CanCollide = false,
				}
			)
		end
	end)
end

BUILDERS.Spire = function(ctx, spec)
	local color = spec.Color or Palette.Ice
	each(ctx, spec, function()
		local x, z = spot(ctx, 40, HALF - 30)
		if ctx.isFree(x - 8, x + 8, z - 8, z + 8, 4) then
			local height = ctx.rng:NextNumber(25, 60)
			local width = ctx.rng:NextNumber(6, 12)
			static(
				ctx,
				"IceSpire",
				Vector3.new(width, height, width),
				CFrame.new(ctx.laneX + x, height / 2 - 2, z)
					* CFrame.Angles(math.rad(ctx.rng:NextNumber(-5, 5)), ctx.rng:NextNumber(0, 3), 0),
				color,
				Enum.Material.Glacier
			)
		end
	end)
end

BUILDERS.Reeds = function(ctx, spec)
	local color = spec.Color or Palette.DarkWood
	each(ctx, spec, function()
		local x, z = spot(ctx, 18, HALF - 20)
		if ctx.isFree(x - 2, x + 2, z - 2, z + 2, 1) then
			for blade = 1, 4 do
				local height = ctx.rng:NextNumber(3, 5)
				static(
					ctx,
					"Reed",
					Vector3.new(0.25, height, 0.25),
					CFrame.new(ctx.laneX + x + blade * 0.4, height / 2 - 0.3, z)
						* CFrame.Angles(ctx.rng:NextNumber(-0.25, 0.25), 0, ctx.rng:NextNumber(-0.25, 0.25)),
					color,
					Enum.Material.Grass,
					{ CanCollide = false }
				)
			end
		end
	end)
end

BUILDERS.Tombstone = function(ctx, spec)
	local color = spec.Color or Palette.Stone
	each(ctx, spec, function()
		local x, z = spot(ctx, 20, HALF - 40, 1.3)
		if ctx.isFree(x - 2, x + 2, z - 2, z + 2, 1) then
			local height = ctx.rng:NextNumber(2.5, 4)
			static(
				ctx,
				"Tombstone",
				Vector3.new(2.2, height, 0.6),
				CFrame.new(ctx.laneX + x, height / 2 - 0.35, z)
					* CFrame.Angles(
						math.rad(ctx.rng:NextNumber(-10, 10)),
						math.rad(ctx.rng:NextNumber(-15, 15)),
						0
					),
				color,
				Enum.Material.Marble
			)
		end
	end)
end

BUILDERS.Fence = function(ctx, spec)
	local color = spec.Color or Palette.DarkWood
	each(ctx, spec, function()
		local x = side(ctx.rng) * ctx.rng:NextNumber(30, HALF - 40)
		if not ctx.isFree(x - 1, x + 1, ctx.zMin, ctx.zMin + L, 2) then
			return
		end
		for z = ctx.zMin + 5, ctx.zMin + L - 5, 10 do
			static(
				ctx,
				"FencePost",
				Vector3.new(0.6, 4, 0.6),
				CFrame.new(ctx.laneX + x, 2, z),
				color,
				Enum.Material.Wood
			)
		end
		for _, y in { 1.6, 3.2 } do
			static(
				ctx,
				"FenceRail",
				Vector3.new(0.3, 0.4, L - 10),
				CFrame.new(ctx.laneX + x, y, ctx.zMin + L / 2),
				color,
				Enum.Material.Wood,
				{
					CanCollide = false,
				}
			)
		end
	end)
end

function BiomeProps.Dress(ctx: Ctx, biome: ExpressConfig.BiomeDef)
	for _, spec in biome.Props do
		local builder = BUILDERS[spec.Kind]
		assert(builder, `[BiomeProps] unknown prop {spec.Kind}`)
		builder(ctx, spec)
	end
end

function BiomeProps.Has(kind: string): boolean
	return BUILDERS[kind] ~= nil
end

return BiomeProps
