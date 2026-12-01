--!strict
-- Streams one run's frozen 20 km route: snowy terrain, ballast/sleepers/rails, pines, rocks, telegraph poles and
-- invisible side walls, built in 200-stud chunks ahead of the train (and around any crew on foot) and torn down
-- behind. Chunks are generated from (run seed, chunk index), so a chunk rebuilt later looks identical.
-- Each chunk is dressed in its leg's biome (ExpressConfig.Biomes): Pinewood forest, Frozen Lakes ice sheets,
-- Icefang Ridge canyon walls, Blackwood dead trees and red lanterns. A roadside sign marks each new leg, and the
-- crew is told when the locomotive enters one (run attributes RouteLeg / RouteLegName / RouteBiome).
--
-- Gameplay features (POIs, passenger stops, Safe Zones, the Sanctuary, boss arenas, hazards) register here with
-- a footprint; scenery never grows inside a footprint, and each feature spawns once when the train approaches
-- and is removed once it is far behind everyone (it never respawns, so loot cannot be farmed).

local Players = game:GetService("Players")

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)
local RouteGenerator = require(script.Parent.RouteGenerator)

local Track = ExpressConfig.Track
local Palette = BuildUtil.Palette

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
	return self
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
	return CFrame.new(run.laneX, Track.GroundY - 6, zCenter),
		Vector3.new(Track.WorldHalfWidth * 2, 12, Track.ChunkLength)
end

local function buildPine(folder: Folder, position: Vector3, scale: number, rng: Random, color: Color3)
	local trunkHeight = 3.5 * scale
	BuildUtil.Static(
		folder,
		"PineTrunk",
		Vector3.new(1.2 * scale, trunkHeight, 1.2 * scale),
		CFrame.new(position + Vector3.new(0, trunkHeight / 2, 0)),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	local y = trunkHeight * 0.7
	local yaw = rng:NextNumber(0, math.pi)
	for tier = 1, 3 do
		local width = (8.5 - tier * 2) * scale
		local height = 3.2 * scale
		BuildUtil.Static(
			folder,
			"PineTier",
			Vector3.new(width, height, width),
			CFrame.new(position + Vector3.new(0, y + height / 2, 0))
				* CFrame.Angles(0, yaw + tier * math.pi / 4, 0),
			color,
			Enum.Material.Grass
		)
		y += height * 0.75
	end
	BuildUtil.Static(
		folder,
		"PineSnow",
		Vector3.new(2.2 * scale, 0.8 * scale, 2.2 * scale),
		CFrame.new(position + Vector3.new(0, y + 0.3 * scale, 0)) * CFrame.Angles(0, yaw, 0),
		Palette.Snow,
		Enum.Material.Snow,
		{ CanCollide = false }
	)
end

-- A bare, crooked dead tree (Blackwood).
local function buildDeadTree(folder: Folder, position: Vector3, rng: Random)
	local height = rng:NextNumber(9, 16)
	local lean = CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), rng:NextNumber(0, math.pi * 2), 0)
	local base = CFrame.new(position) * lean
	BuildUtil.Static(
		folder,
		"DeadTrunk",
		Vector3.new(1, height, 1),
		base * CFrame.new(0, height / 2, 0),
		Color3.fromRGB(48, 42, 40),
		Enum.Material.Wood
	)
	for branch = 1, 2 do
		local length = rng:NextNumber(3, 6)
		local y = height * (0.45 + branch * 0.2)
		BuildUtil.Static(
			folder,
			"DeadBranch",
			Vector3.new(0.45, length, 0.45),
			base
				* CFrame.new(0, y, 0)
				* CFrame.Angles(0, branch * math.pi * 0.8, math.rad(if branch == 1 then 50 else -40))
				* CFrame.new(0, length / 2, 0),
			Color3.fromRGB(48, 42, 40),
			Enum.Material.Wood,
			{ CanCollide = false }
		)
	end
end

-- A red lantern post by the line (Blackwood).
local function buildLantern(folder: Folder, position: Vector3)
	BuildUtil.Static(
		folder,
		"LanternPost",
		Vector3.new(0.5, 7, 0.5),
		CFrame.new(position + Vector3.new(0, 3.5, 0)),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	local lamp = BuildUtil.Static(
		folder,
		"Lantern",
		Vector3.new(1.1, 1.4, 1.1),
		CFrame.new(position + Vector3.new(0, 7.5, 0)),
		Color3.fromRGB(220, 40, 30),
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	BuildUtil.PointLight(lamp, Color3.fromRGB(255, 70, 50), 1.2, 16)
end

-- Canyon walls along both sides of the chunk (Icefang Ridge), kept clear of feature footprints.
function WorldStreamer._buildCliffs(
	self: WorldStreamer,
	folder: Folder,
	zMin: number,
	rng: Random,
	color: Color3
)
	local laneX = self.run.laneX
	local L = Track.ChunkLength
	for _, side in { -1, 1 } do
		local z = zMin
		while z < zMin + L do
			-- Segments overlap a little and never cross the chunk's end, so neighbouring chunks never double up.
			local length = math.min(rng:NextNumber(45, 75), zMin + L - z)
			local depth = rng:NextNumber(30, 55)
			local height = rng:NextNumber(40, 85)
			local inner = rng:NextNumber(150, 175)
			local zMid = z + length / 2
			local xMid = side * (inner + depth / 2)
			if
				self:IsAreaFree(xMid - depth / 2, xMid + depth / 2, zMid - length / 2, zMid + length / 2, 6)
			then
				local cf = CFrame.new(laneX + xMid, height / 2 - 4, zMid)
					* CFrame.Angles(0, math.rad(rng:NextNumber(-8, 8)), 0)
				BuildUtil.Static(
					folder,
					"CliffRock",
					Vector3.new(depth, height, length),
					cf,
					color,
					Enum.Material.Slate
				)
				BuildUtil.Static(
					folder,
					"CliffSnow",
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

function WorldStreamer._buildChunk(self: WorldStreamer, index: number)
	local run = self.run
	local folder = Instance.new("Folder")
	folder.Name = `Chunk{index}`
	local rng = Random.new(run.seed * 131 + index * 7919)
	local zMin = index * Track.ChunkLength
	local zMid = zMin + Track.ChunkLength / 2
	local L = Track.ChunkLength
	local laneX = run.laneX
	local biome = RouteGenerator.BiomeAt(zMid)

	-- Ground.
	local regionCF, regionSize = chunkRegion(run, index)
	workspace.Terrain:FillBlock(regionCF, regionSize, biome.Terrain)
	for _ = 1, rng:NextInteger(biome.Mounds[1], biome.Mounds[2]) do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local x = side * rng:NextNumber(40, Track.WorldHalfWidth - 40)
		local z = zMin + rng:NextNumber(10, L - 10)
		if self:IsAreaFree(x - 14, x + 14, z - 14, z + 14, 6) then
			workspace.Terrain:FillBall(Vector3.new(laneX + x, -4, z), rng:NextNumber(9, 16), biome.Terrain)
		end
	end

	-- Track bed (beyond the Sanctuary buffer there is no more rail).
	if zMin <= Track.EndZ + 20 then
		local railLength = L
		local railMid = zMid
		BuildUtil.Static(
			folder,
			"Ballast",
			Vector3.new(10, 0.6, railLength),
			CFrame.new(laneX, 0.3, railMid),
			Color3.fromRGB(96, 92, 90),
			Enum.Material.Slate
		)
		for z = zMin + 3, zMin + L - 1, 6 do
			BuildUtil.Static(
				folder,
				"Sleeper",
				Vector3.new(8, 0.35, 1.1),
				CFrame.new(laneX, 0.78, z),
				Palette.DarkWood,
				Enum.Material.Wood,
				{ CanCollide = false }
			)
		end
		for _, side in { -1, 1 } do
			BuildUtil.Static(
				folder,
				"Rail",
				Vector3.new(0.45, 0.55, railLength),
				CFrame.new(laneX + side * Track.RailGauge / 2, Track.RailTopY - 0.275, railMid),
				Palette.Steel,
				Enum.Material.Metal
			)
		end
	end

	-- Telegraph poles along the -X verge, wired together.
	for z = zMin, zMin + L - 1, 100 do
		if self:IsAreaFree(-16, -12, z - 2, z + 2, 0) then
			BuildUtil.Static(
				folder,
				"TelegraphPole",
				Vector3.new(0.8, 16, 0.8),
				CFrame.new(laneX - 14, 8, z),
				Palette.DarkWood,
				Enum.Material.Wood
			)
			BuildUtil.Static(
				folder,
				"Crossbar",
				Vector3.new(5, 0.4, 0.4),
				CFrame.new(laneX - 14, 15, z),
				Palette.DarkWood,
				Enum.Material.Wood,
				{ CanCollide = false }
			)
			for _, offset in { -2, 2 } do
				BuildUtil.Static(
					folder,
					"Wire",
					Vector3.new(0.12, 0.12, 100),
					CFrame.new(laneX - 14 + offset, 14.7, z + 50),
					Palette.Black,
					Enum.Material.SmoothPlastic,
					{ CanCollide = false, CanQuery = false, CastShadow = false }
				)
			end
		end
	end

	-- Pines and rocks, kept off the track corridor and out of feature footprints.
	for _ = 1, rng:NextInteger(biome.Pines[1], biome.Pines[2]) do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local x = side * (22 + rng:NextNumber() ^ 1.6 * (Track.WorldHalfWidth - 40))
		local z = zMin + rng:NextNumber(2, L - 2)
		if self:IsAreaFree(x - 5, x + 5, z - 5, z + 5, 4) then
			local scale = rng:NextNumber(biome.PineScale[1], biome.PineScale[2])
			buildPine(folder, Vector3.new(laneX + x, 0, z), scale, rng, biome.PineColor)
		end
	end
	for _ = 1, rng:NextInteger(biome.Rocks[1], biome.Rocks[2]) do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local x = side * rng:NextNumber(16, Track.WorldHalfWidth - 20)
		local z = zMin + rng:NextNumber(2, L - 2)
		if self:IsAreaFree(x - 4, x + 4, z - 4, z + 4, 3) then
			local size = rng:NextNumber(2.5, 7)
			BuildUtil.Static(
				folder,
				"Rock",
				Vector3.new(size, size, size),
				CFrame.new(laneX + x, size * 0.2, z),
				biome.RockColor,
				Enum.Material.Slate,
				{ Shape = Enum.PartType.Ball }
			)
		end
	end

	-- Biome dressing.
	for _ = 1, rng:NextInteger(biome.IceSheets[1], biome.IceSheets[2]) do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local width = rng:NextNumber(40, 90)
		local length = rng:NextNumber(50, 110)
		local x = side * rng:NextNumber(30 + width / 2, Track.WorldHalfWidth - 20 - width / 2)
		local z = zMin + rng:NextNumber(length / 2, math.max(length / 2, L - length / 2))
		if self:IsAreaFree(x - width / 2, x + width / 2, z - length / 2, z + length / 2, 6) then
			BuildUtil.Static(
				folder,
				"FrozenPond",
				Vector3.new(width, 0.4, length),
				CFrame.new(laneX + x, 0.2, z) * CFrame.Angles(0, math.rad(rng:NextNumber(-20, 20)), 0),
				Palette.Ice,
				Enum.Material.Ice
			)
		end
	end
	if biome.Cliffs then
		self:_buildCliffs(folder, zMin, rng, biome.RockColor)
	end
	for _ = 1, rng:NextInteger(biome.DeadTrees[1], biome.DeadTrees[2]) do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local x = side * (22 + rng:NextNumber() ^ 1.4 * (Track.WorldHalfWidth - 40))
		local z = zMin + rng:NextNumber(2, L - 2)
		if self:IsAreaFree(x - 4, x + 4, z - 4, z + 4, 3) then
			buildDeadTree(folder, Vector3.new(laneX + x, 0, z), rng)
		end
	end
	if rng:NextNumber() < biome.LanternChance then
		local z = zMin + rng:NextNumber(10, L - 10)
		if self:IsAreaFree(10, 14, z - 2, z + 2, 2) then
			buildLantern(folder, Vector3.new(laneX + 12, 0, z))
		end
	end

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

-- The start depot: a short platform behind the starting point so the first view is not the void.
function WorldStreamer._buildDepot(self: WorldStreamer)
	local run = self.run
	local depot = BuildUtil.Model("StartDepot", self.featuresFolder)
	local laneX = run.laneX
	BuildUtil.Static(
		depot,
		"DepotPlatform",
		Vector3.new(16, 3.9, 80),
		CFrame.new(laneX + 14, 1.95, Track.StartZ - 30),
		Palette.Stone,
		Enum.Material.Concrete
	)
	local sign = BuildUtil.Static(
		depot,
		"DepotSign",
		Vector3.new(0.6, 4, 16),
		CFrame.new(laneX + 21, 8, Track.StartZ - 30),
		Palette.DeepRed,
		Enum.Material.Wood
	)
	BuildUtil.Sign(sign, "LAST STOP DEPOT — 20 KM TO THE SANCTUARY", Enum.NormalId.Left, Palette.Gold)
	BuildUtil.Static(
		depot,
		"BufferStop",
		Vector3.new(8, 3, 2),
		CFrame.new(laneX, 1.5, Track.StartZ - 40),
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
