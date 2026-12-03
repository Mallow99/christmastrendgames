--!nocheck
-- Route crossings (World/CrossingBuilder + WorldStreamer): frozen rivers under a trestle bridge and tunnels
-- through rock ridges. Checks the sites sit inside one chunk and clear of everything else, the river cuts the
-- ground and terrain, drifts/banks/stakes stop at the water, poles stand on stilts over the ice and leave the
-- ridges alone, the train (and someone standing on it) fits through the bore, and enemies never spawn in rock.
--   lune run tests/ExpressCrossings

local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local Vector3 = roblox.Vector3
local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")
local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, ROOT)

local SSS = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")

local passed = 0
local function check(condition, message)
	if not condition then
		print("WARNINGS SO FAR:")
		for _, w in Engine.warnings do
			print("  " .. w)
		end
		error("FAIL: " .. message, 2)
	end
	passed += 1
	print("ok  " .. message)
end

local function frames(count, dt)
	dt = dt or 1 / 30
	for index = 1, count do
		Engine.clock += dt
		RunService.Heartbeat:Fire(dt)
		Engine.stepPhysics(dt)
		if index % 15 == 0 then
			task.wait()
		end
	end
	task.wait()
end

local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local CrossingBuilder = Engine.require(SSS.World.CrossingBuilder)
local Track = ExpressConfig.Track

local function box(part)
	local p, s = part.Position, part.Size
	local right = part.CFrame.RightVector
	local sx, sz = s.X, s.Z
	if math.abs(right.Z) > 0.7 then
		sx, sz = s.Z, s.X
	end
	return {
		min = Vector3.new(p.X - sx / 2, p.Y - s.Y / 2, p.Z - sz / 2),
		max = Vector3.new(p.X + sx / 2, p.Y + s.Y / 2, p.Z + sz / 2),
	}
end
local function overlaps(a, b)
	return a.min.X < b.max.X
		and a.max.X > b.min.X
		and a.min.Y < b.max.Y
		and a.max.Y > b.min.Y
		and a.min.Z < b.max.Z
		and a.max.Z > b.min.Z
end

-- 1. Sites: each inside a single chunk, rivers and tunnels both present.
local rivers, tunnels = 0, 0
for _, site in CrossingBuilder.Sites do
	local fp = CrossingBuilder.Footprint(site)
	local chunk = math.floor(site.z / Track.ChunkLength)
	local reach = if site.kind == "River" then CrossingBuilder.RIVER_WIDTH / 2 else CrossingBuilder.RIDGE_HALF
	check(
		math.floor((site.z - reach) / Track.ChunkLength) == chunk
			and math.floor((site.z + reach) / Track.ChunkLength) == chunk,
		`{site.name} fits inside chunk {chunk}`
	)
	check(fp.zMin < site.z and fp.zMax > site.z, `{site.name} footprint covers its site`)
	if site.kind == "River" then
		rivers += 1
	else
		tunnels += 1
	end
end
check(rivers >= 3 and tunnels >= 2, `route has rivers ({rivers}) and tunnels ({tunnels})`)

RunManager.Start()
local player = Engine.newPlayer(game, 995, "Trestle")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "crossings run started")
frames(5)
local world = run.world

-- 2. Every crossing is a world feature, and nothing else was planned on its ground (field notes: the note itself).
for _, site in CrossingBuilder.Sites do
	local found
	for _, feature in world:GetFeatures(site.kind) do
		if feature.z == site.z then
			found = feature
		end
	end
	check(found ~= nil, `{site.name} registered as a {site.kind} feature`)
	local fp = found.footprint
	for _, other in world:GetFeatures() do
		if other ~= found then
			if other.kind == "FieldNote" then
				local x, z = other.data.x, other.z
				check(
					not (x > fp.xMin and x < fp.xMax and z > fp.zMin and z < fp.zMax),
					`{other.id} note outside {site.name}`
				)
			else
				local o = other.footprint
				local hit = o.xMin < fp.xMax and o.xMax > fp.xMin and o.zMin < fp.zMax and o.zMax > fp.zMin
				check(not hit, `{other.id} ({other.kind}) planned clear of {site.name}`)
			end
		end
	end
end
-- Sites the other services keep in their own lists (not world features) stay clear too.
local others = {}
for _, site in run.bankVaults:GetPlannedSites() do
	table.insert(others, site.z)
end
for _, site in run.derailments:GetPlannedSites() do
	table.insert(others, site.z)
end
for _, site in CrossingBuilder.Sites do
	local fp = CrossingBuilder.Footprint(site)
	for _, z in others do
		check(z < fp.zMin - 60 or z > fp.zMax + 60, `{site.name} clear of the vault/wreck site at {z}`)
	end
end

-- 3. A river chunk: ground cut, ice and bridge built, drifts/banks/stakes off the water, pole on a stilt.
local function buildChunkAt(z)
	local index = math.floor(z / Track.ChunkLength)
	if world.chunks[index] then
		world:_removeChunk(index)
	end
	world:_buildChunk(index)
	return world.chunks[index]
end
local riverSite = CrossingBuilder.Sites[1]
check(riverSite.kind == "River", "first site is a river")
local g0, g1 = CrossingBuilder.RiverGap(riverSite)
local chunk = buildChunkAt(riverSite.z)
local river = chunk:FindFirstChild(`River_{riverSite.name}`)
check(river ~= nil and river:GetAttribute("Crossing") == "River", "river model built with its chunk")
local grounds = 0
for _, part in chunk:GetChildren() do
	if part:IsA("BasePart") then
		local b = box(part)
		if part.Name == "SnowGround" then
			grounds += 1
			check(b.max.Z <= g0 + 0.01 or b.min.Z >= g1 - 0.01, "snow ground stops at the banks")
		elseif part.Name == "TrackDrift" or part.Name == "TrailBank" or part.Name == "TrailStake" then
			check(b.max.Z <= g0 + 0.01 or b.min.Z >= g1 - 0.01, `{part.Name} stays off the bridge`)
		end
	end
end
check(grounds == 2, "chunk ground split into two pieces around the river")
local ice = river:FindFirstChild("RiverIce")
check(
	ice ~= nil and math.abs(box(ice).max.Y + CrossingBuilder.RIVER_DEPTH) < 0.01,
	"ice sits RIVER_DEPTH below ground"
)
local deck = river:FindFirstChild("BridgeDeck")
local deckBox = box(deck)
check(
	deckBox.min.Z <= g0 + 0.01 and deckBox.max.Z >= g1 - 0.01 and math.abs(deckBox.max.Y) < 0.01,
	"deck spans the gap at ground level"
)
local banks, bents, trusses = 0, 0, 0
for _, part in river:GetChildren() do
	if part.Name == "RiverBank" then
		banks += 1
		check(part.ClassName == "WedgePart", "bank is a slope")
	elseif part.Name == "TrestleLeg" then
		bents += 1
		check(math.abs(box(part).min.Y + CrossingBuilder.RIVER_DEPTH) < 0.01, "trestle leg stands on the ice")
	elseif part.Name == "TrussChordTop" then
		trusses += 1
	end
end
check(banks == 2 and bents >= 6 and trusses == 2, "two banks, trestle bents and both trusses")
local stilts = 0
for _, part in chunk:GetChildren() do
	if part.Name == "PoleStilt" then
		stilts += 1
		check(part.Position.Z > g0 and part.Position.Z < g1, "stilt only under a pole over the ice")
	end
end
check(stilts == 1, "the telegraph pole over the river stands on a stilt")

-- 4. A tunnel chunk: ridge and portals, no telegraph poles in the rock.
local tunnelSite
for _, site in CrossingBuilder.Sites do
	if site.kind == "Tunnel" then
		tunnelSite = site
		break
	end
end
local tchunk = buildChunkAt(tunnelSite.z)
local tunnel = tchunk:FindFirstChild(`Tunnel_{tunnelSite.name}`)
check(tunnel ~= nil, "tunnel model built with its chunk")
local portals = 0
for _, part in tunnel:GetChildren() do
	if part.Name == "PortalLintel" then
		portals += 1
		check(part:FindFirstChild("Sign") ~= nil, "portal lintel carries the tunnel's name")
	end
end
check(portals == 2, "a portal at each end")
for _, part in tchunk:GetChildren() do
	if part.Name == "TelegraphPole" or part.Name == "Wire" then
		local reach = CrossingBuilder.RIDGE_HALF
		local b = box(part)
		check(
			b.max.Z < tunnelSite.z - reach or b.min.Z > tunnelSite.z + reach,
			`{part.Name} kept out of the ridge`
		)
	end
end

-- 5. The train fits through the bore with room for someone standing on the roof, and clears the trusses.
local top, half = 0, 0
for _, part in run.train.model:GetDescendants() do
	if part:IsA("BasePart") and part.Transparency < 1 then
		local b = box(part)
		top = math.max(top, b.max.Y - Track.GroundY)
		half = math.max(half, math.abs(b.min.X - run.laneX), math.abs(b.max.X - run.laneX))
	end
end
print(`train envelope: top {top}, half width {half}`)
local ceiling = CrossingBuilder.BORE_HEIGHT - 0.8 -- underside of the rib beams
local wall = CrossingBuilder.BORE_HALF - 0.8 -- inner face of the rib posts
check(
	top + 5.5 < ceiling,
	`a player standing on the train's highest point clears the tunnel ribs ({top} + 5.5 < {ceiling})`
)
check(half < wall, `the train clears the tunnel walls ({half} < {wall})`)
check(half < 10.6 - 0.4, "the train clears the bridge trusses")
-- Nothing solid in the tunnel intrudes on the envelope the train sweeps through it.
local envelope = {
	min = Vector3.new(run.laneX - half, 0.4, tunnelSite.z - 200),
	max = Vector3.new(run.laneX + half, top, tunnelSite.z + 200),
}
for _, part in tunnel:GetDescendants() do
	if part:IsA("BasePart") and part.CanCollide then
		check(not overlaps(box(part), envelope), `tunnel {part.Name} clear of the train's path`)
	end
end
local riverEnvelope = {
	min = Vector3.new(run.laneX - half, 0.4, riverSite.z - 200),
	max = Vector3.new(run.laneX + half, top, riverSite.z + 200),
}
for _, part in river:GetDescendants() do
	if part:IsA("BasePart") and part.CanCollide then
		check(not overlaps(box(part), riverEnvelope), `bridge {part.Name} clear of the train's path`)
	end
end

-- 6. Rock test and enemy spawns.
local laneX = run.laneX
check(world:IsInsideRock(Vector3.new(laneX + 40, 0, tunnelSite.z)), "ridge flank is rock")
check(not world:IsInsideRock(Vector3.new(laneX, 0, tunnelSite.z)), "the bore is open")
check(not world:IsInsideRock(Vector3.new(laneX + 40, 0, tunnelSite.z + 200)), "past the ridge is open ground")
run.train.z = tunnelSite.z - 60
run.train:_layout(true)
local inRock = 0
local spawned = 0
for _ = 1, 400 do
	local cf = run.enemies:_spawnPoint()
	if cf then
		spawned += 1
		if world:IsInsideRock(cf.Position) then
			inRock += 1
		end
	end
end
check(spawned > 50, `enemy spawn points still found near a tunnel ({spawned})`)
check(inRock == 0, "no enemy spawn point inside the ridge")

RunManager.EndRun(runId, true, "crossings checked")
task.wait(8.5)
frames(2)
check(#Engine.warnings == 0, "zero warnings during ExpressCrossings")
print(`\n{passed} crossing checks passed.`)
