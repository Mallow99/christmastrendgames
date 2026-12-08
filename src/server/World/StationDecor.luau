--!strict
-- Themed dressing for Safe Zone stations (ExpressConfig.StationThemes). SafeZoneService builds the working parts
-- (platform, sell pad, delivery pad, shop); this module adds each theme's signature props behind and around it so
-- every station reads differently: ice-fishing huts, candy canes and gumdrops, glowing crystals, stone walls,
-- aurora tents, lanterns, tombstones, a lighthouse. Placeholder parts only.
--
-- Coordinates: `base` is the station marker on the track centre line; +X is the platform side.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)

local Palette = BuildUtil.Palette

local StationDecor = {}

type Theme = ExpressConfig.StationTheme
type Builder = (Model, CFrame, Theme, Random) -> ()

local function part(
	model: Model,
	base: CFrame,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	return BuildUtil.Static(model, name, size, base * offset, color, material, options)
end

local function light(target: BasePart, color: Color3, brightness: number, range: number)
	BuildUtil.PointLight(target, color, brightness, range)
end

local BUILDERS: { [string]: Builder } = {}

BUILDERS.Trees = function(model, base, theme, _rng)
	for _, z in { -90, 70, 120 } do
		local x = if z == 70 then 62 else 48
		part(
			model,
			base,
			"TreeTrunk",
			Vector3.new(1.4, 4, 1.4),
			CFrame.new(x, 2, z),
			Palette.DarkWood,
			Enum.Material.Wood
		)
		for tier = 1, 4 do
			local width = 13 - tier * 2.6
			part(
				model,
				base,
				"TreeTier",
				Vector3.new(width, 3.6, width),
				CFrame.new(x, 2.5 + tier * 2.8, z) * CFrame.Angles(0, tier * math.pi / 4, 0),
				theme.DecorColor,
				Enum.Material.Grass
			)
		end
		local star = part(
			model,
			base,
			"Star",
			Vector3.new(1.6, 1.6, 1.6),
			CFrame.new(x, 16, z),
			theme.DecorColor2,
			Enum.Material.Neon,
			{
				CanCollide = false,
			}
		)
		light(star, theme.DecorColor2, 1.5, 20)
	end
end

BUILDERS.CandyCanes = function(model, base, theme, _rng)
	for index, z in { -130, -100, 110, 140 } do
		local base2 = base * CFrame.new(30, 0, z) * CFrame.Angles(0, index * 0.7, 0)
		for band = 0, 6 do
			part(
				model,
				base2,
				"CaneBand",
				Vector3.new(1.6, 2, 1.6),
				CFrame.new(0, band * 2 + 1, 0),
				if band % 2 == 0 then theme.DecorColor else theme.DecorColor2,
				Enum.Material.SmoothPlastic
			)
		end
		part(
			model,
			base2,
			"CaneHook",
			Vector3.new(4.4, 1.6, 1.6),
			CFrame.new(1.4, 14.8, 0),
			theme.DecorColor,
			Enum.Material.SmoothPlastic,
			{
				CanCollide = false,
			}
		)
		-- The hook's drop, so the cane reads as a J rather than a T.
		part(
			model,
			base2,
			"CaneTip",
			Vector3.new(1.6, 2, 1.6),
			CFrame.new(2.8, 13, 0),
			theme.DecorColor2,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false, CanQuery = false }
		)
	end
end

BUILDERS.Gumdrops = function(model, base, _theme, rng)
	local colors = {
		Color3.fromRGB(230, 60, 80),
		Color3.fromRGB(80, 200, 110),
		Color3.fromRGB(250, 200, 60),
		Color3.fromRGB(150, 90, 230),
	}
	for index = 1, 8 do
		local size = rng:NextNumber(4, 8)
		part(
			model,
			base,
			"Gumdrop",
			Vector3.new(size, size * 0.9, size),
			CFrame.new(rng:NextNumber(52, 80), size * 0.25, -120 + index * 30),
			colors[(index % #colors) + 1],
			Enum.Material.Glass,
			{ Shape = Enum.PartType.Ball, Transparency = 0.15 }
		)
	end
end

BUILDERS.Huts = function(model, base, theme, _rng)
	for index, z in { -110, -80, 100, 130 } do
		local x = 58 + (index % 2) * 8
		part(
			model,
			base,
			"Hut",
			Vector3.new(10, 8, 10),
			CFrame.new(x, 4, z),
			theme.DecorColor,
			Enum.Material.WoodPlanks
		)
		part(
			model,
			base,
			"HutRoof",
			Vector3.new(11.5, 1, 11.5),
			CFrame.new(x, 8.5, z),
			Palette.Snow,
			Enum.Material.Snow
		)
		local window = part(
			model,
			base,
			"HutWindow",
			Vector3.new(0.3, 2, 3),
			CFrame.new(x - 5.1, 4.5, z),
			theme.DecorColor2,
			Enum.Material.Glass,
			{
				CanCollide = false,
			}
		)
		light(window, theme.DecorColor2, 0.8, 12)
		-- Voxel trim: corner posts, a stepped snow cap, and a door beside the window.
		local deco = { CanCollide = false, CanQuery = false }
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				part(
					model,
					base,
					"HutPost",
					Vector3.new(1, 8, 1),
					CFrame.new(x + sx * 5.5, 4, z + sz * 5.5), -- outside the walls, under the roof
					Palette.DarkWood,
					Enum.Material.Wood,
					deco
				)
			end
		end
		part(
			model,
			base,
			"HutRoofCap",
			Vector3.new(8, 0.8, 8),
			CFrame.new(x, 9.4, z),
			Palette.Snow,
			Enum.Material.Snow,
			deco
		)
		part(
			model,
			base,
			"HutDoor",
			Vector3.new(0.2, 5, 2.4),
			CFrame.new(x - 5.1, 2.5, z + 3),
			Palette.DarkWood,
			Enum.Material.WoodPlanks,
			deco
		)
	end
end

BUILDERS.Crystals = function(model, base, theme, rng)
	for cluster = 1, 6 do
		local x = rng:NextNumber(44, 62) -- shards stay clear of the Walls theme's wall at x 76
		local z = -140 + cluster * 45
		for shard = 1, 4 do
			local crystal = part(
				model,
				base,
				"Crystal",
				Vector3.new(2, rng:NextNumber(6, 14), 2),
				CFrame.new(x + shard * 1.5, 4, z)
					* CFrame.Angles(rng:NextNumber(-0.4, 0.4), 0, rng:NextNumber(-0.4, 0.4)),
				if shard % 2 == 0 then theme.DecorColor else theme.DecorColor2,
				Enum.Material.Neon,
				{ CanCollide = false, Transparency = 0.15 }
			)
			if shard == 1 then
				light(crystal, theme.DecorColor, 1.6, 26)
			end
		end
	end
end

BUILDERS.Walls = function(model, base, theme, _rng)
	-- A low palisade behind the station with two watch posts.
	part(
		model,
		base,
		"StationWall",
		Vector3.new(3, 9, 272), -- ends at the watch posts' faces
		CFrame.new(76, 4.5, 0),
		theme.DecorColor,
		Enum.Material.Cobblestone
	)
	for _, z in { -140, 140 } do
		part(
			model,
			base,
			"WatchPost",
			Vector3.new(8, 16, 8),
			CFrame.new(76, 8, z),
			theme.DecorColor,
			Enum.Material.Cobblestone
		)
		local beacon = part(
			model,
			base,
			"Beacon",
			Vector3.new(2, 2, 2),
			CFrame.new(76, 17, z),
			theme.DecorColor2,
			Enum.Material.Neon,
			{
				CanCollide = false,
			}
		)
		light(beacon, theme.DecorColor2, 2, 30)
		-- Corner merlons on the watch post.
		for _, mx in { -3, 3 } do
			for _, mz in { -3, 3 } do
				part(
					model,
					base,
					"WatchMerlon",
					Vector3.new(2, 2, 2),
					CFrame.new(76 + mx, 17, z + mz),
					theme.DecorColor,
					Enum.Material.Cobblestone,
					{ CanQuery = false }
				)
			end
		end
	end
	-- Crenellated top along the palisade.
	for z = -130, 130, 10 do
		part(
			model,
			base,
			"WallMerlon",
			Vector3.new(3, 2, 4),
			CFrame.new(76, 10, z),
			theme.DecorColor,
			Enum.Material.Cobblestone,
			{ CanQuery = false }
		)
	end
end

BUILDERS.Tents = function(model, base, theme, _rng)
	for index, z in { -120, -90, 95, 125 } do
		-- A-frame: two wedges meeting at a ridge pole.
		local tentCF = CFrame.new(60, 0, z) * CFrame.Angles(0, index * 0.6, 0)
		for _, s in { -1, 1 } do
			part(
				model,
				base,
				"Tent",
				Vector3.new(10, 8, 5),
				tentCF * CFrame.new(s * 2.5, 4, 0) * CFrame.Angles(0, -s * math.pi / 2, 0),
				theme.DecorColor,
				Enum.Material.Fabric,
				{ ClassName = "WedgePart" }
			)
		end
		part(
			model,
			base,
			"TentPole",
			Vector3.new(0.4, 0.4, 10.8),
			tentCF * CFrame.new(0, 8.05, 0),
			Palette.DarkWood,
			Enum.Material.Wood,
			{ CanCollide = false, CanQuery = false }
		)
		local glow = part(
			model,
			base,
			"TentGlow",
			Vector3.new(1, 1, 1),
			CFrame.new(54, 2, z),
			theme.DecorColor2,
			Enum.Material.Neon,
			{
				CanCollide = false,
			}
		)
		light(glow, theme.DecorColor2, 1.2, 16)
	end
end

BUILDERS.Lanterns = function(model, base, theme, _rng)
	for z = -140, 140, 35 do
		part(
			model,
			base,
			"LanternPost",
			Vector3.new(0.5, 8, 0.5),
			CFrame.new(30, 4, z),
			Palette.DarkWood,
			Enum.Material.Wood
		)
		local lamp = part(
			model,
			base,
			"Lantern",
			Vector3.new(1.2, 1.5, 1.2),
			CFrame.new(30, 8.6, z),
			theme.DecorColor2,
			Enum.Material.Neon,
			{
				CanCollide = false,
			}
		)
		light(lamp, theme.DecorColor2, 1.3, 18)
		local deco = { CanCollide = false, CanQuery = false }
		part(
			model,
			base,
			"LanternCap",
			Vector3.new(1.7, 0.4, 1.7),
			CFrame.new(30, 9.55, z),
			Palette.Iron,
			Enum.Material.Metal,
			deco
		)
		part(
			model,
			base,
			"LanternFooting",
			Vector3.new(1.4, 0.6, 1.4),
			CFrame.new(30, 0.3, z),
			Palette.Stone,
			Enum.Material.Slate,
			deco
		)
	end
end

BUILDERS.Tombstones = function(model, base, theme, rng)
	for index = 1, 14 do
		-- Every stone is planted 0.3 deep so none floats; a narrower voxel cap block sits on top.
		local height = rng:NextNumber(2.5, 4)
		local stoneCF = CFrame.new(rng:NextNumber(50, 82), height / 2 - 0.3, -140 + index * 20)
			* CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0)
		part(
			model,
			base,
			"Tombstone",
			Vector3.new(2.2, height, 0.6),
			stoneCF,
			theme.DecorColor,
			Enum.Material.Marble
		)
		part(
			model,
			base,
			"TombstoneCap",
			Vector3.new(1.4, 0.5, 0.6),
			stoneCF * CFrame.new(0, height / 2 + 0.25, 0),
			theme.DecorColor,
			Enum.Material.Marble,
			{ CanCollide = false, CanQuery = false }
		)
	end
	-- Chapel tower: solid base up to 20, an open belfry of four posts, and a stepped spire roof.
	part(
		model,
		base,
		"ChapelSpire",
		Vector3.new(6, 20, 6),
		CFrame.new(66, 10, -60),
		theme.DecorColor,
		Enum.Material.Marble
	)
	for _, bx in { -2.5, 2.5 } do
		for _, bz in { -2.5, 2.5 } do
			part(
				model,
				base,
				"BelfryPost",
				Vector3.new(1, 6, 1),
				CFrame.new(66 + bx, 23, -60 + bz),
				theme.DecorColor,
				Enum.Material.Marble
			)
		end
	end
	for step, spec in { Vector3.new(7, 1, 7), Vector3.new(4.5, 2, 4.5), Vector3.new(2, 3, 2) } do
		local y = if step == 1 then 26.5 elseif step == 2 then 28 else 30.5
		part(model, base, "SpireRoof", spec, CFrame.new(66, y, -60), Palette.Iron, Enum.Material.Slate)
	end
	local bell = part(
		model,
		base,
		"ChapelBell",
		Vector3.new(2.4, 2.4, 2.4),
		CFrame.new(66, 23, -60),
		theme.DecorColor2,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	light(bell, theme.DecorColor2, 1.5, 30)
end

BUILDERS.Tower = function(model, base, theme, _rng)
	-- A striped lighthouse behind the station.
	for band = 0, 7 do
		part(
			model,
			base,
			"LighthouseBand",
			Vector3.new(10 - band * 0.5, 5, 10 - band * 0.5),
			CFrame.new(70, 2.5 + band * 5, -40),
			if band % 2 == 0 then theme.DecorColor else Palette.Snow,
			Enum.Material.SmoothPlastic
		)
	end
	-- Gallery deck closing the gap between the top band (40) and the lamp room (42), and a stepped red cap.
	part(
		model,
		base,
		"LighthouseGallery",
		Vector3.new(7.5, 2, 7.5),
		CFrame.new(70, 41, -40),
		Palette.Iron,
		Enum.Material.Metal
	)
	for step, size in { 6.4, 3.6 } do
		part(
			model,
			base,
			"LighthouseCap",
			Vector3.new(size, 1.5, size),
			CFrame.new(70, 46 + step * 1.5 - 0.75, -40),
			Palette.Red,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false, CanQuery = false }
		)
	end
	local lamp = part(
		model,
		base,
		"LighthouseLamp",
		Vector3.new(5, 4, 5),
		CFrame.new(70, 44, -40),
		theme.DecorColor2,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	light(lamp, theme.DecorColor2, 4, 60)
end

function StationDecor.Build(model: Model, base: CFrame, theme: Theme, rng: Random)
	for _, name in theme.Decor do
		local builder = BUILDERS[name]
		assert(builder, `[StationDecor] unknown decor {name}`)
		builder(model, base, theme, rng)
	end
end

function StationDecor.Has(name: string): boolean
	return BUILDERS[name] ~= nil
end

return StationDecor
