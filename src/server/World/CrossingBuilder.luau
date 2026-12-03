--!strict
-- Route crossings that change the scenery under the line: frozen rivers the track bridges on a timber trestle
-- with steel pony trusses, and rock ridges it runs through in a lined tunnel.
--
-- Each crossing sits wholly inside one 200-stud chunk (centred on the chunk's middle), so WorldStreamer builds it
-- with that chunk: it cuts the snow ground and terrain around a river, keeps drifts and stakes off the bridge,
-- and stands telegraph poles on stilts over the ice or drops them inside a ridge. Every crossing also registers
-- a full-width world feature so stations, POIs, houses, towns and scenery plan around it.
--
-- The train never leaves Track.GroundY: the bridge deck carries the track bed at ground level over a river cut
-- RIVER_DEPTH below it, and the tunnel bore is BORE_HEIGHT tall (tests/ExpressCrossings checks the train fits).

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)

local Palette = BuildUtil.Palette
local Track = ExpressConfig.Track

export type Site = { kind: string, z: number, name: string }
export type Footprint = { xMin: number, xMax: number, zMin: number, zMax: number }

local CrossingBuilder = {}

-- Chunk-centred sites (z = chunk * 200 + 100), clear of stations, boss gates, towns, vaults and wreck spurs.
CrossingBuilder.Sites = table.freeze({
	table.freeze({ kind = "River", z = 4700, name = "Frostwater Creek" }),
	table.freeze({ kind = "River", z = 21100, name = "Peppermint River" }),
	table.freeze({ kind = "Tunnel", z = 25100, name = "Icefang Tunnel" }),
	table.freeze({ kind = "River", z = 36500, name = "Silverbell River" }),
	table.freeze({ kind = "Tunnel", z = 43100, name = "Hollow Pine Tunnel" }),
	table.freeze({ kind = "River", z = 53900, name = "Last Light River" }),
}) :: { Site }

CrossingBuilder.RIVER_WIDTH = 48 -- bank top to bank top, along the line
CrossingBuilder.RIVER_DEPTH = 7 -- ice surface below ground
CrossingBuilder.BANK = 8 -- length of each sloping bank
CrossingBuilder.TUNNEL_LENGTH = 96 -- portal to portal
CrossingBuilder.BORE_HALF = 13 -- half width of the bore (the track shoulder is 9)
CrossingBuilder.BORE_HEIGHT = 26
CrossingBuilder.RIDGE_HALF = 66 -- half length of the ridge's longest (outermost) tier

-- Ridge tiers each side of the bore: x from the previous tier's edge out to `x1`, `y` tall. Inner tiers are the
-- tallest and shortest along the line, so the ridge steps down and out from the crest.
local TIERS = table.freeze({
	table.freeze({ x1 = 60, y = 64, extra = 0 }),
	table.freeze({ x1 = 110, y = 50, extra = 12 }),
	table.freeze({ x1 = 170, y = 36, extra = 24 }),
	table.freeze({ x1 = 240, y = 20, extra = 36 }),
})

local COLORS = table.freeze({
	Ice = Color3.fromRGB(168, 210, 236),
	IceDeep = Color3.fromRGB(120, 170, 210),
	Crack = Color3.fromRGB(84, 120, 156),
	Rock = Color3.fromRGB(104, 110, 124),
	RockDark = Color3.fromRGB(78, 82, 96),
	Truss = Color3.fromRGB(150, 40, 36),
	Timber = Color3.fromRGB(92, 62, 40),
	Lantern = Color3.fromRGB(255, 200, 120),
})

local DECO = table.freeze({ CanCollide = false, CanQuery = false })

local function piece(
	folder: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	return BuildUtil.Static(folder, name, size, cf, color, material, options)
end

local function lantern(folder: Instance, position: Vector3)
	local bulb = piece(
		folder,
		"Lantern",
		Vector3.new(0.8, 1.1, 0.8),
		CFrame.new(position),
		COLORS.Lantern,
		Enum.Material.Neon,
		DECO
	)
	BuildUtil.PointLight(bulb, COLORS.Lantern, 1.6, 22)
end

-- A thin beam from `a` to `b` (world points).
local function beam(
	folder: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	thickness: number,
	color: Color3,
	options: { [string]: any }?
)
	local span = b - a
	return piece(
		folder,
		name,
		Vector3.new(thickness, thickness, span.Magnitude),
		CFrame.lookAt((a + b) / 2, b),
		color,
		Enum.Material.Metal,
		options or DECO
	)
end

function CrossingBuilder.Footprint(site: Site): Footprint
	if site.kind == "River" then
		local half = CrossingBuilder.RIVER_WIDTH / 2 + 8
		return {
			xMin = -Track.WorldHalfWidth,
			xMax = Track.WorldHalfWidth,
			zMin = site.z - half,
			zMax = site.z + half,
		}
	end
	local reach = TIERS[#TIERS].x1 + 10
	local half = CrossingBuilder.RIDGE_HALF + 6
	return { xMin = -reach, xMax = reach, zMin = site.z - half, zMax = site.z + half }
end

-- The ground gap a river cuts (z range, bank top to bank top), or nil for other crossings.
function CrossingBuilder.RiverGap(site: Site): (number?, number?)
	if site.kind ~= "River" then
		return nil, nil
	end
	local half = CrossingBuilder.RIVER_WIDTH / 2
	return site.z - half, site.z + half
end

-- True if a ground-level point (lane-relative x) is inside a tunnel ridge's rock.
function CrossingBuilder.InRock(site: Site, x: number, z: number): boolean
	if site.kind ~= "Tunnel" then
		return false
	end
	local ax = math.abs(x)
	if ax < CrossingBuilder.BORE_HALF then
		return false
	end
	for _, tier in TIERS do
		if ax < tier.x1 then
			return math.abs(z - site.z) < CrossingBuilder.TUNNEL_LENGTH / 2 + tier.extra / 2
		end
	end
	return false
end

function CrossingBuilder.BuildRiver(folder: Instance, laneX: number, site: Site)
	local model = BuildUtil.Model(`River_{site.name}`, folder)
	model:SetAttribute("Crossing", "River")
	model:SetAttribute("CrossingName", site.name)
	local width = Track.WorldHalfWidth * 2
	local depth = CrossingBuilder.RIVER_DEPTH
	local bank = CrossingBuilder.BANK
	local r0, r1 = site.z - CrossingBuilder.RIVER_WIDTH / 2, site.z + CrossingBuilder.RIVER_WIDTH / 2
	local rng = Random.new(math.floor(site.z) * 37 + 11)

	-- The cut: ice across the bed, a snow bank sloping down on each side (a wedge's tall face is at +Z).
	piece(
		model,
		"RiverIce",
		Vector3.new(width, 1, r1 - r0),
		CFrame.new(laneX, -depth - 0.5, site.z),
		COLORS.Ice,
		Enum.Material.Ice
	)
	piece(
		model,
		"RiverBank",
		Vector3.new(width, depth, bank),
		CFrame.new(laneX, -depth / 2, r0 + bank / 2) * CFrame.Angles(0, math.pi, 0),
		Palette.Snow,
		Enum.Material.Snow,
		{ ClassName = "WedgePart" }
	)
	piece(
		model,
		"RiverBank",
		Vector3.new(width, depth, bank),
		CFrame.new(laneX, -depth / 2, r1 - bank / 2),
		Palette.Snow,
		Enum.Material.Snow,
		{ ClassName = "WedgePart" }
	)
	-- Deeper blue channel down the middle, cracks and drifted snow on the ice.
	piece(
		model,
		"RiverChannel",
		Vector3.new(width, 0.1, 10),
		CFrame.new(laneX, -depth + 0.05, site.z + rng:NextNumber(-4, 4)),
		COLORS.IceDeep,
		Enum.Material.Glass,
		DECO
	)
	for _ = 1, 14 do
		local x = laneX + rng:NextNumber(-150, 150)
		if math.abs(x - laneX) > 14 then
			local z = rng:NextNumber(r0 + bank + 2, r1 - bank - 2)
			if rng:NextNumber() < 0.5 then
				piece(
					model,
					"IceCrack",
					Vector3.new(0.3, 0.08, rng:NextNumber(4, 12)),
					CFrame.new(x, -depth + 0.04, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
					COLORS.Crack,
					Enum.Material.SmoothPlastic,
					DECO
				)
			else
				piece(
					model,
					"IceDrift",
					Vector3.new(rng:NextNumber(4, 10), 0.4, rng:NextNumber(3, 6)),
					CFrame.new(x, -depth + 0.2, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
					Palette.Snow,
					Enum.Material.Snow,
					DECO
				)
			end
		end
	end

	-- Bridge: plank deck under the track bed, two steel girders, stone abutments in the banks.
	piece(
		model,
		"BridgeDeck",
		Vector3.new(20, 0.5, r1 - r0),
		CFrame.new(laneX, -0.25, site.z),
		COLORS.Timber,
		Enum.Material.WoodPlanks
	)
	for _, side in { -1, 1 } do
		piece(
			model,
			"Girder",
			Vector3.new(1.6, 2.4, r1 - r0 + 2),
			CFrame.new(laneX + side * 5, -1.7, site.z),
			Palette.Steel,
			Enum.Material.Metal
		)
	end
	for _, z in { r0 + 2, r1 - 2 } do
		piece(
			model,
			"Abutment",
			Vector3.new(22, depth, 4),
			CFrame.new(laneX, -depth / 2, z),
			Palette.Stone,
			Enum.Material.Slate
		)
	end
	-- Timber trestle bents standing on the ice under the girders.
	local legTop, legBottom = -2.9, -depth
	for z = r0 + bank + 4, r1 - bank - 4, 8 do
		for _, side in { -1, 1 } do
			piece(
				model,
				"TrestleLeg",
				Vector3.new(1.2, legTop - legBottom, 1.2),
				CFrame.new(laneX + side * 5, (legTop + legBottom) / 2, z),
				COLORS.Timber,
				Enum.Material.Wood
			)
			piece(
				model,
				"TrestleFooting",
				Vector3.new(2.4, 0.4, 2.4),
				CFrame.new(laneX + side * 5, legBottom + 0.2, z),
				Palette.Stone,
				Enum.Material.Slate,
				DECO
			)
		end
		piece(
			model,
			"TrestleCap",
			Vector3.new(12, 0.6, 1.4),
			CFrame.new(laneX, legTop - 0.3, z),
			COLORS.Timber,
			Enum.Material.Wood,
			DECO
		)
		for _, flip in { -1, 1 } do
			beam(
				model,
				"TrestleBrace",
				Vector3.new(laneX - 5 * flip, legBottom + 0.6, z),
				Vector3.new(laneX + 5 * flip, legTop - 0.8, z),
				0.4,
				COLORS.Timber
			)
		end
	end
	-- Red steel pony trusses along both edges (low enough that nothing on the train can reach them overhead).
	for _, side in { -1, 1 } do
		local x = laneX + side * 10.6
		piece(
			model,
			"TrussChord",
			Vector3.new(0.8, 0.8, r1 - r0),
			CFrame.new(x, 0.4, site.z),
			COLORS.Truss,
			Enum.Material.Metal
		)
		piece(
			model,
			"TrussChordTop",
			Vector3.new(0.8, 0.8, r1 - r0),
			CFrame.new(x, 5.2, site.z),
			COLORS.Truss,
			Enum.Material.Metal
		)
		local step = (r1 - r0) / 8
		for index = 0, 8 do
			local z = r0 + index * step
			piece(
				model,
				"TrussPost",
				Vector3.new(0.6, 4, 0.6),
				CFrame.new(x, 2.8, z),
				COLORS.Truss,
				Enum.Material.Metal
			)
			if index < 8 then
				local up = index % 2 == 0
				beam(
					model,
					"TrussDiagonal",
					Vector3.new(x, if up then 0.8 else 4.8, z),
					Vector3.new(x, if up then 4.8 else 0.8, z + step),
					0.35,
					COLORS.Truss
				)
			end
		end
		for _, z in { r0, r1 } do
			lantern(model, Vector3.new(x, 6.2, z))
		end
	end

	-- Name board facing the oncoming train.
	local board = piece(
		model,
		"CrossingSign",
		Vector3.new(12, 3, 0.4),
		CFrame.new(laneX - 16, 6, r0 - 10),
		Palette.DeepGreen,
		Enum.Material.Wood
	)
	BuildUtil.Sign(board, site.name, Enum.NormalId.Front, Palette.Gold)
	for _, dx in { -5, 5 } do
		piece(
			model,
			"CrossingSignPost",
			Vector3.new(0.5, 6.5, 0.5),
			CFrame.new(laneX - 16 + dx, 3.25, r0 - 10.4),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	return model
end

function CrossingBuilder.BuildTunnel(folder: Instance, laneX: number, site: Site)
	local model = BuildUtil.Model(`Tunnel_{site.name}`, folder)
	model:SetAttribute("Crossing", "Tunnel")
	model:SetAttribute("CrossingName", site.name)
	local length = CrossingBuilder.TUNNEL_LENGTH
	local boreHalf, boreH = CrossingBuilder.BORE_HALF, CrossingBuilder.BORE_HEIGHT
	local crest = TIERS[1].y
	local rng = Random.new(math.floor(site.z) * 53 + 3)

	-- Ridge: stepped rock tiers either side of the bore and a roof block over it, snow on every top.
	for _, side in { -1, 1 } do
		local inner = boreHalf
		for index, tier in TIERS do
			local w = tier.x1 - inner
			local len = length + tier.extra
			local cx = laneX + side * (inner + w / 2)
			piece(
				model,
				"RidgeRock",
				Vector3.new(w, tier.y, len),
				CFrame.new(cx, tier.y / 2, site.z),
				if index % 2 == 0 then COLORS.RockDark else COLORS.Rock,
				Enum.Material.Slate
			)
			if index > 1 then
				piece(
					model,
					"RidgeSnow",
					Vector3.new(w + 0.4, 1, len + 0.4),
					CFrame.new(cx, tier.y + 0.5, site.z),
					Palette.Snow,
					Enum.Material.Snow,
					DECO
				)
			end
			inner = tier.x1
		end
	end
	piece(
		model,
		"TunnelRoof",
		Vector3.new(boreHalf * 2, crest - boreH, length),
		CFrame.new(laneX, (crest + boreH) / 2, site.z),
		COLORS.Rock,
		Enum.Material.Slate
	)
	-- One crest cap across the roof and both inner tiers (they share the crest height).
	piece(
		model,
		"RidgeSnow",
		Vector3.new(TIERS[1].x1 * 2 + 0.4, 1.2, length + 0.4),
		CFrame.new(laneX, crest + 0.6, site.z),
		Palette.Snow,
		Enum.Material.Snow,
		DECO
	)
	-- A few snow-dusted boulders at the foot of the ridge (outside the bore).
	for _ = 1, 10 do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local end_ = if rng:NextNumber() < 0.5 then -1 else 1
		local size = rng:NextNumber(4, 9)
		local x = laneX + side * rng:NextNumber(boreHalf + 6, 200)
		local z = site.z + end_ * (CrossingBuilder.RIDGE_HALF + rng:NextNumber(1, 5))
		piece(
			model,
			"Boulder",
			Vector3.new(size, size * 0.7, size),
			CFrame.new(x, size * 0.35, z),
			COLORS.RockDark,
			Enum.Material.Slate
		)
	end

	-- Portals: stone pillars, lintel with the tunnel's name, keystone and icicles, at both ends.
	for _, dir in { -1, 1 } do
		local face = site.z + dir * length / 2
		local out = face + dir * 1.5
		for _, side in { -1, 1 } do
			piece(
				model,
				"PortalPillar",
				Vector3.new(3, boreH, 3),
				CFrame.new(laneX + side * (boreHalf + 1.5), boreH / 2, out),
				Palette.Stone,
				Enum.Material.Cobblestone
			)
		end
		local lintel = piece(
			model,
			"PortalLintel",
			Vector3.new(boreHalf * 2 + 6, 4, 3),
			CFrame.new(laneX, boreH + 2, out),
			Palette.Stone,
			Enum.Material.Cobblestone
		)
		BuildUtil.Sign(
			lintel,
			string.upper(site.name),
			if dir < 0 then Enum.NormalId.Front else Enum.NormalId.Back,
			Palette.Gold,
			COLORS.RockDark
		)
		piece(
			model,
			"PortalKeystone",
			Vector3.new(3, 5, 3.4),
			CFrame.new(laneX, boreH + 2.5, out),
			Palette.Gold,
			Enum.Material.Slate,
			DECO
		)
		for index = 0, 7 do
			local x = laneX - boreHalf + 1.5 + index * ((boreHalf * 2 - 3) / 7)
			local drop = 1 + (index * 7919 % 5) * 0.5
			piece(
				model,
				"Icicle",
				Vector3.new(0.5, drop, 0.5),
				CFrame.new(x, boreH - drop / 2, out + dir * 1.2),
				Palette.Ice,
				Enum.Material.Ice,
				DECO
			)
		end
	end

	-- Inside: dark rock floor, timber ribs every 12 studs and lanterns on alternate ribs.
	piece(
		model,
		"TunnelFloor",
		Vector3.new(boreHalf * 2, 0.2, length),
		CFrame.new(laneX, 0.1, site.z),
		COLORS.RockDark,
		Enum.Material.Slate
	)
	local rib = 0
	for z = site.z - length / 2 + 6, site.z + length / 2 - 6, 12 do
		rib += 1
		for _, side in { -1, 1 } do
			piece(
				model,
				"RibPost",
				Vector3.new(0.8, boreH - 0.8, 0.8),
				CFrame.new(laneX + side * (boreHalf - 0.4), (boreH - 0.8) / 2, z),
				COLORS.Timber,
				Enum.Material.Wood
			)
			if rib % 2 == 1 then
				lantern(model, Vector3.new(laneX + side * (boreHalf - 1.2), 9, z))
			end
		end
		piece(
			model,
			"RibBeam",
			Vector3.new(boreHalf * 2, 0.8, 0.8),
			CFrame.new(laneX, boreH - 0.4, z),
			COLORS.Timber,
			Enum.Material.Wood
		)
	end
	return model
end

function CrossingBuilder.Build(folder: Instance, laneX: number, site: Site): Model
	if site.kind == "River" then
		return CrossingBuilder.BuildRiver(folder, laneX, site)
	end
	return CrossingBuilder.BuildTunnel(folder, laneX, site)
end

return CrossingBuilder
