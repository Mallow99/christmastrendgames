--!strict
-- Rolls one run's route from ExpressConfig.Route: a fixed spine (six legs, stations, bosses) where legs 2-5 each
-- roll one of several variants (biome, places, enemies, station look), and every slot along a leg rolls one
-- structure from a weighted table. Pure and deterministic: the same seed always yields the same plan, and it
-- creates no instances, so it runs headless. The feature services place their features from the plan;
-- WorldStreamer dresses each chunk in its leg's biome.
--
-- Rolling, in order:
--   1. each spine leg picks its variant and lays out its slots (generated every SlotSpacing, plus Fixed slots
--      and a Supply slot before a boss gate);
--   2. every slot rolls one kind from its table ("@Local" expands to the variant's own places);
--   3. each leg's Limits are enforced, then the route-wide Limits (maximums first, then minimums);
--   4. back-to-back identical POIs are split up;
--   5. hired hands are assigned to Wanderers, Reindeer Stables and station Hiring Boards.

local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)

local Route = ExpressConfig.Route

local RouteGenerator = {}

export type Placement = {
	kind: string,
	category: string, -- Stop | Loot | Fuel | Crash | Rare | Vault | Blockade | Hand | Quest | Halt | Quiet
	z: number,
	side: number, -- -1 or 1
	leg: number,
	slot: number,
	roll: string,
	fixed: boolean,
	hand: string?, -- the hired hand waiting here (Wanderer, ReindeerStable)
}

export type StationPlan = { index: number, z: number, name: string, theme: string, hires: { string } }

export type Plan = {
	seed: number,
	legs: { ExpressConfig.RouteLeg },
	placements: { Placement },
	stations: { StationPlan },
}

type Entry = { kind: string, weight: number }

-- When a minimum has to be forced onto a slot whose table cannot produce that category.
local FALLBACK_KIND: { [string]: string } = {
	Stop = "PassengerStop",
	Loot = "SnowedInCabin",
	Fuel = "CoalTipple",
	Crash = "SleighCrashSite",
	Blockade = "Blockade",
	Hand = "Wanderer",
	Quest = "JobPost",
}

-- Slots that may be overwritten to satisfy a minimum, most expendable first.
local DONOR_ORDER = { "Quiet", "Loot", "Stop", "Fuel", "Quest", "Hand", "Blockade", "Crash", "Rare" }

function RouteGenerator.CategoryOf(kind: string): string
	local slotKind = Route.SlotKinds[kind]
	if slotKind then
		return slotKind
	end
	local place = ExpressConfig.Places[kind]
	return if place then place.Category else "Quiet"
end
local categoryOf = RouteGenerator.CategoryOf

---------------------------------------------------------------- tables

-- Flattens a roll table for one variant: "@Name" entries expand into table Name (variant first, then shared),
-- with the parent weight shared across the child's entries in proportion.
local function expand(variant: ExpressConfig.VariantDef, name: string, depth: number?): { Entry }
	local source = variant.Rolls[name] or Route.Rolls[name]
	assert(source, `[RouteGenerator] unknown roll table {name}`)
	assert((depth or 0) < 4, `[RouteGenerator] roll table {name} nests too deep`)
	local entries: { Entry } = {}
	for _, entry in source do
		if string.sub(entry.Kind, 1, 1) == "@" then
			local child = expand(variant, string.sub(entry.Kind, 2), (depth or 0) + 1)
			local total = 0
			for _, sub in child do
				total += sub.weight
			end
			for _, sub in child do
				table.insert(entries, { kind = sub.kind, weight = entry.Weight * sub.weight / total })
			end
		else
			table.insert(entries, { kind = entry.Kind, weight = entry.Weight })
		end
	end
	return entries
end

-- Weighted pick; `allow` filters candidate kinds (nil = all). Returns nil if nothing is allowed.
local function pick(rng: Random, entries: { Entry }, allow: ((string) -> boolean)?): string?
	local total = 0
	for _, entry in entries do
		if not allow or allow(entry.kind) then
			total += entry.weight
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	local last: string? = nil
	for _, entry in entries do
		if not allow or allow(entry.kind) then
			last = entry.kind
			roll -= entry.weight
			if roll <= 0 then
				return entry.kind
			end
		end
	end
	return last
end

---------------------------------------------------------------- legs

local function sortedKeys(map: { [string]: any }): { string }
	local keys = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local function layoutSlots(spine: ExpressConfig.SpineLeg): { ExpressConfig.RouteSlot }
	local fixed: { ExpressConfig.RouteSlot } = {}
	local authored: { ExpressConfig.RouteSlot } = spine.Fixed or {}
	for _, slot in authored do
		table.insert(fixed, slot)
	end
	local lastZ = spine.EndZ - Route.SlotMarginEnd
	if spine.Boss then
		local boss = ExpressConfig.Bosses[spine.Boss]
		assert(boss, `[RouteGenerator] spine leg {spine.Key} names unknown boss {spine.Boss}`)
		lastZ = boss.GateZ - Route.SlotMarginEnd
		table.insert(fixed, { Z = boss.GateZ - Route.SupplyBeforeBoss, Roll = "Supply", Fixed = true })
	end
	local slots: { ExpressConfig.RouteSlot } = {}
	local patternIndex = 0
	local z = spine.StartZ + Route.SlotMarginStart
	while z <= lastZ do
		local crowded = false
		for _, slot in fixed do
			crowded = crowded or math.abs(slot.Z - z) < Route.SlotSpacing / 2
		end
		-- A Safe Stop inside the leg (not at its end) keeps the same margin as a leg-end station.
		for _, station in ExpressConfig.SafeZones.Stations do
			if station.Z > spine.StartZ and station.Z < spine.EndZ then
				crowded = crowded or math.abs(station.Z - z) < Route.SlotMarginStart
			end
		end
		if not crowded then
			patternIndex += 1
			table.insert(slots, { Z = z, Roll = spine.Pattern[(patternIndex - 1) % #spine.Pattern + 1] })
		end
		z += Route.SlotSpacing
	end
	for _, slot in fixed do
		table.insert(slots, slot)
	end
	table.sort(slots, function(a, b)
		return a.Z < b.Z
	end)
	return slots
end

local function resolveLeg(rng: Random, spine: ExpressConfig.SpineLeg): ExpressConfig.RouteLeg
	local variantKey = spine.Variants[rng:NextInteger(1, #spine.Variants)]
	local variant = ExpressConfig.Variants[variantKey]
	assert(variant, `[RouteGenerator] spine leg {spine.Key} names unknown variant {variantKey}`)
	return {
		Key = spine.Key,
		Variant = variantKey,
		Name = variant.Name,
		Blurb = variant.Blurb,
		Biome = variant.Biome,
		StartZ = spine.StartZ,
		EndZ = spine.EndZ,
		Danger = spine.Danger,
		FuelBurn = spine.FuelBurn,
		Boss = spine.Boss,
		Station = variant.Station,
		Slots = layoutSlots(spine),
		Limits = spine.Limits,
	}
end

---------------------------------------------------------------- limits

local function count(placements: { Placement }, category: string): number
	local n = 0
	for _, placement in placements do
		if placement.category == category then
			n += 1
		end
	end
	return n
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

type Context = {
	rng: Random,
	all: { Placement },
	legs: { ExpressConfig.RouteLeg },
	tables: { { [string]: { Entry } } }, -- per leg: roll name -> expanded entries
}

local function entriesFor(ctx: Context, placement: Placement): { Entry }
	return ctx.tables[placement.leg][placement.roll]
end

-- True if turning `placement` into `category` keeps its leg within that leg's maximum.
local function legHasRoom(ctx: Context, placement: Placement, category: string): boolean
	local limit = ctx.legs[placement.leg].Limits[category]
	return limit == nil or legCount(ctx.all, placement.leg, category) < limit[2]
end

-- True if `placement` can give up its current category without dropping its leg below that leg's minimum.
local function legCanSpare(ctx: Context, placement: Placement): boolean
	local limit = ctx.legs[placement.leg].Limits[placement.category]
	return limit == nil or legCount(ctx.all, placement.leg, placement.category) > limit[1]
end

-- Enforces { min, max } per category over `scope`. Never touches Fixed slots, and never breaks a leg's own
-- Limits while doing so (that matters for the route-wide pass).
local function enforce(ctx: Context, scope: { Placement }, limits: { [string]: { number } })
	local rng = ctx.rng
	local categories = sortedKeys(limits)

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
			if placement.category == category and not placement.fixed and legCanSpare(ctx, placement) then
				local kind = pick(rng, entriesFor(ctx, placement), function(candidate: string): boolean
					local other = categoryOf(candidate)
					return other ~= category and not atMax(other) and legHasRoom(ctx, placement, other)
				end)
				setKind(placement, kind or "Quiet")
			end
		end
	end

	-- Minimums: take donors (Quiet first) whose own category stays above its minimum.
	local function canDonate(placement: Placement): boolean
		if placement.fixed or not legCanSpare(ctx, placement) then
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
						and legHasRoom(ctx, placement, category)
					then
						local kind = pick(
							rng,
							entriesFor(ctx, placement),
							function(candidate: string): boolean
								return categoryOf(candidate) == category
							end
						)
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

-- Avoids the same POI twice in a row. The non-fixed one of a repeated pair is re-rolled into a POI that differs
-- from both of its POI neighbours (from its own table, else any POI its leg can roll).
local function varyLoot(ctx: Context)
	local loot = {}
	for _, placement in ctx.all do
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
				local function isFreshLoot(candidate: string): boolean
					return categoryOf(candidate) == "Loot" and not avoid[candidate]
				end
				local kind = pick(ctx.rng, entriesFor(ctx, target), isFreshLoot)
				if not kind then
					for _, name in sortedKeys(ctx.tables[target.leg]) do
						kind = kind or pick(ctx.rng, ctx.tables[target.leg][name], isFreshLoot)
					end
				end
				if kind then
					setKind(target, kind)
				end
			end
		end
	end
end

---------------------------------------------------------------- hands

local function assignHands(ctx: Context, stations: { StationPlan })
	local rng = ctx.rng
	local pool = {}
	for _, key in sortedKeys(ExpressConfig.Hands) do
		if not ExpressConfig.Hands[key].StableOnly then
			table.insert(pool, key)
		end
	end
	local taken: { [string]: boolean } = {}
	local stableHand: string? = nil
	for _, key in sortedKeys(ExpressConfig.Hands) do
		if ExpressConfig.Hands[key].StableOnly then
			stableHand = stableHand or key
		end
	end
	for _, placement in ctx.all do
		if placement.kind == "Wanderer" then
			local free = {}
			for _, key in pool do
				if not taken[key] then
					table.insert(free, key)
				end
			end
			if #free > 0 then
				local key = free[rng:NextInteger(1, #free)]
				taken[key] = true
				placement.hand = key
			else
				setKind(placement, "PassengerStop")
			end
		elseif placement.kind == "ReindeerStable" and stableHand and not taken[stableHand] then
			taken[stableHand] = true
			placement.hand = stableHand
		end
	end
	for _, station in stations do
		local free = {}
		for _, key in pool do
			if not taken[key] then
				table.insert(free, key)
			end
		end
		for _ = 1, math.min(ExpressConfig.Hiring.OffersPerStation, #free) do
			local index = rng:NextInteger(1, #free)
			table.insert(station.hires, free[index])
			table.remove(free, index)
		end
	end
end

---------------------------------------------------------------- generate

function RouteGenerator.Generate(seed: number): Plan
	local rng = Random.new(seed * 7 + 4099)
	local legs: { ExpressConfig.RouteLeg } = {}
	local tables: { { [string]: { Entry } } } = {}
	for index, spine in Route.Spine do
		local leg = resolveLeg(rng, spine)
		legs[index] = leg
		local variant = ExpressConfig.Variants[leg.Variant]
		local legTables: { [string]: { Entry } } = {}
		for _, slot in leg.Slots do
			legTables[slot.Roll] = legTables[slot.Roll] or expand(variant, slot.Roll)
		end
		tables[index] = legTables
	end

	local placements: { Placement } = {}
	local byLeg: { { Placement } } = {}
	for legIndex, leg in legs do
		local legPlacements = {}
		for slotIndex, slot in leg.Slots do
			local kind = pick(rng, tables[legIndex][slot.Roll]) :: string
			local placement: Placement = {
				kind = kind,
				category = categoryOf(kind),
				z = slot.Z + rng:NextNumber(-Route.Jitter, Route.Jitter),
				side = if rng:NextNumber() < 0.5 then -1 else 1,
				-- (rolled even when the slot fixes its side, so the seed's stream doesn't shift)
				leg = legIndex,
				slot = slotIndex,
				roll = slot.Roll,
				fixed = slot.Fixed == true,
				hand = nil,
			}
			if slot.Side then
				placement.side = slot.Side
			end
			table.insert(placements, placement)
			table.insert(legPlacements, placement)
		end
		byLeg[legIndex] = legPlacements
	end

	local ctx: Context = { rng = rng, all = placements, legs = legs, tables = tables }
	for legIndex, leg in legs do
		enforce(ctx, byLeg[legIndex], leg.Limits)
	end
	enforce(ctx, placements, Route.Limits)
	varyLoot(ctx)

	local stations: { StationPlan } = {}
	for _, config in ExpressConfig.SafeZones.Stations do
		local leg = legs[RouteGenerator.LegIndexAt(config.Z - 1)]
		-- Leg-end stations take the rolled variant's name and look; the extra stops have their own.
		local def = if config.Theme then nil else leg.Station
		table.insert(stations, {
			index = #stations + 1,
			z = config.Z,
			name = if def then def.Name else config.Name,
			theme = if def then def.Theme else config.Theme or "Junction",
			hires = {},
		})
	end
	assignHands(ctx, stations)
	return { seed = seed, legs = legs, placements = placements, stations = stations }
end

---------------------------------------------------------------- lookups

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

-- The spine leg index containing `z` (clamped to the first and last legs). Same for every run.
function RouteGenerator.LegIndexAt(z: number): number
	local spine = Route.Spine
	for index, leg in spine do
		if z < leg.EndZ then
			return index
		end
	end
	return #spine
end

function RouteGenerator.LegAt(plan: Plan, z: number): ExpressConfig.RouteLeg
	return plan.legs[RouteGenerator.LegIndexAt(z)]
end

function RouteGenerator.BiomeAt(plan: Plan, z: number): ExpressConfig.BiomeDef
	local biome = ExpressConfig.Biomes[RouteGenerator.LegAt(plan, z).Biome]
	assert(biome, `[RouteGenerator] leg at {z} names an unknown biome`)
	return biome
end

function RouteGenerator.VariantAt(plan: Plan, z: number): ExpressConfig.VariantDef
	return ExpressConfig.Variants[RouteGenerator.LegAt(plan, z).Variant]
end

function RouteGenerator.DisplayName(kind: string): string
	local place = ExpressConfig.Places[kind]
	if place then
		return place.DisplayName
	end
	local names: { [string]: string } = {
		PassengerStop = "Stranded Passengers",
		Blockade = "Frozen Blockade",
		Wanderer = "Wandering Hand",
		JobPost = "Job Post",
	}
	return names[kind] or kind
end

-- One line per placement, for debugging and the /route chat command.
function RouteGenerator.Describe(plan: Plan): { string }
	local lines = {}
	local currentLeg = 0
	for _, placement in plan.placements do
		if placement.leg ~= currentLeg then
			currentLeg = placement.leg
			local leg = plan.legs[currentLeg]
			table.insert(lines, `Leg {currentLeg}: {leg.Name} ({leg.StartZ / 1000}-{leg.EndZ / 1000} km)`)
		end
		if placement.category ~= "Quiet" then
			local extra = if placement.hand
				then ` ({ExpressConfig.Hands[placement.hand].DisplayName})`
				else ""
			table.insert(
				lines,
				string.format(
					"  %5.2f km  %s%s",
					placement.z / 1000,
					RouteGenerator.DisplayName(placement.kind),
					extra
				)
			)
		end
	end
	for _, station in plan.stations do
		table.insert(lines, string.format("Station %5.1f km  %s", station.z / 1000, station.name))
	end
	return lines
end

return RouteGenerator
