--!nocheck
-- Route generator invariants over many seeds: the fixed spine never moves, every leg and the whole route stay
-- inside their Limits, nothing lands in a station or boss arena, and the same seed always rolls the same route.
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
local SEEDS = 3000

local passed = 0
local function check(condition, message)
	if not condition then
		error("FAIL: " .. message, 2)
	end
	passed += 1
end

---------------------------------------------------------------- config sanity
local legs = Route.Legs
check(legs[1].StartZ == 0 and legs[#legs].EndZ == ExpressConfig.Track.FinishZ, "legs span the whole route")
for index = 2, #legs do
	check(legs[index].StartZ == legs[index - 1].EndZ, `leg {index} starts where leg {index - 1} ends`)
end
for _, station in ExpressConfig.SafeZones.Stations do
	local isBoundary = false
	for _, leg in legs do
		isBoundary = isBoundary or leg.StartZ == station.Z
	end
	check(isBoundary, `{station.Name} sits on a leg boundary`)
end
for _, leg in legs do
	check(ExpressConfig.Biomes[leg.Biome] ~= nil, `{leg.Key} names a known biome`)
	for _, slot in leg.Slots do
		check(Route.Rolls[slot.Roll] ~= nil, `{leg.Key} slot at {slot.Z} names a known roll table`)
		check(
			slot.Z - Route.Jitter > leg.StartZ and slot.Z + Route.Jitter < leg.EndZ,
			`{leg.Key} slot at {slot.Z} stays inside its leg after jitter`
		)
	end
end
for name, entries in Route.Rolls do
	for _, entry in entries do
		check(RouteGenerator.Category[entry.Kind] ~= nil, `roll table {name} uses known kind {entry.Kind}`)
		check(entry.Weight > 0, `roll table {name} weights are positive`)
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
local function countIn(placements, category, leg)
	local n = 0
	for _, placement in placements do
		if placement.category == category and (leg == nil or placement.leg == leg) then
			n += 1
		end
	end
	return n
end

for seed = 1, SEEDS do
	local plan = RouteGenerator.Generate(seed)
	local again = RouteGenerator.Generate(seed)
	local slotCount = 0
	for _, leg in legs do
		slotCount += #leg.Slots
	end
	check(#plan.placements == slotCount, `seed {seed}: one placement per slot`)

	local previousZ = -math.huge
	local previousLoot = nil
	for index, placement in plan.placements do
		local twin = again.placements[index]
		check(
			twin.kind == placement.kind and twin.z == placement.z and twin.side == placement.side,
			`seed {seed}: deterministic`
		)
		check(placement.z > previousZ, `seed {seed}: placements in route order`)
		previousZ = placement.z
		local leg = legs[placement.leg]
		local slot = leg.Slots[placement.slot]
		if slot.Fixed then
			local inTable = false
			for _, entry in Route.Rolls[slot.Roll] do
				inTable = inTable or entry.Kind == placement.kind
			end
			check(inTable, `seed {seed}: fixed slot keeps a kind from its own table`)
		end
		-- Every structure keeps clear of stations and boss gates (hazards need the most room).
		if placement.category ~= "Quiet" then
			check(
				clearance(placement.z) > 200,
				`seed {seed}: {placement.kind} at {placement.z} clears stations`
			)
		end
		if placement.category == "Blockade" or placement.category == "Crash" then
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
		kindTotals[placement.kind] = (kindTotals[placement.kind] or 0) + 1
	end

	for legIndex, leg in legs do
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
		totals[category] = (totals[category] or 0) + n
	end
	totals.Loot = (totals.Loot or 0) + countIn(plan.placements, "Loot")
	totals.Quiet = (totals.Quiet or 0) + countIn(plan.placements, "Quiet")
end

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
check(distinctCount > 150, `200 seeds roll at least 150 distinct routes ({distinctCount})`)

check(RouteGenerator.LegIndexAt(0) == 1 and RouteGenerator.LegIndexAt(4999) == 1, "leg lookup: leg 1")
check(
	RouteGenerator.LegIndexAt(5000) == 2 and RouteGenerator.LegIndexAt(19999) == 4,
	"leg lookup: boundaries"
)
check(RouteGenerator.LegIndexAt(25000) == #legs, "leg lookup clamps past the end")
check(RouteGenerator.BiomeAt(12000) == ExpressConfig.Biomes.IcefangRidge, "biome lookup")
check(#RouteGenerator.Describe(RouteGenerator.Generate(7)) > #legs, "describe lists the route")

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
	local function placedNear(kind, placement, predicate)
		for _, feature in run.world:GetFeatures(kind) do
			local offset = feature.z - placement.z
			if
				offset >= -0.01
				and offset <= Route.SlotShift * 5 + 0.01
				and (not predicate or predicate(feature))
			then
				return true
			end
		end
		return false
	end
	for _, placement in run.route.placements do
		local found = true
		if placement.category == "Stop" then
			found = placedNear("PassengerStop", placement)
		elseif placement.category == "Loot" or placement.category == "Crash" then
			found = placedNear("Poi", placement, function(feature)
				return feature.data.kind == placement.kind
			end)
		elseif placement.category == "Blockade" then
			found = placedNear("Blockade", placement)
		end
		check(found, `{placement.kind} at {math.floor(placement.z)} became a world feature`)
	end
	check(#run.world:GetFeatures("LegMarker") == #legs - 1, "a roadside sign marks every leg after the first")

	-- Each biome dresses its chunks (built directly, away from the train, then removed).
	local function partNames(chunkIndex)
		run.world:_buildChunk(chunkIndex)
		local names = {}
		for _, part in run.world.chunks[chunkIndex]:GetChildren() do
			names[part.Name] = (names[part.Name] or 0) + 1
		end
		run.world:_removeChunk(chunkIndex)
		return names
	end
	local cliffs, deadTrees, lanterns, ponds, pinewoodExtras = 0, 0, 0, 0, 0
	for chunkIndex = 61, 70 do -- 12.2-14.2 km: Icefang Ridge
		cliffs += partNames(chunkIndex).CliffRock or 0
	end
	for chunkIndex = 86, 95 do -- 17.2-19.2 km: Blackwood
		local names = partNames(chunkIndex)
		deadTrees += names.DeadTrunk or 0
		lanterns += names.Lantern or 0
	end
	for chunkIndex = 31, 40 do -- 6.2-8.2 km: Frozen Lakes
		ponds += partNames(chunkIndex).FrozenPond or 0
	end
	for chunkIndex = 8, 17 do -- 1.6-3.6 km: Pinewood
		local names = partNames(chunkIndex)
		pinewoodExtras += (names.CliffRock or 0) + (names.DeadTrunk or 0) + (names.FrozenPond or 0)
	end
	check(cliffs >= 20, `Icefang Ridge chunks build canyon walls ({cliffs})`)
	check(
		deadTrees >= 30 and lanterns >= 1,
		`Blackwood chunks build dead trees and lanterns ({deadTrees}, {lanterns})`
	)
	check(ponds >= 5, `Frozen Lakes chunks build frozen ponds ({ponds})`)
	check(pinewoodExtras == 0, "Pinewood chunks carry no other biome's dressing")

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
	stepAt(12500)
	check(run.folder:GetAttribute("RouteLeg") == 3, "leg 3 at 12.5 km")
	check(run.folder:GetAttribute("RouteLegName") == "Icefang Ridge", "leg name published")
	check(run.folder:GetAttribute("RouteBiome") == "IcefangRidge", "biome published")
	check(legToasts() == before + 1, "entering a leg is announced")
	stepAt(9000)
	stepAt(12600)
	check(legToasts() == before + 1, "reversing out of a leg and back is not announced again")
	RunManager.EndRun(id, false, "test over")
	task.wait()
end

print(string.format("ExpressRoute: %d checks passed over %d seeds", passed, SEEDS))
print("Average per route:")
local categories = {}
for category in totals do
	table.insert(categories, category)
end
table.sort(categories)
for _, category in categories do
	print(string.format("  %-9s %.2f", category, totals[category] / SEEDS))
end
local kinds = {}
for kind in kindTotals do
	table.insert(kinds, kind)
end
table.sort(kinds)
for _, kind in kinds do
	print(string.format("  %-17s %.2f", kind, kindTotals[kind] / SEEDS))
end
print("Sample route (seed 7):")
for _, line in RouteGenerator.Describe(RouteGenerator.Generate(7)) do
	print("  " .. line)
end
