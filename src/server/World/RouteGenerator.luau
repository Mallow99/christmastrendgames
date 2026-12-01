--!strict
-- Rolls one run's route from `ExpressConfig.Route`: a fixed spine (legs, biomes, stations, bosses) with rolled
-- slots. Pure and deterministic: the same seed always yields the same plan, and it creates no instances, so it
-- runs headless. The feature services (PoiFactory, PassengerRescueService, TrackHazardService) place their
-- features from the plan; WorldStreamer dresses each chunk in its leg's biome.
--
-- Rolling, in order:
--   1. every slot rolls one kind from its weighted table (Fixed slots too; their tables have one entry);
--   2. each leg's Limits are enforced, then the route-wide Limits (maximums first, then minimums);
--   3. back-to-back identical POIs are swapped for another POI from the same slot's table where possible.

local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)

local Route = ExpressConfig.Route

local RouteGenerator = {}

export type Placement = {
	kind: string, -- a slot kind (see ExpressConfig.Route)
	category: string, -- Stop | Loot | Crash | Blockade | Quiet
	z: number,
	side: number, -- -1 or 1
	leg: number,
	slot: number,
	roll: string,
	fixed: boolean,
}

export type Plan = {
	seed: number,
	legs: { ExpressConfig.RouteLeg },
	placements: { Placement },
}

local CATEGORY: { [string]: string } = {
	PassengerStop = "Stop",
	SnowedInCabin = "Loot",
	AbandonedToyShop = "Loot",
	FrozenDepot = "Loot",
	SleighCrashSite = "Crash",
	Blockade = "Blockade",
	Quiet = "Quiet",
}
RouteGenerator.Category = table.freeze(table.clone(CATEGORY))

-- When a minimum has to be forced onto a slot whose table cannot produce that category.
local FALLBACK_KIND: { [string]: string } = {
	Stop = "PassengerStop",
	Loot = "SnowedInCabin",
	Crash = "SleighCrashSite",
	Blockade = "Blockade",
}

-- Slots that may be overwritten to satisfy a minimum, most expendable first.
local DONOR_ORDER = { "Quiet", "Loot", "Stop", "Blockade", "Crash" }

local function categoryOf(kind: string): string
	return CATEGORY[kind] or "Quiet"
end

local function rollTable(name: string): ExpressConfig.RouteRoll
	local entries = Route.Rolls[name]
	assert(entries, `[RouteGenerator] unknown roll table {name}`)
	return entries
end

-- Weighted pick; `allow` filters candidate kinds (nil = all). Returns nil if nothing is allowed.
local function pick(rng: Random, entries: ExpressConfig.RouteRoll, allow: ((string) -> boolean)?): string?
	local total = 0
	for _, entry in entries do
		local kind = entry.Kind
		if not allow or allow(kind) then
			total += entry.Weight
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	local last: string? = nil
	for _, entry in entries do
		local kind = entry.Kind
		if not allow or allow(kind) then
			last = kind
			roll -= entry.Weight
			if roll <= 0 then
				return kind
			end
		end
	end
	return last
end

local function count(placements: { Placement }, category: string): number
	local n = 0
	for _, placement in placements do
		if placement.category == category then
			n += 1
		end
	end
	return n
end

local function setKind(placement: Placement, kind: string)
	placement.kind = kind
	placement.category = categoryOf(kind)
end

local function shuffled(rng: Random, list: { Placement }): { Placement }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = rng:NextInteger(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

local function legCount(all: { Placement }, leg: number, category: string): number
	local n = 0
	for _, placement in all do
		if placement.leg == leg and placement.category == category then
			n += 1
		end
	end
	return n
end

-- True if turning `placement` into `category` keeps its leg within that leg's maximum.
local function legHasRoom(all: { Placement }, placement: Placement, category: string): boolean
	local limit = Route.Legs[placement.leg].Limits[category]
	return limit == nil or legCount(all, placement.leg, category) < limit[2]
end

-- True if `placement` can give up its current category without dropping its leg below that leg's minimum.
local function legCanSpare(all: { Placement }, placement: Placement): boolean
	local limit = Route.Legs[placement.leg].Limits[placement.category]
	return limit == nil or legCount(all, placement.leg, placement.category) > limit[1]
end

-- Enforces { min, max } per category over `scope` (a subset of `all`). Never touches Fixed slots, and never
-- breaks a leg's own Limits while doing so (that matters for the route-wide pass).
local function enforce(
	rng: Random,
	scope: { Placement },
	limits: { [string]: { number } },
	all: { Placement }
)
	-- Iterate categories in a stable order so the result is deterministic.
	local categories = {}
	for category in limits do
		table.insert(categories, category)
	end
	table.sort(categories)

	local function atMax(category: string): boolean
		local limit = limits[category]
		return limit ~= nil and count(scope, category) >= limit[2]
	end

	-- Maximums: re-roll surplus slots into anything that is not already at its own maximum.
	for _, category in categories do
		local max = limits[category][2]
		for _, placement in shuffled(rng, scope) do
			if count(scope, category) <= max then
				break
			end
			if placement.category == category and not placement.fixed and legCanSpare(all, placement) then
				local kind = pick(rng, rollTable(placement.roll), function(candidate: string): boolean
					local other = categoryOf(candidate)
					return other ~= category and not atMax(other) and legHasRoom(all, placement, other)
				end)
				setKind(placement, kind or "Quiet")
			end
		end
	end

	-- Minimums: take donors (Quiet first) whose own category stays above its minimum.
	local function canDonate(placement: Placement): boolean
		if placement.fixed or not legCanSpare(all, placement) then
			return false
		end
		local limit = limits[placement.category]
		return limit == nil or count(scope, placement.category) > limit[1]
	end
	for _, category in categories do
		local min = limits[category][1]
		-- Pass 1: donors whose own table can roll this category. Pass 2: any donor, forced to the fallback kind.
		for pass = 1, 2 do
			for _, donorCategory in DONOR_ORDER do
				for _, placement in shuffled(rng, scope) do
					if count(scope, category) >= min then
						break
					end
					if
						placement.category == donorCategory
						and donorCategory ~= category
						and canDonate(placement)
						and legHasRoom(all, placement, category)
					then
						local kind = pick(rng, rollTable(placement.roll), function(candidate: string): boolean
							return categoryOf(candidate) == category
						end)
						if not kind and pass == 2 then
							kind = FALLBACK_KIND[category]
						end
						if kind then
							setKind(placement, kind)
						end
					end
				end
			end
		end
	end
end

-- Avoids the same POI twice in a row (two Frozen Depots back to back feels like a repeat, not a route). The
-- non-fixed one of a repeated pair is re-rolled into a POI that differs from both of its POI neighbours.
local function varyLoot(rng: Random, placements: { Placement })
	local loot = {}
	for _, placement in placements do
		if placement.category == "Loot" then
			table.insert(loot, placement)
		end
	end
	for index = 2, #loot do
		local before, current = loot[index - 1], loot[index]
		if current.kind == before.kind then
			local target, targetIndex = current, index
			if current.fixed then
				target, targetIndex = before, index - 1
			end
			if not target.fixed then
				local avoid: { [string]: boolean } = { [current.kind] = true }
				local neighbour = loot[targetIndex - 1]
				if neighbour then
					avoid[neighbour.kind] = true
				end
				neighbour = loot[targetIndex + 1]
				if neighbour then
					avoid[neighbour.kind] = true
				end
				local kind = pick(rng, rollTable(target.roll), function(candidate: string): boolean
					return categoryOf(candidate) == "Loot" and not avoid[candidate]
				end)
				if not kind then
					-- The slot's table has no other POI; any other POI keeps the category counts intact.
					for _, other in ExpressConfig.Poi.Kinds do
						if not avoid[other] then
							kind = other
							break
						end
					end
				end
				if kind then
					setKind(target, kind)
				end
			end
		end
	end
end

function RouteGenerator.Generate(seed: number): Plan
	local rng = Random.new(seed * 7 + 4099)
	local placements: { Placement } = {}
	local byLeg: { { Placement } } = {}
	for legIndex, leg in Route.Legs do
		local legPlacements = {}
		for slotIndex, slot in leg.Slots do
			local kind = pick(rng, rollTable(slot.Roll)) :: string
			local placement: Placement = {
				kind = kind,
				category = categoryOf(kind),
				z = slot.Z + rng:NextNumber(-Route.Jitter, Route.Jitter),
				side = if rng:NextNumber() < 0.5 then -1 else 1,
				leg = legIndex,
				slot = slotIndex,
				roll = slot.Roll,
				fixed = slot.Fixed == true,
			}
			table.insert(placements, placement)
			table.insert(legPlacements, placement)
		end
		byLeg[legIndex] = legPlacements
	end
	for legIndex, leg in Route.Legs do
		enforce(rng, byLeg[legIndex], leg.Limits, placements)
	end
	enforce(rng, placements, Route.Limits, placements)
	varyLoot(rng, placements)
	return { seed = seed, legs = Route.Legs, placements = placements }
end

-- Placements of one category (or one kind when `isKind` is true), in route order.
function RouteGenerator.Filter(plan: Plan, value: string, isKind: boolean?): { Placement }
	local list = {}
	for _, placement in plan.placements do
		if (if isKind then placement.kind else placement.category) == value then
			table.insert(list, placement)
		end
	end
	return list
end

-- The leg index containing `z` (clamped to the first and last legs).
function RouteGenerator.LegIndexAt(z: number): number
	local legs = Route.Legs
	for index, leg in legs do
		if z < leg.EndZ then
			return index
		end
	end
	return #legs
end

function RouteGenerator.LegAt(z: number): ExpressConfig.RouteLeg
	return Route.Legs[RouteGenerator.LegIndexAt(z)]
end

function RouteGenerator.BiomeAt(z: number): ExpressConfig.BiomeDef
	local biome = ExpressConfig.Biomes[RouteGenerator.LegAt(z).Biome]
	assert(biome, `[RouteGenerator] leg at {z} names an unknown biome`)
	return biome
end

-- One line per placement, for debugging and the /route chat command.
function RouteGenerator.Describe(plan: Plan): { string }
	local lines = {}
	local currentLeg = 0
	for _, placement in plan.placements do
		if placement.leg ~= currentLeg then
			currentLeg = placement.leg
			table.insert(lines, `Leg {currentLeg}: {plan.legs[currentLeg].Name}`)
		end
		if placement.category ~= "Quiet" then
			table.insert(lines, string.format("  %5.2f km  %s", placement.z / 1000, placement.kind))
		end
	end
	return lines
end

return RouteGenerator
