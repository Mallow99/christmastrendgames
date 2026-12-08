--!nocheck
-- Headless end-to-end run of the North Pole Express server modules against Engine.luau.
--   lune run tests/ExpressRun

local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")

local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, ROOT)

local SSS = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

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

local ridingHooks = {}
local function frames(count, dt)
	dt = dt or 1 / 30
	for index = 1, count do
		Engine.clock += dt
		for _, hook in ridingHooks do
			hook()
		end
		RunService.Heartbeat:Fire(dt)
		Engine.stepPhysics(dt)
		if index % 15 == 0 then
			task.wait()
		end
	end
	task.wait()
end

local function fire(remote, player, payload)
	RS.Remotes[remote].OnServerEvent:Fire(player, payload)
end

local function firedTo(remote, player)
	local list = {}
	for _, entry in Engine.fired[remote] or {} do
		if entry.player == player then
			table.insert(list, entry.payload)
		end
	end
	return list
end

local function root(player)
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end

local function teleport(player, position)
	player.Character:PivotTo(CFrame.new(position))
end

local function fxCountSince(mark, kind)
	local count = 0
	local log = Engine.fired.ExpressFx or {}
	for index = mark + 1, #log do
		local entry = log[index]
		if entry.payload.kind == kind and (entry.player == "all" or entry.player.UserId == 101) then
			count += 1
		end
	end
	return count
end
local function ensureUp(run, player)
	local CrewService = Engine.require(SSS.Gameplay.CrewService)
	local state = run.players[player]
	if state.state == "Downed" then
		CrewService.Revive(run, player, nil)
	elseif state.state == "Eliminated" then
		CrewService.RespawnEliminated(run, run.train:GetSpawnCFrames()[1])
		task.wait()
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Health = humanoid.MaxHealth
	end
end
local function calm(run, players, parkZ)
	for _, player in players do
		ensureUp(run, player)
	end
	run.enemies:ClearNonBosses()
	if run.dayNight:IsNight() then
		run.dayNight:Advance()
	end
	if parkZ then
		run.train.z = parkZ
		run.train.speed = 0
		run.train:_layout(true)
	end
	task.wait()
end
local function fxMark()
	return #(Engine.fired.ExpressFx or {})
end
-- Load modules exactly as the server would.
local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local CrewService = Engine.require(SSS.Gameplay.CrewService)
local ItemFactory = Engine.require(SSS.Gameplay.ItemFactory)
local BuildUtil = Engine.require(SSS.Gameplay.BuildUtil)
local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)

-- Equip a weapon, granting it first when the player's class did not start with it (rifles come from
-- classes, the Supply Shop and loot now, not the base loadout).
local function arm(player, weaponId)
	local tool = Engine.equip(player, weaponId)
	if tool then
		return tool
	end
	local owning = RunUtil.GetRunForPlayer(player)
	if owning and Engine.require(SSS.Gameplay.CombatService).GiveTool(owning, player, weaponId) then
		return Engine.equip(player, weaponId)
	end
	return nil
end
check(type(RunManager.StartRun) == "function", "RunManager exports StartRun")
check(type(RunManager.RevivePlayer) == "function", "RunManager exports RevivePlayer")
check(type(RunManager.AttachExtraCar) == "function", "RunManager exports AttachExtraCar")

RunManager.Start()
for _, name in
	{ "TrainControl", "DragAction", "WeaponFire", "RescueAction", "RunHudUpdate", "PlayerDowned", "RunEnded" }
do
	check(
		RS.Remotes:FindFirstChild(name) and RS.Remotes[name].ClassName == "RemoteEvent",
		"contract remote " .. name
	)
end
local baselineHeartbeat = #RunService.Heartbeat._connections

local endedEvents = {}
RunManager.OnRunEnded(function(runId, detail)
	table.insert(endedEvents, { runId = runId, detail = detail })
end)

---------------------------------------------------------------- run 1
local p1 = Engine.newPlayer(game, 101, "Alice")
local p2 = Engine.newPlayer(game, 102, "Bob")
local onboardingSteps = { [p1] = {}, [p2] = {} }
local runId = RunManager.StartRun({ p1, p2, p1 }, {
	difficulty = "hard",
	extraCars = 1,
	classMap = { [p1] = "Engineer", [p2] = "medic" },
	recordOnboarding = function(player, step)
		table.insert(onboardingSteps[player], step)
	end,
})
check(type(runId) == "string" and runId ~= "", "StartRun returns a run id")
local run = RunUtil.GetRun(runId)
check(run ~= nil and run.difficulty == "Hard", "difficulty resolves case-insensitively")
check(#run.train:GetCars() == 3, "locomotive + caboose + 1 extra car")
frames(5)
check(p1.Character and root(p1), "players get characters")
check(run.players[p1].state == "Up" and run.players[p2].state == "Up", "both players are Up")
check(
	#onboardingSteps[p1] == 0 and #onboardingSteps[p2] == 0,
	"boarding a parked train does not count as departure"
)
check(
	run.players[p1].className == "Conductor" and run.players[p2].className == "ElfMedic",
	"class map resolves (legacy names alias to ClassConfig ids)"
)
local backpack = p1:FindFirstChildOfClass("Backpack")
local toolIds = {}
for _, tool in backpack:GetChildren() do
	toolIds[tool:GetAttribute("WeaponId")] = true
end
check(toolIds.SnowShovel and toolIds.SnowballTurret, "conductor loadout: shovel and turret")
check(not toolIds.CandyCaneRifle, "nobody departs with a Candy-Cane Rifle unless their class grants one")
local spawnZ = root(p1).Position.Z
check(
	root(p1).Position.X - run.laneX > 10 and spawnZ < run.train:FrontZ(),
	"players spawn on the starting depot platform"
)
check(#firedTo("RunHudUpdate", p1) > 0, "HUD updates sent")
local hud = firedTo("RunHudUpdate", p1)[#firedTo("RunHudUpdate", p1)]
for _, key in
	{
		"distanceKm",
		"fuelPct",
		"speed",
		"isNight",
		"timeRemaining",
		"passengersOnboard",
		"maxSeats",
		"jingleBucks",
		"safeZoneNearby",
	}
do
	check(hud[key] ~= nil, "HUD field " .. key)
end
check(hud.maxSeats == 6, "2 caboose + 4 passenger car seats")
check(game.Workspace.Terrain.__fills > 0, "terrain chunks streamed")

-- Keep the crew riding in the cab (stands in for the conveyor carry).
local function rideCab(player, offset)
	table.insert(ridingHooks, function()
		local character = player.Character
		local loco = run.train:GetLocomotive()
		if
			character
			and loco
			and loco.PrimaryPart
			and run.players[player]
			and run.players[player].state ~= "Eliminated"
		then
			if not player.__walking then
				character:PivotTo(loco.PrimaryPart.CFrame * CFrame.new(offset.X, 3.5, offset.Z))
			end
		end
	end)
end
rideCab(p1, Vector3.new(-2, 0, -9))
rideCab(p2, Vector3.new(2, 0, -9))

---------------------------------------------------------------- driving
local fuelBefore = run.train.fuel
fire("TrainControl", p1, { action = "Throttle", value = "FULL" })
frames(300)
check(run.train:FrontZ() > ExpressConfig.Track.StartZ + 200, "train drives forward at FULL")
check(
	table.concat(onboardingSteps[p1], ",") == "DepartedDepot"
		and table.concat(onboardingSteps[p2], ",") == "DepartedDepot",
	"the first forward movement records departure once for each crew member"
)
check(run.train.fuel < fuelBefore, "fuel burns while driving")
check(math.abs(run.train.speed - 55) < 1, "reaches FULL speed")
local chassis = run.train:GetLocomotive().PrimaryPart
if ExpressConfig.Train.CarryMode == "ClientDelta" then
	check(
		chassis.AssemblyLinearVelocity.Magnitude == 0
			and run.folder:GetAttribute("CarryMode") == "ClientDelta",
		"ClientDelta carry mode keeps chassis conveyor velocity at zero"
	)
else
	check(chassis.AssemblyLinearVelocity.Z > 50, "chassis carries conveyor velocity")
end
local mouth = run.train:GetFurnaceMouth()
-- The furnace mouth sits 6.3 design studs behind the chassis centre; cars are stretched by TrainBuilder.Scale.Z.
check(
	math.abs(mouth.Position.Z - (chassis.Position.Z - 6.3 * 1.3)) < 1,
	"welded cab parts follow the chassis"
)
fire("TrainControl", p1, { action = "Throttle", value = "UP" })
check(run.train.throttle == "FULL", "throttle step clamps at FULL")
fire("TrainControl", p1, { action = "Horn" })
fire("TrainControl", p1, { action = "Bogus" })
fire("TrainControl", p1, "garbage")

-- Throttle needs the player aboard.
p2.__walking = true
teleport(p2, Vector3.new(run.laneX + 200, 3, run.train:FrontZ()))
fire("TrainControl", p2, { action = "Throttle", value = "STOP" })
check(run.train.throttle == "FULL", "players off the train cannot drive")
p2.__walking = false

-- Buying cars.
local cars = #run.train:GetCars()
fire("TrainControl", p1, { action = "BuyExtraCar", value = "PassengerCar" })
check(#run.train:GetCars() == cars, "cannot buy a car without enough Jingle Bucks")
RunUtil.AddBucks(run, 2000)
frames(40)
fire("TrainControl", p1, { action = "BuyExtraCar", value = "PassengerCar" })
check(#run.train:GetCars() == cars + 1, "BuyExtraCar couples a passenger car while moving")
local lastCar = run.train:GetCars()[#run.train:GetCars()]
check(
	math.abs(lastCar.PrimaryPart.Position.Z - (run.train:RearZ() + lastCar:GetAttribute("Length") / 2)) < 1,
	"the rear car is laid out at the rear"
)
do
	check(
		lastCar:GetAttribute("CarType") == "Caboose",
		"a bought car couples ahead of the caboose: the caboose stays last"
	)
	local coupled = run.train:GetCars()[#run.train:GetCars() - 1]
	check(
		coupled:GetAttribute("CarType") == "PassengerCar",
		"the new passenger car rides just ahead of the caboose"
	)
	for index, car in run.train:GetCars() do
		check(car:GetAttribute("CarIndex") == index, `car {index} knows its place in the train`)
	end
end

---------------------------------------------------------------- passengers
local stops = run.world:GetFeatures("PassengerStop")
check(
	#stops >= ExpressConfig.Route.Limits.Stop[1] * 0.8 and #stops <= ExpressConfig.Route.Limits.Stop[2],
	"ride requests are planned along the route (" .. #stops .. ")"
)
local stop
for _, candidate in stops do
	if candidate.z > run.train:FrontZ() + 100 then
		stop = candidate
		break
	end
end
fire("TrainControl", p1, { action = "Throttle", value = "STOP" })
run.train.z = stop.z + 15
run.train.speed = 0
frames(40)
check(stop.state == "Live", "approaching stop spawns it")
local npcs = run.npcFolder:GetChildren()
check(#npcs >= 1, "stranded passengers spawned (" .. #npcs .. ")")
local npc
do
	local best = math.huge
	for _, candidate in npcs do
		local distance = math.abs(candidate.PrimaryPart.Position.Z - stop.z)
		if run.passengers.byModel[candidate] and distance < best then
			npc, best = candidate, distance
		end
	end
end
p1.__walking = true
teleport(p1, npc.PrimaryPart.Position + Vector3.new(3, 0, 0))
-- Force a known real passenger for deterministic payouts.
local record = run.passengers.byModel[npc]
record.isMimic = false
fire("RescueAction", p1, { action = "BoardPassenger", npc = npc })
check(npc:GetAttribute("Aboard") == true, "RescueAction boards a passenger")
check(
	npc:FindFirstChild("Speech", true) ~= nil,
	"a boarding passenger says a line (playtest 1: NPC dialogue)"
)
local seats, onboard = run.passengers:GetCapacity()
check(onboard == 1 and seats == 10, "capacity counts the boarded passenger")
local seatZ = npc.PrimaryPart.Position.Z
run.train.z += 10
run.train:_layout(true)
check(math.abs(npc.PrimaryPart.Position.Z - (seatZ + 10)) < 0.01, "seated passenger rides with the car")
run.train.z -= 10
run.train:_layout(true)
-- The route is dense enough that the next stop's passengers may already be out: board one from this stop.
local second
for _, other in npcs do
	if
		other ~= npc
		and run.passengers.byModel[other]
		and (other.PrimaryPart.Position - npc.PrimaryPart.Position).Magnitude < 40
	then
		second = other
		break
	end
end
if second then
	teleport(p1, second.PrimaryPart.Position + Vector3.new(3, 0, 0))
	run.passengers.byModel[second].isMimic = false
	second.PrimaryPart.RescuePrompt.Triggered:Fire(p1)
	check(second:GetAttribute("Aboard") == true, "prompt boards a passenger")
end
-- Kick a real passenger and re-board them.
teleport(p1, npc.PrimaryPart.Position + Vector3.new(1, 0, 0))
fire("RescueAction", p1, { action = "KickPassenger", npc = npc })
check(
	npc:GetAttribute("Aboard") == nil and run.passengers.byModel[npc].state == "Stranded",
	"kicked passenger is stranded again"
)
teleport(p1, npc.PrimaryPart.Position + Vector3.new(3, 0, 0))
fire("RescueAction", p1, { action = "BoardPassenger", npc = npc })
check(npc:GetAttribute("Aboard") == true, "kicked passenger can re-board")
-- Moving train refuses boarding.
local mimicCF = CFrame.new(run.laneX + 15, 0, run.train:FrontZ() - 5)
local mimic =
	run.passengers:_spawnPassenger(run.passengers.Archetypes[1], true, mimicCF, nil, Engine.Random.new(1))
run.train.speed = 20
teleport(p1, mimic.root.Position + Vector3.new(2, 0, 0))
fire("RescueAction", p1, { action = "BoardPassenger", npc = mimic.npc })
check(mimic.state == "Stranded", "cannot board while the train is moving")
run.train.speed = 0
Engine.clock += 2 -- the RescueAction rate limit (4/s) refills
fire("RescueAction", p1, { action = "BoardPassenger", npc = mimic.npc })
check(mimic.state == "Aboard", "mimic boards (looks like a normal passenger)")
check(mimic.npc:GetAttribute("IsMimic") == nil, "mimic identity is never replicated as an attribute")
local mimicParts = 0
for _, d in mimic.npc:GetDescendants() do
	if
		d.ClassName == "Part"
		and d.Name ~= "BlobShadow"
		and d.Name ~= "HumanoidRootPart"
		and d.CastShadow == false
		and d.Name ~= "LeftEye"
		and d.Name ~= "RightEye"
	then
		mimicParts += 1
	end
end
local tellCount = 0
for _ in mimic.tells do
	tellCount += 1
end
check(tellCount == 2, "each mimic draws two tells")
if mimic.tells.WrongShadow then
	check(mimicParts > 0, "WrongShadow tell: body casts no real shadow")
else
	check(mimicParts == 0, "without WrongShadow a mimic casts a normal shadow")
end
p1.__walking = false

---------------------------------------------------------------- furnace, drag, weld
frames(5)
local furnace = run.train:GetFurnaceMouth()
local coal = ItemFactory.Spawn(run, "Coal", CFrame.new(furnace.Position + Vector3.new(0, 0, -3)))
check(coal and coal:FindFirstChild("Label"), "loot item spawned with a label")
run.train.fuel = 40
p1.__walking = true
teleport(p1, furnace.Position + Vector3.new(0, 0, -4))
fire("DragAction", p1, { action = "Grab", target = coal })
check(
	coal:GetAttribute("HeldBy") == p1.UserId and coal:FindFirstChild("DragAlign"),
	"Grab gives the player the item"
)
check(coal.__networkOwner == p1, "holder gets network ownership")
fire("DragAction", p2, { action = "Grab", target = coal })
check(coal:GetAttribute("HeldBy") == p1.UserId, "another player cannot steal a held item")
coal.DragAlign.Position = furnace.Position
frames(2)
fire("DragAction", p1, { action = "Drop" })
check(coal.Parent == nil and run.train.fuel >= 64.9, "dropping coal at the furnace burns it (+25%)")
check(
	onboardingSteps[p1][2] == "FirstGiftOrCoal" and #onboardingSteps[p2] == 1,
	"burning coal credits the player who dropped it at the furnace"
)

local crate =
	ItemFactory.Spawn(run, "GiftCrate", run.train:GetCars()[2].PrimaryPart.CFrame * CFrame.new(0, 2, 0))
teleport(p1, crate.Position + Vector3.new(2, 0, 0))
fire("DragAction", p1, { action = "Grab", target = crate })
fire("DragAction", p1, { action = "Weld" })
check(
	crate:FindFirstChild("ItemWeld") and crate:GetAttribute("HeldBy") == 0,
	"Weld fixes the item to the car"
)
local crateZ = crate.Position.Z
run.train.z += 5
run.train:_layout(true)
check(math.abs(crate.Position.Z - (crateZ + 5)) < 0.01, "welded loot rides with the train")
fire("DragAction", p1, { action = "Fuel", target = crate })
check(crate.Parent ~= nil, "cannot burn an item that is not at the furnace")
local far = ItemFactory.Spawn(run, "Firewood", CFrame.new(run.laneX + 100, 2, run.train:FrontZ()))
fire("DragAction", p1, { action = "Grab", target = far })
check(far:GetAttribute("HeldBy") == 0, "grab range enforced")
p1.__walking = false

---------------------------------------------------------------- combat
frames(3)
p1.__walking = true
local front = Vector3.new(run.laneX, 0, run.train:FrontZ() + 40) -- on the rails: no scenery in the way
teleport(p1, front + Vector3.new(0, 3, -25))
local zombie = run.enemies:Spawn("ElfZombie", CFrame.new(front), { forced = true })
check(zombie and zombie:FindFirstChildOfClass("Humanoid"), "enemy spawns with a humanoid")
local killsBefore = run.enemiesKilled
local rifle = arm(p1, "CandyCaneRifle")
check(rifle ~= nil, "rifle equips")
local shots = 0
while zombie:FindFirstChildOfClass("Humanoid").Health > 0 and shots < 40 do
	local head = p1.Character.Head.Position
	local target = zombie.Torso.Position
	fire("WeaponFire", p1, { origin = head, direction = (target - head).Unit, weaponId = "CandyCaneRifle" })
	shots += 1
	frames(8)
end
check(
	zombie:FindFirstChildOfClass("Humanoid").Health <= 0,
	"rifle kills an Elf Zombie (" .. shots .. " shots)"
)
check(rifle:GetAttribute("Ammo") < 14, "rifle consumes ammo")
frames(5)
check(run.enemiesKilled == killsBefore + 1, "kill counted")
-- Spoofed origin is clamped to the character.
fire(
	"WeaponFire",
	p1,
	{ origin = Vector3.new(0, 1e6, 0), direction = Vector3.new(0, -1, 0), weaponId = "CandyCaneRifle" }
)
fire(
	"WeaponFire",
	p1,
	{ origin = Vector3.new(0 / 0, 0, 0), direction = Vector3.new(0, 0, 1), weaponId = "CandyCaneRifle" }
)
fire("WeaponFire", p1, { origin = Vector3.new(), direction = Vector3.new(0, 0, 1), weaponId = "SnowShovel" })
check(true, "malformed / unequipped WeaponFire payloads are ignored without errors")
-- Shovel melee.
local shovel = Engine.equip(p1, "SnowShovel")
local nut =
	run.enemies:Spawn("Nutcracker", CFrame.new(root(p1).Position + Vector3.new(0, -3, -4)), { forced = true })
local nutHealth = nut.Humanoid.Health
fire(
	"WeaponFire",
	p1,
	{ origin = p1.Character.Head.Position, direction = Vector3.new(0, 0, -1), weaponId = "SnowShovel" }
)
check(shovel and nut.Humanoid.Health < nutHealth, "shovel melee hits in front")
-- Turret deploy onto a car deck.
local turretTool = arm(p1, "SnowballTurret")
local deck = run.train:GetCars()[2].PrimaryPart
teleport(p1, deck.Position + Vector3.new(0, 4, 0))
local turretsBefore = run.turrets:Count()
fire("WeaponFire", p1, {
	origin = p1.Character.Head.Position,
	direction = Vector3.new(0, -1, 0.2).Unit,
	weaponId = "SnowballTurret",
})
check(
	run.turrets:Count() == turretsBefore + 1 and turretTool.Parent == nil,
	"turret deploys and consumes the tool"
)
local afterShovel = nut.Humanoid.Health
nut:PivotTo(CFrame.new(deck.Position + Vector3.new(15, 0, 0)))
frames(30)
check(nut.Humanoid.Health == afterShovel, "an unmanned turret holds its fire")
local nutDead = false
do
	-- Out in the open ahead of the train (inside a roofed car, the walls rightly block the shot).
	local field = Vector3.new(run.laneX, 0, run.train:FrontZ() + 60)
	run.turrets:Deploy(CFrame.new(field), nil, p1)
	local deployed = run.turrets.turrets[#run.turrets.turrets]
	check(deployed.seat ~= nil, "a turret has a gunner's seat")
	deployed.seat.Occupant = p1.Character.Humanoid
	for _ = 1, 40 do
		nut:PivotTo(CFrame.new(field + Vector3.new(15, 0, 0)))
		local aim = (nut.PrimaryPart.Position - deployed.barrel.Position).Unit
		fire("TrainControl", p1, { action = "TurretFire", value = aim })
		frames(15)
		if nut.Humanoid.Health <= 0 then
			nutDead = true
			break
		end
	end
	deployed.seat.Occupant = nil
end
check(nutDead or nut.Humanoid.Health < afterShovel, "the gunner shoots enemies they aim at")
p1.__walking = false

---------------------------------------------------------------- stretch 1: shotgun, bomb, shutters, planks
local CombatService = Engine.require(SSS.Gameplay.CombatService)
p1.__walking = true
check(CombatService.GiveTool(run, p1, "IcicleShotgun"), "shop/loadout can grant the Icicle Shotgun")
local shotgun = arm(p1, "IcicleShotgun")
check(shotgun:GetAttribute("Pellets") == 7, "shotgun tool exposes pellet count")
local spot = Vector3.new(run.laneX, 0, run.train:FrontZ() + 60) -- on the rails: no scenery in the way
teleport(p1, spot + Vector3.new(0, 3, -8))
local elf = run.enemies:Spawn("ElfZombie", CFrame.new(spot), { forced = true })
local elfHealth = elf.Humanoid.Health
fire("WeaponFire", p1, {
	origin = p1.Character.Head.Position,
	direction = (elf.Torso.Position - p1.Character.Head.Position).Unit,
	weaponId = "IcicleShotgun",
})
check(
	elfHealth - elf.Humanoid.Health > 11,
	"close-range shotgun lands several pellets (" .. (elfHealth - elf.Humanoid.Health) .. ")"
)
check(shotgun:GetAttribute("Ammo") == 5, "shotgun uses one shell per blast")
check(CombatService.GiveTool(run, p1, "PresentBomb"), "grant Present Bombs")
local bombTool = arm(p1, "PresentBomb")
local frost = run.enemies:Spawn(
	"FrostWalker",
	CFrame.new(p1.Character.Head.Position + Vector3.new(0, -4, -6)),
	{ forced = true }
)
local frostHealth = frost.Humanoid.Health
frames(40)
fire(
	"WeaponFire",
	p1,
	{ origin = p1.Character.Head.Position, direction = Vector3.new(0, 0, -1), weaponId = "PresentBomb" }
)
check(bombTool:GetAttribute("Uses") == 2, "throwing uses one bomb")
task.wait(1.7)
frames(2)
check(frost.Humanoid.Health < frostHealth, "Present Bomb splash damages enemies in the blast")
run.enemies:ClearNonBosses()
-- Snow Globe: the burst freezes enemies solid (stunned, brittle) for a few seconds, then they thaw.
check(CombatService.GiveTool(run, p1, "SnowGlobe"), "grant Snow Globes")
local globeTool = arm(p1, "SnowGlobe")
local frozenElf = run.enemies:Spawn(
	"ElfZombie",
	CFrame.new(p1.Character.Head.Position + Vector3.new(0, -4, -6)),
	{ forced = true }
)
local frozenHealth = frozenElf.Humanoid.Health
frames(40)
fire(
	"WeaponFire",
	p1,
	{ origin = p1.Character.Head.Position, direction = Vector3.new(0, 0, -1), weaponId = "SnowGlobe" }
)
check(globeTool:GetAttribute("Uses") == 1, "throwing uses one Snow Globe")
task.wait(1.7)
frames(2)
check(frozenElf:GetAttribute("Frozen") == true, "the Snow Globe freezes enemies in the burst")
check(frozenElf.Humanoid.Health < frozenHealth, "the Snow Globe burst chips frozen enemies")
local brittleBefore = frozenElf.Humanoid.Health
run.enemies:Damage(frozenElf, 4, p1, "Test")
local brittleHit = brittleBefore - frozenElf.Humanoid.Health
-- The freeze window runs on os.clock (simulated frames) and the attribute clears on task.delay (real time).
local freezeSeconds = Engine.require(RS.Contracts.ArsenalConfig).ById.SnowGlobe.Duration + 0.3
frames(math.ceil(freezeSeconds * 30))
task.wait(freezeSeconds)
frames(2)
check(frozenElf:GetAttribute("Frozen") == nil, "frozen enemies thaw when the freeze ends")
local thawedBefore = frozenElf.Humanoid.Health
run.enemies:Damage(frozenElf, 4, p1, "Test")
local thawedHit = thawedBefore - frozenElf.Humanoid.Health
check(
	brittleHit > thawedHit * 1.4,
	string.format("frozen enemies take extra damage (%.1f vs %.1f)", brittleHit, thawedHit)
)
run.enemies:ClearNonBosses()
-- Steel shutter on the extra passenger car.
local carriage = run.train:GetCars()[3]
local windowPart
for _, d in carriage:GetDescendants() do
	if d:GetAttribute("Window") then
		windowPart = d
		break
	end
end
local shutterItem = ItemFactory.Spawn(run, "SteelShutter", windowPart.CFrame * CFrame.new(-1, 0, 0))
teleport(p1, shutterItem.Position + Vector3.new(0, 0, 2))
local maxBefore = carriage:GetAttribute("MaxHealth")
fire("DragAction", p1, { action = "Grab", target = shutterItem })
frames(10)
fire("DragAction", p1, { action = "Weld" })
check(
	shutterItem.Parent == nil and carriage:GetAttribute("Shutters") == 1,
	"steel shutter snaps over a window"
)
check(
	carriage:GetAttribute("MaxHealth") == maxBefore + 120 and windowPart:GetAttribute("Shuttered"),
	"shutter adds max health and marks the window"
)
local hpBefore = carriage:GetAttribute("Health")
run.train:DamageCar(carriage, 100)
check(
	math.abs((hpBefore - carriage:GetAttribute("Health")) - 90) < 0.01,
	"one shutter cuts car damage by 10%"
)
-- Barricade repair.
local caboose = run.train:GetCars()[2]
run.train:DamageCar(caboose, 250)
local damaged = caboose:GetAttribute("Health")
local planks = ItemFactory.Spawn(run, "RepairPlanks", caboose.PrimaryPart.CFrame * CFrame.new(0, 2, 0))
teleport(p1, planks.Position + Vector3.new(1, 0, 0))
frames(10)
fire("DragAction", p1, { action = "Grab", target = planks })
frames(10)
fire("DragAction", p1, { action = "Weld" })
check(
	planks.Parent == nil
		and caboose:GetAttribute("Health") == math.min(caboose:GetAttribute("MaxHealth"), damaged + 200),
	"Repair Planks restore car health"
)
p1.__walking = false

---------------------------------------------------------------- downed / revive
frames(5)
CrewService.DamagePlayer(run, p1, 9999, Vector3.new())
check(
	run.players[p1].state == "Downed" and p1:GetAttribute("Downed"),
	"lethal damage downs instead of killing"
)
local downedPayloads = firedTo("PlayerDowned", p1)
check(
	#downedPayloads == 1 and downedPayloads[1].reviveWindowSec == 15 and downedPayloads[1].canRevive == true,
	"PlayerDowned contract payload"
)
fire(
	"WeaponFire",
	p1,
	{ origin = p1.Character.Head.Position, direction = Vector3.new(0, 0, 1), weaponId = "CandyCaneRifle" }
)
p2.__walking = true
teleport(p2, root(p1).Position + Vector3.new(2, 0, 0))
root(p1).ExpressRevivePrompt.Triggered:Fire(p1)
check(run.players[p1].state == "Downed", "cannot revive yourself")
root(p1).ExpressRevivePrompt.Triggered:Fire(p2)
check(run.players[p1].state == "Up", "medic revives in one hold")
p2.__walking = false
CrewService.DamagePlayer(run, p1, 9999, Vector3.new())
check(
	RunManager.RevivePlayer(p1) == true and run.players[p1].state == "Up",
	"RunManager.RevivePlayer API revives"
)
check(RunManager.RevivePlayer(p1) == false, "RevivePlayer on an Up player returns false")
-- Non-medic needs two pumps.
CrewService.DamagePlayer(run, p2, 9999, Vector3.new())
p1.__walking = true
teleport(p1, root(p2).Position + Vector3.new(2, 0, 0))
root(p2).ExpressRevivePrompt.Triggered:Fire(p1)
check(run.players[p2].state == "Downed", "non-medic first pump only makes progress")
root(p2).ExpressRevivePrompt.Triggered:Fire(p1)
check(run.players[p2].state == "Up", "non-medic revives after the full hold")
p1.__walking = false

---------------------------------------------------------------- POI ambush
local poi
for _, feature in run.world:GetFeatures("Poi") do
	if feature.z > run.train:FrontZ() + 300 then
		poi = feature
		break
	end
end
check(poi ~= nil, "POIs planned ahead")
run.train.z = poi.z - 100
run.train:_layout(true)
frames(30)
check(poi.state == "Live" and poi.instance, "POI spawned as the train approaches")
local lootCount = #run.itemsFolder:GetChildren()
check(lootCount >= 3, "POI loot spawned (" .. lootCount .. " items)")
local enemiesBefore = run.enemies:GetCount(true)
p1.__walking = true
teleport(p1, Vector3.new(run.laneX + poi.data.offsetX, 3, poi.z))
frames(15)
check(run.enemies:GetCount(true) > enemiesBefore, "POI ambush triggers near the crew")
p1.__walking = false
run.enemies:ClearNonBosses()

---------------------------------------------------------------- stretch 2: weather & hazards
run.hazards:StartWhiteout(5)
check(
	run.folder:GetAttribute("Visibility") == 0.3 and run.fuelBurnMultiplier == 1.5,
	"whiteout drops visibility and raises fuel burn"
)
Engine.clock += 6
frames(10)
check(
	run.folder:GetAttribute("Visibility") == 1 and run.fuelBurnMultiplier == 1,
	"whiteout ends and restores"
)
local blockadeFeature = run.world:GetFeatures("Blockade")[1]
check(
	blockadeFeature ~= nil and #run.world:GetFeatures("Blockade") >= 2,
	"2-3 frozen track blockades planned"
)
local crash
for _, feature in run.world:GetFeatures("Poi") do
	if feature.data.kind == "SleighCrashSite" then
		crash = feature
		break
	end
end
check(crash ~= nil and #crash.data.guaranteed >= 2, "sleigh crash site planned with guaranteed Golden Gifts")
-- Blockade: approach, stop, ambush, shovel clear.
calm(run, { p1, p2 })
-- Only this blockade may stand in the way for the test drive.
local savedBlockers = table.clone(run.train.blockers)
for id in savedBlockers do
	if id ~= "Blockade_" .. blockadeFeature.id then -- it may already be streamed in: keep it
		run.train:SetBlocker(id, nil)
	end
end
if run.dayNight:IsNight() then
	run.dayNight:Advance()
end
local startZ = blockadeFeature.z - 500
for _, other in run.world:GetFeatures("Blockade") do
	if other ~= blockadeFeature and other.z < blockadeFeature.z then
		startZ = math.max(startZ, other.z + 30)
		run.hazards.blockades[other.id] = nil -- keep only the blockade under test in the way
		run.train:SetBlocker("Blockade_" .. other.id, nil)
		other.state = "Done"
	end
end
run.train.z = startZ
run.train.speed = 0
run.train.fuel = 90
run.train:_layout(true)
frames(2)
fire("TrainControl", p1, { action = "Throttle", value = "FULL" })
local enemiesBeforeBlockade = run.enemies:GetCount(true)
frames(30 * 16)
if not (run.train:FrontZ() <= blockadeFeature.z - 5 and run.train:FrontZ() > blockadeFeature.z - 40) then
	local bl = {}
	for id, z in run.train.blockers do
		table.insert(bl, id .. "=" .. math.floor(z))
	end
	print(
		"DIAG blockade",
		math.floor(blockadeFeature.z),
		"start",
		math.floor(startZ),
		"front",
		math.floor(run.train:FrontZ()),
		"speed",
		run.train.speed,
		"throttle",
		run.train.throttle,
		"fuel",
		math.floor(run.train.fuel),
		"state",
		blockadeFeature.state,
		"blockers",
		table.concat(bl, ","),
		"p1",
		run.players[p1].state,
		"dock",
		run.safeZones:GetDockedStation() and run.safeZones:GetDockedStation().name
	)
end
check(
	run.train:FrontZ() <= blockadeFeature.z - 5 and run.train:FrontZ() > blockadeFeature.z - 40,
	"blockade stops the train just short of the ice"
)
check(run.enemies:GetCount(true) > enemiesBeforeBlockade, "blockade ambush spawns Elf Zombies")
run.enemies:ClearNonBosses()
p1.__walking = true
Engine.equip(p1, "SnowShovel")
local swings = 0
while #run.hazards.blockades[blockadeFeature.id].pieces > 0 and swings < 40 do
	run.enemies:ClearNonBosses()
	if run.players[p1].state == "Downed" then
		RunManager.RevivePlayer(p1)
	end
	local piece = run.hazards.blockades[blockadeFeature.id].pieces[1]
	teleport(p1, piece.Position + Vector3.new(0, 1, -3))
	fire(
		"WeaponFire",
		p1,
		{ origin = p1.Character.Head.Position, direction = Vector3.new(0, 0, 1), weaponId = "SnowShovel" }
	)
	swings += 1
	frames(25)
end
check(
	run.hazards.blockades[blockadeFeature.id].cleared,
	"shovel clears the blockade (" .. swings .. " swings)"
)
check(run.train.blockers["Blockade_" .. blockadeFeature.id] == nil, "cleared blockade releases the train")
p1.__walking = false
frames(30 * 3)
check(run.train:FrontZ() > blockadeFeature.z, "train rolls through the cleared blockade")
for id, z in savedBlockers do
	if not string.find(id, blockadeFeature.id, 1, true) then
		run.train:SetBlocker(id, z)
	end
end
fire("TrainControl", p1, { action = "Throttle", value = "STOP" })
-- Sleigh crash loot (a fresh site ahead of the train; passed features never respawn by design).
local crashZ = run.train:FrontZ() + 1200
crash = run.world:AddFeature(
	"Poi",
	crashZ,
	1,
	{ kind = "SleighCrashSite", offsetX = 90, guaranteed = { "GoldenGift", "GoldenGift" } },
	{
		xMin = 70,
		xMax = 110,
		zMin = crashZ - 18,
		zMax = crashZ + 18,
	}
)
run.train.z = crash.z - 300
run.train.speed = 0
run.train:_layout(true)
frames(20)
check(crash.state == "Live", "sleigh crash site spawns")
local golden = 0
for _, item in run.itemsFolder:GetChildren() do
	if
		item:GetAttribute("ItemId") == "GoldenGift"
		and (item.Position - Vector3.new(run.laneX + crash.data.offsetX, 0, crash.z)).Magnitude < 30
	then
		golden += 1
	end
end
check(golden >= 2, "sleigh crash site holds Golden Gifts (" .. golden .. ")")
run.enemies:ClearNonBosses()

---------------------------------------------------------------- stretch 3: archetypes & tells
do
	local PassengerRescueService = Engine.require(SSS.Gameplay.PassengerRescueService)
	local archetypes = {}
	for _, archetype in PassengerRescueService.Archetypes do
		archetypes[archetype.id] = archetype
	end
	check(
		archetypes.LostKid
			and archetypes.InjuredElfEngineer
			and archetypes.RichCaroler
			and archetypes.HotCocoaVendor
			and archetypes.LanternGrandma,
		"five passenger archetypes"
	)
	local rng = Engine.Random.new(7)
	local function spawnNear(archetype, isMimic)
		local cf = CFrame.new(run.laneX + 14, 0, run.train:FrontZ() - 12)
		return run.passengers:_spawnPassenger(archetype, isMimic, cf, nil, rng)
	end
	local function board(passenger)
		p1.__walking = true
		teleport(p1, passenger.root.Position + Vector3.new(2, 0, 0))
		Engine.clock += 1
		fire("RescueAction", p1, { action = "BoardPassenger", npc = passenger.npc })
		p1.__walking = false
	end
	calm(run, { p1, p2 }, 7500) -- well away from any Safe Zone so nobody gets delivered mid-test
	frames(2)
	-- Free seats first.
	for _, passenger in table.clone(run.passengers.passengers) do
		if passenger.state == "Aboard" then
			run.passengers:_unseat(passenger)
			passenger.state = "Gone"
		end
	end
	local engineer = spawnNear(archetypes.InjuredElfEngineer, false)
	local breath = engineer.npc.Head.Breath
	check(breath.Enabled == true, "humans breathe fog outdoors")
	board(engineer)
	check(
		engineer.state == "Aboard" and math.abs(run.speedMultiplier - 1.1) < 1e-6,
		"Injured Elf Engineer aboard: +10% train speed"
	)
	check(breath.Enabled == false, "...and no breath fog inside the warm car")
	local fakeEngineer = spawnNear(archetypes.InjuredElfEngineer, true)
	fakeEngineer.tells = { FrostBreath = true, NoFootprints = true }
	board(fakeEngineer)
	check(
		fakeEngineer.state == "Aboard" and math.abs(run.speedMultiplier - 1.1) < 1e-6,
		"a Mimic posing as an engineer grants nothing"
	)
	run.passengers:_updateBreath(fakeEngineer)
	check(fakeEngineer.npc.Head.Breath.Enabled == true, "FrostBreath tell: Mimic fogs indoors")
	local cocoa = spawnNear(archetypes.HotCocoaVendor, false)
	board(cocoa)
	check(cocoa.state == "Aboard", "Hot Cocoa Vendor boards")
	if run.dayNight:IsNight() then
		run.dayNight:Advance()
	end
	run.enemies:ClearNonBosses()
	if run.players[p1].state == "Downed" then
		RunManager.RevivePlayer(p1)
	end
	local humanoid = p1.Character.Humanoid
	humanoid.Health = 50
	p1.__walking = true
	teleport(p1, cocoa.root.Position + Vector3.new(0, 0, 3))
	frames(30 * 3)
	p1.__walking = false
	check(humanoid.Health > 50, "Hot Cocoa Vendor heals nearby crew")
	local grandma = spawnNear(archetypes.LanternGrandma, false)
	board(grandma)
	check(grandma.npc:FindFirstChild("Lantern") ~= nil, "Lantern Grandma carries a lantern")
	local sneaky = spawnNear(archetypes.LostKid, true)
	sneaky.tells = { NoFootprints = true, FrostBreath = true } -- would normally never blink or glance
	board(sneaky)
	local sameCar = sneaky.car == grandma.car
	if sameCar then
		local neck = sneaky.npc.Torso.Neck
		local before = neck.C0
		sneaky.nextGlance = 0
		run.passengers:_showTells(sneaky, Engine.clock + 1)
		check(neck.C0 ~= before, "Lantern Grandma makes a hidden Mimic glance backwards")
	else
		check(true, "Lantern Grandma reveal (skipped: seated in different cars)")
	end
	-- Rich Caroler pays double at the next delivery.
	local caroler = spawnNear(archetypes.RichCaroler, false)
	for _, passenger in table.clone(run.passengers.passengers) do
		if passenger.state == "Aboard" and passenger ~= caroler then
			run.passengers:_unseat(passenger)
			passenger.state = "Gone"
		end
	end
	board(caroler)
	local before = run.jingleBucks
	run.passengers:DeliverAll(CFrame.new(run.laneX + 17, 4, run.train:FrontZ()), "Test Stop")
	check(run.jingleBucks - before == RunUtil.Payout(run, 200), "Rich Caroler pays 2x Jingle Bucks")
	check(run.speedMultiplier == 1, "speed bonus clears when the engineer leaves")
end

---------------------------------------------------------------- safe zone
local stationMimic = run.passengers:_spawnPassenger(
	run.passengers.Archetypes[1],
	true,
	CFrame.new(run.laneX + 14, 0, run.train:FrontZ() - 12),
	nil,
	Engine.Random.new(3)
)
p1.__walking = true
teleport(p1, stationMimic.root.Position + Vector3.new(2, 0, 0))
Engine.clock += 1
run.train.speed = 0
fire("RescueAction", p1, { action = "BoardPassenger", npc = stationMimic.npc })
p1.__walking = false
check(stationMimic.state == "Aboard", "a fresh mimic rides to the station")
local exposedBefore = run.mimicsExposed
local bucksBefore = run.jingleBucks
local kidsBeforeDock, ornamentsBeforeDock, realAboard, expectedOrnaments =
	run.kidsRescued, run.ornaments, 0, 0
for _, passenger in run.passengers.passengers do
	if passenger.state == "Aboard" and not passenger.isMimic then
		realAboard += 1
		expectedOrnaments += RunUtil.Payout(run, 5 * passenger.archetype.ornaments)
	end
end
-- The leg-end stations (the 4 and 55 km Safe Stops have their own Theme and are skipped here).
local legStations = {}
for _, config in ExpressConfig.SafeZones.Stations do
	if not config.Theme then
		table.insert(legStations, config)
	end
end
run.train.z = legStations[1].Z + 10
run.train.speed = 0
run.train:_layout(true)
frames(60)
local station = run.safeZones:GetDockedStation()
check(station ~= nil and station.name == "Candy Cane Junction", "docks at the first Safe Zone")
check(
	table.find(onboardingSteps[p1], "FirstSafeStop") ~= nil
		and table.find(onboardingSteps[p2], "FirstSafeStop") ~= nil,
	"the first actual docking records the Safe Stop for both crew members"
)
check(
	station.model ~= nil and station.model.Parent ~= nil and station.model:FindFirstChild("Stand_Coal") ~= nil,
	"docked station is physically present (rebuilt if it had despawned)"
)
check(
	run.kidsRescued == kidsBeforeDock + realAboard,
	"every real passenger aboard is delivered (" .. realAboard .. ")"
)
check(
	run.ornaments == ornamentsBeforeDock + expectedOrnaments,
	"ornaments paid per delivered passenger (Hard payout x1.5)"
)
local expectedReal = run.kidsRescued
check(
	stationMimic.state == "Gone" and run.mimicsExposed == exposedBefore + 1,
	"a mimic delivered to a station is caught, not paid"
)
local sold = ItemFactory.Spawn(run, "GoldenGift", station.sellRegion * CFrame.new(0, -2, 0))
local bucksMid = run.jingleBucks
frames(20)
check(sold.Parent == nil and run.jingleBucks > bucksMid, "sell pad sells loot")
check(run.jingleBucks > bucksBefore, "station payouts landed")
-- Shop.
local shopStand = station.model:FindFirstChild("Stand_Coal")
p1.__walking = true
teleport(p1, shopStand.Position)
local itemsBefore = #run.itemsFolder:GetChildren()
shopStand.ShopPrompt.Triggered:Fire(p1)
check(#run.itemsFolder:GetChildren() == itemsBefore + 1, "shop sells a coal sack")
p1.__walking = false
-- Eliminated players respawn at the next dock.
CrewService.Eliminate(run, p2, "test")
check(run.players[p2].state == "Eliminated", "elimination")
run.train.z = legStations[1].Z + 300
run.train:_layout(true)
frames(10)
run.train.z = legStations[2].Z + 50
run.train:_layout(true)
run.train:SetBlocker("Boss_Snowman", nil)

---------------------------------------------------------------- night & mimics
local mimic2 = run.passengers:_spawnPassenger(
	run.passengers.Archetypes[1],
	true,
	CFrame.new(run.laneX + 12, 0, run.train:FrontZ() - 8),
	nil,
	Engine.Random.new(2)
)
p1.__walking = true
teleport(p1, mimic2.root.Position + Vector3.new(2, 0, 0))
fire("RescueAction", p1, { action = "BoardPassenger", npc = mimic2.npc })
p1.__walking = false
check(mimic2.state == "Aboard", "second mimic aboard before nightfall")
local horrorsBefore = 0
for _, model in run.enemiesFolder:GetChildren() do
	if model:GetAttribute("ExpressEnemy") == "MimicHorror" then
		horrorsBefore += 1
	end
end
run.train.z = legStations[1].Z + 4000
run.train:_layout(true)
if run.dayNight:IsNight() then
	run.dayNight:Advance() -- to day first, so the next Advance is a real nightfall
end
run.dayNight:Advance()
frames(5)
check(run.dayNight:IsNight() and run.folder:GetAttribute("IsNight") == true, "nightfall")
local horrors = 0
for _, model in run.enemiesFolder:GetChildren() do
	if model:GetAttribute("ExpressEnemy") == "MimicHorror" then
		horrors += 1
	end
end
check(mimic2.state == "Mutated" and horrors == horrorsBefore + 1, "mimic aboard mutates at nightfall")
-- Night spawns: wait one full night interval at this spot. The leg's Danger.Spawn and the difficulty stretch it
-- (18 s / 0.8 = 22.5 s in Leg 2), so a fixed 18 + 2 s wait only passed when earlier frames had banked enough time.
local nightDanger = Engine.require(SSS.World.RouteGenerator).LegAt(run.route, run.train:FrontZ()).Danger.Spawn
local nightInterval = ExpressConfig.Spawning.NightInterval / (run.diff.SpawnRate * nightDanger)
frames(math.ceil(30 * (nightInterval + 2)))
check(run.enemies:GetCount(false) >= 1, "night spawns enemies")

---------------------------------------------------------------- boss: Snowman
run.enemies:ClearNonBosses()
run.train:SetBlocker("Boss_Snowman", ExpressConfig.Bosses.Snowman.GateZ)
for _, player in { p1, p2 } do
	if run.players[player].state == "Downed" then
		RunManager.RevivePlayer(player)
	end
end
CrewService.HealAll(run)
run.dayNight:Advance() -- back to day so night spawns do not swarm the test crew
run.train.z = ExpressConfig.Bosses.Snowman.GateZ - 60
run.train.speed = 0
run.train.fuel = 80
fire("TrainControl", p1, { action = "Throttle", value = "FULL" })
frames(30)
local boss = run.bosses:GetActive()
if not boss then
	for _, e in run.bosses.encounters do
		print(
			"DIAG enc",
			e.key,
			"spawned",
			e.spawned,
			"defeated",
			e.defeated,
			"model",
			e.model and e.model.Parent
		)
	end
	print("DIAG front", run.train:FrontZ(), "blockade z", blockadeFeature.z)
end
check(boss and boss.key == "Snowman" and boss.model, "Abominable Snowman spawns at the end of the Lowlands")
check(run.folder:GetAttribute("BossName") == "Abominable Snowman", "boss bar attributes published")
local fuelAtGate = run.train.fuel
frames(30 * 20)
check(run.train:FrontZ() <= ExpressConfig.Bosses.Snowman.GateZ - 5, "boss gate blocks the train")
check(
	fuelAtGate - run.train.fuel < 4,
	"a train pinned at a gate idles instead of burning full fuel (" .. (fuelAtGate - run.train.fuel) .. ")"
)
do
	local state = run.bossMechanics:GetState(boss.model)
	local enemy = run.enemies:GetEnemy(boss.model)
	check(state ~= nil and state.key == "Snowman", "boss mechanics attach to the Snowman")
	run.enemies:ClearNonBosses()
	ensureUp(run, p2)
	ensureUp(run, p1)
	p2.__walking = true
	-- Ground slam.
	teleport(p2, boss.model.PrimaryPart.Position + Vector3.new(6, 0, 0))
	state.nextSlam = 0
	state.nextBoulder = math.huge
	local mark = fxMark()
	frames(4)
	check(
		fxCountSince(mark, "Telegraph") >= 1 and enemy.busyUntil > Engine.clock,
		"slam telegraph rings the ground and roots the Snowman"
	)
	local hp = p2.Character.Humanoid.Health
	teleport(p2, boss.model.PrimaryPart.Position + Vector3.new(6, 0, 0))
	frames(45)
	check(
		p2.Character.Humanoid.Health < hp or run.players[p2].state ~= "Up",
		"slam shockwave hits crew inside the ring"
	)
	ensureUp(run, p2)
	-- Snowball boulder at range; dodging out of the ring avoids it. Park p1 out of range so p2 is the target.
	p1.__walking = true
	teleport(p1, boss.model.PrimaryPart.Position + Vector3.new(-200, 0, 0))
	teleport(p2, boss.model.PrimaryPart.Position + Vector3.new(45, 0, 0))
	state.nextSlam = math.huge
	state.nextBoulder = 0
	mark = fxMark()
	frames(4)
	check(fxCountSince(mark, "Boulder") == 1, "boulder throw is telegraphed with a landing ring")
	-- Only the boulder may hurt p2 here: clear the leg's ambient enemies (some variants roll Ice Witches and
	-- Icicle Imp swarms) and hold ambient spawns for the window.
	run.enemies:ClearNonBosses()
	run.enemies.spawnClock = -1e9
	hp = p2.Character.Humanoid.Health
	teleport(p2, boss.model.PrimaryPart.Position + Vector3.new(45, 0, 30)) -- dodge
	frames(50)
	check(p2.Character.Humanoid.Health == hp, "dodging out of the ring avoids the boulder")
	run.enemies.spawnClock = 0
	state.nextBoulder = 0
	frames(4)
	hp = p2.Character.Humanoid.Health
	frames(50)
	check(
		p2.Character.Humanoid.Health < hp or run.players[p2].state ~= "Up",
		"standing in the ring gets crushed"
	)
	p2.__walking = false
	p1.__walking = false
	-- Enrage.
	local humanoid = boss.model.Humanoid
	run.enemies:Damage(boss.model, humanoid.MaxHealth * 0.55, p1, "CandyCaneRifle")
	frames(4)
	check(state.enraged and enemy.speedBoost == 1.25, "Snowman enrages below 50% health")
	ensureUp(run, p2)
end
run.enemies:Damage(boss.model, 1e7, p1, "CandyCaneRifle")
frames(10)
local stillActive = run.bosses:GetActive()
check(
	run.bossesDefeated.Snowman == true and (stillActive == nil or stillActive.key ~= "Snowman"),
	"Snowman defeated (boss bar moves on)"
)
frames(30 * 3)
if run.train:FrontZ() <= ExpressConfig.Bosses.Snowman.GateZ then
	local blockers = {}
	for id, z in run.train.blockers do
		table.insert(blockers, id .. "=" .. z)
	end
	print(
		"DIAG z",
		run.train.z,
		"speed",
		run.train.speed,
		"fuel",
		run.train.fuel,
		"throttle",
		run.train.throttle,
		"blockers",
		table.concat(blockers, ","),
		"p1",
		run.players[p1].state
	)
end
check(run.train:FrontZ() > ExpressConfig.Bosses.Snowman.GateZ, "track clears after the boss falls")

---------------------------------------------------------------- API car + Krampus + victory
local turretsNow = run.turrets:Count()
check(RunManager.AttachExtraCar(runId, "ArmoredFlatbed") == true, "AttachExtraCar API")
check(run.turrets:Count() == turretsNow + 1, "armored flatbed comes with a turret")
check(RunManager.AttachExtraCar("nope", "ArmoredFlatbed") == false, "AttachExtraCar rejects unknown runs")
check(RunManager.AttachExtraCar(runId, "Spaceship") == false, "AttachExtraCar rejects unknown car types")
-- The Nutcracker King guards the Deep Woods on the way; this test goes straight on to Krampus.
for _, encounter in run.bosses.encounters do
	if encounter.key == "NutcrackerKing" then
		encounter.defeated = true
		run.train:SetBlocker("Boss_NutcrackerKing", nil)
	end
end
run.train.z = ExpressConfig.Bosses.Krampus.SpawnAtTrainZ + 50
run.train.speed = 0
frames(10)
local krampus = run.bosses:GetActive()
check(krampus and krampus.key == "Krampus", "Krampus spawns at the Sanctuary approach")
do
	ensureUp(run, p1)
	ensureUp(run, p2)
	local state = run.bossMechanics:GetState(krampus.model)
	local humanoid = krampus.model.Humanoid
	local enemy = run.enemies:GetEnemy(krampus.model)
	check(
		state and state.phase == 1 and state.weakPoint and state.weakPoint.Transparency == 1,
		"Krampus phase 1: weak point hidden"
	)
	run.enemies:ClearNonBosses()
	state.nextSummon = 0
	local mark = fxMark()
	frames(4)
	check(fxCountSince(mark, "Bell") == 0, "Krampus waits for the crew before summoning")
	run.train.z = ExpressConfig.Bosses.Krampus.GateZ - 7 -- pull up to the gate: crew within reach
	run.train.speed = 0
	run.train:_layout(true)
	mark = fxMark()
	frames(4)
	check(fxCountSince(mark, "Bell") == 1 and run.enemies:GetCount(false) >= 4, "bell ring summons minions")
	run.enemies:ClearNonBosses()
	run.enemies:Damage(krampus.model, humanoid.MaxHealth * 0.52, p1, "CandyCaneRifle")
	frames(4)
	check(state.phase == 2 and run.folder:GetAttribute("BossPhase") == 2, "Krampus enters phase 2 below 50%")
	check(
		state.weakPoint.Transparency == 0 and state.weakPoint.CanQuery == true,
		"phase 2 opens a glowing weak point"
	)
	local before = humanoid.Health
	run.enemies:Damage(krampus.model, 100, p1, "CandyCaneRifle", krampus.model.Torso)
	check(math.abs((before - humanoid.Health) - 25) < 0.01, "phase 2 armour: body hits deal 25%")
	-- Real shot at the weak point from behind.
	p1.__walking = true
	local weak = state.weakPoint
	teleport(p1, weak.Position + Vector3.new(0, -1.5, 14))
	before = humanoid.Health
	arm(p1, "CandyCaneRifle")
	local rifleTool = p1.Character:FindFirstChildOfClass("Tool")
	rifleTool:SetAttribute("Ammo", 14)
	rifleTool:SetAttribute("Reloading", false)
	fire("WeaponFire", p1, {
		origin = p1.Character.Head.Position,
		direction = (weak.Position - p1.Character.Head.Position).Unit,
		weaponId = "CandyCaneRifle",
	})
	check(
		before - humanoid.Health > 26 * 1.5,
		"a rifle shot on the weak point deals 3x (" .. math.floor(before - humanoid.Health) .. ")"
	)
	p1.__walking = false
	run.enemies:Damage(krampus.model, 10, p1, "CandyCaneRifle", weak)
	run.enemies:Damage(krampus.model, 10, p1, "CandyCaneRifle", weak)
	check(
		state.stunnedUntil > Engine.clock and enemy.stunnedUntil > Engine.clock,
		"three weak-point hits stun Krampus"
	)
	before = humanoid.Health
	run.enemies:Damage(krampus.model, 100, p1, "CandyCaneRifle", krampus.model.Torso)
	check(math.abs((before - humanoid.Health) - 200) < 0.01, "stunned Krampus takes double damage")
	frames(4)
	check(run.folder:GetAttribute("BossStunned") == true, "stun is published for the HUD")
end
run.enemies:Damage(krampus.model, 1e7, p2, "SnowballTurret")
frames(10)
check(run.bossesDefeated.Krampus, "Krampus defeated")
run.enemies:ClearNonBosses()
run.train.z = ExpressConfig.Track.FinishZ + 10
run.train.speed = 0
fire("TrainControl", p1, { action = "Throttle", value = "STOP" })
frames(30 * 4)
task.wait(2.2)
frames(5)
check(run.ended and run.victory, "docking at the Sanctuary wins the run")
local endedPayload = firedTo("RunEnded", p1)[1]
check(
	endedPayload and endedPayload.victory == true and endedPayload.kidsRescued == expectedReal,
	"RunEnded contract payload"
)
check(
	type(endedPayload.distanceKm) == "number"
		and endedPayload.distanceKm == ExpressConfig.Track.FinishZ / 1000,
	"RunEnded distance is the full route"
)
check(endedPayload.ornamentsEarned >= 60, "victory ornaments included")
check(#endedEvents == 1 and endedEvents[1].runId == runId, "OnRunEnded callback fired")
print("  waiting for post-run cleanup...")
task.wait(8.5)
frames(2)
check(run.folder.Parent == nil, "run folder destroyed after cleanup")
check(RunUtil.GetRun(runId) == nil and RunUtil.GetRunForPlayer(p1) == nil, "run unregistered")
check(p1:GetAttribute("ExpressRunId") == nil, "player run attribute cleared")
check(#RunService.Heartbeat._connections == baselineHeartbeat, "no leaked Heartbeat connections")
local leftoverTools = 0
for _ in p1:FindFirstChildOfClass("Backpack"):GetChildren() do
	leftoverTools += 1
end
check(leftoverTools == 0, "loadout removed after the run")
table.clear(ridingHooks)

---------------------------------------------------------------- run 2: solo bleed-out defeat
local p3 = Engine.newPlayer(game, 103, "Cara")
local soloId = RunManager.StartRun({ p3 }, nil)
local solo = RunUtil.GetRun(soloId)
check(solo and solo.laneIndex == 0, "lane is reused after cleanup")
frames(5)
CrewService.DamagePlayer(solo, p3, 9999, Vector3.new())
check(firedTo("PlayerDowned", p3)[1].canRevive == false, "solo downed player cannot be revived by a teammate")
print("  waiting out the 15 s revive window...")
local waited = 0
while waited < 16 and not solo.ended do
	task.wait(0.5)
	waited += 0.5
	frames(15)
end
frames(30 * 3)
check(solo.ended and not solo.victory, "bleeding out solo ends the run in defeat")

---------------------------------------------------------------- run 3: disconnect mid-run
local p4 = Engine.newPlayer(game, 104, "Dan")
local p5 = Engine.newPlayer(game, 105, "Eve")
local duoId = RunManager.StartRun({ p4, p5 }, { difficulty = "Nightmare" })
local duo = RunUtil.GetRun(duoId)
check(duo.laneIndex == 1 or duo.laneIndex == 0, "parallel runs get their own lane")
frames(10)
local item = ItemFactory.Spawn(duo, "Coal", root(p4).CFrame)
fire("DragAction", p4, { action = "Grab", target = item })
Players.PlayerRemoving:Fire(p4)
p4.Parent = nil
frames(5)
check(item:GetAttribute("HeldBy") == 0, "leaving player drops their item")
check(not duo.ended and duo.players[p4] == nil, "run continues for the remaining player")
Players.PlayerRemoving:Fire(p5)
p5.Parent = nil
frames(5)
check(duo.ended and duo.folder.Parent == nil, "last player leaving ends and cleans the run")

---------------------------------------------------------------- stretch 6: difficulty & isolation
do
	local order = { "Easy", "Normal", "Hard", "Nightmare" }
	for index = 2, #order do
		local a, b = ExpressConfig.Difficulty[order[index - 1]], ExpressConfig.Difficulty[order[index]]
		check(
			b.EnemyHealth > a.EnemyHealth
				and b.EnemyDamage > a.EnemyDamage
				and b.SpawnRate > a.SpawnRate
				and b.MimicRate > a.MimicRate
				and b.FuelBurn > a.FuelBurn
				and b.Payout > a.Payout
				and b.StartBucks < a.StartBucks,
			order[index] .. " is strictly harder (and pays more) than " .. order[index - 1]
		)
	end
	local pa = Engine.newPlayer(game, 301, "Ann")
	local pb = Engine.newPlayer(game, 302, "Ben")
	local pc = Engine.newPlayer(game, 303, "Cal")
	local idA = RunManager.StartRun({ pa, pc }, { difficulty = "Nightmare" })
	local idB = RunManager.StartRun({ pb }, { difficulty = "Easy" })
	local runA, runB = RunUtil.GetRun(idA), RunUtil.GetRun(idB)
	check(runA and runB and runA.laneX ~= runB.laneX, "concurrent runs get separate lanes")
	check(runA.jingleBucks == 100 and runB.jingleBucks == 300, "start wallets follow difficulty")
	frames(10)
	-- Enemy health follows difficulty.
	local nz = runA.enemies:Spawn("ElfZombie", CFrame.new(runA.laneX + 40, 0, 200), { forced = true })
	local ez = runB.enemies:Spawn("ElfZombie", CFrame.new(runB.laneX + 40, 0, 200), { forced = true })
	check(
		nz.Humanoid.MaxHealth > ez.Humanoid.MaxHealth * 2,
		"Nightmare enemies are much tougher than Easy ones"
	)
	-- Ambush size scales with SpawnRate.
	runA.enemies:ClearNonBosses()
	local points = {
		CFrame.new(runA.laneX + 60, 0, 300),
		CFrame.new(runA.laneX + 64, 0, 300),
		CFrame.new(runA.laneX + 68, 0, 300),
	}
	runA.enemies:RegisterAmbush("test", Vector3.new(runA.laneX + 60, 0, 300), points, { "ElfZombie" }, 50)
	pa.Character:PivotTo(CFrame.new(runA.laneX + 60, 3, 290))
	frames(10)
	check(
		runA.enemies:GetCount(false) >= RunUtil.ScaleCount(runA, 3),
		"Nightmare ambushes bring extra enemies (" .. runA.enemies:GetCount(false) .. ")"
	)
	-- Hard cap holds even for forced spawns.
	for _ = 1, 80 do
		runA.enemies:Spawn("ElfZombie", CFrame.new(runA.laneX + 80, 0, 400), { forced = true })
	end
	check(
		runA.enemies:GetCount(true) <= ExpressConfig.Spawning.HardCap,
		"hard enemy cap holds (" .. runA.enemies:GetCount(true) .. ")"
	)
	runA.enemies:ClearNonBosses()
	-- Cross-run interference is rejected.
	local itemB = ItemFactory.Spawn(runB, "Coal", CFrame.new(runB.laneX + 5, 2, 30))
	pa.Character:PivotTo(CFrame.new(itemB.Position + Vector3.new(2, 0, 0)))
	fire("DragAction", pa, { action = "Grab", target = itemB })
	check(itemB:GetAttribute("HeldBy") == 0, "a player cannot grab another run's loot")
	local throttleB = runB.train.throttle
	fire("TrainControl", pa, { action = "Drive", value = 1 })
	check(runB.train.throttle == throttleB, "a player cannot drive another run's train")
	local zombieB = runB.enemies:Spawn("ElfZombie", CFrame.new(runB.laneX, 0, 120), { forced = true })
	arm(pa, "CandyCaneRifle")
	local hpB = zombieB.Humanoid.Health
	pa.Character:PivotTo(CFrame.new(runB.laneX, 3, 100))
	fire("WeaponFire", pa, {
		origin = pa.Character.Head.Position,
		direction = (zombieB.Torso.Position - pa.Character.Head.Position).Unit,
		weaponId = "CandyCaneRifle",
	})
	check(zombieB.Humanoid.Health == hpB, "a player cannot damage another run's enemies")
	fire("TrainControl", pb, { action = "BuyExtraCar", value = "ArmoredFlatbed" })
	check(#runA.train:GetCars() == 2, "buying a car only affects your own train")
	-- Last player goes down while reviving.
	pa.Character:PivotTo(runA.train:GetSpawnCFrames()[1])
	pc.Character:PivotTo(runA.train:GetSpawnCFrames()[2])
	CrewService.DamagePlayer(runA, pa, 9999, Vector3.new())
	root(pa).ExpressRevivePrompt.Triggered:Fire(pc) -- first pump
	CrewService.DamagePlayer(runA, pc, 9999, Vector3.new())
	check(
		runA.players[pa].state == "Downed" and runA.players[pc].state == "Downed",
		"reviver goes down mid-revive"
	)
	check(
		firedTo("PlayerDowned", pc)[1].canRevive == false,
		"last player down is told nobody can revive them"
	)
	root(pa).ExpressRevivePrompt.Triggered:Fire(pc)
	check(runA.players[pa].state == "Downed", "a downed player cannot finish a revive")
	check(not runA.ended, "run holds while the paid-revive window is open")
	print("  waiting out the 15 s window for both...")
	local bothWaited = 0
	while bothWaited < 17 and not runA.ended do
		task.wait(0.5)
		bothWaited += 0.5
		frames(15)
	end
	frames(30 * 3)
	check(runA.ended and not runA.victory, "both bleeding out ends the run in defeat")
	check(not runB.ended, "the other run is unaffected")
	Players.PlayerRemoving:Fire(pb)
	pb.Parent = nil
	frames(3)
	check(runB.ended and runB.folder.Parent == nil, "remaining run cleans up when its last player leaves")
end

---------------------------------------------------------------- Core (Agent 2) integration contract
do
	local pd = Engine.newPlayer(game, 401, "Dee")
	local pe = Engine.newPlayer(game, 402, "Eli")
	local guid = "8D0F3A2E-CORE-RUN-0001"
	pd:SetAttribute("ExpressRunId", guid)
	pe:SetAttribute("ExpressRunId", guid)
	local finished, nightsRecorded = {}, {}
	local endedBefore = #(Engine.fired.RunEnded or {})
	local id = RunManager.StartRun({ pd, pe }, {
		difficulty = "Hard",
		classes = { [401] = "KrampusHunter", [402] = "RichKid" },
		startingPassengerCars = 1,
		armoredCaboose = true,
		finish = function(player, result)
			table.insert(
				finished,
				{ player = player, result = result, attr = player:GetAttribute("ExpressRunId") }
			)
			player:SetAttribute("ExpressRunId", nil) -- Core returns them to the lodge
			return true
		end,
		recordNight = function(player, night)
			table.insert(nightsRecorded, { player = player, night = night })
			return true
		end,
	})
	check(id == guid, "StartRun adopts Core's run GUID so settlement ids match")
	local core = RunUtil.GetRun(id)
	frames(5)
	check(
		core.players[pd].className == "KrampusHunter" and core.players[pe].className == "RichKid",
		"ClassConfig ids by user id map like Core's bridge"
	)
	check(
		core.jingleBucks == ExpressConfig.Difficulty.Hard.StartBucks + 150,
		"Rich Kid adds 150 Jingle Bucks to the crew wallet"
	)
	local coreCars = core.train:GetCars()
	check(
		#coreCars == 3
			and coreCars[2]:GetAttribute("CarType") == "PassengerCar"
			and coreCars[3]:GetAttribute("CarType") == "ArmoredCaboose",
		"starting passenger car ahead of the armored caboose, which rides last"
	)
	check(
		coreCars[3]:GetAttribute("Seats") == 4 and coreCars[3]:GetAttribute("Shutters") >= 4,
		"armored caboose: 4 seats and factory shutters"
	)
	check(core.turrets:Count() == 1, "armored caboose mounts a turret")
	check(
		RunManager.AttachExtraCar(pd) == true and #core.train:GetCars() == 4,
		"AttachExtraCar(player) couples a passenger car"
	)
	check(
		RunManager.AttachExtraCar(Engine.newPlayer(game, 499, "Nobody")) == false,
		"AttachExtraCar refuses players outside a run"
	)
	-- Krampus Hunter perk.
	local snow = core.enemies:Spawn("AbominableSnowman", CFrame.new(core.laneX + 30, 0, 200), { boss = true })
	local before = snow.Humanoid.Health
	arm(pd, "CandyCaneRifle")
	CombatService.DamageEnemy(core, pd, snow, 100, "CandyCaneRifle", nil, nil)
	check(math.abs((before - snow.Humanoid.Health) - 135) < 0.01, "Krampus Hunter deals +35% to bosses")
	core.enemies:Damage(snow, 1e7, nil, "test")
	-- Mobile-style grab: the client sends the decoration part its raycast hit.
	local coreCrate =
		ItemFactory.Spawn(core, "SteelShutter", CFrame.new(root(pd).Position + Vector3.new(3, 0, 0)))
	fire("DragAction", pd, { action = "Grab", target = coreCrate:FindFirstChild("Stripe") })
	check(coreCrate:GetAttribute("HeldBy") == pd.UserId, "grabbing a decoration part grabs the item")
	do
		local cocoa = ItemFactory.Create("HotCocoa", CFrame.new(0, 50, 0))
		local itemMesh = cocoa:FindFirstChild("ItemMesh")
		check(
			itemMesh ~= nil and string.find(itemMesh.MeshId, "125804560216215", 1, true) ~= nil,
			"Hot Cocoa wears its generated mug model"
		)
		check(cocoa:GetAttribute("Placeholder") == nil, "a meshed item is no longer a placeholder")
		cocoa:Destroy()
	end
	fire("DragAction", pd, { action = "Drop" })
	-- Mobile throttle sends normalized values.
	frames(2)
	pd.Character:PivotTo(core.train:GetSpawnCFrames()[1])
	fire("TrainControl", pd, { action = "Throttle", value = 0.75 })
	check(core.train.throttle == "FULL", "normalized throttle 0.75 maps to FULL")
	Engine.clock += 1
	fire("TrainControl", pd, { action = "Throttle", value = 0 })
	check(core.train.throttle == "STOP", "normalized throttle 0 maps to STOP")
	-- Nights.
	if core.dayNight:IsNight() then
		core.dayNight:Advance()
	end
	core.dayNight:Advance() -- nightfall
	core.dayNight:Advance() -- dawn: night 1 survived
	task.wait()
	check(
		#nightsRecorded == 2 and nightsRecorded[1].night == 1,
		"recordNight fires for each surviving player at dawn"
	)
	-- Settlement.
	RunManager.EndRun(id, true, "test victory")
	check(
		#(Engine.fired.RunEnded or {}) == endedBefore,
		"with Core's finish hook, gameplay does not send RunEnded itself"
	)
	task.wait(3.5)
	frames(2)
	check(
		#finished == 2 and finished[1].attr == guid,
		"finish(player, result) called once per player while still tagged"
	)
	local result = finished[1].result
	check(
		result.victory == true and type(result.ornamentsEarned) == "number" and result.ornamentsEarned > 0,
		"finish receives the base Ornaments reward"
	)
	check(
		pd:GetAttribute("ExpressRunId") == nil and RunUtil.GetRun(id) == nil,
		"run cleans up after settlement"
	)
	-- A new departure tag must survive the old run's cleanup.
	pe:SetAttribute("ExpressRunId", "NEXT-RUN")
	RunUtil.SetPlayerRun(pe, nil)
	check(pe:GetAttribute("ExpressRunId") == "NEXT-RUN", "cleanup never clears a newer run tag")
	pe:SetAttribute("ExpressRunId", nil)
end

---------------------------------------------------------------- Core RunBridge path (OnRunEnded settlement)
do
	local pf = Engine.newPlayer(game, 501, "Fay")
	local seen
	local unsubscribe = RunManager.OnRunEnded(function(endedRunId, detail)
		task.defer(function()
			seen = { runId = endedRunId, detail = detail, attr = pf:GetAttribute("ExpressRunId") }
			RunManager.RemovePlayer(pf) -- what Core's retireRun does after settling
		end)
	end)
	local id = RunManager.StartRun(
		{ pf },
		{ difficulty = "Normal", extraCars = 1, classMap = { [pf] = "Scavenger" } }
	)
	frames(5)
	check(pf:GetAttribute("ExpressRunId") == id, "gameplay tags the player with its run id")
	RunManager.EndRun(id, false, "bridge test")
	task.wait()
	task.wait()
	check(
		seen and seen.runId == id and seen.attr == id,
		"run tag is still set when Core settles in OnRunEnded"
	)
	check(
		table.find(seen.detail.players, pf) ~= nil and seen.detail.ornamentsEarned ~= nil,
		"OnRunEnded detail lists the crew and the base reward"
	)
	check(
		pf:GetAttribute("ExpressRunId") == nil and RunUtil.GetRunForPlayer(pf) == nil,
		"RemovePlayer after settlement releases the player"
	)
	unsubscribe()
end

---------------------------------------------------------------- playtest debug commands
do
	local DebugCommands = Engine.require(SSS.Gameplay.DebugCommands)
	local pg = Engine.newPlayer(game, 601, "Gus")
	check(DebugCommands.Execute(pg, "/help") == nil, "debug commands are refused outside Studio")
	Engine.method("IsStudio", function()
		return true
	end, "RunService")
	check(
		string.find(DebugCommands.Execute(pg, "/help") or "", "listed in chat", 1, true) ~= nil
			and DebugCommands.Help("km")[1].rows[1][1] == "/km <0-60>",
		"/help lists the commands"
	)
	check(DebugCommands.Execute(pg, "/km 3") == "Board a run first.", "commands need a run")
	check(
		DebugCommands.Execute(pg, "hello") == nil and DebugCommands.Execute(pg, "/nope") == nil,
		"ordinary chat passes through"
	)
	local id = RunManager.StartRun({ pg }, { difficulty = "Normal" })
	local dbg = RunUtil.GetRun(id)
	frames(5)
	DebugCommands.Execute(pg, "/km 9.25")
	check(math.abs(dbg.train:FrontZ() - 9250) < 0.01 and dbg.train.speed == 0, "/km jumps the train")
	check(math.abs(root(pg).Position.Z - dbg.train:FrontZ()) < 40, "/km brings the crew along")
	DebugCommands.Execute(pg, "/fuel 50")
	check(math.abs(dbg.train:GetFuelPercent() - 50) < 0.01, "/fuel sets fuel")
	local bucks = dbg.jingleBucks
	DebugCommands.Execute(pg, "/bucks 500")
	check(dbg.jingleBucks == bucks + 500, "/bucks adds Jingle Bucks")
	DebugCommands.Execute(pg, "/night")
	check(dbg.dayNight:IsNight(), "/night")
	DebugCommands.Execute(pg, "/day")
	check(not dbg.dayNight:IsNight(), "/day")
	DebugCommands.Execute(pg, "/whiteout 5")
	check(dbg.folder:GetAttribute("Weather") == "Whiteout", "/whiteout")
	dbg.enemies:ClearNonBosses()
	DebugCommands.Execute(pg, "/spawn frostwalker 3")
	check(dbg.enemies:GetCount(false) == 3, "/spawn")
	dbg.enemies:ClearNonBosses()
	check(
		string.find(DebugCommands.Execute(pg, "/enemies") or "", "Naughty Elf", 1, true) ~= nil,
		"/enemies lists ids and names"
	)
	DebugCommands.Execute(pg, "/spawn naughty 4 here")
	check(dbg.enemies:GetCount(false) == 4, "/spawn takes a display name and rings you with 'here'")
	DebugCommands.Execute(pg, "/wave 6")
	check(dbg.enemies:GetCount(false) == 10, "/wave adds a mixed pack")
	DebugCommands.Execute(pg, "/clear")
	check(dbg.enemies:GetCount(false) == 0, "/clear removes the non-boss enemies")
	DebugCommands.Execute(pg, "/peace")
	check(dbg.enemies:_cap() == 0, "/peace stops natural spawns")
	DebugCommands.Execute(pg, "/peace")
	check(dbg.enemies:_cap() > 0, "/peace again lets them spawn")
	check(
		string.find(DebugCommands.Execute(pg, "/loadout gunner") or "", "CandyCaneRifle", 1, true) ~= nil,
		"/loadout gunner hands out the guns"
	)
	check(pg:GetAttribute("KnitHelmet") == true, "/loadout gunner puts armor on")
	check(string.find(DebugCommands.Execute(pg, "/gear all") or "", "all kit", 1, true) ~= nil, "/gear all")
	check(
		string.find(DebugCommands.Execute(pg, "/loadout") or "", "Usage", 1, true) ~= nil,
		"/loadout lists kits"
	)
	check(
		string.find(DebugCommands.Execute(pg, "/stops") or "", "Sleighbell Halt", 1, true) ~= nil,
		"/stops lists the Safe Stops"
	)
	DebugCommands.Execute(pg, "/stop 2")
	frames(30)
	local dockedAt = dbg.safeZones:GetDockedStation()
	check(dockedAt ~= nil and dockedAt.index == 2, "/stop docks at the chosen Safe Stop")
	DebugCommands.Execute(pg, "/tp store")
	check(
		(root(pg).Position - Vector3.new(dbg.laneX + 58, 3, dockedAt.z + 96)).Magnitude < 5,
		"/tp store hops to the General Store"
	)
	local hurtHumanoid = pg.Character:FindFirstChildOfClass("Humanoid")
	hurtHumanoid.Health = hurtHumanoid.MaxHealth
	DebugCommands.Execute(pg, "/hurt 30")
	check(hurtHumanoid.Health < hurtHumanoid.MaxHealth, "/hurt")
	DebugCommands.Execute(pg, "/damage 40")
	local dented = false
	for _, car in dbg.train:GetCars() do
		if car:GetAttribute("Health") < car:GetAttribute("MaxHealth") then
			dented = true
		end
	end
	check(dented, "/damage knocks the cars down")
	DebugCommands.Execute(pg, "/speed 40")
	check(hurtHumanoid.WalkSpeed == 40, "/speed")
	DebugCommands.Execute(pg, "/speed")
	check(
		string.find(DebugCommands.Execute(pg, "/town") or "", "halt", 1, true) ~= nil,
		"/town stops at a Snow Town"
	)
	dbg.enemies:ClearNonBosses()
	local npcCount = #dbg.npcFolder:GetChildren()
	DebugCommands.Execute(pg, "/kids 3")
	check(#dbg.npcFolder:GetChildren() == npcCount + 3, "/kids")
	local items = #dbg.itemsFolder:GetChildren()
	DebugCommands.Execute(pg, "/loot goldengift 2")
	check(#dbg.itemsFolder:GetChildren() == items + 2, "/loot")
	check(DebugCommands.Execute(pg, "/give snowglobe") == "Gave SnowGlobe.", "/give hands out gear")
	local globes = nil
	for _, holder in { pg:FindFirstChildOfClass("Backpack"), pg.Character } do
		for _, tool in holder and holder:GetChildren() or {} do
			if tool:GetAttribute("WeaponId") == "SnowGlobe" then
				globes = tool
			end
		end
	end
	check(globes ~= nil, "/give puts the Snow Globe in the backpack")
	check(
		string.find(DebugCommands.Execute(pg, "/give") or "", "SnowGlobe", 1, true) ~= nil,
		"/give lists gear"
	)
	local carCount = #dbg.train:GetCars()
	DebugCommands.Execute(pg, "/car armored")
	check(#dbg.train:GetCars() == carCount + 1, "/car")
	DebugCommands.Execute(pg, "/god")
	CrewService.DamagePlayer(dbg, pg, 1e6, nil)
	check(dbg.players[pg].state == "Up", "/god blocks damage")
	DebugCommands.Execute(pg, "/god")
	DebugCommands.Execute(pg, "/down")
	check(dbg.players[pg].state == "Downed", "/down")
	DebugCommands.Execute(pg, "/revive")
	check(dbg.players[pg].state == "Up", "/revive")
	DebugCommands.Execute(pg, "/boss krampus")
	check(
		math.abs(dbg.train:FrontZ() - (ExpressConfig.Bosses.Krampus.GateZ - 80)) < 0.01,
		"/boss jumps to the gate"
	)
	DebugCommands.Execute(pg, "/lose")
	check(dbg.ended and not dbg.victory, "/lose ends the run")
	Engine.method("IsStudio", function()
		return false
	end, "RunService")
	Players.PlayerRemoving:Fire(pg)
	pg.Parent = nil
	task.wait()
end

---------------------------------------------------------------- ride fallback: ClientDelta carry mode
do
	local savedTrain = ExpressConfig.Train
	local patched = table.clone(savedTrain)
	patched.CarryMode = "ClientDelta"
	ExpressConfig.Train = table.freeze(patched)
	local ph = Engine.newPlayer(game, 651, "Hal")
	local id = RunManager.StartRun({ ph }, { difficulty = "Normal" })
	local ride = RunUtil.GetRun(id)
	frames(3)
	check(ride.folder:GetAttribute("CarryMode") == "ClientDelta", "carry mode is published to clients")
	ride.train.fuel = 100
	ride.train:SetThrottle("FULL", nil)
	frames(60)
	local locoChassis = ride.train:GetLocomotive().PrimaryPart
	check(
		ride.train.speed > 5 and locoChassis.AssemblyLinearVelocity.Magnitude == 0,
		"ClientDelta: chassis carries no conveyor velocity"
	)
	local car = ride.train:GetCars()[2]
	local rider =
		ride.enemies:Spawn("ElfZombie", car.PrimaryPart.CFrame * CFrame.new(0, 0.5, 0), { forced = true })
	local riderZ = rider.PrimaryPart.Position.Z
	local trainZ = ride.train:FrontZ()
	frames(10)
	check(
		math.abs((rider.PrimaryPart.Position.Z - riderZ) - (ride.train:FrontZ() - trainZ)) < 3,
		"ClientDelta: enemies riding a car move with it"
	)
	ride.enemies:ClearNonBosses()
	ride.train:SetThrottle("STOP", nil)
	local loot = ItemFactory.Spawn(ride, "Coal", car.PrimaryPart.CFrame * CFrame.new(0, 2, 0))
	ph.Character:PivotTo(loot.CFrame * CFrame.new(2, 0, 0))
	fire("DragAction", ph, { action = "Grab", target = loot })
	frames(2)
	fire("DragAction", ph, { action = "Drop" })
	check(loot:FindFirstChild("ItemWeld") ~= nil, "ClientDelta: loot dropped inside a car auto-welds")
	ExpressConfig.Train = savedTrain
	RunManager.EndRun(id, false, "carry test")
	Players.PlayerRemoving:Fire(ph)
	ph.Parent = nil
	task.wait()
end

---------------------------------------------------------------- driving from the seat (playtest 1)
do
	local pdv = Engine.newPlayer(game, 661, "Dee")
	local id = RunManager.StartRun({ pdv }, { difficulty = "Normal" })
	local drive = RunUtil.GetRun(id)
	frames(3)
	local train = drive.train
	train.fuel = 100
	local seat = train:GetLocomotive():FindFirstChild("DriverSeat", true)
	check(seat ~= nil, "the sleigh has a driver's seat")
	check(
		train:GetLocomotive():FindFirstChild("ThrottleUp", true) == nil,
		"no brass throttle levers in the cab"
	)
	-- Standing aboard is not enough: Drive needs the seat.
	pdv.Character:PivotTo(train:GetSpawnCFrames()[1])
	fire("TrainControl", pdv, { action = "Drive", value = 1 })
	check(train.lever == 0, "Drive is ignored unless you sit in the driver's seat")
	pdv.Character.Humanoid.SeatPart = seat
	seat.Occupant = pdv.Character.Humanoid
	fire("TrainControl", pdv, { action = "Drive", value = 1 })
	check(train.lever == 1 and train.throttle == "FULL", "the seated driver opens the throttle")
	frames(400)
	check(train.speed > 50, `the sleigh reaches full speed ({math.floor(train.speed)})`)
	fire("TrainControl", pdv, { action = "Drive", value = -1 })
	check(train.lever == 0, "reverse is refused while rolling forward")
	local held = 0
	while train.speed > 0.5 and held < 120 do
		train:Drive(0, true)
		frames(1)
		held += 1
	end
	check(held / 30 <= 2, `holding the brake stops the sleigh from full speed in ≤ 2 s ({held / 30} s)`)
	train:Drive(-1, false)
	check(train.lever == -1 and train.throttle == "REVERSE", "reverse engages from a stop")
	pdv.Character.Humanoid.SeatPart = nil
	seat.Occupant = nil
	check(
		train.lever == 0 and train.throttle == "STOP",
		"leaving the seat in reverse drops the throttle to STOP"
	)
	-- Crouching (playtest 1): the server lowers the hips and marks the player for every client.
	local hum = pdv.Character.Humanoid
	hum.HipHeight = 2
	fire("TrainControl", pdv, { action = "Crouch", value = true })
	check(
		pdv:GetAttribute("Crouching") == true and math.abs(hum.HipHeight - 1.24) < 0.01,
		"crouching lowers the hips"
	)
	fire("TrainControl", pdv, { action = "Crouch", value = false })
	check(pdv:GetAttribute("Crouching") == nil and hum.HipHeight == 2, "standing up restores the hips")
	RunManager.EndRun(id, false, "drive test")
	Players.PlayerRemoving:Fire(pdv)
	pdv.Parent = nil
	task.wait()
end

---------------------------------------------------------------- anti-softlock recovery
do
	local pk = Engine.newPlayer(game, 801, "Kit")
	local pl = Engine.newPlayer(game, 802, "Lou")
	local id = RunManager.StartRun({ pk, pl }, { difficulty = "Normal" })
	local rec = RunUtil.GetRun(id)
	frames(5)
	local recovery = ExpressConfig.Recovery
	-- Stuck enemy: jumps and detours, then is cleaned up if nobody is near.
	pk.Character:PivotTo(CFrame.new(rec.laneX + 120, 3, rec.train:FrontZ() + 40))
	pl.Character:PivotTo(rec.train:GetSpawnCFrames()[1])
	local stuck = rec.enemies:Spawn(
		"ElfZombie",
		CFrame.new(rec.laneX + 80, 0, rec.train:FrontZ() + 40),
		{ forced = true }
	)
	local stuckHumanoid = stuck:FindFirstChildOfClass("Humanoid")
	stuckHumanoid.__frozen = true
	frames(30 * 3)
	local stuckRecord = rec.enemies:GetEnemy(stuck)
	check(
		stuckRecord and stuckHumanoid.Jump == true and stuckRecord.detourTarget ~= nil,
		"a stuck enemy jumps and takes a detour"
	)
	pk.Character:PivotTo(rec.train:GetSpawnCFrames()[2])
	frames(30 * (recovery.StuckDespawnSeconds + 2))
	check(stuck.Parent == nil, "an enemy stuck with no crew nearby is cleaned up")
	-- Stuck boss hops toward its target.
	pk.Character:PivotTo(CFrame.new(rec.laneX + 30, 3, rec.train:FrontZ() + 30))
	local yeti = rec.enemies:Spawn(
		"AbominableSnowman",
		CFrame.new(rec.laneX + 30, 0, rec.train:FrontZ() + 90),
		{ boss = true }
	)
	yeti:FindFirstChildOfClass("Humanoid").__frozen = true
	local yetiStart = yeti.PrimaryPart.Position
	frames(30 * (recovery.BossUnstickSeconds + 1.5))
	check((yeti.PrimaryPart.Position - yetiStart).Magnitude >= 7, "a stuck boss hops toward its target")
	rec.enemies:Damage(yeti, 1e7, nil, "test")
	rec.enemies:ClearNonBosses()
	-- Left behind: hauled back aboard with frostbite. Ambient spawns are paused so only frostbite touches health.
	rec.enemies:ClearNonBosses()
	rec.enemies.spawnClock = -1e9
	local health = pk.Character.Humanoid.Health
	pk.Character:PivotTo(CFrame.new(rec.laneX + 100, 3, rec.train:FrontZ() - 450))
	frames(30 * 4)
	check(
		(root(pk).Position - rec.train:GetLocomotive().PrimaryPart.Position).Magnitude > 300,
		"a short trip away is left alone"
	)
	frames(30 * recovery.LeftBehindSeconds)
	local _, gap = rec.train:GetNearestCar(root(pk).Position)
	check(gap < 15, "a crew member left far behind is hauled back aboard")
	check(
		pk.Character.Humanoid.Health == math.max(1, health - recovery.LeftBehindDamage),
		"...with a little frostbite"
	)
	-- Fell through the world on a stopped train: set back down on a spawn and held until it loads, never killed.
	rec.train.speed = 0
	rec.train:SetThrottle("STOP", nil)
	frames(30)
	local voidHealth = pk.Character.Humanoid.Health
	pk.Character:PivotTo(CFrame.new(rec.laneX, recovery.VoidCatchY - 40, rec.train:FrontZ()))
	for _ = 1, 30 do -- recovery checks twice a second
		frames(1)
		if root(pk).Position.Y > 0 then
			break
		end
	end
	local _, voidGap = rec.train:GetNearestCar(root(pk).Position)
	check(
		root(pk).Position.Y > 0 and voidGap < 15,
		"a crew member who falls through the world is set back aboard"
	)
	check(rec.players[pk].state == "Up" and not rec.ended, "...still up, and the run goes on")
	check(pk.Character.Humanoid.Health == voidHealth, "...without frostbite")
	check(
		root(pk):GetAttribute("ExpressPlaceHold") ~= nil,
		"...and their device is told to hold them until the ground there loads"
	)
	task.wait(recovery.PlaceHoldCap + 0.2)
	frames(1)
	check(root(pk):GetAttribute("ExpressPlaceHold") == nil, "...and the hold always lifts after its cap")
	-- Dry furnace with nothing to burn: emergency coal arrives.
	for _, leftover in rec.itemsFolder:GetChildren() do
		leftover:Destroy()
	end
	rec.train.fuel = 0
	rec.train.speed = 0
	rec.train:SetThrottle("STOP", nil)
	frames(30 * (recovery.SupplyDropAfter - 5))
	check(#rec.itemsFolder:GetChildren() == 0, "no supply drop before the wait is up")
	frames(30 * 7)
	local droppedCoal = 0
	for _, dropped in rec.itemsFolder:GetChildren() do
		if dropped:GetAttribute("ItemId") == "Coal" then
			droppedCoal += 1
		end
	end
	check(droppedCoal == 2, "an empty, stranded train gets emergency coal")
	frames(30 * 30)
	check(#rec.itemsFolder:GetChildren() == droppedCoal, "no second drop while coal is lying nearby")
	RunManager.EndRun(id, false, "recovery test")
	for _, player in { pk, pl } do
		Players.PlayerRemoving:Fire(player)
		player.Parent = nil
	end
	task.wait()
end

---------------------------------------------------------------- car health bars
do
	local pm = Engine.newPlayer(game, 851, "Max")
	local id = RunManager.StartRun({ pm }, { difficulty = "Normal" })
	local hb = RunUtil.GetRun(id)
	frames(3)
	local barCar = hb.train:GetCars()[2]
	local bar = barCar.PrimaryPart:FindFirstChild("CarHealth")
	check(bar and bar.Enabled == false, "car health bar hidden at full health")
	hb.train:DamageCar(barCar, 100)
	check(bar.Enabled == true and string.find(bar.Text.Text, "250/350") ~= nil, "car health bar shows damage")
	hb.train:DamageCar(barCar, 1000)
	check(string.find(bar.Text.Text, "BREACHED") ~= nil, "car health bar shows a breach")
	hb.train:RepairAll(1)
	check(bar.Enabled == false, "car health bar hides once repaired")
	RunManager.EndRun(id, false, "health bar test")
	Players.PlayerRemoving:Fire(pm)
	pm.Parent = nil
	task.wait()
end

---------------------------------------------------------------- horn scare
do
	local pn = Engine.newPlayer(game, 861, "Ned")
	local id = RunManager.StartRun({ pn }, { difficulty = "Normal" })
	local hr = RunUtil.GetRun(id)
	frames(3)
	local loco = hr.train:GetLocomotive().PrimaryPart.Position
	local nearElf = hr.enemies:Spawn("ElfZombie", CFrame.new(loco.X + 12, 0, loco.Z), { forced = true })
	local farElf = hr.enemies:Spawn("ElfZombie", CFrame.new(loco.X + 120, 0, loco.Z), { forced = true })
	check(hr.train:Horn(pn), "horn sounds")
	local scared = hr.enemies:GetEnemy(nearElf)
	check(
		scared.detourUntil > Engine.clock and scared.detourTarget.X > nearElf.PrimaryPart.Position.X,
		"the horn scatters enemies near the locomotive"
	)
	check(hr.enemies:GetEnemy(farElf).detourUntil <= Engine.clock, "enemies out of range ignore the horn")
	Engine.clock += 3
	scared.detourUntil = 0
	check(hr.train:Horn(pn), "horn sounds again after its cooldown")
	check(scared.detourUntil <= Engine.clock, "the scare has a longer cooldown than the horn")
	RunManager.EndRun(id, false, "horn test")
	Players.PlayerRemoving:Fire(pn)
	pn.Parent = nil
	task.wait()
end

---------------------------------------------------------------- contextual tips
do
	local HintService = Engine.require(SSS.Gameplay.HintService)
	local po = Engine.newPlayer(game, 871, "Oli")
	local function tips()
		local list = {}
		for _, entry in Engine.fired.ExpressFx or {} do
			if entry.player == po and entry.payload.tone == "Tip" then
				table.insert(list, entry.payload.text)
			end
		end
		return list
	end
	local id = RunManager.StartRun({ po }, { difficulty = "Normal" })
	local tr = RunUtil.GetRun(id)
	frames(30 * 6)
	check(#tips() == 1 and string.find(tips()[1], "cab") ~= nil, "first tip explains driving")
	tr.train.fuel = 30
	frames(30 * 5)
	check(#tips() == 1, "tips are spaced out")
	frames(30 * 20)
	local shown = tips()
	check(#shown == 2 and shown[2] == HintService.Tips.Fuel, "low fuel brings the stove tip")
	tr.train.fuel = 30
	frames(30 * 25)
	local fuelTips = 0
	for _, text in tips() do
		if text == HintService.Tips.Fuel then
			fuelTips += 1
		end
	end
	check(fuelTips == 1, "each tip shows only once")
	RunManager.EndRun(id, false, "tips test")
	task.wait(8.5)
	frames(2)
	local before = #tips()
	local id2 = RunManager.StartRun({ po }, { difficulty = "Normal" })
	frames(30 * 6)
	check(
		#tips() == before or not string.find(tips()[#tips()], "cab"),
		"a new run on the same server does not repeat seen tips"
	)
	RunManager.EndRun(id2, false, "tips test 2")
	HintService.Reset(nil)
	Players.PlayerRemoving:Fire(po)
	po.Parent = nil
	task.wait()
end

---------------------------------------------------------------- swap-to-reload
do
	local pq = Engine.newPlayer(game, 881, "Quin")
	local id = RunManager.StartRun({ pq }, { difficulty = "Normal" })
	frames(3)
	local swapRifle = arm(pq, "CandyCaneRifle")
	swapRifle:SetAttribute("Ammo", 5)
	local reserve = swapRifle:GetAttribute("Reserve")
	Engine.equip(pq, "SnowShovel")
	arm(pq, "CandyCaneRifle")
	swapRifle.Equipped:Fire()
	check(swapRifle:GetAttribute("Reloading") == true, "re-equipping a part-empty weapon starts a reload")
	task.wait(1.8)
	check(
		swapRifle:GetAttribute("Ammo") == 14 and swapRifle:GetAttribute("Reserve") == reserve - 9,
		"the reload tops up from reserve"
	)
	swapRifle.Equipped:Fire()
	check(swapRifle:GetAttribute("Reloading") == false, "a full magazine does not reload")
	RunManager.EndRun(id, false, "reload test")
	Players.PlayerRemoving:Fire(pq)
	pq.Parent = nil
	task.wait()
end

---------------------------------------------------------------- rejoin timer, boss ammo, run stats
do
	local pr = Engine.newPlayer(game, 891, "Rae")
	local ps = Engine.newPlayer(game, 892, "Sol")
	local endedDetail
	local unsubscribe = RunManager.OnRunEnded(function(_, detail)
		endedDetail = detail
	end)
	local id = RunManager.StartRun({ pr, ps }, { difficulty = "Normal" })
	local rj = RunUtil.GetRun(id)
	rj.enemies.spawnClock = -1e9 -- no ambient enemies: this section measures timers and counters
	frames(3)
	-- Eliminated crew wait for a Safe Zone: there is no timed rejoin (owner decision).
	CrewService.Eliminate(rj, ps, "test")
	frames(30 * 120)
	check(rj.players[ps].state == "Eliminated", "eliminated crew stay out until a Safe Zone")
	CrewService.RespawnEliminated(rj, rj.train:GetSpawnCFrames()[1])
	task.wait()
	check(rj.players[ps].state == "Up", "a Safe Zone dock brings them back")
	-- Revive and rescue stats.
	CrewService.DamagePlayer(rj, ps, 1e6, nil)
	pr.Character:PivotTo(root(ps).CFrame * CFrame.new(2, 0, 0))
	root(ps).ExpressRevivePrompt.Triggered:Fire(pr)
	root(ps).ExpressRevivePrompt.Triggered:Fire(pr)
	check(rj.players[pr].revives == 1, "revives are counted per reviver")
	-- Boss ammo spills.
	rj.enemies:ClearNonBosses()
	local function ammoCount()
		local n = 0
		for _, loot in rj.itemsFolder:GetChildren() do
			if loot:GetAttribute("ItemId") == "AmmoBox" then
				n += 1
			end
		end
		return n
	end
	local yeti = rj.enemies:Spawn(
		"AbominableSnowman",
		CFrame.new(rj.laneX + 40, 0, rj.train:FrontZ() + 60),
		{ boss = true }
	)
	rj.bossMechanics:_onSpawned("Snowman", yeti)
	local ammoBefore = ammoCount()
	rj.enemies:Damage(yeti, yeti.Humanoid.MaxHealth * 0.55, pr, "CandyCaneRifle")
	rj.bossMechanics:_stepBoss(yeti)
	check(
		ammoCount() == ammoBefore + ExpressConfig.BossMechanics.Snowman.EnrageAmmoDrops,
		"the Snowman's enrage knocks ammo loose"
	)
	rj.enemies:Damage(yeti, 1e7, pr, "CandyCaneRifle")
	local horned =
		rj.enemies:Spawn("Krampus", CFrame.new(rj.laneX + 40, 0, rj.train:FrontZ() + 90), { boss = true })
	rj.bossMechanics:_onSpawned("Krampus", horned)
	rj.enemies:Damage(horned, horned.Humanoid.MaxHealth * 0.52, pr, "CandyCaneRifle")
	rj.bossMechanics:_stepBoss(horned)
	local weak = rj.bossMechanics:GetState(horned).weakPoint
	ammoBefore = ammoCount()
	for _ = 1, 3 do
		rj.enemies:Damage(horned, 10, pr, "CandyCaneRifle", weak)
	end
	check(
		ammoCount() == ammoBefore + ExpressConfig.BossMechanics.Krampus.StunAmmoDrops,
		"stunning Krampus spills ammo"
	)
	rj.enemies:Damage(horned, 1e7, pr, "CandyCaneRifle")
	frames(3)
	check(rj.players[pr].kills >= 2, "kills are counted per player")
	RunManager.EndRun(id, false, "stats test")
	task.wait()
	local mine = endedDetail and endedDetail.stats and endedDetail.stats[891]
	check(
		mine and mine.revives == 1 and mine.kills >= 2 and mine.className ~= nil,
		"run end detail carries per-player stats"
	)
	unsubscribe()
	for _, player in { pr, ps } do
		Players.PlayerRemoving:Fire(player)
		player.Parent = nil
	end
	task.wait()
end

---------------------------------------------------------------- cowcatcher
do
	local pt = Engine.newPlayer(game, 901, "Tam")
	local id = RunManager.StartRun({ pt }, { difficulty = "Normal" })
	local cc = RunUtil.GetRun(id)
	cc.enemies.spawnClock = -1e9
	frames(3)
	cc.train.fuel = 100
	cc.train.speed = 55
	cc.train:SetThrottle("FULL", nil)
	local ahead = cc.train:FrontZ() + 30
	local onRails = cc.enemies:Spawn("ElfZombie", CFrame.new(cc.laneX + 1, 0, ahead), { forced = true })
	local beside = cc.enemies:Spawn("ElfZombie", CFrame.new(cc.laneX + 25, 0, ahead), { forced = true })
	onRails:FindFirstChildOfClass("Humanoid").__frozen = true
	beside:FindFirstChildOfClass("Humanoid").__frozen = true
	local hp = onRails.Humanoid.Health
	frames(30)
	check(onRails.Humanoid.Health < hp, "the cowcatcher hits enemies on the rails")
	check(math.abs(onRails.PrimaryPart.Position.X - cc.laneX) > 6, "...and throws them clear of the track")
	check(beside.Humanoid.Health == beside.Humanoid.MaxHealth, "enemies beside the track are untouched")
	cc.train.speed = 5
	cc.train:SetThrottle("STOP", nil)
	local slowTarget =
		cc.enemies:Spawn("ElfZombie", CFrame.new(cc.laneX, 0, cc.train:FrontZ() + 1), { forced = true })
	slowTarget:FindFirstChildOfClass("Humanoid").__frozen = true
	frames(10)
	check(slowTarget.Humanoid.Health == slowTarget.Humanoid.MaxHealth, "a crawling train does not plow")
	RunManager.EndRun(id, false, "plow test")
	Players.PlayerRemoving:Fire(pt)
	pt.Parent = nil
	task.wait()
end

---------------------------------------------------------------- class roster + perks
do
	local count, rarities = 0, {}
	for id, perks in ExpressConfig.Classes do
		count += 1
		local info = ExpressConfig.ClassCatalog[id]
		check(
			info ~= nil and table.find(ExpressConfig.Rarities, info.Rarity) ~= nil,
			`{id} has a valid rarity`
		)
		rarities[info.Rarity] = true
		check(
			type(perks.WalkSpeed) == "number" and type(perks.LootFind) == "number",
			`{id} perks are defaulted`
		)
	end
	check(count >= 20, "at least 20 elf classes")
	for _, rarity in ExpressConfig.Rarities do
		check(rarities[rarity], `some class is {rarity}`)
	end
	check(ExpressConfig.Classes[ExpressConfig.DefaultClass] ~= nil, "the default class exists")
	check(table.find(ExpressConfig.BaseLoadout, "CandyCaneRifle") == nil, "the base loadout has no rifle")
	check(ExpressConfig.Shop.CandyCaneRifle ~= nil, "the rifle is sold at the Supply Shop")

	local pu = Engine.newPlayer(game, 951, "Uma")
	local pv = Engine.newPlayer(game, 952, "Vic")
	local pw = Engine.newPlayer(game, 953, "Wes")
	local px = Engine.newPlayer(game, 954, "Xia")
	local id = RunManager.StartRun({ pu, pv, pw, px }, {
		difficulty = "Normal",
		classes = {
			[951] = "CoalStoker",
			[952] = "SnowballScout",
			[953] = "ReindeerWrangler",
			[954] = "CocoaBrewer",
		},
	})
	local kr = RunUtil.GetRun(id)
	kr.enemies.spawnClock = -1e9
	frames(20)
	check(
		math.abs(kr.train.fuel - math.min(ExpressConfig.Fuel.Max, ExpressConfig.Fuel.Start + 20)) < 1,
		"a Coal Stoker tops up the furnace at departure"
	)
	check(kr.train.classFuelMultiplier == 0.9, "...and trims the crew's fuel burn")
	local scoutHumanoid = pv.Character:FindFirstChildOfClass("Humanoid")
	check(math.abs(scoutHumanoid.WalkSpeed - 16 * 1.15) < 0.01, "Snowball Scouts move faster")
	local scoutTools = {}
	for _, tool in pv:FindFirstChildOfClass("Backpack"):GetChildren() do
		scoutTools[tool:GetAttribute("WeaponId")] = true
	end
	check(scoutTools.CandyCaneRifle, "rifle classes still start with one")

	local wrangler = pw.Character:FindFirstChildOfClass("Humanoid")
	local before = wrangler.WalkSpeed
	kr.enemies:_slowPlayer(pw, 0.5)
	check(wrangler.WalkSpeed == before, "Reindeer Wranglers shrug off frost")
	kr.enemies:_slowPlayer(pv, 0.5)
	check(math.abs(scoutHumanoid.WalkSpeed - 16 * 1.15 * 0.5) < 0.01, "frost slows from the class speed")

	local brewer = px.Character:FindFirstChildOfClass("Humanoid")
	brewer.Health = 50
	CrewService.StepPerks(kr, 5)
	check(brewer.Health == 60, "Cocoa Brewers regenerate")
	check(kr.train.classSpeedMultiplier == 1, "no Navigator, no train speed bonus")

	RunManager.EndRun(id, false, "class test")
	for _, player in { pu, pv, pw, px } do
		Players.PlayerRemoving:Fire(player)
		player.Parent = nil
	end
	task.wait()

	local pn = Engine.newPlayer(game, 955, "Nia")
	local id2 = RunManager.StartRun(
		{ pn },
		{ difficulty = "Normal", classes = { [955] = "RudolphsNavigator" } }
	)
	local nr = RunUtil.GetRun(id2)
	nr.enemies.spawnClock = -1e9
	frames(20)
	check(math.abs(nr.train.classSpeedMultiplier - 1.1) < 1e-6, "Rudolph's Navigator speeds the train")
	local prey =
		nr.enemies:Spawn("ElfZombie", CFrame.new(nr.laneX, 0, nr.train:FrontZ() + 60), { forced = true })
	local bucks = nr.jingleBucks
	local bounty = nr.enemies:GetEnemy(prey).def.Bounty
	nr.enemies:Damage(prey, 1e7, pn, "SnowShovel")
	task.wait()
	check(nr.jingleBucks - bucks == RunUtil.Payout(nr, bounty), "a plain kill pays the normal bounty")
	RunManager.EndRun(id2, false, "class test 2")
	Players.PlayerRemoving:Fire(pn)
	pn.Parent = nil
	task.wait()
end

---------------------------------------------------------------- presents + houses
do
	local ItemDragService = Engine.require(SSS.Gameplay.ItemDragService)
	local pa = Engine.newPlayer(game, 961, "Ana")
	local pb = Engine.newPlayer(game, 962, "Ben")
	local id = RunManager.StartRun({ pa, pb }, { difficulty = "Normal" })
	local pr = RunUtil.GetRun(id)
	pr.enemies.spawnClock = -1e9
	frames(10)
	local expected = ExpressConfig.Presents.StartAboard + ExpressConfig.Presents.PerExtraPlayer
	check(
		pr.presents:CountAboard() == 0,
		"at depot start presents wait on the loading dock instead of pre-welded aboard"
	)
	do
		local staged = {}
		for _, child in pr.itemsFolder:GetChildren() do
			if child:GetAttribute("DepotCargo") == true then
				table.insert(staged, child)
			end
		end
		check(#staged == expected, `all {expected} starting presents spawn on the depot dock`)
		for _, child in staged do
			child:Destroy()
		end
	end
	pr.presents:LoadCargo(2)
	check(
		pr.presents:CountAboard() == expected,
		`loading cargo puts {pr.presents:CountAboard()} presents aboard`
	)
	frames(40)
	local hudLog = firedTo("RunHudUpdate", pa)
	check(hudLog[#hudLog] and hudLog[#hudLog].presentsAboard == expected, "the HUD reports presents aboard")
	check(hudLog[#hudLog].presentsDelivered == 0, "...and presents delivered")

	local houses = pr.houses:GetHouses()
	check(#houses >= 20, `houses line the route ({#houses})`)
	local first = houses[1]
	check(first.wants >= 1 and first.wants <= 3, "each house wants 1-3 presents")

	-- Park beside a house so it streams in.
	local function visit(house)
		calm(pr, { pa, pb }, house.origin.Position.Z + 10)
		pr.world:Step()
		frames(3)
		check(house.model ~= nil, `the {house.family}' house streams in`)
	end
	visit(first)
	first.wants = 3
	first.delivered = 0
	local bucks = pr.jingleBucks
	local gift = ItemFactory.Spawn(pr, "Present", CFrame.new(first.treeBase + Vector3.new(1, 1, 0)))
	gift:SetAttribute("LastHeldBy", pa.UserId)
	frames(2)
	check(gift.Parent == nil and first.delivered == 1, "a present under the tree is delivered")
	check(
		pr.jingleBucks - bucks == RunUtil.Payout(pr, 45 * ExpressConfig.Houses.SneakBonus),
		"sneaking it under the tree pays the sneak bonus"
	)
	check(pr.players[pa].deliveries == 1, "the delivery is credited to whoever carried it")
	bucks = pr.jingleBucks
	local thrown = ItemFactory.Spawn(pr, "GiftCrate", CFrame.new(first.chimneyTop + Vector3.new(0.5, 2, 0)))
	frames(2)
	check(thrown.Parent == nil and first.delivered == 2, "a present dropped down the chimney is delivered")
	check(pr.jingleBucks - bucks == RunUtil.Payout(pr, 90), "found presents pay their own (higher) rate")
	local ornaments = pr.ornaments
	ItemFactory.Spawn(pr, "Present", CFrame.new(first.chimneyTop + Vector3.new(0, 1, 0)))
	frames(2)
	check(first.delivered == 3 and not pr.houses:IsOpen(first), "the wish list fills up")
	check(
		pr.ornaments - ornaments == ExpressConfig.Houses.CompleteOrnaments,
		"a full wish list pays Ornaments"
	)
	check(pr.housesCompleted == 1 and pr.presentsDelivered == 3, "run counters track deliveries")
	local extra = ItemFactory.Spawn(pr, "Present", CFrame.new(first.treeBase + Vector3.new(0, 1, 0)))
	frames(2)
	check(extra.Parent ~= nil, "a full house takes no more presents")
	extra:Destroy()

	-- Unwrapping a present: it's gone at once (with its delivery money) and a prize appears after the animation.
	check(first.model:FindFirstChild("RoofLadder") ~= nil, "houses have a roof ladder for the chimney route")
	-- Solid stepped roof (VoxelRoof): shingle courses up to the ridge, no wedges, and not snow-white.
	local roofLayers, roofTop, wedges = 0, 0, 0
	for _, d in first.model:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "Roof" then
				roofLayers += 1
				roofTop = math.max(roofTop, d.Position.Y + d.Size.Y / 2)
				check(d.Color ~= BuildUtil.Palette.Snow, "house roof courses are shingle-coloured, not snow")
			end
			if d.ClassName == "WedgePart" then
				wedges += 1
			end
		end
	end
	local ridgeY = first.origin.Position.Y + 12 + 0.4 + 7
	check(
		roofLayers >= 7 and math.abs(roofTop - ridgeY) < 0.05,
		"house roof is solid courses up to the ridge"
	)
	check(wedges == 0, "house roof and gables use no wedges")
	local mouthPart
	for _, d in first.model:GetDescendants() do
		if d:GetAttribute("ChimneyMouth") then
			mouthPart = d
		end
	end
	check(
		mouthPart and mouthPart:FindFirstChild("ChimneyPrompt") ~= nil,
		"the chimney mouth offers a slide down"
	)
	ensureUp(pr, pa)
	local wrapped =
		ItemFactory.Spawn(pr, "GiftCrate", CFrame.new(first.origin.Position + Vector3.new(0, 30, 0)))
	check(wrapped:FindFirstChild("UnwrapPrompt") ~= nil, "presents can be unwrapped")
	local lootBefore = #pr.itemsFolder:GetChildren()
	local toolsBefore = #pa:FindFirstChildOfClass("Backpack"):GetChildren()
	local unwrapMark = fxMark()
	check(pr.presents.Unwrap(pr, pa, wrapped), "unwrapping starts")
	local unwrapFx = 0
	local unwrapLog = Engine.fired.ExpressFx or {}
	for index = unwrapMark + 1, #unwrapLog do
		if unwrapLog[index].payload.kind == "Unwrap" and unwrapLog[index].player == pa then
			unwrapFx += 1
		end
	end
	check(wrapped.Parent == nil and unwrapFx == 1, "the box is opened with an animation")
	task.wait(ExpressConfig.Presents.Unwrap.RevealDelay + 0.2)
	local gotItem = #pr.itemsFolder:GetChildren() >= lootBefore
	local gotTool = #pa:FindFirstChildOfClass("Backpack"):GetChildren() > toolsBefore
	check(gotItem or gotTool, "unwrapping reveals a prize")

	-- The night owl.
	local owlHouse
	for index = 2, #houses do
		if not houses[index].asleep then
			owlHouse = houses[index]
			break
		end
	end
	visit(owlHouse)
	check(owlHouse.watcher ~= nil, "awake houses have a night owl")
	owlHouse.phaseOffset = 0
	pr.houses.clock = 0
	pr.houses:_stepWatcher(owlHouse, 0) -- face the middle of the sweep
	local eye = owlHouse.watcherHead.Position
	local inside = Vector3.new(eye.X, owlHouse.origin.Position.Y + 3, eye.Z) + owlHouse.facing * 7
	ensureUp(pr, pa)
	teleport(pa, inside)
	pa.__walking = false
	frames(12)
	local noticed = pa:GetAttribute("Noticed")
	check(type(noticed) == "number" and noticed > 0 and noticed < 1, "standing in its sight fills the meter")
	local crowdBefore = pr.enemies.count
	frames(45)
	check(owlHouse.caught, "staying in sight too long gets you caught")
	check(not pr.houses:IsOpen(owlHouse) and pr.housesSpoiled == 1, "a caught house is spoiled")
	check(pr.enemies.count == crowdBefore, "no monster appears in the room the moment you're caught")
	task.wait(ExpressConfig.Houses.CaughtAmbushDelay + 0.2)
	check(pr.enemies.count > crowdBefore, "the commotion draws monsters a few seconds later")
	check(pa:GetAttribute("Noticed") == nil, "the meter clears once caught")
	local spoiled = ItemFactory.Spawn(pr, "Present", CFrame.new(owlHouse.treeBase + Vector3.new(0, 1, 0)))
	frames(2)
	check(spoiled.Parent ~= nil, "spoiled houses take no deliveries")
	spoiled:Destroy()

	-- A dozing night owl sees nothing.
	local napHouse
	for index = 2, #houses do
		local house = houses[index]
		if not house.asleep and house ~= owlHouse then
			napHouse = house
			break
		end
	end
	visit(napHouse)
	napHouse.phaseOffset = 10 -- 9 s awake, 5 s dozing: this lands mid-doze
	pr.houses.clock = 0
	pr.houses:_stepWatcher(napHouse, 0)
	local napEye = napHouse.watcherHead.Position
	ensureUp(pr, pa)
	teleport(pa, Vector3.new(napEye.X, napHouse.origin.Position.Y + 3, napEye.Z) + napHouse.facing * 7)
	frames(20)
	check(not napHouse.caught and pa:GetAttribute("Noticed") == nil, "a dozing night owl notices nothing")

	-- Flick-throw: the server clamps the reported swing and adds an arc.
	calm(pr, { pa, pb })
	local held = ItemFactory.Spawn(pr, "Present", root(pa).CFrame * CFrame.new(0, 0, -3))
	check(ItemDragService.Grab(pa, held), "grab a present")
	ItemDragService.Drop(pa, Vector3.new(0, 0, 400))
	local v = held.AssemblyLinearVelocity
	check(
		math.abs(v.Z - ExpressConfig.Presents.ThrowMaxSpeed) < 0.01
			and v.Y == ExpressConfig.Presents.ThrowLift,
		"a flick throws (clamped, with lift)"
	)
	check(ItemDragService.Grab(pa, held), "grab it again")
	held.AssemblyLinearVelocity = Vector3.zero
	ItemDragService.Drop(pa, Vector3.new(0, 0, 5))
	check(held.AssemblyLinearVelocity.Magnitude < 1, "a slow release is just a drop")
	check(ItemDragService.Grab(pa, held), "grab it once more")
	ItemDragService.Drop(pa, Vector3.new(0 / 0, 0, 0))
	check(held.AssemblyLinearVelocity.Magnitude < 1, "a NaN throw is ignored")
	held:Destroy()

	-- The Present Cannon lobs cargo down the chimney you aim at.
	local cannonHouse
	for index = 2, #houses do
		local house = houses[index]
		if pr.houses:IsOpen(house) and house ~= napHouse then
			cannonHouse = house
			break
		end
	end
	visit(cannonHouse)
	ensureUp(pr, pa)
	-- Parking moves the train, not the crew: stand by the track opposite the house.
	teleport(pa, Vector3.new(pr.laneX, 6, cannonHouse.origin.Position.Z))
	local cannon = arm(pa, "PresentCannon")
	check(cannon ~= nil, "the Present Cannon equips")
	local aboard = pr.presents:CountAboard()
	local deliveredBefore = cannonHouse.delivered
	local head = pa.Character.Head.Position
	local arcMark = fxMark()
	fire("WeaponFire", pa, {
		origin = head,
		direction = (cannonHouse.chimneyTop - head).Unit,
		weaponId = "PresentCannon",
	})
	check(pr.presents:CountAboard() == aboard - 1, "the cannon loads a present from the cargo")
	local arcs = 0
	local fxLog = Engine.fired.ExpressFx or {}
	for index = arcMark + 1, #fxLog do
		local entry = fxLog[index]
		if entry.payload.kind == "PresentArc" and (entry.player == "all" or entry.player == pa) then
			arcs += 1
		end
	end
	check(arcs == 1, "the present arcs toward the chimney")
	task.wait(2.4) -- the landing is a real-time task.delay (flight time is at most 2.2 s)
	frames(3)
	check(cannonHouse.delivered == deliveredBefore + 1, "...and lands down it")

	-- Bosses drop Golden Presents.
	local bigBoss = pr.enemies:Spawn(
		"AbominableSnowman",
		CFrame.new(pr.laneX + 30, 0, pr.train:FrontZ() + 30),
		{ forced = true, bigBoss = true }
	)
	if bigBoss then
		local goldCount = 0
		pr.enemies:Damage(bigBoss, 1e7, pa, "SnowShovel")
		task.wait()
		for _, child in pr.itemsFolder:GetChildren() do
			if child:GetAttribute("ItemId") == "GoldenGift" then
				goldCount += 1
			end
		end
		check(goldCount >= 1, "bosses drop a Golden Present")
	end

	local endMark = #(Engine.fired.RunEnded or {})
	RunManager.EndRun(id, false, "present test")
	local ended = Engine.fired.RunEnded[endMark + 1]
	check(
		ended and ended.payload.presentsDelivered == pr.presentsDelivered,
		"RunEnded reports presents delivered"
	)
	for _, player in { pa, pb } do
		Players.PlayerRemoving:Fire(player)
		player.Parent = nil
	end
	task.wait()
end

---------------------------------------------------------------- ride requests
do
	local PassengerRescueService = Engine.require(SSS.Gameplay.PassengerRescueService)
	local pc = Engine.newPlayer(game, 971, "Cy")
	local id = RunManager.StartRun({ pc }, { difficulty = "Normal" })
	local rr = RunUtil.GetRun(id)
	rr.enemies.spawnClock = -1e9
	frames(5)
	local requests = rr.passengers.requests
	local firstId, first = nil, nil
	for featureId, request in requests do
		if not first or request.z < first.z then
			firstId, first = featureId, request
		end
	end
	check(first ~= nil and first.destination >= 1, "ride requests name a destination station")
	local stations = ExpressConfig.SafeZones.Stations
	local nextStation = 1
	while stations[nextStation] and stations[nextStation].Z < first.z do
		nextStation += 1
	end
	check(
		first.destination == nextStation or first.destination == nextStation + 1,
		"the destination is the next station (or one further)"
	)
	local mark = fxMark()
	calm(rr, { pc }, first.z - 120)
	rr.world:Step()
	frames(10)
	check(first.asked, "the crew hears the request on approach")
	local announced = 0
	local rideLog = Engine.fired.ExpressFx or {}
	for index = mark + 1, #rideLog do
		local entry = rideLog[index]
		if entry.payload.kind == "RideRequest" and (entry.player == "all" or entry.player == pc) then
			announced += 1
		end
	end
	check(announced == 1, "the request is announced once")
	local rider
	for _, passenger in rr.passengers.passengers do
		if passenger.featureId == firstId then
			rider = passenger
		end
	end
	check(rider and rider.destination == first.destination, "riders carry their destination")
	check(
		rider.prompt
			and string.find(rider.prompt.ActionText, "Give a Ride", 1, true) == 1
			and string.find(rider.prompt.ActionText, "fare", 1, true) ~= nil,
		"the prompt offers a ride and shows the fare"
	)
	-- Delivered only at their own station.
	rider.isMimic = false
	rider.state = "Aboard"
	rr.passengers:DeliverAll(CFrame.new(), "Too Early", first.destination - 1)
	check(rider.state == "Aboard", "a rider stays aboard before their station")
	local bucks = rr.jingleBucks
	rr.passengers:DeliverAll(CFrame.new(), "Their Stop", first.destination)
	check(rider.state == "Delivered", "...and gets off at it")
	check(
		rr.jingleBucks - bucks
			== RunUtil.Payout(rr, ExpressConfig.Rescue.KidPayoutBucks * rider.archetype.payout * rider.bonus),
		"far destinations pay their bonus"
	)
	check(PassengerRescueService ~= nil, "service loads")
	check(ExpressConfig.Difficulty.Normal.MimicRate < 0.2, "Mimics are rarer than 1 in 5")
	RunManager.EndRun(id, false, "ride test")
	Players.PlayerRemoving:Fire(pc)
	pc.Parent = nil
	task.wait()
end

-- Hired hands, side quests and rare finds are covered on a live 60 km run by tests/ExpressRouteSystems.luau.

---------------------------------------------------------------- summary
local problems = {}
for _, w in Engine.warnings do
	if string.find(w, "failed") or string.find(w, "ERROR") or string.find(w, "error") then
		table.insert(problems, w)
	end
end
print(("\n%d checks passed. %d warnings captured, %d problems."):format(passed, #Engine.warnings, #problems))
for _, w in Engine.warnings do
	print("  warn: " .. w)
end
assert(#problems == 0, "runtime problems were logged")
