--!strict
-- Playtest shortcuts, typed in chat. Enabled in Roblox Studio; for user IDs in `ExpressConfig.Debug.AllowedUserIds`;
-- for the experience owner in a published copy while `Debug.CreatorCommands` is on (switch it off for launch); and
-- for anyone an allowed player has /allow-ed this server session.
--
-- /help lists every command with what it does, grouped by topic, in chat; /help <command|topic> narrows it.
--
-- On a run:
--   /help                  list commands            /km <n>            jump the train to n km
--   /station               jump to the next Safe Zone                  /boss snowman|king|krampus
--   /fuel [pct]            set fuel (default 100)   /bucks <n>         add Jingle Bucks
--   /night  /day           change the phase         /whiteout [sec]    start a blizzard whiteout
--   /spawn <enemy> [n] [here] [elite]   ids or names (naughty, brute); ahead, or around you with "here"
--   /enemies               list enemy ids           /wave [n]          mixed pack around you
--   /clear                 remove non-boss enemies  /peace             toggle natural enemy spawns
--   /loadout <kit>         (or /gear) starter|gunner|demo|survival|all weapons, items and armor for this run
--   /stops  /stop <n|name> list / dock at any Safe Stop                /town [n]          stop at a Snow Town halt
--   /tp <spot>             platform|gate|store|sell|infirmary|repair|coal|tower at the Safe Stop
--   /hurt [n]  /damage [%] hurt yourself / the sleigh (try the Infirmary and Repair Yard)   /speed [n]
--   /kids [n]              ride-request riders + a Mimic
--   /loot <item> [n]       spawn loot beside you    /car <type>        couple a free car
--   /god                   toggle invulnerability   /heal  /down  /revive
--   /win  /lose            end the run
--   /route                 what this run rolled (next stops; full plan in Output)
--   /leg <1-6>             jump to the start of a route leg
--   /hire <hand>           hire a hand for free     /quest <kind>      take a side quest of that kind
--   /rare                  jump to the next rare find or Santa's Lost Vault
--   /give <gear> [n]       put a weapon or tool in your backpack (e.g. snowglobe)
--   /reindeer  /rudolph    spawn a rideable mount beside you
--   /armor  /bounty        equip full 3D armor set / spawn a wanted outlaw
--   /storm  /siege         force CracklingStorm + rods / jump to the Frozen Drawbridge
--   /shelf  /vault /wreck  spawn Outfitter shelf / 5-digit Toy Bank Vault / derailment spur
--
-- Anywhere, editing saves (Core/DevProfileCommands; end with @name or @all to target others):
--   /data  /kit  /ornaments [set] <n>  /tokens  /carcredits  /tickets  /class [lock] <id|all>
--   /livery [lock] <id|all>  /pass [revoke] <key|all>  /calendar open <date|all|today> | reset
--   /time [+3d|-1d|2026-12-24|reset]  /quests complete|reset  /milestones all|reset  /lore all|reset
--   /codes reset  /onboarding reset  /starterpack reset  /runs <n>  /stat <name> <n>  /reset confirm
--   /allow @name  /deny @name

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arsenal = require(ReplicatedStorage.Contracts.ArsenalConfig)
local CombatService = require(script.Parent.CombatService)
local DevProfileCommands = require(script.Parent.Parent.Core.DevProfileCommands)
local CrewService = require(script.Parent.CrewService)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)
local RouteGenerator = require(script.Parent.Parent.World.RouteGenerator)

local DebugCommands = {}

type Handler = (run: RunUtil.Run, player: Player, args: { string }) -> string?

type LodgeHandler = (player: Player, args: { string }) -> string?

local started = false
local commands: { [string]: Handler } = {}
local lodgeCommands: { [string]: LodgeHandler } = {}
local order: { string } = {}
local lodgeOrder: { string } = {}
local lodgeHelp: { [string]: string } = {}
local allowedThisSession: { [number]: boolean } = {}

-- Hook for ending runs without a require cycle (RunManager sets it).
DebugCommands.EndRun = nil :: ((string, boolean, string?) -> boolean)?

local function register(name: string, handler: Handler)
	commands[name] = handler
	table.insert(order, name)
end

-- Commands that work anywhere (lodge or run): save editing, the dev clock, permissions.
local function registerLodge(name: string, handler: LodgeHandler, help: string?)
	lodgeCommands[name] = handler
	table.insert(lodgeOrder, name)
	lodgeHelp[name] = help or ""
end

function DebugCommands.IsAllowed(player: Player): boolean
	if RunService:IsStudio() or allowedThisSession[player.UserId] then
		return true
	end
	if table.find(ExpressConfig.Debug.AllowedUserIds, player.UserId) ~= nil then
		return true
	end
	-- The experience owner, in a published copy, while CreatorCommands is on (switch it off for launch).
	return ExpressConfig.Debug.CreatorCommands == true
		and game.CreatorType == Enum.CreatorType.User
		and game.CreatorId ~= 0
		and player.UserId == game.CreatorId
end

-- Moves the train (and everyone riding it) to `z`, stopped, and lets the world stream in around it.
local function jumpTrain(run: RunUtil.Run, z: number)
	local train = run.train
	train.z = math.clamp(z, ExpressConfig.Track.StartZ, ExpressConfig.Track.EndZ)
	train.speed = 0
	train:SetThrottle("STOP", nil)
	train:_layout(true)
	local spawns = train:GetSpawnCFrames()
	local index = 0
	for player, state in run.players do
		local character = player.Character
		if character and state.state ~= "Eliminated" and #spawns > 0 then
			index += 1
			character:PivotTo(spawns[(index - 1) % #spawns + 1] * CFrame.new(0, 3.2, 0))
		end
	end
	if run.world then
		run.world:Prewarm()
	end
end

local function aheadOf(run: RunUtil.Run, distance: number, side: number): CFrame
	return CFrame.new(run.laneX + side, ExpressConfig.Track.GroundY, run.train:FrontZ() + distance)
end

register("km", function(run, _player, args)
	local km = tonumber(args[1] or "")
	if not km then
		return `Usage: /km <0-{ExpressConfig.Track.FinishZ // 1000}>`
	end
	jumpTrain(run, km * 1000)
	return `Jumped to {string.format("%.2f", km)} km.`
end)

register("station", function(run)
	local front = run.train:FrontZ()
	for _, station in ExpressConfig.SafeZones.Stations do
		if station.Z > front + 50 then
			jumpTrain(run, station.Z)
			return `Docked at {station.Name}.`
		end
	end
	jumpTrain(run, ExpressConfig.Track.FinishZ)
	return "At the Sanctuary."
end)

register("boss", function(run, _player, args)
	local aliases =
		{ snowman = "Snowman", king = "NutcrackerKing", nutcracker = "NutcrackerKing", krampus = "Krampus" }
	local key = aliases[string.lower(args[1] or "")]
	local boss = key and ExpressConfig.Bosses[key]
	if not boss then
		return "Usage: /boss snowman|king|krampus"
	end
	jumpTrain(run, boss.GateZ - 80)
	return "Pulled up to the boss gate."
end)

register("route", function(run)
	print(`[DebugCommands] Route for {run.id} (seed {run.seed}):`)
	for _, line in RouteGenerator.Describe(run.route) do
		print(line)
	end
	local front = run.train:FrontZ()
	local ahead = {}
	for _, placement in run.route.placements do
		if placement.z > front and placement.category ~= "Quiet" and #ahead < 4 then
			table.insert(ahead, `{string.format("%.1f", placement.z / 1000)} km {placement.kind}`)
		end
	end
	local leg = RouteGenerator.LegAt(run.route, front)
	return `{leg.Name}. Next: {if #ahead > 0 then table.concat(ahead, ", ") else "the Sanctuary"}. Full plan in Output.`
end)

register("leg", function(run, _player, args)
	local index = tonumber(args[1] or "")
	local leg = index and run.route.legs[index]
	if not leg then
		return `Usage: /leg <1-{#run.route.legs}>`
	end
	jumpTrain(run, leg.StartZ + 300)
	return `Jumped into {leg.Name}.`
end)

register("fuel", function(run, _player, args)
	local pct = math.clamp(tonumber(args[1] or "") or 100, 0, 100)
	run.train.fuel = pct / 100 * ExpressConfig.Fuel.Max
	return `Fuel set to {pct}%.`
end)

register("bucks", function(run, _player, args)
	local amount = tonumber(args[1] or "") or 1000
	RunUtil.AddBucks(run, amount)
	return `+{amount} Jingle Bucks.`
end)

local function sortedKeys(map: { [string]: any }): { string }
	local keys = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

register("hire", function(run, _player, args)
	if not run.hands then
		return "No hired hands in this run."
	end
	local wanted = string.lower(args[1] or "")
	for _, key in sortedKeys(ExpressConfig.Hands) do
		local def = ExpressConfig.Hands[key]
		if
			wanted ~= ""
			and (string.lower(key) == wanted or string.find(string.lower(def.DisplayName), wanted, 1, true))
		then
			return if run.hands:Hire(nil, key, 0)
				then `Hired {def.DisplayName}.`
				else `Could not hire {def.DisplayName}.`
		end
	end
	return `Usage: /hire {table.concat(sortedKeys(ExpressConfig.Hands), "|")}`
end)

register("quest", function(run, player, args)
	if not run.sideQuests then
		return "No side quests in this run."
	end
	local wanted = string.lower(args[1] or "")
	for _, kind in sortedKeys(ExpressConfig.SideQuests.Types) do
		if string.lower(kind) == wanted then
			local quest = run.sideQuests:_make(kind, run.train:FrontZ(), Random.new())
			if not quest then
				return `No {kind} quest fits here (past the last station?).`
			end
			return if run.sideQuests:Accept(player, quest)
				then `Accepted {quest.title}.`
				else "Could not accept it."
		end
	end
	return `Usage: /quest {table.concat(sortedKeys(ExpressConfig.SideQuests.Types), "|")}`
end)

register("rare", function(run)
	local front = run.train:FrontZ()
	for _, placement in run.route.placements do
		if (placement.category == "Rare" or placement.category == "Vault") and placement.z > front + 50 then
			jumpTrain(run, placement.z - 60)
			return `Jumped to {RouteGenerator.DisplayName(placement.kind)} ({string.format(
				"%.1f",
				placement.z / 1000
			)} km).`
		end
	end
	return "No rare find ahead on this run."
end)

register("night", function(run)
	if not run.dayNight:IsNight() then
		run.dayNight:Advance()
	end
	return "Night falls."
end)

register("day", function(run)
	if run.dayNight:IsNight() then
		run.dayNight:Advance()
	end
	return "Dawn."
end)

register("whiteout", function(run, _player, args)
	if not run.hazards then
		return "No hazard service."
	end
	run.hazards:StartWhiteout(tonumber(args[1] or ""))
	return "Whiteout started."
end)

-- Enemy id from an id or display name, whole or the start of one ("naughty", "elfzombie", "brute").
local function resolveEnemy(word: string): string?
	local wanted = string.lower((string.gsub(word, "[%s_%-]", "")))
	if wanted == "" then
		return nil
	end
	local partial: string? = nil
	for _, id in sortedKeys(ExpressConfig.Enemies) do
		local display = string.lower((string.gsub(ExpressConfig.Enemies[id].DisplayName, "[%s%-']", "")))
		local lowered = string.lower(id)
		if lowered == wanted or display == wanted then
			return id
		end
		if
			not partial and (string.find(lowered, wanted, 1, true) or string.find(display, wanted, 1, true))
		then
			partial = id
		end
	end
	return partial
end

-- Ground points in a ring of `radius` around `centre`, `count` of them.
local function ring(centre: Vector3, radius: number, count: number): { CFrame }
	local points = {}
	for index = 1, count do
		local angle = (index / count) * math.pi * 2
		local at = Vector3.new(
			centre.X + math.cos(angle) * radius,
			ExpressConfig.Track.GroundY + 3,
			centre.Z + math.sin(angle) * radius
		)
		table.insert(points, CFrame.lookAt(at, Vector3.new(centre.X, at.Y, centre.Z)))
	end
	return points
end

register("enemies", function()
	local lines = {}
	for _, id in sortedKeys(ExpressConfig.Enemies) do
		local def = ExpressConfig.Enemies[id]
		table.insert(lines, `{id} ({def.DisplayName}{if def.IsBoss then ", boss" else ""})`)
	end
	return "Enemies: " .. table.concat(lines, ", ")
end)

-- /spawn <enemy> [n] [here] [elite]: ahead of the train by default, or in a ring around you with "here".
register("spawn", function(run, player, args)
	local resolved = resolveEnemy(args[1] or "ElfZombie")
	if not resolved then
		return "Unknown enemy. /enemies lists them (ids or names work: naughty, brute, imp, nutcracker)."
	end
	local count, here, elite = 1, false, false
	for index = 2, #args do
		local word = string.lower(args[index])
		if tonumber(word) then
			count = math.clamp(tonumber(word) :: number, 1, 20)
		elseif word == "here" then
			here = true
		elseif word == "elite" then
			elite = true
		end
	end
	local root = RunUtil.GetRoot(player)
	local points: { CFrame } = {}
	if here and root then
		points = ring(root.Position, 30, count)
	else
		for index = 1, count do
			table.insert(points, aheadOf(run, 40 + index * 3, (if index % 2 == 0 then -1 else 1) * 25))
		end
	end
	local spawned = 0
	for _, point in points do
		if run.enemies:Spawn(resolved, point, { forced = true, elite = elite }) then
			spawned += 1
		end
	end
	return `Spawned {spawned} {ExpressConfig.Enemies[resolved].DisplayName}{if elite then " (elite)" else ""}.`
end)

-- /wave [n]: a mixed pack of every non-boss enemy in a ring around you.
register("wave", function(run, player, args)
	local root = RunUtil.GetRoot(player)
	if not root then
		return "No character."
	end
	local kinds = {}
	for _, id in sortedKeys(ExpressConfig.Enemies) do
		if not ExpressConfig.Enemies[id].IsBoss then
			table.insert(kinds, id)
		end
	end
	local count = math.clamp(tonumber(args[1] or "") or 8, 1, 20)
	local spawned = 0
	for index, point in ring(root.Position, 35, count) do
		if run.enemies:Spawn(kinds[(index - 1) % #kinds + 1], point, { forced = true }) then
			spawned += 1
		end
	end
	return `A wave of {spawned} closes in.`
end)

register("clear", function(run)
	local before = run.enemies:GetCount(false)
	run.enemies:ClearNonBosses()
	return `Cleared {before} enemies (bosses stay).`
end)

register("peace", function(run)
	local state = run :: any
	state.debugPeace = not state.debugPeace
	return if state.debugPeace
		then "Peace on: no natural enemy spawns (/spawn and /wave still work)."
		else "Peace off: enemies spawn again."
end)

register("kids", function(run, _player, args)
	local count = math.clamp(tonumber(args[1] or "") or 3, 1, 8)
	local passengers = run.passengers
	for index = 1, count do
		local archetypes = passengers.Archetypes
		local archetype = archetypes[(index - 1) % #archetypes + 1]
		local feet = CFrame.lookAt(
			Vector3.new(run.laneX + 14, 0, run.train:FrontZ() - 10 - index * 3),
			Vector3.new(run.laneX, 0, run.train:FrontZ() - 10 - index * 3)
		)
		passengers:_spawnPassenger(archetype, index == count, feet, nil, run.rng)
	end
	return `{count} riders asking for a lift beside the train (the last one is a Mimic).`
end)

register("loot", function(run, player, args)
	local itemId = args[1] or "Coal"
	local resolved = nil
	for name in ExpressConfig.Items do
		if string.lower(name) == string.lower(itemId) then
			resolved = name
		end
	end
	if not resolved then
		return "Unknown item. Try Coal, Firewood, GiftCrate, GoldenGift, AmmoBox, Medkit, RepairPlanks, SteelShutter."
	end
	local root = RunUtil.GetRoot(player)
	if not root then
		return "No character."
	end
	local count = math.clamp(tonumber(args[2] or "") or 1, 1, 10)
	for index = 1, count do
		ItemFactory.Spawn(run, resolved, root.CFrame * CFrame.new((index - 1) * 2.5, 0, -4))
	end
	return `Spawned {count} {resolved}.`
end)

register("give", function(run, player, args)
	local wanted = string.lower(args[1] or "")
	local ids = {}
	for _, id in Arsenal.Order do
		table.insert(ids, id)
	end
	for _, id in sortedKeys(ExpressConfig.Weapons) do
		if not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	for _, id in ids do
		if wanted ~= "" and string.lower(id) == wanted then
			local count = math.clamp(tonumber(args[2] or "") or 1, 1, 5)
			for _ = 1, count do
				if not CombatService.GiveTool(run, player, id) then
					return `Could not give {id}.`
				end
			end
			return `Gave {id}.`
		end
	end
	return `Usage: /give <{table.concat(ids, "|")}> [n]`
end)

register("car", function(run, _player, args)
	local carType = ExpressConfig.ResolveCarType(args[1] or "PassengerCar")
	if not carType then
		return "Usage: /car passenger|armored"
	end
	return if run.extraCars:Attach(carType, { charge = false })
		then `Coupled a {carType}.`
		else "Could not couple."
end)

register("god", function(_run, player)
	local character = player.Character
	if not character then
		return "No character."
	end
	local existing = character:FindFirstChild("ExpressDebugGod")
	if existing then
		existing:Destroy()
		return "God mode off."
	end
	local field = Instance.new("ForceField")
	field.Name = "ExpressDebugGod"
	field.Visible = false
	field.Parent = character
	return "God mode on."
end)

register("heal", function(run, player)
	local humanoid = RunUtil.GetHumanoid(player)
	if humanoid and run.players[player] and run.players[player].state == "Up" then
		humanoid.Health = humanoid.MaxHealth
	end
	return "Healed."
end)

register("down", function(run, player)
	CrewService.DamagePlayer(run, player, 1e6, nil, "debug")
	return "Downed."
end)

register("revive", function(run, player)
	return if CrewService.Revive(run, player, nil) then "Revived." else "Not downed."
end)

register("win", function(run)
	local endRun = DebugCommands.EndRun
	if endRun then
		endRun(run.id, true, "Debug victory.")
	end
	return nil
end)

register("lose", function(run)
	local endRun = DebugCommands.EndRun
	if endRun then
		endRun(run.id, false, "Debug defeat.")
	end
	return nil
end)

local function spawnMountCommand(run: RunUtil.Run, player: Player, rudolph: boolean): string
	local root = RunUtil.GetRoot(player)
	if not root or not run.reindeer then
		return "No character or mount service."
	end
	local feet = CFrame.new(root.Position.X + 12, ExpressConfig.Track.GroundY, root.Position.Z)
	run.reindeer:SpawnAt(feet, rudolph)
	return if rudolph then "Spawned Rare Rudolph!" else "Spawned Reindeer mount!"
end

register("reindeer", function(run, player)
	return spawnMountCommand(run, player, false)
end)

register("rudolph", function(run, player)
	return spawnMountCommand(run, player, true)
end)

register("armor", function(_run, player)
	for slot in ExpressConfig.Armor do
		player:SetAttribute(slot, true)
		CrewService.AttachArmorVisual(player, slot)
	end
	return "Equipped full armor set (55% protection)."
end)

register("storm", function(run, player)
	if run.dayNight and not run.dayNight:IsNight() then
		run.dayNight:Advance()
	end
	if run.lightning then
		run.lightning:SetForceActive(true)
	end
	local root = RunUtil.GetRoot(player)
	if root then
		ItemFactory.Spawn(run, "LightningRod", root.CFrame * CFrame.new(-3, 0, -4))
		ItemFactory.Spawn(run, "BarbedWire", root.CFrame * CFrame.new(3, 0, -4))
	end
	return "Crackling Storm forced with Lightning Rod & Barbed Wire!"
end)

register("bounty", function(run, player)
	local root = RunUtil.GetRoot(player)
	if not root or not run.enemies then
		return "No character or enemy service."
	end
	local spawned = run.enemies:Spawn("BountyOutlaw", root.CFrame * CFrame.new(0, 0, -24), { elite = true })
	return if spawned then "Spawned a Wanted Krew Boss ahead!" else "Could not spawn the Krew Boss."
end)

register("siege", function(run)
	local bridge = run.folder:FindFirstChild("FrozenDrawbridge")
	local crank = if bridge then bridge:FindFirstChild("GateCrank") else nil
	local gateZ = if crank and crank:IsA("BasePart")
		then crank.Position.Z - 35
		else ExpressConfig.Track.FinishZ - 420
	jumpTrain(run, gateZ)
	return `Jumped to the Frozen Drawbridge ({math.round(gateZ / 100) / 10} km).`
end)

register("shelf", function(run, player)
	local root = RunUtil.GetRoot(player)
	local shelves = (run :: any).shopShelves
	if not root or not shelves then
		return "No character or shop shelf service."
	end
	shelves:EnsureStationShelf(0, root.Position + Vector3.new(10, 0, 0))
	return "Spawned Outfitter supply shelf beside you!"
end)

register("vault", function(run, player)
	local root = RunUtil.GetRoot(player)
	local bankVaults = (run :: any).bankVaults
	if not root or not bankVaults then
		return "No character or bank vault service."
	end
	bankVaults:SpawnAt(root.Position + Vector3.new(0, 0, -24), "Studio Toy Bank")
	return "Spawned 5-digit Toy Bank Vault ahead!"
end)

register("wreck", function(run, player)
	local root = RunUtil.GetRoot(player)
	local derailments = (run :: any).derailments
	if not root or not derailments then
		return "No character or derailment service."
	end
	derailments:SpawnAt(root.Position + Vector3.new(-18, 0, -24), "Studio Derailment Spur")
	return "Spawned abandoned derailment spur nearby!"
end)

---------------------------------------------------------------- kits

-- Combat kits for a run (the lodge's /kit unlocks the save instead). Unknown ids are skipped.
local LOADOUTS: { [string]: { tools: { string }, items: { string }, armor: boolean? } } = {
	starter = {
		tools = { "SnowShovel", "CandyCaneRifle" },
		items = { "Medkit", "Medkit", "AmmoBox", "AmmoBox" },
	},
	gunner = {
		tools = {
			"CandyCaneRifle",
			"IcicleShotgun",
			"PeppermintRevolver",
			"FrostbiteCarbine",
			"TinselGatling",
		},
		items = { "AmmoBox", "AmmoBox", "AmmoBox", "Medkit" },
		armor = true,
	},
	demo = {
		tools = { "PresentBomb", "PresentCannon", "FrostMine", "SnowballTurret", "FurnaceFlamer" },
		items = { "AmmoBox", "AmmoBox" },
	},
	survival = {
		tools = { "WarmthLantern", "HotCocoaThermos", "TowRope", "Spyglass", "IcePickaxe", "SnowGlobe" },
		items = { "Coal", "Coal", "Firewood", "Medkit", "RepairPlanks" },
	},
}

local function allToolIds(): { string }
	local ids = {}
	for _, id in Arsenal.Order do
		table.insert(ids, id)
	end
	for _, id in sortedKeys(ExpressConfig.Weapons) do
		if not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	return ids
end

local function loadout(run: RunUtil.Run, player: Player, args: { string }): string?
	local name = string.lower(args[1] or "")
	local kit = LOADOUTS[name]
	if name == "all" then
		kit = {
			tools = allToolIds(),
			items = { "Medkit", "Medkit", "AmmoBox", "AmmoBox", "Coal" },
			armor = true,
		}
	end
	if not kit then
		local names = sortedKeys(LOADOUTS)
		table.insert(names, "all")
		return `Usage: /loadout <{table.concat(names, "|")}> (weapons and tools for this run)`
	end
	local root = RunUtil.GetRoot(player)
	if not root then
		return "No character."
	end
	local given = {}
	for _, id in kit.tools do
		if
			(ExpressConfig.Weapons[id] or table.find(Arsenal.Order, id))
			and CombatService.GiveTool(run, player, id)
		then
			table.insert(given, id)
		end
	end
	local dropped = 0
	for index, itemId in kit.items do
		if ExpressConfig.Items[itemId] then
			ItemFactory.Spawn(run, itemId, root.CFrame * CFrame.new(-4 + (index - 1) * 2.2, 0, -4))
			dropped += 1
		end
	end
	if kit.armor then
		for slot in ExpressConfig.Armor do
			player:SetAttribute(slot, true)
			CrewService.AttachArmorVisual(player, slot)
		end
	end
	return `{name} kit: {#given} in your backpack ({table.concat(given, ", ")}), {dropped} items at your feet{if kit.armor
		then ", armor on"
		else ""}.`
end

register("loadout", loadout)
register("gear", loadout)

---------------------------------------------------------------- stops, towns, testing helpers

register("stops", function(run)
	local lines = {}
	for index, station in run.safeZones:GetStations() do
		table.insert(lines, `{index}. {station.name} ({string.format("%.1f", station.z / 1000)} km)`)
	end
	return "Safe Stops: " .. table.concat(lines, ", ") .. ". /stop <n> docks there."
end)

-- /stop <n|name>: dock at any Safe Stop (or the Sanctuary, the last one).
register("stop", function(run, _player, args)
	local stations = run.safeZones:GetStations()
	local wanted = string.lower(table.concat(args, " "))
	local target = stations[tonumber(wanted) or -1]
	if not target and wanted ~= "" then
		for _, station in stations do
			if string.find(string.lower(station.name), wanted, 1, true) then
				target = station
				break
			end
		end
	end
	if not target then
		return `Usage: /stop <1-{#stations}|name> (/stops lists them)`
	end
	jumpTrain(run, if target.isSanctuary then target.z else target.z + 10)
	return `Docked at {target.name}.`
end)

-- /town [n]: stop at the halt of the next Snow Town (or the nth).
register("town", function(run, _player, args)
	local towns = (run :: any).towns
	if not towns then
		return "No Snow Towns this run."
	end
	local list = towns:GetTowns()
	if #list == 0 then
		return "No Snow Towns this run."
	end
	local pick = list[tonumber(args[1] or "") or -1]
	if not pick then
		local front = run.train:FrontZ()
		for _, town in list do
			if town.site.z > front + 50 then
				pick = town
				break
			end
		end
	end
	pick = pick or list[1]
	jumpTrain(run, pick.site.z)
	return `Stopped at {pick.site.name}'s halt: follow the road to the gate.`
end)

-- /tp <spot>: walk-free hops around the Safe Stop you are docked at (or the nearest one).
local STOP_SPOTS = {
	platform = function(base: CFrame)
		return base * CFrame.new(20, 6, 0)
	end,
	gate = function(base: CFrame)
		return base * CFrame.new(48, 3, -40)
	end,
	store = function(base: CFrame)
		return base * CFrame.new(58, 3, 96)
	end,
	sell = function(base: CFrame)
		return base * CFrame.new(64, 3, -50)
	end,
	infirmary = function(base: CFrame)
		return base * CFrame.new(66, 3.4, -106)
	end,
	repair = function(base: CFrame)
		return base * CFrame.new(20, 6.5, -128)
	end,
	coal = function(base: CFrame)
		return base * CFrame.new(20, 6.5, 128)
	end,
	tower = function(base: CFrame)
		return base * CFrame.new(110, 18, -165)
	end,
}

register("tp", function(run, player, args)
	local spot = STOP_SPOTS[string.lower(args[1] or "")]
	if not spot then
		return `Usage: /tp <{table.concat(sortedKeys(STOP_SPOTS), "|")}> (at the Safe Stop you are at)`
	end
	local character = player.Character
	local root = RunUtil.GetRoot(player)
	if not character or not root then
		return "No character."
	end
	local station = run.safeZones:GetDockedStation()
	if not station or station.isSanctuary then
		local best = math.huge
		for _, candidate in run.safeZones:GetStations() do
			local distance = math.abs(candidate.z - root.Position.Z)
			if not candidate.isSanctuary and distance < best then
				station, best = candidate, distance
			end
		end
	end
	if not station then
		return "No Safe Stop."
	end
	local base = CFrame.new(run.laneX, ExpressConfig.Track.GroundY, station.z)
	character:PivotTo(spot(base))
	return `At {station.name}: {string.lower(args[1])}.`
end)

-- /hurt [n]: take damage (to try the Infirmary). /god blocks it.
register("hurt", function(run, player, args)
	local amount = math.clamp(tonumber(args[1] or "") or 50, 1, 1000)
	CrewService.DamagePlayer(run, player, amount, nil, "debug")
	local humanoid = RunUtil.GetHumanoid(player)
	return `Took {amount} damage{if humanoid then ` ({math.floor(humanoid.Health)} HP left)` else ""}.`
end)

-- /damage [pct]: knock every sleigh car down by pct of its health (to try the Repair Yard).
register("damage", function(run, _player, args)
	local pct = math.clamp(tonumber(args[1] or "") or 50, 1, 95) / 100
	for _, car in run.train:GetCars() do
		local maxHealth = car:GetAttribute("MaxHealth")
		if type(maxHealth) == "number" then
			run.train:DamageCar(car, maxHealth * pct)
		end
	end
	return `Every car lost {math.floor(pct * 100)}% of its health.`
end)

register("speed", function(_run, player, args)
	local humanoid = RunUtil.GetHumanoid(player)
	if not humanoid then
		return "No character."
	end
	humanoid.WalkSpeed = math.clamp(tonumber(args[1] or "") or 16, 4, 120)
	return `Walk speed {humanoid.WalkSpeed}.`
end)

-- Runs one command line ("/km 9.5"). Returns the reply, or nil if the text was not a known command.
DevProfileCommands.Install(registerLodge)

---------------------------------------------------------------- /help

-- Every command's topic, usage and one line on what it does. tests/DevCommands fails if a command is missing here
-- (save commands bring their own line from DevProfileCommands; this table only adds their usage).
type HelpEntry = { topic: string, usage: string, text: string? }

local TOPICS = {
	"Travel",
	"Safe Stops and towns",
	"Enemies",
	"Gear and items",
	"Player",
	"Train",
	"World and events",
	"Run",
	"Save (works anywhere; end with @name or @all for other players)",
	"Access",
}
local SAVE = TOPICS[9]

local HELP: { [string]: HelpEntry } = {
	help = {
		topic = "Run",
		usage = "/help [command|topic]",
		text = "this list, or one command or topic in detail",
	},
	win = { topic = "Run", usage = "/win", text = "end the run as a victory" },
	lose = { topic = "Run", usage = "/lose", text = "end the run as a defeat" },

	km = { topic = "Travel", usage = "/km <0-60>", text = "jump the train (and the crew aboard) to that km" },
	leg = { topic = "Travel", usage = "/leg <1-6>", text = "jump to the start of a route leg" },
	station = { topic = "Travel", usage = "/station", text = "jump to the next Safe Stop" },
	boss = { topic = "Travel", usage = "/boss snowman|king|krampus", text = "jump to a boss gate" },
	rare = { topic = "Travel", usage = "/rare", text = "jump to the next rare find or Santa's Lost Vault" },
	route = {
		topic = "Travel",
		usage = "/route",
		text = "what this run rolled: next stops here, the full plan in Output",
	},
	siege = { topic = "Travel", usage = "/siege", text = "jump to the Frozen Drawbridge siege" },

	stops = {
		topic = "Safe Stops and towns",
		usage = "/stops",
		text = "list every Safe Stop with its number",
	},
	stop = {
		topic = "Safe Stops and towns",
		usage = "/stop <n|name>",
		text = "dock at any Safe Stop (/stop 2, /stop fort; the last one is the Sanctuary)",
	},
	tp = {
		topic = "Safe Stops and towns",
		usage = "/tp <spot>",
		text = "hop around the Safe Stop you're at: platform, gate, store, sell, infirmary, repair, coal, tower",
	},
	town = {
		topic = "Safe Stops and towns",
		usage = "/town [n]",
		text = "stop at the next Snow Town's halt (or the nth)",
	},

	enemies = { topic = "Enemies", usage = "/enemies", text = "list enemy ids and names" },
	spawn = {
		topic = "Enemies",
		usage = "/spawn <enemy> [n] [here] [elite]",
		text = "spawn by id or name (naughty, brute, imp): ahead of the train, or around you with 'here'",
	},
	wave = { topic = "Enemies", usage = "/wave [n]", text = "a mixed pack in a ring around you (default 8)" },
	clear = { topic = "Enemies", usage = "/clear", text = "remove every enemy except bosses" },
	peace = { topic = "Enemies", usage = "/peace", text = "toggle natural enemy spawns off and on" },
	bounty = { topic = "Enemies", usage = "/bounty", text = "spawn a Wanted Krew Boss to claim a bounty on" },

	loadout = {
		topic = "Gear and items",
		usage = "/loadout <kit>",
		text = "weapons, items and armor for this run: starter, gunner, demo, survival, all",
	},
	gear = { topic = "Gear and items", usage = "/gear <kit>", text = "same as /loadout" },
	give = {
		topic = "Gear and items",
		usage = "/give <gear> [n]",
		text = "one weapon or tool into your backpack (/give alone lists them)",
	},
	loot = {
		topic = "Gear and items",
		usage = "/loot <item> [n]",
		text = "spawn loot at your feet (coal, goldengift, medkit...)",
	},
	armor = { topic = "Gear and items", usage = "/armor", text = "put on the full armor set" },
	bucks = { topic = "Gear and items", usage = "/bucks <n>", text = "add Jingle Bucks" },

	god = { topic = "Player", usage = "/god", text = "toggle invulnerability" },
	heal = { topic = "Player", usage = "/heal", text = "heal to full" },
	hurt = {
		topic = "Player",
		usage = "/hurt [n]",
		text = "take n damage (default 50), to try the Infirmary",
	},
	down = { topic = "Player", usage = "/down", text = "get downed" },
	revive = { topic = "Player", usage = "/revive", text = "get back up" },
	speed = {
		topic = "Player",
		usage = "/speed [n]",
		text = "set your walk speed (no number resets it to 16)",
	},
	reindeer = { topic = "Player", usage = "/reindeer", text = "a rideable reindeer beside you" },
	rudolph = { topic = "Player", usage = "/rudolph", text = "the rare Rudolph mount beside you" },

	fuel = { topic = "Train", usage = "/fuel [pct]", text = "set fuel (default 100)" },
	car = { topic = "Train", usage = "/car passenger|armored", text = "couple a free car" },
	damage = {
		topic = "Train",
		usage = "/damage [pct]",
		text = "knock every car down by pct of its health (default 50), to try the Repair Yard",
	},
	wreck = { topic = "Train", usage = "/wreck", text = "spawn an abandoned derailment spur nearby" },

	night = { topic = "World and events", usage = "/night", text = "make it night" },
	day = { topic = "World and events", usage = "/day", text = "make it day" },
	whiteout = { topic = "World and events", usage = "/whiteout [sec]", text = "start a blizzard whiteout" },
	storm = {
		topic = "World and events",
		usage = "/storm",
		text = "force a crackling storm with lightning rods",
	},
	kids = {
		topic = "World and events",
		usage = "/kids [n]",
		text = "riders asking for a lift beside the train (the last one is a Mimic)",
	},
	hire = { topic = "World and events", usage = "/hire <hand>", text = "hire a hired hand for free" },
	quest = { topic = "World and events", usage = "/quest <kind>", text = "take a side quest of that kind" },
	shelf = { topic = "World and events", usage = "/shelf", text = "spawn an Outfitter shelf" },
	vault = { topic = "World and events", usage = "/vault", text = "spawn a 5-digit Toy Bank vault" },

	data = { topic = SAVE, usage = "/data" },
	kit = { topic = SAVE, usage = "/kit" },
	ornaments = { topic = SAVE, usage = "/ornaments [set] <n>" },
	tokens = { topic = SAVE, usage = "/tokens [set] <n>" },
	carcredits = { topic = SAVE, usage = "/carcredits [set] <n>" },
	tickets = { topic = SAVE, usage = "/tickets [set] <n>" },
	class = { topic = SAVE, usage = "/class [lock] <id|all>" },
	livery = { topic = SAVE, usage = "/livery [lock] <id|all>" },
	pass = { topic = SAVE, usage = "/pass [revoke] <key|all>" },
	calendar = { topic = SAVE, usage = "/calendar open <date|all|today> | reset" },
	time = { topic = SAVE, usage = "/time [+3d|-1d|2026-12-24|reset]" },
	quests = { topic = SAVE, usage = "/quests complete|reset" },
	milestones = { topic = SAVE, usage = "/milestones all|reset" },
	lore = { topic = SAVE, usage = "/lore all|reset" },
	codes = { topic = SAVE, usage = "/codes reset" },
	onboarding = { topic = SAVE, usage = "/onboarding reset" },
	starterpack = { topic = SAVE, usage = "/starterpack reset" },
	runs = { topic = SAVE, usage = "/runs <n>" },
	stat = { topic = SAVE, usage = "/stat <name> <n>" },
	reset = { topic = SAVE, usage = "/reset confirm" },

	allow = { topic = "Access", usage = "/allow @name" },
	deny = { topic = "Access", usage = "/deny @name" },
}

export type HelpSection = { title: string, rows: { { string } } }

local function helpRow(name: string): { string }
	local entry = HELP[name]
	local text = (entry and entry.text) or lodgeHelp[name] or ""
	return { if entry then entry.usage else `/{name}`, text }
end

-- Every registered command (run and anywhere) with no help line: tests keep this empty.
function DebugCommands.MissingHelp(): { string }
	local missing = {}
	for _, list in { order, lodgeOrder } do
		for _, name in list do
			local entry = HELP[name]
			if not entry or not ((entry.text and entry.text ~= "") or lodgeHelp[name]) then
				table.insert(missing, name)
			end
		end
	end
	return missing
end

-- The help sheet, grouped by topic. `filter` narrows it to one command or to topics whose name contains it.
function DebugCommands.Help(filter: string?): { HelpSection }
	local wanted = string.lower((string.gsub(filter or "", "^/", "")))
	local all = table.clone(order)
	for _, name in lodgeOrder do
		table.insert(all, name)
	end
	if wanted ~= "" and (commands[wanted] or lodgeCommands[wanted]) then
		return { { title = (HELP[wanted] and HELP[wanted].topic) or "Commands", rows = { helpRow(wanted) } } }
	end
	local sections = {}
	for _, topic in TOPICS do
		if wanted == "" or string.find(string.lower(topic), wanted, 1, true) then
			local rows = {}
			for _, name in all do
				local entry = HELP[name]
				if entry and entry.topic == topic and not (name == "gear") then
					table.insert(rows, helpRow(name))
				end
			end
			if #rows > 0 then
				table.insert(sections, { title = topic, rows = rows })
			end
		end
	end
	return sections
end

registerLodge("help", function(player, args)
	local filter = args[1]
	local sections = DebugCommands.Help(filter)
	if #sections == 0 then
		return `No command or topic "{filter}". Type /help for everything.`
	end
	RunUtil.FxTo(player, { kind = "DevHelp", sections = sections })
	-- Studio's Output gets a copy too.
	for _, section in sections do
		print(`[Dev commands] {section.title}`)
		for _, row in section.rows do
			print(`  {row[1]}  -  {row[2]}`)
		end
	end
	local count = 0
	for _, section in sections do
		count += #section.rows
	end
	return if filter
		then `Help for "{filter}" is in chat.`
		else `{count} dev commands listed in chat (scroll up). /help <command> or /help <topic> for one.`
end, "this list, or one command or topic in detail")

registerLodge("allow", function(player, args)
	local targets, problem = DevProfileCommands.Targets(player, args)
	if not targets then
		return problem
	end
	local names = {}
	for _, target in targets do
		allowedThisSession[target.UserId] = true
		table.insert(names, target.Name)
	end
	return `Debug commands allowed this server session: {table.concat(names, ", ")}`
end, "let other players use debug commands this session")

registerLodge("deny", function(player, args)
	local targets, problem = DevProfileCommands.Targets(player, args)
	if not targets then
		return problem
	end
	local names = {}
	for _, target in targets do
		if target ~= player then
			allowedThisSession[target.UserId] = nil
			table.insert(names, target.Name)
		end
	end
	return `Debug commands taken back from: {table.concat(names, ", ")}`
end, "take debug commands back")

function DebugCommands.Execute(player: Player, text: string): string?
	if string.sub(text, 1, 1) ~= "/" or not DebugCommands.IsAllowed(player) then
		return nil
	end
	local words = {}
	for word in string.gmatch(string.sub(text, 2), "%S+") do
		table.insert(words, word)
	end
	local name = string.lower(table.remove(words, 1) or "")
	local lodgeHandler = lodgeCommands[name]
	if lodgeHandler then
		local ok, reply = pcall(lodgeHandler, player, words)
		if not ok then
			return `/{name} failed: {reply}`
		end
		return reply
	end
	local handler = commands[name]
	if not handler then
		return nil
	end
	local run = RunUtil.GetRunForPlayer(player)
	if not run and name ~= "help" then
		return "Board a run first."
	end
	local ok, reply = pcall(handler, run :: RunUtil.Run, player, words)
	if not ok then
		return `/{name} failed: {reply}`
	end
	return reply
end

local function reply(player: Player, text: string?)
	if text then
		RunUtil.ToastTo(player, text, "Info")
	end
end

function DebugCommands.Start()
	if started then
		return
	end
	started = true
	local ok, textChat = pcall(function()
		return game:GetService("TextChatService")
	end)
	local useTextChat = false
	if ok and textChat then
		local versionOk, chatVersion = pcall(function()
			return textChat.ChatVersion
		end)
		useTextChat = versionOk and chatVersion == Enum.ChatVersion.TextChatService
	end
	if useTextChat and textChat then
		-- Parent directly under TextChatCommands (reparenting once Roblox creates it if it's absent on frame 1).
		local commandsFolder = textChat:FindFirstChild("TextChatCommands")
		local targetParent: Instance = commandsFolder or textChat
		local created: { TextChatCommand } = {}
		local all = table.clone(order)
		for _, name in lodgeOrder do
			table.insert(all, name)
		end
		for _, name in all do
			local command = Instance.new("TextChatCommand")
			command.Name = `Express_{name}`
			command.PrimaryAlias = `/{name}`
			command.Enabled = true
			command.Triggered:Connect(function(source: TextSource, text: string)
				local player = Players:GetPlayerByUserId(source.UserId)
				if player then
					reply(player, DebugCommands.Execute(player, text))
				end
			end)
			command.Parent = targetParent
			table.insert(created, command)
		end
		if not commandsFolder then
			local conn: RBXScriptConnection? = nil
			conn = textChat.ChildAdded:Connect(function(child: Instance)
				if child.Name == "TextChatCommands" then
					if conn then
						conn:Disconnect()
						conn = nil
					end
					for _, command in created do
						if command.Parent == textChat then
							command.Parent = child
						end
					end
				end
			end)
		end
	else
		-- LegacyChatService (default for Rojo-built places) fires Player.Chatted instead of TextChatCommand.
		local function bindPlayer(player: Player)
			local chatted = (player :: any).Chatted
			if chatted then
				chatted:Connect(function(text: string)
					reply(player, DebugCommands.Execute(player, text))
				end)
			end
		end
		for _, player in Players:GetPlayers() do
			bindPlayer(player)
		end
		Players.PlayerAdded:Connect(bindPlayer)
	end
end

return DebugCommands
