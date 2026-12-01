--!nocheck
-- Route generator invariants over many seeds: the spine never moves, every leg variant is well formed, every leg
-- and the whole route stay inside their Limits, nothing lands in a station or boss arena, hired hands are never
-- double-booked, and the same seed always rolls the same route. Then a live run checks the plan reaches the world.
--   lune run tests/ExpressRoute

local Engine = require("./support/ExpressEngine")

local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")

local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, ROOT)

local SSS = game:GetService("ServerScriptService")
local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local RouteGenerator = Engine.require(SSS.World.RouteGenerator)

local Route = ExpressConfig.Route
local SEEDS = 1500

local passed = 0
local function check(condition, message)
	if not condition then
		error("FAIL: " .. message, 2)
	end
	passed += 1
end

---------------------------------------------------------------- config sanity
local spine = Route.Spine
check(spine[1].StartZ == 0 and spine[#spine].EndZ == ExpressConfig.Track.FinishZ, "the spine spans the route")
for index = 2, #spine do
	check(spine[index].StartZ == spine[index - 1].EndZ, `leg {index} starts where leg {index - 1} ends`)
end
local stationZ = {}
for _, station in ExpressConfig.SafeZones.Stations do
	stationZ[station.Z] = true
end
for index, leg in spine do
	if index < #spine then
		check(stationZ[leg.EndZ], `a station ends leg {index}`)
	end
	if leg.Boss then
		local boss = ExpressConfig.Bosses[leg.Boss]
		check(
			boss and boss.GateZ > leg.StartZ and boss.GateZ < leg.EndZ,
			`{leg.Key}'s boss gate lies inside it`
		)
		check(ExpressConfig.Enemies[boss.Enemy] ~= nil, `{leg.Key}'s boss enemy exists`)
	end
	for _, name in leg.Pattern do
		check(Route.Rolls[name] ~= nil, `{leg.Key} pattern table {name} exists`)
	end
	check(leg.Danger.Health > 0 and leg.Danger.Spawn > 0, `{leg.Key} has a danger profile`)
	if index > 1 then
		check(leg.Danger.Health > spine[index - 1].Danger.Health, `danger climbs into {leg.Key}`)
	end
	for _, key in leg.Variants do
		local variant = ExpressConfig.Variants[key]
		check(variant ~= nil, `{leg.Key} variant {key} exists`)
		check(ExpressConfig.Biomes[variant.Biome] ~= nil, `{key} names a known biome`)
		check(variant.Rolls.Local ~= nil, `{key} has its own places`)
		if index < #spine then
			check(
				variant.Station and ExpressConfig.StationThemes[variant.Station.Theme] ~= nil,
				`{key} has a themed station`
			)
		end
		for _, phase in { "Day", "Night" } do
			for enemy in variant.Enemies[phase] do
				check(
					ExpressConfig.Enemies[enemy] and not ExpressConfig.Enemies[enemy].IsBoss,
					`{key} {phase} roster: {enemy}`
				)
			end
		end
		for name, entries in variant.Rolls do
			for _, entry in entries do
				check(
					RouteGenerator.CategoryOf(entry.Kind) ~= "Quiet" or entry.Kind == "Quiet",
					`{key}.{name}: {entry.Kind}`
				)
			end
		end
	end
end
for name, entries in Route.Rolls do
	for _, entry in entries do
		local kind = entry.Kind
		if string.sub(kind, 1, 1) == "@" then
			check(
				string.sub(kind, 2) == "Local" or Route.Rolls[string.sub(kind, 2)] ~= nil,
				`{name}: {kind} resolves`
			)
		else
			check(
				RouteGenerator.CategoryOf(kind) ~= "Quiet" or kind == "Quiet",
				`roll table {name} uses known kind {kind}`
			)
		end
		check(entry.Weight > 0, `roll table {name} weights are positive`)
	end
end
for kind, place in ExpressConfig.Places do
	check(place.Footprint.X > 0 and place.Footprint.Y > 0, `{kind} has a footprint`)
	if place.Loot then
		for item in place.Loot do
			check(ExpressConfig.Items[item] ~= nil, `{kind} loot item {item} exists`)
		end
		check(ExpressConfig.LootTables[kind] ~= nil, `{kind} loot table is registered`)
	end
end

-- Distance from z to the nearest station or boss gate.
local anchors = {}
for _, station in ExpressConfig.SafeZones.Stations do
	table.insert(anchors, station.Z)
end
for _, boss in ExpressConfig.Bosses do
	table.insert(anchors, boss.GateZ)
end
local function clearance(z)
	local best = math.huge
	for _, anchor in anchors do
		best = math.min(best, math.abs(anchor - z))
	end
	return best
end

---------------------------------------------------------------- many seeds
local totals = {}
local kindTotals = {}
local variantSeen = {}
local vaultRuns = 0
local function countIn(placements, category, leg)
	local n = 0
	for _, placement in placements do
		if placement.category == category and (leg == nil or placement.leg == leg) then
			n += 1
		end
	end
	return n
end
local hazardous = { Blockade = true, Crash = true, Rare = true, Vault = true }

for seed = 1, SEEDS do
	local plan = RouteGenerator.Generate(seed)
	local again = RouteGenerator.Generate(seed)
	check(#plan.legs == #spine, `seed {seed}: one resolved leg per spine leg`)
	for index, leg in plan.legs do
		check(
			table.find(spine[index].Variants, leg.Variant) ~= nil,
			`seed {seed}: leg {index} variant allowed`
		)
		check(again.legs[index].Variant == leg.Variant, `seed {seed}: variant deterministic`)
		variantSeen[leg.Variant] = true
	end

	local previousZ = -math.huge
	local previousLoot = nil
	local hands = {}
	for index, placement in plan.placements do
		local twin = again.placements[index]
		check(
			twin.kind == placement.kind and twin.z == placement.z and twin.side == placement.side,
			`seed {seed}: deterministic`
		)
		check(placement.z > previousZ, `seed {seed}: placements in route order`)
		previousZ = placement.z
		if placement.category ~= "Quiet" then
			check(
				clearance(placement.z) > 200,
				`seed {seed}: {placement.kind} at {placement.z} clears stations`
			)
		end
		if hazardous[placement.category] then
			check(
				clearance(placement.z) > ExpressConfig.Hazards.KeepClearOfStations,
				`seed {seed}: {placement.kind} at {placement.z} keeps hazard clearance`
			)
		end
		if placement.category == "Loot" then
			if previousLoot then
				check(placement.kind ~= previousLoot, `seed {seed}: no back-to-back identical POIs`)
			end
			previousLoot = placement.kind
		end
		if placement.kind == "Wanderer" then
			check(placement.hand ~= nil, `seed {seed}: every Wanderer brings a hand`)
		end
		if placement.hand then
			check(not hands[placement.hand], `seed {seed}: {placement.hand} waits in one place only`)
			hands[placement.hand] = true
		end
		kindTotals[placement.kind] = (kindTotals[placement.kind] or 0) + 1
	end
	check(#plan.stations == #ExpressConfig.SafeZones.Stations, `seed {seed}: every station planned`)
	for _, station in plan.stations do
		check(ExpressConfig.StationThemes[station.theme] ~= nil, `seed {seed}: {station.name} has a theme`)
		check(
			#station.hires == ExpressConfig.Hiring.OffersPerStation,
			`seed {seed}: {station.name} hiring board`
		)
		for _, hand in station.hires do
			check(not hands[hand], `seed {seed}: {station.name} does not offer a hand waiting elsewhere`)
			check(
				not ExpressConfig.Hands[hand].StableOnly,
				`seed {seed}: stable-only hands are never for hire`
			)
		end
	end

	for legIndex, leg in plan.legs do
		for category, limit in leg.Limits do
			local n = countIn(plan.placements, category, legIndex)
			check(
				n >= limit[1] and n <= limit[2],
				`seed {seed}: leg {leg.Key} {category} = {n} within limits`
			)
		end
	end
	for category, limit in Route.Limits do
		local n = countIn(plan.placements, category)
		check(n >= limit[1] and n <= limit[2], `seed {seed}: route {category} = {n} within limits`)
	end
	for _, category in
		{ "Stop", "Loot", "Fuel", "Crash", "Rare", "Vault", "Blockade", "Hand", "Quest", "Quiet" }
	do
		totals[category] = (totals[category] or 0) + countIn(plan.placements, category)
	end
	if countIn(plan.placements, "Vault") > 0 then
		vaultRuns += 1
	end
end

for _, leg in spine do
	for _, key in leg.Variants do
		check(variantSeen[key], `variant {key} shows up across seeds`)
	end
end
local vaultShare = vaultRuns / SEEDS
check(
	vaultShare > 0.05 and vaultShare < 0.3,
	`Santa's Vault is rare ({string.format("%.1f", vaultShare * 100)}% of runs)`
)

-- Different seeds really do differ.
local distinct = {}
for seed = 1, 200 do
	local signature = {}
	for _, placement in RouteGenerator.Generate(seed).placements do
		table.insert(signature, placement.kind)
	end
	distinct[table.concat(signature, ",")] = true
end
local distinctCount = 0
for _ in distinct do
	distinctCount += 1
end
check(distinctCount == 200, `200 seeds roll 200 distinct routes ({distinctCount})`)

check(RouteGenerator.LegIndexAt(0) == 1 and RouteGenerator.LegIndexAt(7999) == 1, "leg lookup: leg 1")
check(
	RouteGenerator.LegIndexAt(8000) == 2 and RouteGenerator.LegIndexAt(59999) == 6,
	"leg lookup: boundaries"
)
check(RouteGenerator.LegIndexAt(65000) == #spine, "leg lookup clamps past the end")
local samplePlan = RouteGenerator.Generate(7)
check(
	RouteGenerator.BiomeAt(samplePlan, 22000) == ExpressConfig.Biomes[samplePlan.legs[3].Biome],
	"biome lookup follows the rolled variant"
)
check(#RouteGenerator.Describe(samplePlan) > #spine, "describe lists the route")

---------------------------------------------------------------- report
local function report()
	print(string.format("ExpressRoute: %d checks passed over %d seeds", passed, SEEDS))
	print(string.format("Santa's Vault in %.1f%% of runs", vaultShare * 100))
	print("Average per route:")
	for _, category in
		{ "Stop", "Loot", "Fuel", "Crash", "Rare", "Vault", "Blockade", "Hand", "Quest", "Quiet" }
	do
		print(string.format("  %-9s %.2f", category, totals[category] / SEEDS))
	end
	print("Sample route (seed 7):")
	for _, line in RouteGenerator.Describe(samplePlan) do
		print("  " .. line)
	end
end

if require("@lune/process").env.ROUTE_GEN_ONLY then -- generator checks only
	report()
	return
end

---------------------------------------------------------------- a live run follows its plan
do
	local task = require("@lune/task")
	local RunService = game:GetService("RunService")
	local RunManager = Engine.require(SSS.Gameplay.RunManager)
	local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
	RunManager.Start()
	local player = Engine.newPlayer(game, 4242, "Rae")
	local id = RunManager.StartRun({ player }, { difficulty = "Normal" })
	local run = RunUtil.GetRun(id)
	check(run ~= nil and run.route ~= nil, "a started run carries its route plan")
	check(run.route.seed == run.seed, "the plan is rolled from the run seed")

	-- Every rolled structure became a world feature (or was nudged along by up to five SlotShifts).
	local featureKind = {
		Stop = "PassengerStop",
		Loot = "Poi",
		Fuel = "Poi",
		Crash = "Poi",
		Rare = "Poi",
		Vault = "Vault",
		Blockade = "Blockade",
		Hand = "Wanderer",
		Quest = "JobPost",
	}
	for _, placement in run.route.placements do
		local kind = featureKind[placement.category]
		if kind then
			local found = false
			for _, feature in run.world:GetFeatures(kind) do
				local offset = feature.z - placement.z
				if
					offset >= -0.01
					and offset <= Route.SlotShift * 5 + 0.01
					and (kind ~= "Poi" or feature.data.kind == placement.kind)
				then
					found = true
				end
			end
			check(found, `{placement.kind} at {math.floor(placement.z)} became a world feature`)
		end
	end
	check(
		#run.world:GetFeatures("LegMarker") == #spine - 1,
		"a roadside sign marks every leg after the first"
	)

	-- Every chunk of the line builds in its leg's biome without errors (sampled every 2 km).
	local built = 0
	for z = 1000, ExpressConfig.Track.FinishZ - 1000, 2000 do
		local chunkIndex = math.floor(z / ExpressConfig.Track.ChunkLength)
		run.world:_buildChunk(chunkIndex)
		check(#run.world.chunks[chunkIndex]:GetChildren() > 10, `chunk at {z / 1000} km is dressed`)
		run.world:_removeChunk(chunkIndex)
		built += 1
	end
	check(built >= 29, "sampled the whole line")

	-- Crossing into a new leg updates the run attributes and is announced once.
	local function legToasts()
		local n = 0
		for _, entry in Engine.fired.ExpressFx or {} do
			if entry.payload.kind == "Toast" and string.find(entry.payload.text, "^Leg %d") then
				n += 1
			end
		end
		return n
	end
	local function stepAt(z)
		run.train.z = z
		run.train.speed = 0
		run.train:_layout(true)
		for _ = 1, 20 do -- the world steps every 0.5 s
			Engine.clock += 1 / 30
			RunService.Heartbeat:Fire(1 / 30)
		end
		task.wait()
	end
	stepAt(1000)
	check(run.folder:GetAttribute("RouteLeg") == 1, "leg 1 at departure")
	local before = legToasts()
	stepAt(22500)
	check(run.folder:GetAttribute("RouteLeg") == 3, "leg 3 at 22.5 km")
	check(run.folder:GetAttribute("RouteLegName") == run.route.legs[3].Name, "leg name published")
	check(run.folder:GetAttribute("RouteBiome") == run.route.legs[3].Biome, "biome published")
	check(legToasts() == before + 1, "entering a leg is announced")
	stepAt(17000)
	stepAt(22600)
	check(legToasts() == before + 1, "reversing out of a leg and back is not announced again")
	RunManager.EndRun(id, false, "test over")
	task.wait()
end

report()
