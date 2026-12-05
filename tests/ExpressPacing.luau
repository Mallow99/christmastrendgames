--!nocheck
-- Monte Carlo pacing model for North Pole Express, driven by the live ExpressConfig numbers.
-- Plays a sensible crew strategy (loot every POI, burn coal/firewood, sell gifts, buy coal and cars at stations)
-- and reports win rate, fuel margin, run length, deliveries and income per difficulty, then asserts the targets:
--   Normal >= 90% wins, Hard >= 70%, Nightmare >= 35%, median Normal run 100-140 minutes (the 60 km route
--   is built for about two hours).
-- The model covers fuel, money, seats and time only; it assumes the crew survives combat, so it bounds how
-- forgiving the economy is, not how hard a difficulty feels.
--   lune run tests/ExpressPacing [runs]

local process = require("@lune/process")
local Engine = require("./support/ExpressEngine")

local ROOT = string.gsub(process.cwd, "/$", "")
local game = Engine.newGame()
Engine.game = game
Engine.mount(ROOT .. "/src/server", game:GetService("ServerScriptService"))
local C = Engine.require(game:GetService("ServerScriptService").Gameplay.ExpressConfig)
local RouteGenerator = Engine.require(game:GetService("ServerScriptService").World.RouteGenerator)

local RUNS = tonumber(process.args[1] or "") or 400

-- Strategy / behaviour assumptions (documented in the report).
local A = {
	poiStopSeconds = 50, -- walk in, fight the ambush, carry loot back
	passengerStopSeconds = 25,
	stationSeconds = 110, -- deliver, sell, shop, read the Hiring and Quest Boards
	bossSeconds = { Snowman = 100, NutcrackerKing = 140, Krampus = 160 },
	blockadeSeconds = 35,
	roadsideSeconds = 30, -- Job Post or Wanderer: stop, talk, take the job or hire
	vaultSeconds = 30, -- on top of cracking and holding the alarm
	questSeconds = 40, -- extra time per side quest (detours, bounty hunting)
	questsPerStation = 1, -- side quests the crew takes at each Quest Board
	houseSneakShare = 0.5, -- presents delivered by stopping to sneak in (the rest go down chimneys on the move)
	houseSneakSeconds = 25,
	mimicSpotChance = 0.5, -- crew notices a Mimic's tells and kicks it before night
	killShare = 0.7, -- share of ambient spawns the crew actually kills
	sellGifts = true,
	coalBuffer = 15, -- keep this much extra fuel% in stock when shopping
}

local function weightedPick(rng, weights)
	local total = 0
	local keys = {}
	for key, weight in weights do
		total += weight
		table.insert(keys, key)
	end
	table.sort(keys)
	local roll = rng:NextNumber() * total
	for _, key in keys do
		roll -= weights[key]
		if roll <= 0 then
			return key
		end
	end
	return keys[#keys]
end

local archetypePay = { 1, 1.2, 2, 1, 1 }
local archetypeOrn = { 1, 1, 1, 1, 1.5 }
local archetypeWeight = { 5, 2, 2, 2, 1 }

local function simulate(difficultyName, _crewSize, hasEngineer, rng)
	local diff = C.Difficulty[difficultyName]
	local fuelClass = if hasEngineer then C.Classes.Conductor.FuelBurn else 1
	local burnPerStud = C.Fuel.BurnPerSecond.FULL / C.Train.Speeds.FULL
	local state = {
		arrivals = { 0 }, -- run time (s) at the start and at each stop's arrival, for the stop-gap report
		z = C.Track.StartZ,
		fuel = C.Fuel.Start,
		stock = 0, -- fuel% carried as coal/firewood
		sellable = 0,
		bucks = diff.StartBucks,
		seats = C.Cars.Caboose.Seats,
		onboard = 0,
		onboardPay = 0,
		onboardOrn = 0,
		mimics = 0,
		left = 0,
		delivered = 0,
		ornaments = 0,
		time = 0,
		minFuel = math.huge,
		boughtCars = 0,
		boughtCoal = 0,
	}

	local function phaseNight(t)
		local cycle = C.Cycle.DaySeconds + C.Cycle.NightSeconds
		return (t % cycle) >= C.Cycle.DaySeconds
	end

	local function ambient(seconds)
		-- Ambient enemy pressure: kills earn bounties.
		local nightShare = C.Cycle.NightSeconds / (C.Cycle.DaySeconds + C.Cycle.NightSeconds)
		local perSecond = (
			(1 - nightShare) / C.Spawning.DayInterval + nightShare * 2 / C.Spawning.NightInterval
		)
			* diff.SpawnRate
			* C.Route.Spine[RouteGenerator.LegIndexAt(state.z)].Danger.Spawn
		local kills = seconds * perSecond * A.killShare
		state.bucks += kills * 12 * diff.Payout
	end

	local function wait(seconds)
		local before = state.time
		state.time += seconds
		-- Furnace idles while stopped.
		state.fuel -= seconds * C.Fuel.BurnPerSecond.STOP * diff.FuelBurn
		-- Nightfall: undetected Mimics aboard mutate (seats free up, nobody paid).
		local cycle = C.Cycle.DaySeconds + C.Cycle.NightSeconds
		local beforeCycle = math.floor((before - C.Cycle.DaySeconds) / cycle)
		local afterCycle = math.floor((state.time - C.Cycle.DaySeconds) / cycle)
		if afterCycle > beforeCycle and state.mimics > 0 then
			state.onboard -= state.mimics
			state.mimics = 0
		end
		ambient(seconds)
	end

	local function refuel()
		-- Burn stock whenever the furnace drops below 35%.
		while state.fuel < 35 and state.stock > 0 do
			local take = math.min(state.stock, 25)
			state.stock -= take
			state.fuel = math.min(C.Fuel.Max, state.fuel + take)
		end
	end

	local function drive(toZ)
		while state.z < toZ do
			local step = math.min(200, toZ - state.z)
			refuel()
			local night = phaseNight(state.time)
			local legBurn = C.Route.Spine[RouteGenerator.LegIndexAt(state.z)].FuelBurn
			local burn = step
				* burnPerStud
				* legBurn
				* diff.FuelBurn
				* fuelClass
				* (if night then C.Fuel.NightMultiplier else 1)
			if state.fuel <= 0 then
				return false
			end
			state.fuel -= burn
			state.minFuel = math.min(state.minFuel, state.fuel + state.stock)
			state.z += step
			local seconds = step / C.Train.Speeds.FULL
			state.time += seconds
			ambient(seconds)
			if state.fuel < 0 then
				refuel()
				if state.fuel < 0 then
					-- Coast on momentum, then stuck.
					state.z += 600
					return state.z >= toZ
				end
			end
		end
		return true
	end

	-- Plan the route with the real route generator (World/RouteGenerator).
	local events = {}
	local plan = RouteGenerator.Generate(rng:NextInteger(1, 2 ^ 30))
	for _, placement in plan.placements do
		local category = placement.category
		if category == "Loot" or category == "Fuel" or category == "Rare" or category == "Crash" then
			table.insert(events, { z = placement.z, kind = "Poi", poi = placement.kind })
		elseif category == "Vault" then
			table.insert(events, { z = placement.z, kind = "Vault" })
		elseif category == "Hand" or category == "Quest" then
			table.insert(events, { z = placement.z, kind = "Roadside" })
		elseif placement.category == "Stop" then
			table.insert(events, {
				z = placement.z,
				kind = "Stop",
				count = rng:NextInteger(C.Rescue.PerStopMin, C.Rescue.PerStopMax),
			})
		elseif placement.category == "Blockade" then
			table.insert(events, { z = placement.z, kind = "Blockade" })
		end
	end
	for _, station in C.SafeZones.Stations do
		table.insert(events, { z = station.Z, kind = "Station" })
	end
	for key, boss in C.Bosses do
		table.insert(events, { z = boss.GateZ - 6, kind = "Boss", boss = key })
	end
	-- Present deliveries: the cargo car's presents plus each station's restock, one house each.
	local presents = C.Presents.StartAboard + C.Presents.RestockCount * #C.SafeZones.Stations
	for index = 1, presents do
		if rng:NextNumber() < A.houseSneakShare then
			table.insert(events, { z = index / (presents + 1) * C.Track.FinishZ, kind = "House" })
		end
	end
	table.insert(events, { z = C.Track.FinishZ, kind = "Finish" })
	table.sort(events, function(a, b)
		return a.z < b.z
	end)

	for _, event in events do
		if not drive(event.z) then
			return false, state
		end
		if event.kind == "Poi" then
			wait(A.poiStopSeconds)
			local counts = C.LootCounts[event.poi] or { 3, 5 }
			for _ = 1, rng:NextInteger(counts[1], counts[2]) do
				local item = weightedPick(rng, C.LootTables[event.poi])
				local def = C.Items[item]
				if
					(item == "Coal" or item == "CoalCrate" or item == "Firewood" or item == "RepairPlanks")
					and def.Fuel > 0
				then
					state.stock += def.Fuel
				elseif A.sellGifts and def.Sell > 0 then
					state.sellable += def.Sell
				end
			end
			state.bucks += 3 * diff.SpawnRate * 12 * diff.Payout -- ambush bounties
		elseif event.kind == "Stop" then
			wait(A.passengerStopSeconds)
			for _ = 1, event.count do
				local mimic = rng:NextNumber() < diff.MimicRate
				if mimic and rng:NextNumber() < A.mimicSpotChance then
					state.bucks += C.Rescue.MimicKickBonus * diff.Payout
				elseif state.onboard < state.seats then
					state.onboard += 1
					if mimic then
						state.mimics += 1
					else
						local pick = weightedPick(rng, {
							[1] = archetypeWeight[1],
							[2] = archetypeWeight[2],
							[3] = archetypeWeight[3],
							[4] = archetypeWeight[4],
							[5] = archetypeWeight[5],
						})
						state.onboardPay += archetypePay[pick]
						state.onboardOrn += archetypeOrn[pick]
					end
				else
					state.left += 1
				end
			end
		elseif event.kind == "Station" then
			table.insert(state.arrivals, state.time)
			wait(A.stationSeconds)
			local real = state.onboard - state.mimics
			state.delivered += real
			state.bucks += state.onboardPay * C.Rescue.KidPayoutBucks * diff.Payout
			state.ornaments += math.floor(state.onboardOrn * C.Rescue.KidPayoutOrnaments * diff.Payout)
			state.onboard, state.mimics, state.onboardPay, state.onboardOrn = 0, 0, 0, 0
			state.bucks += state.sellable * diff.Payout
			state.sellable = 0
			-- Side quests from the board: extra time, extra pay.
			for _ = 1, A.questsPerStation do
				wait(A.questSeconds)
				state.bucks += 200 * diff.Payout
			end
			-- Fuel shopping: cover the run to the next station (or the Sanctuary) plus a buffer.
			local nextZ = C.Track.FinishZ
			for _, other in C.SafeZones.Stations do
				if other.Z > event.z + 1 then
					nextZ = math.min(nextZ, other.Z)
				end
			end
			local need = (nextZ - event.z) * burnPerStud * diff.FuelBurn * fuelClass * 1.15
				+ A.coalBuffer
				- state.fuel
				- state.stock
			while need > 0 and state.bucks >= C.Shop.Coal do
				state.bucks -= C.Shop.Coal
				state.stock += C.Items.Coal.Fuel
				state.boughtCoal += 1
				need -= C.Items.Coal.Fuel
			end
			-- Seats: buy a car if passengers were left behind and fuel is covered.
			while
				state.left > 0
				and need <= 0
				and state.bucks >= C.Cars.PassengerCar.Cost
				and state.boughtCars < C.Train.MaxExtraCars
			do
				state.bucks -= C.Cars.PassengerCar.Cost
				state.seats += C.Cars.PassengerCar.Seats
				state.boughtCars += 1
				state.left = math.max(0, state.left - C.Cars.PassengerCar.Seats)
			end
			state.left = 0
		elseif event.kind == "Vault" then
			wait(C.Vault.CrackSeconds + C.Vault.DefendSeconds + A.vaultSeconds)
			state.sellable += 5 * C.Items.GoldenGift.Sell + 1.5 * C.Items.StarShard.Sell
		elseif event.kind == "Roadside" then
			wait(A.roadsideSeconds)
		elseif event.kind == "House" then
			wait(A.houseSneakSeconds)
		elseif event.kind == "Boss" then
			wait(A.bossSeconds[event.boss] or 140)
			state.bucks += C.Enemies[C.Bosses[event.boss].Enemy].Bounty * diff.Payout
			state.ornaments += math.floor(25 * diff.Payout)
		elseif event.kind == "Blockade" then
			wait(A.blockadeSeconds)
		elseif event.kind == "Finish" then
			table.insert(state.arrivals, state.time)
			wait(A.stationSeconds)
			state.delivered += state.onboard - state.mimics
			state.ornaments += math.floor(state.onboardOrn * C.Rescue.KidPayoutOrnaments * diff.Payout)
			state.ornaments += math.floor(C.SafeZones.VictoryOrnaments * diff.Payout)
			return true, state
		end
	end
	return true, state
end

local function percentile(list, p)
	table.sort(list)
	if #list == 0 then
		return 0
	end
	return list[math.max(1, math.ceil(#list * p))]
end

local results = {}
local rng = Engine.Random.new(20261201) -- fixed seed: deterministic report
print(("North Pole Express pacing — %d simulated runs per row\n"):format(RUNS))
print(
	"difficulty  engineer  win%   minutes(p50)  minFuel%(p10)  kids(p50)  ornaments(p50)  cars  coal bought(p50)"
)
for _, difficulty in { "Easy", "Normal", "Hard", "Nightmare" } do
	for _, engineer in { false, true } do
		local wins, minutes, fuels, kids, orns, cars, coal = 0, {}, {}, {}, {}, {}, {}
		for _ = 1, RUNS do
			local won, state = simulate(difficulty, 2, engineer, rng)
			if won then
				wins += 1
				table.insert(minutes, state.time / 60)
				table.insert(kids, state.delivered)
				table.insert(orns, state.ornaments)
			end
			table.insert(fuels, state.minFuel)
			table.insert(cars, state.boughtCars)
			table.insert(coal, state.boughtCoal)
		end
		local row = {
			difficulty = difficulty,
			engineer = engineer,
			win = wins / RUNS,
			minutes = percentile(minutes, 0.5),
			minFuel = percentile(fuels, 0.1),
			kids = percentile(kids, 0.5),
			ornaments = percentile(orns, 0.5),
			cars = percentile(cars, 0.5),
			coal = percentile(coal, 0.5),
		}
		table.insert(results, row)
		print(
			("%-10s  %-8s  %5.1f  %12.1f  %13.1f  %9d  %14d  %4d  %16d"):format(
				difficulty,
				if engineer then "yes" else "no",
				row.win * 100,
				row.minutes,
				row.minFuel,
				row.kids,
				row.ornaments,
				row.cars,
				row.coal
			)
		)
	end
end

-- Minutes from one stop's arrival to the next (Normal, no engineer, median per gap). The owner's target is a
-- Safe Stop every 8 to 12 minutes (docs/plans/STOPS-OVERHAUL.md step 4); reported, not enforced, because the
-- 10-12 km legs between the leg-end stations run longer than that.
do
	local gaps = {}
	for _ = 1, RUNS do
		local won, state = simulate("Normal", 2, false, rng)
		if won then
			for index = 2, #state.arrivals do
				gaps[index - 1] = gaps[index - 1] or {}
				table.insert(gaps[index - 1], (state.arrivals[index] - state.arrivals[index - 1]) / 60)
			end
		end
	end
	local stops = { "start" }
	for _, station in C.SafeZones.Stations do
		table.insert(stops, ("%.0f km"):format(station.Z / 1000))
	end
	table.insert(stops, "Sanctuary")
	print("\nMinutes between stops, arrival to arrival (Normal, median):")
	for index, list in gaps do
		print(("  %-9s -> %-9s  %5.1f"):format(stops[index], stops[index + 1], percentile(list, 0.5)))
	end
end

local function row(difficulty, engineer)
	for _, r in results do
		if r.difficulty == difficulty and r.engineer == engineer then
			return r
		end
	end
	return nil
end
local failures = {}
local function target(condition, message)
	if not condition then
		table.insert(failures, message)
	end
end
target(row("Normal", false).win >= 0.9, "Normal win rate below 90%")
target(row("Hard", false).win >= 0.7, "Hard win rate below 70%")
target(row("Nightmare", false).win >= 0.35, "Nightmare win rate below 35%")
local m = row("Normal", false).minutes
target(m >= 100 and m <= 140, ("Normal run length %.1f min outside 100-140"):format(m))
if #failures > 0 then
	print("\nPacing targets missed:\n  " .. table.concat(failures, "\n  "))
	error("pacing targets missed")
end
print("\nPacing targets met.")
