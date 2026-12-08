--!strict
-- Streams one run's frozen 60 km route: snowy terrain, ballast/sleepers/rails, pines, rocks, telegraph poles and
-- invisible side walls, built in 200-stud chunks ahead of the train (and around any crew on foot) and torn down
-- behind. Chunks are generated from (run seed, chunk index), so a chunk rebuilt later looks identical.
-- Each chunk is dressed in the biome of the leg variant the run rolled (ExpressConfig.Biomes, built by
-- World/BiomeProps). A roadside sign marks each new leg, and the
-- crew is told when the locomotive enters one (run attributes RouteLeg / RouteLegName / RouteBiome).
--
-- Gameplay features (POIs, passenger stops, Safe Zones, the Sanctuary, boss arenas, hazards) register here with
-- a footprint; scenery never grows inside a footprint, and each feature spawns once when the train approaches
-- and is removed once it is far behind everyone (it never respawns, so loot cannot be farmed).

local Players = game:GetService("Players")

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)
local BiomeProps = require(script.Parent.BiomeProps)
local CrossingBuilder = require(script.Parent.CrossingBuilder)
local RouteGenerator = require(script.Parent.RouteGenerator)

local Track = ExpressConfig.Track
local Palette = BuildUtil.Palette
local SLEIGH = ExpressConfig.Vehicle.Kind == "Sleigh"

-- Right-of-way palette: high-contrast gravel and timber against the white SnowGround, bright rail heads.
local TRACK = table.freeze({
	Shoulder = Color3.fromRGB(74, 70, 68),
	Ballast = Color3.fromRGB(128, 120, 112),
	SleeperLight = Color3.fromRGB(92, 58, 36),
	SleeperDark = Color3.fromRGB(64, 40, 26),
	RailFoot = Color3.fromRGB(58, 52, 48),
	RailHead = Color3.fromRGB(196, 202, 212),
	Insulator = Color3.fromRGB(120, 190, 160),
})

local WorldStreamer = {}
WorldStreamer.__index = WorldStreamer

export type Footprint = {
	xMin: number,
	xMax: number,
	zMin: number,
	zMax: number,
}

export type Feature = {
	id: string,
	kind: string,
	z: number,
	side: number,
	data: { [string]: any },
	footprint: Footprint,
	state: string, -- "Pending" | "Live" | "Done"
	instance: Instance?,
	alwaysSpawn: boolean,
}

export type Handler = {
	Spawn: (Feature) -> Instance?,
	Despawn: ((Feature) -> ())?,
}

type Fields = {
	run: RunUtil.Run,
	chunks: { [number]: Folder },
	chunksFolder: Folder,
	featuresFolder: Folder,
	features: { Feature },
	handlers: { [string]: Handler },
	featureCounter: number,
	clearedTerrain: { [number]: boolean },
	legsAnnounced: number,
}

export type WorldStreamer = typeof(setmetatable({} :: Fields, WorldStreamer))

local MAX_CHUNKS_PER_STEP = 3

function WorldStreamer.new(run: RunUtil.Run): WorldStreamer
	local chunksFolder = Instance.new("Folder")
	chunksFolder.Name = "Chunks"
	chunksFolder.Parent = run.worldFolder
	local featuresFolder = Instance.new("Folder")
	featuresFolder.Name = "Features"
	featuresFolder.Parent = run.worldFolder
	local self = setmetatable(
		{
			run = run,
			chunks = {},
			chunksFolder = chunksFolder,
			featuresFolder = featuresFolder,
			features = {},
			handlers = {},
			featureCounter = 0,
			clearedTerrain = {},
			legsAnnounced = 0,
		} :: Fields,
		WorldStreamer
	)
	self:_buildDepot()
	self:_planLegMarkers()
	self:_planCrossings()
	return self
end

-- Rivers and tunnels (World/CrossingBuilder) claim their ground first, as features with no handler: the chunk
-- that holds each one builds it, and everything planned later sees its full-width footprint and stays out.
function WorldStreamer._planCrossings(self: WorldStreamer)
	for _, site in CrossingBuilder.Sites do
		self:AddFeature(site.kind, site.z, 0, { name = site.name }, CrossingBuilder.Footprint(site))
	end
end

-- True if a ground-level world position is inside a tunnel ridge's rock (enemy spawns skip those).
function WorldStreamer.IsInsideRock(self: WorldStreamer, position: Vector3): boolean
	local x = position.X - self.run.laneX
	for _, site in CrossingBuilder.Sites do
		if CrossingBuilder.InRock(site, x, position.Z) then
			return true
		end
	end
	return false
end

-- The river gaps (z ranges, bank top to bank top) that overlap [z0, z1].
local function riverGapsIn(z0: number, z1: number): { { number } }
	local gaps = {}
	for _, site in CrossingBuilder.Sites do
		local g0, g1 = CrossingBuilder.RiverGap(site)
		if g0 and g1 and g1 > z0 and g0 < z1 then
			table.insert(gaps, { math.max(g0, z0), math.min(g1, z1) })
		end
	end
	return gaps
end

-- [z0, z1] minus every river gap: the stretches that still have ground (and drifts, banks, stakes) on them.
local function landSpans(z0: number, z1: number): { { number } }
	local spans = { { z0, z1 } }
	for _, gap in riverGapsIn(z0, z1) do
		local nextSpans = {}
		for _, span in spans do
			if gap[2] <= span[1] or gap[1] >= span[2] then
				table.insert(nextSpans, span)
			else
				if gap[1] > span[1] then
					table.insert(nextSpans, { span[1], gap[1] })
				end
				if gap[2] < span[2] then
					table.insert(nextSpans, { gap[2], span[2] })
				end
			end
		end
		spans = nextSpans
	end
	return spans
end

local function onLand(z: number): boolean
	return #riverGapsIn(z - 0.5, z + 0.5) == 0
end

local function tunnelAt(z: number): boolean
	for _, site in CrossingBuilder.Sites do
		if site.kind == "Tunnel" and math.abs(z - site.z) <= CrossingBuilder.RIDGE_HALF then
			return true
		end
	end
	return false
end

function WorldStreamer.RegisterHandler(self: WorldStreamer, kind: string, handler: Handler)
	self.handlers[kind] = handler
end

-- `x` values in the footprint are lane-relative (0 = track centre).
function WorldStreamer.AddFeature(
	self: WorldStreamer,
	kind: string,
	z: number,
	side: number,
	data: { [string]: any }?,
	footprint: Footprint?,
	alwaysSpawn: boolean?
): Feature
	self.featureCounter += 1
	local feature: Feature = {
		id = `{kind}{self.featureCounter}`,
		kind = kind,
		z = z,
		side = side,
		data = data or {},
		footprint = footprint or { xMin = -20, xMax = 20, zMin = z - 20, zMax = z + 20 },
		state = "Pending",
		instance = nil,
		alwaysSpawn = alwaysSpawn == true,
	}
	table.insert(self.features, feature)
	return feature
end

function WorldStreamer.GetFeatures(self: WorldStreamer, kind: string?): { Feature }
	if not kind then
		return self.features
	end
	local list = {}
	for _, feature in self.features do
		if feature.kind == kind then
			table.insert(list, feature)
		end
	end
	return list
end

function WorldStreamer.GetFeatureFolder(self: WorldStreamer): Folder
	return self.featuresFolder
end

-- True if the lane-relative rectangle overlaps no registered footprint (plus padding).
function WorldStreamer.IsAreaFree(
	self: WorldStreamer,
	xMin: number,
	xMax: number,
	zMin: number,
	zMax: number,
	padding: number?
): boolean
	local pad = padding or 0
	for _, feature in self.features do
		local fp = feature.footprint
		if
			xMax + pad > fp.xMin
			and xMin - pad < fp.xMax
			and zMax + pad > fp.zMin
			and zMin - pad < fp.zMax
		then
			return false
		end
	end
	return true
end

local function chunkIndexFor(z: number): number
	return math.floor(z / Track.ChunkLength)
end

function WorldStreamer._keepRange(self: WorldStreamer): (number, number, { number })
	local train = self.run.train
	local front = train:FrontZ()
	local rear = train:RearZ()
	local minIndex = chunkIndexFor(rear) - Track.ChunksBehind
	local maxIndex = chunkIndexFor(front) + Track.ChunksAhead
	local playerZs = {}
	for player in self.run.players do
		if player.Parent == Players then
			local root = RunUtil.GetRoot(player)
			if root and math.abs(root.Position.X - self.run.laneX) < Track.WorldHalfWidth + 200 then
				table.insert(playerZs, root.Position.Z)
			end
		end
	end
	return minIndex, maxIndex, playerZs
end

function WorldStreamer._isWanted(
	_self: WorldStreamer,
	index: number,
	minIndex: number,
	maxIndex: number,
	playerZs: { number }
): boolean
	if index < -2 or index > chunkIndexFor(Track.EndZ + 400) then
		return false
	end
	if index >= minIndex and index <= maxIndex then
		return true
	end
	local chunkMin = index * Track.ChunkLength
	local chunkMax = chunkMin + Track.ChunkLength
	for _, z in playerZs do
		if z + Track.PlayerKeepRadius >= chunkMin and z - Track.PlayerKeepRadius <= chunkMax then
			return true
		end
	end
	return false
end

function WorldStreamer.Step(self: WorldStreamer)
	if self.run.ended then
		return
	end
	local minIndex, maxIndex, playerZs = self:_keepRange()

	-- Build nearest-first so the track under the train always exists.
	local frontIndex = chunkIndexFor(self.run.train:FrontZ())
	local wanted = {}
	local scanMin, scanMax = minIndex, maxIndex
	for _, z in playerZs do
		scanMin = math.min(scanMin, chunkIndexFor(z - Track.PlayerKeepRadius))
		scanMax = math.max(scanMax, chunkIndexFor(z + Track.PlayerKeepRadius))
	end
	for index = scanMin, scanMax do
		if not self.chunks[index] and self:_isWanted(index, minIndex, maxIndex, playerZs) then
			table.insert(wanted, index)
		end
	end
	table.sort(wanted, function(a: number, b: number)
		return math.abs(a - frontIndex) < math.abs(b - frontIndex)
	end)
	for i = 1, math.min(#wanted, MAX_CHUNKS_PER_STEP) do
		self:_buildChunk(wanted[i])
	end
	for index in self.chunks do
		if not self:_isWanted(index, minIndex, maxIndex, playerZs) then
			self:_removeChunk(index)
		end
	end

	self:_stepFeatures(playerZs)
	self:_stepLeg()
end

-- Tracks the leg the locomotive is in; each leg is announced once, the first time the train reaches it.
function WorldStreamer._stepLeg(self: WorldStreamer)
	local run = self.run
	local index = RouteGenerator.LegIndexAt(run.train:FrontZ())
	if index == run.legIndex then
		return
	end
	run.legIndex = index
	local leg = run.route.legs[index]
	run.folder:SetAttribute("RouteLeg", index)
	run.folder:SetAttribute("RouteLegName", leg.Name)
	run.folder:SetAttribute("RouteBiome", leg.Biome)
	RunUtil.SetModifiers(run, "Leg", { FuelBurn = leg.FuelBurn })
	if index > self.legsAnnounced then
		self.legsAnnounced = index
		RunUtil.Toast(run, `Leg {index} of {#run.route.legs}: {leg.Name}. {leg.Blurb}`, "Info")
	end
end

-- Builds the first chunks synchronously so the crew never spawns over the void.
function WorldStreamer.Prewarm(self: WorldStreamer)
	local frontIndex = chunkIndexFor(self.run.train:FrontZ())
	for index = frontIndex - 1, frontIndex + 2 do
		if not self.chunks[index] then
			self:_buildChunk(index)
		end
	end
	self:_stepFeatures({})
end

function WorldStreamer._stepFeatures(self: WorldStreamer, playerZs: { number })
	local train = self.run.train
	local front = train:FrontZ()
	local rear = train:RearZ()
	local behindZ = rear
	for _, z in playerZs do
		behindZ = math.min(behindZ, z)
	end
	for _, feature in self.features do
		local fp = feature.footprint
		if feature.state == "Pending" then
			local near = fp.zMin <= front + Track.FeatureSpawnAhead
			if not near then
				for _, z in playerZs do
					if math.abs(z - feature.z) < Track.PlayerKeepRadius + 100 then
						near = true
						break
					end
				end
			end
			if near and fp.zMax >= behindZ - Track.FeatureDespawnBehind then
				self:_spawnFeature(feature)
			elseif fp.zMax < behindZ - Track.FeatureDespawnBehind and not feature.alwaysSpawn then
				feature.state = "Done" -- passed without ever being near (never happens at normal speeds)
			end
		elseif feature.state == "Live" then
			if fp.zMax < behindZ - Track.FeatureDespawnBehind then
				self:_despawnFeature(feature)
			end
		end
	end
end

function WorldStreamer._spawnFeature(self: WorldStreamer, feature: Feature)
	local handler = self.handlers[feature.kind]
	feature.state = "Live"
	if not handler then
		return
	end
	local ok, result = pcall(function()
		return handler.Spawn(feature)
	end)
	if ok then
		feature.instance = result
	else
		warn(`[WorldStreamer] {feature.id} spawn failed: {result}`)
	end
end

function WorldStreamer._despawnFeature(self: WorldStreamer, feature: Feature)
	-- Persistent features (stations, the Sanctuary) rebuild if the crew ever reverses back to them.
	feature.state = if feature.alwaysSpawn then "Pending" else "Done"
	local handler = self.handlers[feature.kind]
	if handler and handler.Despawn then
		local despawn = handler.Despawn
		local ok, message = pcall(function()
			despawn(feature)
		end)
		if not ok then
			warn(`[WorldStreamer] {feature.id} despawn failed: {message}`)
		end
	end
	if feature.instance then
		feature.instance:Destroy()
		feature.instance = nil
	end
end

local function chunkRegion(run: RunUtil.Run, index: number): (CFrame, Vector3)
	local zCenter = index * Track.ChunkLength + Track.ChunkLength / 2
	-- Keep smooth terrain subsurface so 4-stud voxels never swell above Y=0 and bury rails/floors.
	return CFrame.new(run.laneX, Track.GroundY - 10, zCenter),
		Vector3.new(Track.WorldHalfWidth * 2, 12, Track.ChunkLength)
end

function WorldStreamer._buildChunk(self: WorldStreamer, index: number)
	local run = self.run
	local folder = Instance.new("Folder")
	folder.Name = `Chunk{index}`
	local rng = Random.new(run.seed * 131 + index * 7919)
	local zMin = index * Track.ChunkLength
	local zMid = zMin + Track.ChunkLength / 2
	local L = Track.ChunkLength
	local laneX = run.laneX
	local biome = RouteGenerator.BiomeAt(run.route, zMid)

	-- Ground: exact Y=0 snow plane above subsurface terrain so tracks, floors, and NPCs never sink.
	local regionCF, regionSize = chunkRegion(run, index)
	workspace.Terrain:FillBlock(regionCF, regionSize, biome.Terrain)
	-- A river cuts the ground: snow only on the land either side, and the terrain cleared down to the ice.
	for _, span in landSpans(zMin, zMin + L) do
		BuildUtil.Static(
			folder,
			"SnowGround",
			Vector3.new(Track.WorldHalfWidth * 2, 1, span[2] - span[1]),
			CFrame.new(laneX, Track.GroundY - 0.5, (span[1] + span[2]) / 2),
			Palette.Snow,
			Enum.Material.Snow
		)
	end
	for _, gap in riverGapsIn(zMin, zMin + L) do
		workspace.Terrain:FillBlock(
			CFrame.new(
				laneX,
				Track.GroundY - (CrossingBuilder.RIVER_DEPTH + 1) / 2 - 1,
				(gap[1] + gap[2]) / 2
			),
			Vector3.new(Track.WorldHalfWidth * 2, CrossingBuilder.RIVER_DEPTH + 3, gap[2] - gap[1]),
			Enum.Material.Air
		)
	end
	for _, site in CrossingBuilder.Sites do
		if site.z >= zMin and site.z < zMin + L then
			CrossingBuilder.Build(folder, laneX, site)
		end
	end

	-- Track bed (beyond the Sanctuary buffer there is no more rail). Stepped voxel profile, bottom to top:
	-- dark gravel shoulder (0 → 0.35), light ballast crown (0.35 → 0.7), two-tone sleepers (0.7 → 1.0),
	-- iron rail foot (1.0 → 1.1) and a bright steel rail head whose top is exactly Track.RailTopY (1.3).
	-- Every layer runs the full chunk length, so neighbouring chunks butt together with no gaps.
	if zMin <= Track.EndZ + 20 and SLEIGH then
		-- Santa's sleigh runs on a packed sled trail instead: a firm blue-white lane, two glassy runner grooves
		-- where the sleigh's runners ride (Track.RailGauge apart), snow banks on both edges, and a candy-striped
		-- marker stake every 20 studs so the line still reads at speed and at night.
		local trim = { CanCollide = false, CanQuery = false }
		BuildUtil.Static(
			folder,
			"SledTrail",
			Vector3.new(16, 0.3, L),
			CFrame.new(laneX, 0.15, zMid),
			Color3.fromRGB(214, 226, 240),
			Enum.Material.Snow
		)
		for _, side in { -1, 1 } do
			BuildUtil.Static(
				folder,
				"RunnerGroove",
				Vector3.new(1, 0.06, L),
				CFrame.new(laneX + side * Track.RailGauge / 2, 0.33, zMid),
				Color3.fromRGB(150, 196, 230),
				Enum.Material.Ice,
				trim
			)
			-- Banks and stakes stop at a river's edge; the bridge's own trusses line the crossing.
			for _, span in landSpans(zMin, zMin + L) do
				BuildUtil.Static(
					folder,
					"TrailBank",
					Vector3.new(2.2, 0.7, span[2] - span[1]),
					CFrame.new(laneX + side * 9.1, 0.35, (span[1] + span[2]) / 2),
					Palette.Snow,
					Enum.Material.Snow,
					trim
				)
			end
			for z = zMin + 10, zMin + L - 1, 20 do
				if not onLand(z) then
					continue
				end
				for band = 0, 2 do
					BuildUtil.Static(
						folder,
						"TrailStake",
						Vector3.new(0.4, 0.8, 0.4),
						CFrame.new(laneX + side * 10.4, 0.7 + band * 0.8, z),
						if band % 2 == 0 then Palette.Red else Palette.White,
						Enum.Material.SmoothPlastic,
						trim
					)
				end
			end
		end
	elseif zMin <= Track.EndZ + 20 then
		local railLength = L
		local railMid = zMid
		local trim = { CanCollide = false, CanQuery = false }
		BuildUtil.Static(
			folder,
			"BallastShoulder",
			Vector3.new(18, 0.35, railLength),
			CFrame.new(laneX, 0.175, railMid),
			TRACK.Shoulder,
			Enum.Material.Slate
		)
		BuildUtil.Static(
			folder,
			"Ballast",
			Vector3.new(13.4, 0.35, railLength),
			CFrame.new(laneX, 0.525, railMid),
			TRACK.Ballast,
			Enum.Material.Pebble
		)
		-- Snow drifts banked against the shoulder: one voxel step that sinks into the white ground.
		for _, side in { -1, 1 } do
			for _, span in landSpans(zMin, zMin + L) do
				BuildUtil.Static(
					folder,
					"TrackDrift",
					Vector3.new(1.6, 0.2, span[2] - span[1]),
					CFrame.new(laneX + side * 9.8, 0.1, (span[1] + span[2]) / 2),
					Palette.Snow,
					Enum.Material.Snow,
					trim
				)
			end
		end
		local sleeperIndex = 0
		for z = zMin + 2, zMin + L - 1, 4 do
			sleeperIndex += 1
			BuildUtil.Static(
				folder,
				"Sleeper",
				Vector3.new(11, 0.3, 1.3),
				CFrame.new(laneX, 0.85, z),
				if sleeperIndex % 2 == 0 then TRACK.SleeperDark else TRACK.SleeperLight,
				Enum.Material.WoodPlanks,
				{ CanCollide = false }
			)
		end
		for _, side in { -1, 1 } do
			local railX = laneX + side * Track.RailGauge / 2
			BuildUtil.Static(
				folder,
				"RailFoot",
				Vector3.new(0.9, 0.1, railLength),
				CFrame.new(railX, 1.05, railMid),
				TRACK.RailFoot,
				Enum.Material.Metal,
				trim
			)
			BuildUtil.Static(
				folder,
				"Rail",
				Vector3.new(0.5, 0.25, railLength),
				CFrame.new(railX, Track.RailTopY - 0.125, railMid),
				TRACK.RailHead,
				Enum.Material.Metal
			)
		end
	end

	-- Telegraph poles along the -X verge: stone footing, square timber pole, cap block, crossarm, glass
	-- insulators, and one continuous wire per insulator strung to the next pole (wire height WIRE_Y).
	local WIRE_Y = 15.6
	-- Safe Stops span both sides of the line now: no pole or wire inside a station's compound.
	local function inStation(z: number): boolean
		for _, feature in self.features do
			if feature.kind == "SafeZone" and z >= feature.footprint.zMin and z <= feature.footprint.zMax then
				return true
			end
		end
		return false
	end
	local function poleXAt(z: number): number
		if self:IsAreaFree(-18, -14, z - 2, z + 2, 0) then
			return laneX - 16
		end
		return laneX - 24
	end
	for z = zMin, zMin + L - 1, 100 do
		-- No pole inside a tunnel ridge, and no wire running into one.
		if tunnelAt(z) or inStation(z) then
			continue
		end
		local strung = not tunnelAt(z + 100) and not inStation(z + 100)
		local x0 = poleXAt(z)
		local x1 = poleXAt(z + 100)
		local footingY = 0.4
		if not onLand(z) then
			-- Over a river the pole stands on a stilt down to the ice.
			local depth = CrossingBuilder.RIVER_DEPTH
			footingY = -depth + 0.4
			BuildUtil.Static(
				folder,
				"PoleStilt",
				Vector3.new(0.8, depth, 0.8),
				CFrame.new(x0, -depth / 2, z),
				Palette.DarkWood,
				Enum.Material.Wood
			)
		end
		BuildUtil.Static(
			folder,
			"PoleFooting",
			Vector3.new(1.6, 0.8, 1.6),
			CFrame.new(x0, footingY, z),
			Palette.Stone,
			Enum.Material.Slate
		)
		BuildUtil.Static(
			folder,
			"TelegraphPole",
			Vector3.new(0.8, 16, 0.8),
			CFrame.new(x0, 8, z),
			Palette.DarkWood,
			Enum.Material.Wood
		)
		BuildUtil.Static(
			folder,
			"PoleCap",
			Vector3.new(1, 0.3, 1),
			CFrame.new(x0, 16.15, z),
			Palette.Iron,
			Enum.Material.Metal,
			{ CanCollide = false, CanQuery = false }
		)
		BuildUtil.Static(
			folder,
			"Crossbar",
			Vector3.new(5, 0.4, 0.5),
			CFrame.new(x0, 15, z),
			Palette.Wood,
			Enum.Material.Wood,
			{ CanCollide = false }
		)
		-- Voxel knee braces: two short blocks stepped under the crossarm.
		for _, offset in { -1, 1 } do
			BuildUtil.Static(
				folder,
				"CrossbarBrace",
				Vector3.new(0.4, 0.8, 0.4),
				CFrame.new(x0 + offset * 0.6, 14.4, z),
				Palette.DarkWood,
				Enum.Material.Wood,
				{ CanCollide = false, CanQuery = false }
			)
		end
		for _, offset in { -2, 2 } do
			BuildUtil.Static(
				folder,
				"Insulator",
				Vector3.new(0.3, 0.5, 0.3),
				CFrame.new(x0 + offset, 15.45, z),
				TRACK.Insulator,
				Enum.Material.Glass,
				{ CanCollide = false, CanQuery = false }
			)
			if strung then
				local startPos = Vector3.new(x0 + offset, WIRE_Y, z)
				local endPos = Vector3.new(x1 + offset, WIRE_Y, z + 100)
				local span = endPos - startPos
				BuildUtil.Static(
					folder,
					"Wire",
					Vector3.new(0.12, 0.12, span.Magnitude),
					CFrame.lookAt((startPos + endPos) * 0.5, endPos),
					Palette.Black,
					Enum.Material.SmoothPlastic,
					{ CanCollide = false, CanQuery = false, CastShadow = false }
				)
			end
		end
	end

	-- Biome scenery (World/BiomeProps), kept off the track corridor and out of feature footprints.
	BiomeProps.Dress({
		folder = folder,
		laneX = laneX,
		zMin = zMin,
		rng = rng,
		isFree = function(xMin: number, xMax: number, z0: number, z1: number, padding: number): boolean
			return self:IsAreaFree(xMin, xMax, z0, z1, padding)
		end,
	}, biome)

	-- Invisible walls keep the crew inside the generated strip.
	for _, side in { -1, 1 } do
		BuildUtil.Static(
			folder,
			"Boundary",
			Vector3.new(2, 80, L),
			CFrame.new(laneX + side * (Track.WorldHalfWidth - 6), 40, zMid),
			Palette.White,
			Enum.Material.SmoothPlastic,
			{ Transparency = 1, CanQuery = false, CastShadow = false }
		)
	end

	-- Far mountain silhouettes beyond the boundary walls so the horizon is never empty: one snow-capped ridge per
	-- side per chunk, built from back-to-back wedges. They use their own Random (seeded by run + chunk), so the
	-- scenery rng stream above is untouched.
	local far = Random.new(run.seed * 977 + index * 101)
	for _, side in { -1, 1 } do
		local height = far:NextNumber(70, 150)
		local width = far:NextNumber(120, 200)
		local x = laneX + side * (Track.WorldHalfWidth + 60 + far:NextNumber(0, 90))
		local z = zMid + far:NextNumber(-40, 40)
		local rock = Color3.fromRGB(96, 108, 132):Lerp(Color3.fromRGB(70, 78, 98), far:NextNumber())
		for _, face in { -1, 1 } do
			BuildUtil.Static(
				folder,
				"FarMountain",
				Vector3.new(L * 1.1, height, width / 2),
				CFrame.new(x + face * width / 4, height / 2 - 2, z) * CFrame.Angles(0, -face * math.pi / 2, 0),
				rock,
				Enum.Material.Slate,
				{ ClassName = "WedgePart", CanCollide = false, CanQuery = false, CastShadow = false }
			)
			local cap = height * 0.32
			BuildUtil.Static(
				folder,
				"FarMountainSnow",
				Vector3.new(L * 1.1 - 4, cap, width / 2 * 0.32),
				CFrame.new(x + face * width / 4 * 0.32, height - cap / 2 - 1.9, z)
					* CFrame.Angles(0, -face * math.pi / 2, 0),
				Palette.Snow,
				Enum.Material.Snow,
				{ ClassName = "WedgePart", CanCollide = false, CanQuery = false, CastShadow = false }
			)
		end
	end

	folder.Parent = self.chunksFolder
	self.chunks[index] = folder
	self.clearedTerrain[index] = nil
end

function WorldStreamer._removeChunk(self: WorldStreamer, index: number)
	local folder = self.chunks[index]
	self.chunks[index] = nil
	if folder then
		folder:Destroy()
	end
	self:_clearTerrain(index)
end

function WorldStreamer._clearTerrain(self: WorldStreamer, index: number)
	if self.clearedTerrain[index] then
		return
	end
	self.clearedTerrain[index] = true
	local regionCF, regionSize = chunkRegion(self.run, index)
	-- Clear a taller box so snow mounds above ground go too.
	workspace.Terrain:FillBlock(
		regionCF * CFrame.new(0, 12, 0),
		regionSize + Vector3.new(0, 36, 0),
		Enum.Material.Air
	)
end

function WorldStreamer.GetDepotGiftDockOrigin(run: RunUtil.Run): Vector3
	return Vector3.new(run.laneX + 14.5, 5.95, -5)
end

function WorldStreamer.GetDepotCoalBinOrigin(run: RunUtil.Run): Vector3
	return Vector3.new(run.laneX + 14.5, 4.9, 14)
end

function WorldStreamer.GetDepotShopOrigin(run: RunUtil.Run): Vector3
	return Vector3.new(run.laneX + 29, 3.9, 4)
end

-- The depot's sell pad, on the open north end of the platform (station-sized, SafeZones.SellPadSize).
function WorldStreamer.GetDepotSellCFrame(run: RunUtil.Run): CFrame
	return CFrame.new(run.laneX + 24, 4.1, 32)
end

function WorldStreamer.GetDepotSpawnCFrames(run: RunUtil.Run): { CFrame }
	local laneX = run.laneX
	local lookAt = Vector3.new(laneX + 6, 5.5, 3)
	local list = {}
	for _, z in { 2, 6, -2, 10 } do
		local pos = Vector3.new(laneX + 19, 3.9, z)
		table.insert(list, CFrame.lookAt(pos, lookAt))
	end
	return list
end

function WorldStreamer.GetDepotSpawns(self: WorldStreamer): { CFrame }
	return WorldStreamer.GetDepotSpawnCFrames(self.run)
end

-- The start depot: festive Dispatch Compound with boarding bridges, gift loading dock, starter coal bin, and outfitter space.
function WorldStreamer._buildDepot(self: WorldStreamer)
	local run = self.run
	local depot = BuildUtil.Model("StartDepot", self.featuresFolder)
	local laneX = run.laneX
	local platCenterZ = Track.StartZ - 30 -- +10 -> Z spans -26..+46

	-- Stone plinth & main timber loading platform (top Y = 3.9 flush with sleigh/caboose floors).
	BuildUtil.Static(
		depot,
		"DepotFoundation",
		Vector3.new(25.2, 1.2, 71.2),
		CFrame.new(laneX + 22, 0.6, platCenterZ),
		Palette.Stone,
		Enum.Material.Slate
	)
	BuildUtil.Static(
		depot,
		"DepotPlatform",
		Vector3.new(26, 3.9, 72),
		CFrame.new(laneX + 22, 1.95, platCenterZ),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)

	-- Flush boarding bridges connecting DepotPlatform (X = laneX+9) to Caboose and Sleigh decks (X = laneX+7).
	BuildUtil.Static(
		depot,
		"BoardingBridge",
		Vector3.new(2.2, 0.4, 12),
		CFrame.new(laneX + 8, 3.7, -5),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	BuildUtil.Static(
		depot,
		"BoardingBridge",
		Vector3.new(2.2, 0.4, 10),
		CFrame.new(laneX + 8, 3.7, 14),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)

	-- Access steps off the north and south platform ends.
	for _, endSpec in { { z = -26, dir = -1 }, { z = 46, dir = 1 } } do
		for step = 1, 4 do
			BuildUtil.Static(
				depot,
				"DepotStep",
				Vector3.new(8, 0.9, 1.4),
				CFrame.new(laneX + 16, 3.45 - (step - 1) * 0.9, endSpec.z + endSpec.dir * (step * 1.2)),
				Palette.Wood,
				Enum.Material.WoodPlanks
			)
		end
	end

	-- Timber canopy posts, roof, snow cap, and warm golden lanterns.
	local canopyCenterZ = 8
	for _, xOffset in { 21, 34 } do
		for _, zPos in { -18, 0, 18, 34 } do
			BuildUtil.Static(
				depot,
				"CanopyPost",
				Vector3.new(0.8, 10.6, 0.8),
				CFrame.new(laneX + xOffset, 9.2, zPos),
				Palette.DarkWood,
				Enum.Material.Wood
			)
		end
	end
	BuildUtil.Static(
		depot,
		"DepotRoof",
		Vector3.new(16, 0.8, 60),
		CFrame.new(laneX + 27.5, 14.9, canopyCenterZ),
		Palette.DeepRed,
		Enum.Material.SmoothPlastic
	)
	BuildUtil.Static(
		depot,
		"DepotRoofSnow",
		Vector3.new(15, 0.4, 59),
		CFrame.new(laneX + 27.5, 15.5, canopyCenterZ),
		Palette.Snow,
		Enum.Material.Snow,
		{ CanCollide = false }
	)
	for i = 0, 9 do
		BuildUtil.Static(
			depot,
			"CanopyFascia",
			Vector3.new(0.3, 0.9, 5.8),
			CFrame.new(laneX + 19.6, 14.3, -19 + i * 6),
			if i % 2 == 0 then Palette.Crimson else Palette.Snow,
			Enum.Material.Fabric,
			{ CanCollide = false }
		)
	end
	for _, zPos in { -14, 0, 14, 28 } do
		local lantern = BuildUtil.Static(
			depot,
			"DepotLantern",
			Vector3.new(1.1, 1.1, 1.1),
			CFrame.new(laneX + 20.6, 13.6, zPos),
			Palette.Warm,
			Enum.Material.Neon,
			{ CanCollide = false }
		)
		BuildUtil.PointLight(lantern, Palette.Warm, 1.8, 36)
	end

	-- Back & end perimeter railings so the depot compound feels enclosed.
	BuildUtil.Static(
		depot,
		"DepotRailBack",
		Vector3.new(0.5, 2.4, 71),
		CFrame.new(laneX + 34.6, 5.1, platCenterZ),
		Palette.Wood,
		Enum.Material.Wood
	)
	for _, railZ in { -25.6, 45.6 } do
		BuildUtil.Static(
			depot,
			"DepotRailEnd",
			Vector3.new(14, 2.4, 0.5),
			CFrame.new(laneX + 27.5, 5.1, railZ),
			Palette.Wood,
			Enum.Material.Wood
		)
	end

	-- Overhead Depot Sign facing the sleigh & platform.
	local sign = BuildUtil.Static(
		depot,
		"DepotSign",
		Vector3.new(0.6, 2.8, 22),
		CFrame.new(laneX + 19.6, 12.6, canopyCenterZ),
		Palette.DeepRed,
		Enum.Material.Wood
	)
	BuildUtil.Sign(
		sign,
		"NORTH POLE DISPATCH DEPOT — LOAD PRESENTS & GEAR UP",
		Enum.NormalId.Left,
		Palette.Gold
	)

	-- Gift Loading Dock right beside the Caboose bridge where starting presents wait to be carried aboard.
	local dockOrigin = WorldStreamer.GetDepotGiftDockOrigin(run)
	local dock = BuildUtil.Static(
		depot,
		"PresentDock",
		Vector3.new(4.2, 2.0, 16),
		CFrame.new(dockOrigin.X, 4.9, dockOrigin.Z),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	BuildUtil.Static(
		depot,
		"PresentDockCloth",
		Vector3.new(3.6, 0.12, 15.2),
		CFrame.new(dockOrigin.X, 5.95, dockOrigin.Z),
		Palette.Crimson,
		Enum.Material.Fabric,
		{ CanCollide = false }
	)
	for _, dx in { -1.8, 1.8 } do
		for _, dz in { -7.6, 7.6 } do
			BuildUtil.Static(
				depot,
				"DockPost",
				Vector3.new(0.35, 1.4, 0.35),
				CFrame.new(dockOrigin.X + dx, 6.6, dockOrigin.Z + dz),
				Palette.Gold,
				Enum.Material.Metal,
				{ CanCollide = false }
			)
		end
	end
	BuildUtil.Billboard(dock, "GIFT LOADING DOCK\nGRAB & LOAD ONTO SLEIGH", 3.6, Palette.Gold, 75)

	-- Starter Coal Bin right beside the Sleigh cab & Magic Stove.
	local coalOrigin = WorldStreamer.GetDepotCoalBinOrigin(run)
	local coalBin = BuildUtil.Static(
		depot,
		"CoalBin",
		Vector3.new(4.2, 0.3, 5.2),
		CFrame.new(coalOrigin.X, 4.05, coalOrigin.Z),
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	for _, dx in { -1.95, 1.95 } do
		BuildUtil.Static(
			depot,
			"CoalBinWall",
			Vector3.new(0.3, 0.85, 5.2),
			CFrame.new(coalOrigin.X + dx, 4.48, coalOrigin.Z),
			Palette.Wood,
			Enum.Material.WoodPlanks
		)
	end
	for _, dz in { -2.45, 2.45 } do
		BuildUtil.Static(
			depot,
			"CoalBinWall",
			Vector3.new(3.6, 0.85, 0.3),
			CFrame.new(coalOrigin.X, 4.48, coalOrigin.Z + dz),
			Palette.Wood,
			Enum.Material.WoodPlanks
		)
	end
	BuildUtil.Billboard(
		coalBin,
		`COAL · ${ExpressConfig.Depot.CoalPrice} JB A SACK\nBUY, THEN PUT IN THE MAGIC STOVE`,
		2.8,
		Color3.fromRGB(255, 185, 85),
		75
	)

	-- Sell pad: drop loot here for Jingle Bucks, same as at every station.
	local sellCF = WorldStreamer.GetDepotSellCFrame(run)
	local padSize = ExpressConfig.SafeZones.SellPadSize
	local sellPad = BuildUtil.Static(
		depot,
		"DepotSellPad",
		Vector3.new(padSize.X, 0.2, padSize.Z),
		sellCF * CFrame.new(0, -0.1, 0),
		Palette.Gold,
		Enum.Material.SmoothPlastic,
		{ CanCollide = false }
	)
	BuildUtil.Marker(sellPad, 12)
	for _, side in { -1, 1 } do
		BuildUtil.Static(
			depot,
			"DepotSellPadEdge",
			Vector3.new(padSize.X + 0.6, 0.3, 0.3),
			sellCF * CFrame.new(0, 0, side * (padSize.Z / 2 + 0.15)),
			Palette.DarkWood,
			Enum.Material.WoodPlanks,
			{ CanCollide = false }
		)
	end
	BuildUtil.Billboard(sellPad, "SELL PAD\nDROP LOOT HERE FOR JINGLE BUCKS", 3, Palette.Gold, 90)

	-- Departure Arch spanning over the sled trail ahead of Santa's Sleigh.
	local archZ = Track.StartZ + 16
	for _, side in { -1, 1 } do
		BuildUtil.Static(
			depot,
			"DeparturePillar",
			Vector3.new(1.6, 16, 1.6),
			CFrame.new(laneX + side * 12.5, 8, archZ),
			Palette.DeepRed,
			Enum.Material.Wood
		)
		local archLamp = BuildUtil.Static(
			depot,
			"DepartureLantern",
			Vector3.new(1.2, 1.2, 1.2),
			CFrame.new(laneX + side * 11.4, 15.6, archZ),
			Palette.Warm,
			Enum.Material.Neon,
			{ CanCollide = false }
		)
		BuildUtil.PointLight(archLamp, Palette.Warm, 1.6, 30)
	end
	local archBanner = BuildUtil.Static(
		depot,
		"DepartureArch",
		Vector3.new(26.6, 2.6, 1.2),
		CFrame.new(laneX, 17.2, archZ),
		Palette.DeepRed,
		Enum.Material.Wood
	)
	BuildUtil.Sign(archBanner, "60 KM TO THE SANCTUARY ->", Enum.NormalId.Back, Palette.Gold)

	BuildUtil.Static(
		depot,
		"BufferStop",
		Vector3.new(8, 3, 2),
		CFrame.new(laneX, 1.5, Track.StartZ - 60),
		Palette.Red,
		Enum.Material.Metal
	)
	run.cleaner:Add(depot)
end

-- A roadside sign facing the oncoming train a little past the start of every leg after the first.
function WorldStreamer._planLegMarkers(self: WorldStreamer)
	local legs = self.run.route.legs
	for index = 2, #legs do
		local z = legs[index].StartZ + ExpressConfig.Route.LegMarkerOffset
		self:AddFeature(
			"LegMarker",
			z,
			-1,
			{ leg = index },
			{ xMin = -34, xMax = -18, zMin = z - 4, zMax = z + 4 }
		)
	end
	self:RegisterHandler("LegMarker", {
		Spawn = function(feature: Feature): Instance?
			local run = self.run
			local leg = run.route.legs[feature.data.leg :: number]
			local model = BuildUtil.Model("LegMarker", self.featuresFolder)
			local x = run.laneX - 26
			for _, offset in { -6.5, 6.5 } do
				BuildUtil.Static(
					model,
					"SignPost",
					Vector3.new(0.6, 9, 0.6),
					CFrame.new(x + offset, 4.5, feature.z),
					Palette.DarkWood,
					Enum.Material.Wood
				)
			end
			local board = BuildUtil.Static(
				model,
				"SignBoard",
				Vector3.new(15, 4.5, 0.5),
				CFrame.new(x, 7.5, feature.z),
				Palette.DeepGreen,
				Enum.Material.Wood
			)
			BuildUtil.Sign(
				board,
				`LEG {feature.data.leg} · {string.upper(leg.Name)}`,
				Enum.NormalId.Front,
				Palette.Gold
			)
			return model
		end,
	})
end

function WorldStreamer.Destroy(self: WorldStreamer)
	for _, feature in self.features do
		if feature.state == "Live" then
			self:_despawnFeature(feature)
		end
	end
	for index in self.chunks do
		self:_removeChunk(index)
	end
	-- Also clear any terrain left over from chunks removed earlier but never re-cleared.
	for index, cleared in self.clearedTerrain do
		if not cleared then
			self:_clearTerrain(index)
		end
	end
	self.chunksFolder:Destroy()
	self.featuresFolder:Destroy()
end

return WorldStreamer
