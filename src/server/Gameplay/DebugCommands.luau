--!strict
-- Playtest shortcuts, typed in chat. Enabled only in Roblox Studio, or for user IDs listed in
-- `ExpressConfig.Debug.AllowedUserIds` (empty by default, so live servers never expose them).
--
--   /help                  list commands            /km <n>            jump the train to n km
--   /station               jump to the next Safe Zone                  /boss snowman|krampus
--   /fuel [pct]            set fuel (default 100)   /bucks <n>         add Jingle Bucks
--   /night  /day           change the phase         /whiteout [sec]    start a blizzard whiteout
--   /spawn <enemy> [n]     spawn enemies ahead      /kids [n]          ride-request riders + a Mimic
--   /loot <item> [n]       spawn loot beside you    /car <type>        couple a free car
--   /god                   toggle invulnerability   /heal  /down  /revive
--   /win  /lose            end the run
--   /route                 what this run rolled (next stops; full plan in Output)
--   /leg <1-4>             jump to the start of a route leg
--   /hire <role>           hire a hand free         /quest [station]   accept that station's side quest
--   /rare                  jump to the next Rare Find

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CrewService = require(script.Parent.CrewService)
local ExpeditionConfig = require(script.Parent.ExpeditionConfig)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)
local RouteGenerator = require(script.Parent.Parent.World.RouteGenerator)

local DebugCommands = {}

type Handler = (run: RunUtil.Run, player: Player, args: { string }) -> string?

local started = false
local commands: { [string]: Handler } = {}
local order: { string } = {}

-- Hook for ending runs without a require cycle (RunManager sets it).
DebugCommands.EndRun = nil :: ((string, boolean, string?) -> boolean)?

local function register(name: string, handler: Handler)
	commands[name] = handler
	table.insert(order, name)
end

function DebugCommands.IsAllowed(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	return table.find(ExpressConfig.Debug.AllowedUserIds, player.UserId) ~= nil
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

register("help", function()
	return "Commands: /" .. table.concat(order, " /")
end)

register("km", function(run, _player, args)
	local km = tonumber(args[1] or "")
	if not km then
		return "Usage: /km <0-20>"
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
	local key = string.lower(args[1] or "")
	local boss = if key == "krampus"
		then ExpressConfig.Bosses.Krampus
		elseif key == "snowman" then ExpressConfig.Bosses.Snowman
		else nil
	if not boss then
		return "Usage: /boss snowman|krampus"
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
	local leg = RouteGenerator.LegAt(front)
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

register("hire", function(run, _player, args)
	if not run.hands then
		return "No Hired Hand service in this run."
	end
	local role = args[1] or ""
	for key in ExpeditionConfig.HiredHands.Roster do
		if string.lower(key) == string.lower(role) then
			run.hands:GrantFreeHire()
			return if run.hands:Hire(nil, key, nil) then `Hired {key}.` else `Could not hire {key}.`
		end
	end
	local keys = {}
	for key in ExpeditionConfig.HiredHands.Roster do
		table.insert(keys, key)
	end
	table.sort(keys)
	return `Usage: /hire {table.concat(keys, "|")}`
end)

register("quest", function(run, _player, args)
	if not run.quests then
		return "No side quests in this run."
	end
	local index = tonumber(args[1]) or 1
	local kind = run.quests:GetOffer(index)
	if not kind then
		return `Station {index} has no quest.`
	end
	return if run.quests:Accept(nil, index) then `Accepted {kind}.` else `Could not accept {kind}.`
end)

register("rare", function(run)
	local finds = if run.rareFinds then run.rareFinds:GetFinds() else {}
	local front = run.train:FrontZ()
	for _, find in finds do
		if find.z > front + 50 then
			jumpTrain(run, find.z - 60)
			return `Jumped to {find.def.DisplayName} ({math.floor(find.z / 100) / 10} km).`
		end
	end
	return "No Rare Find ahead."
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

register("spawn", function(run, _player, args)
	local kind = args[1] or "ElfZombie"
	local resolved = nil
	for name in ExpressConfig.Enemies do
		if string.lower(name) == string.lower(kind) then
			resolved = name
		end
	end
	if not resolved then
		return "Unknown enemy. Try ElfZombie, FrostWalker, Nutcracker, MimicHorror."
	end
	local count = math.clamp(tonumber(args[2] or "") or 1, 1, 20)
	for index = 1, count do
		run.enemies:Spawn(
			resolved,
			aheadOf(run, 40 + index * 3, (if index % 2 == 0 then -1 else 1) * 25),
			{ forced = true }
		)
	end
	return `Spawned {count} {resolved}.`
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

-- Runs one command line ("/km 9.5"). Returns the reply, or nil if the text was not a known command.
function DebugCommands.Execute(player: Player, text: string): string?
	if string.sub(text, 1, 1) ~= "/" or not DebugCommands.IsAllowed(player) then
		return nil
	end
	local words = string.split(string.sub(text, 2), " ")
	local name = string.lower(table.remove(words, 1) or "")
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
	-- Each command is a TextChatCommand so the chat box swallows it instead of broadcasting.
	local ok, textChat = pcall(function()
		return game:GetService("TextChatService")
	end)
	if not ok or not textChat then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "ExpressDebugCommands"
	for _, name in order do
		local command = Instance.new("TextChatCommand")
		command.Name = `Express_{name}`
		command.PrimaryAlias = `/{name}`
		command.Parent = folder
		command.Triggered:Connect(function(source: TextSource, text: string)
			local player = Players:GetPlayerByUserId(source.UserId)
			if player then
				reply(player, DebugCommands.Execute(player, text))
			end
		end)
	end
	folder.Parent = textChat
end

return DebugCommands
