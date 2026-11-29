--!strict
-- Tycoon economy simulator (docs/TYCOON.md). Plays whole in-game years with a simulated player: customers
-- want what the store stocks, the player wraps gift sales at the counter, rings up supply sales, restocks
-- empty shelves from the backroom and reorders crates from the supplier. Warehouses make their line
-- automatically before each season. Year end clears leftover stock and buys the next upgrade it can afford.
-- Deterministic, so a change in Config shows up as a change in the table. Nothing here ships.
--
--   lune run prototypes/tycoon/Sim            typical player
--   lune run prototypes/tycoon/Sim --all      fast, typical and slow players

local process = require("@lune/process")
local Config = require("./Config")

type Profile = { Name: string, Speed: number } -- Speed scales every action time

local byKey: { [string]: Config.Product } = {}
for _, product in Config.Products do
	byKey[product.Key] = product
end

local CLEARANCE_SHARE = 0.3 -- leftover units sell at this share of price in the Dec 26 clearance
local YEARS = 8

local function crateCost(key: string): number
	return math.ceil(byKey[key].Price * Config.SupplierShare * Config.CrateSize)
end

local function simulate(profile: Profile)
	local seed = 4242
	local function random(): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end

	local coins = Config.StartCoins
	local owned: { [string]: boolean } = {}
	local tier = 1
	local warehouses = 0
	local temps = 0
	local lastRevenue: { [string]: number } = {}
	local rows = {}
	local milestones: { [string]: number } = {}
	local minutes = 0

	for year = 1, YEARS do
		local lines = Config.StoreTiers[tier]
		local seasonTemps, seasonWarehouses = temps, warehouses
		local shelf: { [string]: number } = {}
		local backroom: { [string]: number } = {}
		local pending: { { Key: string, At: number, Units: number } } = {}
		local stats = {
			Gift = 0,
			Supply = 0,
			Lost = 0,
			Restocks = 0,
			Reorders = 0,
			Revenue = 0,
			StockCost = 0,
			Made = 0,
			Clearance = 0,
			TempSales = 0,
		}
		local revenue: { [string]: number } = {}
		for _, key in lines do
			shelf[key] = 0
			backroom[key] = 0
			revenue[key] = 0
		end

		-- Year one opens pre-stocked so the first customer is served at once.
		if year == 1 then
			for _, key in lines do
				shelf[key] = Config.ShelfCapacity
				backroom[key] = Config.CrateSize * Config.StartBackroomCrates
			end
		end

		-- Off-season: each warehouse makes the best-selling gift lines it can, paid at own-made cost.
		if warehouses > 0 then
			local ranked = {}
			for _, key in lines do
				if byKey[key].Kind == "Gift" then
					table.insert(ranked, key)
				end
			end
			table.sort(ranked, function(a, b)
				return (lastRevenue[a] or 0) > (lastRevenue[b] or 0)
			end)
			for index = 1, math.min(warehouses, #ranked) do
				local key = ranked[index]
				local unitCost = byKey[key].Price * Config.OwnShare
				local units = math.min(Config.WarehouseUnits, math.floor(coins / unitCost))
				coins -= math.ceil(units * unitCost)
				stats.StockCost += math.ceil(units * unitCost)
				backroom[key] += units
				stats.Made += units
			end
		end

		-- The season, one action at a time.
		local t = 0
		local p = Config.Player
		local tempNext: { number } = {}
		for index = 1, temps do
			tempNext[index] = Config.TempSeconds * index / (temps + 1)
		end
		local totalDemand = 0
		for _, key in lines do
			totalDemand += byKey[key].Demand
		end
		while t < Config.SeasonSeconds do
			for index = #pending, 1, -1 do
				local delivery = pending[index]
				if delivery.At <= t then
					backroom[delivery.Key] += delivery.Units
					table.remove(pending, index)
				end
			end
			-- Temps serve customers on their own clock, from the same shelves
			for index = 1, temps do
				while tempNext[index] <= t do
					tempNext[index] += Config.TempSeconds
					local roll = random() * totalDemand
					local want = lines[#lines]
					for _, key in lines do
						roll -= byKey[key].Demand
						if roll <= 0 then
							want = key
							break
						end
					end
					if shelf[want] > 0 then
						shelf[want] -= 1
						local price = byKey[want].Price
						coins += price
						stats.Revenue += price
						revenue[want] += price
						stats.TempSales += 1
					else
						stats.Lost += 1
					end
				end
			end
			local acted = false
			-- 1. Restock an empty shelf (one tap)
			for _, key in lines do
				if shelf[key] == 0 and backroom[key] > 0 then
					local moved = math.min(Config.ShelfCapacity, backroom[key])
					shelf[key] += moved
					backroom[key] -= moved
					stats.Restocks += 1
					t += p.Restock * profile.Speed
					acted = true
					break
				end
			end
			-- 2. Reorder a running-low line (one tap, if affordable and not already on the way)
			if not acted then
				for _, key in lines do
					local onTheWay = false
					for _, delivery in pending do
						if delivery.Key == key then
							onTheWay = true
						end
					end
					local cost = crateCost(key)
					if not onTheWay and backroom[key] < p.ReorderBelow and coins >= cost then
						coins -= cost
						stats.StockCost += cost
						stats.Reorders += 1
						table.insert(
							pending,
							{ Key = key, At = t + Config.DeliverySeconds, Units = Config.CrateSize }
						)
						t += p.Reorder * profile.Speed
						acted = true
						break
					end
				end
			end
			-- 3. Serve the next customer
			if not acted then
				local roll = random() * totalDemand
				local want = lines[#lines]
				for _, key in lines do
					roll -= byKey[key].Demand
					if roll <= 0 then
						want = key
						break
					end
				end
				local product = byKey[want]
				if shelf[want] > 0 then
					shelf[want] -= 1
					coins += product.Price
					stats.Revenue += product.Price
					revenue[want] += product.Price
					if product.Kind == "Gift" then
						stats.Gift += 1
						t += p.GiftSale * profile.Speed
					else
						stats.Supply += 1
						t += p.SupplySale * profile.Speed
					end
				else
					stats.Lost += 1
					t += 1 -- the customer looks, finds nothing, and leaves
				end
			end
		end
		minutes += Config.SeasonSeconds / 60

		-- Dec 26 clearance: leftover stock sells cheaply
		for _, key in lines do
			local left = shelf[key] + backroom[key]
			local value = math.floor(left * byKey[key].Price * CLEARANCE_SHARE)
			coins += value
			stats.Clearance += value
		end
		lastRevenue = revenue

		-- Year end: buy the next upgrades, keeping enough to restock every line next season
		local reserve = 0
		for _, key in lines do
			reserve += crateCost(key) * 2
		end
		local bought = {}
		for _, item in Config.Ladder do
			if not owned[item.Key] and coins - item.Cost >= reserve then
				owned[item.Key] = true
				coins -= item.Cost
				table.insert(bought, item.Key)
				milestones[item.Key] = minutes
				if string.sub(item.Key, 1, 5) == "Store" then
					tier = tonumber(string.sub(item.Key, 6)) or tier
				elseif string.sub(item.Key, 1, 4) == "Temp" then
					temps += 1
				else
					warehouses += 1
				end
			elseif not owned[item.Key] then
				break -- the ladder is bought in order
			end
		end

		local profit = stats.Revenue + stats.Clearance - stats.StockCost
		local served = stats.Gift + stats.Supply
		table.insert(
			rows,
			string.format(
				"| %d | %d lines, %d temps, %d wh | %d + %d + %d | %d%% | %.0f s | %d | %d | %d | %d | %s |",
				year,
				#lines,
				seasonTemps,
				seasonWarehouses,
				stats.Gift,
				stats.Supply,
				stats.TempSales,
				math.floor(stats.Lost / math.max(1, served + stats.Lost) * 100 + 0.5),
				Config.SeasonSeconds / math.max(1, stats.Restocks + stats.Reorders),
				stats.Revenue,
				stats.StockCost,
				profit,
				coins,
				if #bought > 0 then table.concat(bought, ", ") else "—"
			)
		)
	end
	return rows, milestones
end

local profiles: { Profile } = { { Name = "Typical", Speed = 1 } }
if table.find(process.args, "--all") then
	profiles =
		{ { Name = "Fast", Speed = 0.7 }, { Name = "Typical", Speed = 1 }, { Name = "Slow", Speed = 1.5 } }
end

for _, profile in profiles do
	local rows, milestones = simulate(profile)
	print(`\n### {profile.Name} player ({Config.SeasonSeconds // 60}-minute seasons)\n`)
	print(
		"| Year | Store this season | Gift + supply + temp sales | Lost | Seconds per chore | Revenue | Stock cost | Profit | Coins after | Bought at year end |"
	)
	print("|---:|---|---:|---:|---:|---:|---:|---:|---:|---|")
	for _, row in rows do
		print(row)
	end
	local order = {}
	for _, item in Config.Ladder do
		local at = milestones[item.Key]
		table.insert(order, `{item.Key} {if at then string.format("%d min", at) else "not reached"}`)
	end
	print(`\nMilestones (play time): {table.concat(order, " · ")}`)
end
