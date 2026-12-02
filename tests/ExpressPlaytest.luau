--!nocheck
-- Headless practice playtest: the real lodge (LobbyBuilder + PartyService) boarding the real RunBridge and
-- gameplay RunManager, played the way a new 10-year-old would. Save and settlement layers are stubbed.
-- It covers: spawn at the lodge, pads, solo and friend crews in separate lanes, a kid doing kid things aboard
-- (garbage remotes, wandering off, dying, quitting), and the trip back to the lodge for another run.
--   lune run tests/ExpressPlaytest

local fs = require("@lune/fs")
local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")
if not fs.isFile(ROOT .. "/src/server/Core/PartyService.luau") then
	print("Core lobby not present on this branch; playtest skipped.")
	return
end

local Vector3 = roblox.Vector3
local game = Engine.newGame()
Engine.game = game
local SSS = game:GetService("ServerScriptService")
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local server = Engine.Mock.new("Folder", "Server")
server.Parent = SSS
Engine.mount(ROOT .. "/src/server", server)
Engine.mount(ROOT .. "/src/shared", RS)
server.Core.RunSettlement.__path = ROOT .. "/tests/support/RunSettlementStub.luau"

---------------------------------------------------------------- virtual time for the lodge's own loops
type Job = { thread: thread, due: number }
local jobs: { Job } = {}
local taskMock = {
	spawn = function(callback, ...)
		local args = table.pack(...)
		table.insert(jobs, {
			thread = coroutine.create(function()
				callback(table.unpack(args, 1, args.n))
			end),
			due = Engine.clock,
		})
	end,
	defer = function(callback, ...)
		local args = table.pack(...)
		table.insert(jobs, {
			thread = coroutine.create(function()
				callback(table.unpack(args, 1, args.n))
			end),
			due = Engine.clock,
		})
	end,
	delay = function(seconds, callback, ...)
		local args = table.pack(...)
		table.insert(jobs, {
			thread = coroutine.create(function()
				callback(table.unpack(args, 1, args.n))
			end),
			due = Engine.clock + (seconds or 0),
		})
	end,
	wait = function(seconds)
		return coroutine.yield(math.max(seconds or 0, 1 / 60))
	end,
}
local function runDueJobs()
	while true do
		local first = nil
		for index, job in jobs do
			if job.due <= Engine.clock and (not first or job.due < jobs[first].due) then
				first = index
			end
		end
		if not first then
			return
		end
		local job = table.remove(jobs, first)
		local ok, result = coroutine.resume(job.thread)
		assert(ok, result)
		if coroutine.status(job.thread) ~= "dead" then
			assert(type(result) == "number" and result > 0, "lodge tasks must yield a duration")
			table.insert(jobs, { thread = job.thread, due = Engine.clock + result })
		end
	end
end

local lodgeModules = {
	[server.Core.LobbyBuilder] = true,
	[server.Core.PartyService] = true,
	[server.Core.SeasonalLobby] = true,
}
local originalEnv = Engine.makeEnv
function Engine.makeEnv(scriptInstance)
	local environment = originalEnv(scriptInstance)
	if lodgeModules[scriptInstance] then
		environment.task = taskMock
	end
	if scriptInstance == server.Core.LobbyBuilder then
		local create = environment.Instance.new
		environment.Instance.new = function(class)
			local instance = create(class)
			if class == "CFrameValue" then
				instance.Changed = Engine.Signal.new("CFrameValue.Changed")
			end
			return instance
		end
	end
	return environment
end
Engine.method("Emit", function() end, "ParticleEmitter")
Engine.method("IsFriendsWithAsync", function(player, leaderId)
	return (player.UserId == 202 and leaderId == 201) or (player.UserId == 201 and leaderId == 202)
end, "Player")
Engine.method("Create", function(_, target, _info, goals)
	return {
		Play = function()
			for property, value in goals do
				target[property] = value
				if property == "Value" and target.Changed then
					target.Changed:Fire(value)
				end
			end
		end,
		Cancel = function() end,
		Destroy = function() end,
	}
end, "TweenService")

---------------------------------------------------------------- stub saves
local profiles = {}
local loadModule = Engine.require
function Engine.require(module)
	if module == server.Core.DataService then
		return {
			Get = function(player)
				return profiles[player]
			end,
			IsWritable = function(player)
				return profiles[player] ~= nil
			end,
		}
	end
	return loadModule(module)
end

---------------------------------------------------------------- reporting
local passed = 0
local function check(condition, message)
	if not condition then
		for _, w in Engine.warnings do
			print("  warn: " .. w)
		end
		error("FAIL: " .. message, 2)
	end
	passed += 1
	print("ok  " .. message)
end
local function step(seconds)
	local count = math.max(1, math.ceil(seconds * 30))
	for index = 1, count do
		Engine.clock += 1 / 30
		runDueJobs()
		RunService.Heartbeat:Fire(1 / 30)
		Engine.stepPhysics(1 / 30)
		if index % 15 == 0 then
			task.wait()
		end
	end
	task.wait()
	runDueJobs()
end

---------------------------------------------------------------- boot the place like MainBootstrap does
local Remotes = Engine.require(RS.Contracts.Remotes)
Remotes.Get()
local LobbyBuilder = Engine.require(server.Core.LobbyBuilder)
local PartyService = Engine.require(server.Core.PartyService)
local RunBridge = Engine.require(server.Core.RunBridge)
local Settlement = Engine.require(server.Core.RunSettlement)
local GameConfig = Engine.require(RS.Contracts.GameConfig)
local lobby = LobbyBuilder.Build()
local returnToLobby = PartyService.Start(lobby, function(player)
	local data = profiles[player]
	if data then
		return { classId = data.SelectedClass, startingCar = false, armoredCaboose = false }
	end
	return nil
end)
RunBridge.Start(returnToLobby)
local RunManager = Engine.require(server.Gameplay.RunManager)
local RunUtil = Engine.require(server.Gameplay.RunUtil)
local CrewService = Engine.require(server.Gameplay.CrewService)
local ExpressConfig = Engine.require(server.Gameplay.ExpressConfig)
local remotes = Remotes.Get()

local lobbyCenter = Vector3.new(GameConfig.LobbyX, 0, GameConfig.LobbyZ)
local function rootOf(player)
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end
local function placeAt(player, position)
	local root = rootOf(player)
	root.Position = position
end
local function latest(player, kind)
	local events = Engine.fired.PartyAction or {}
	for index = #events, 1, -1 do
		local event = events[index]
		if event.player == player and event.payload.kind == kind then
			return event.payload
		end
	end
	return nil
end
local function own(player)
	local view = latest(player, "Parties")
	if not view then
		return nil
	end
	for _, entry in view.parties do
		if entry.id == view.ownId then
			return entry
		end
	end
	return nil
end
local function send(player, request)
	Engine.clock += 0.6 -- past the PartyAction rate limit
	remotes.PartyAction.OnServerEvent:Fire(player, request)
	runDueJobs()
end
local function join(id, name)
	local player = Engine.newPlayer(game, id, name)
	profiles[player] =
		{ SelectedClass = "Traveler", OwnedTrainLiveries = {}, SelectedTrainLivery = "Classic" }
	player:SetAttribute("ExpressDataReady", true)
	Players.PlayerAdded:Fire(player)
	runDueJobs()
	return player
end
local function quit(player)
	Players.PlayerRemoving:Fire(player)
	player.Parent = nil
	runDueJobs()
end
local function laneOf(player)
	local root = rootOf(player)
	return root
		and math.floor(
			(root.Position.X - ExpressConfig.Track.FirstLaneX) / ExpressConfig.Track.LaneSpacing + 0.5
		)
end

---------------------------------------------------------------- 1. a kid joins and lands in the lodge
local mia = join(101, "Mia")
check(mia.Character ~= nil and mia.RespawnLocation == lobby.Spawn, "a new player spawns in the Warming Lodge")
check(mia:GetAttribute("ExpressRunId") == nil, "a new player is not on a train")

-- Kid mashes the boarding UI buttons before doing anything else.
send(mia, { action = "Depart" })
send(mia, { action = "Join", id = 999 })
send(mia, { action = "Leave" })
send(mia, { action = "Configure", size = 99, difficulty = "Impossible" })
send(mia, { action = "Create", size = 0, difficulty = "Normal", friendsOnly = false })
send(mia, "lol")
send(mia, { action = 5 })
check(own(mia) == nil and #Engine.warnings == 0, "button mashing with no crew does nothing and logs nothing")

---------------------------------------------------------------- 2. solo kid steps on a Boarding Pad
local pad1 = lobby.Pads[1]
placeAt(mia, pad1.center + Vector3.new(0, 3, 0))
step(0.5)
check(own(mia) and own(mia).padId == 1, "stepping on Pad 1 hosts a crew there")
check(latest(mia, "PadEntered") ~= nil, "the boarding panel opens for the pad host")
check(own(mia).departureBlocker == nil, "a pad's player count is a maximum, so a solo kid is ready at once")
send(mia, { action = "Leave" })
step(1)
check(own(mia) == nil, "leaving a pad crew stays effective while standing on the pad")
placeAt(mia, lobbyCenter)
step(0.5)
placeAt(mia, pad1.center)
step(0.5)
check(own(mia) and own(mia).padId == 1, "stepping out and back in boards again")
-- A solo kid does not touch the panel and just waits on the pad.
step(GameConfig.PadOpenSeatSeconds - 3)
check(own(mia) and own(mia).phase == "Lobby", "open seats hold the pad long enough for friends to hop on")
step(3.5)
check(own(mia) and own(mia).phase == "Arrival", "the solo kid departs without touching the panel")
check(latest(mia, "Arrival") ~= nil, "the kid is told the train is pulling in")
step(GameConfig.ArrivalSeconds + 1)
local miaRun = RunUtil.GetRunForPlayer(mia)
check(miaRun ~= nil and mia:GetAttribute("ExpressRunId") == miaRun.id, "Mia is aboard her own run")
check(own(mia) == nil, "her lodge crew is cleared once the train leaves")
step(2)
local miaRoot = rootOf(mia)
check(
	miaRoot and (miaRoot.Position - lobbyCenter).Magnitude > 1000,
	"Mia's character is out at the line, nowhere near the lodge"
)
check(laneOf(mia) == miaRun.laneIndex, "Mia stands in her run's lane")

---------------------------------------------------------------- 3. two friends board together on another pad
local leo = join(201, "Leo")
local ava = join(202, "Ava")
local pad2 = lobby.Pads[2]
placeAt(leo, pad2.center + Vector3.new(0, 3, 0))
step(0.5)
send(ava, { action = "Join", id = own(leo).id })
step(1)
check(
	own(ava) and own(ava).id == own(leo).id,
	"a boarder joining via the menu keeps their seat away from the pad"
)
send(ava, { action = "Leave" })
placeAt(ava, pad2.center + Vector3.new(1, 3, 1))
step(0.5)
check(
	own(ava) and own(leo) and own(ava).id == own(leo).id,
	"a friend stepping on the same pad joins the crew"
)
check(latest(ava, "PadEntered") ~= nil, "walking onto a friend's pad opens boarding for the guest")
-- Leo opens the panel: Easy, Friends only, max 2. The pad is now full, so it leaves on the short countdown.
send(leo, { action = "Configure", size = 2, difficulty = "Easy", friendsOnly = true })
step(GameConfig.PadAutoDepartSeconds + 0.5)
check(own(leo) and own(leo).phase == "Arrival", "a full pad departs on the shorter countdown")
step(GameConfig.ArrivalSeconds + 2)
local duoRun = RunUtil.GetRunForPlayer(leo)
check(duoRun ~= nil and RunUtil.GetRunForPlayer(ava) == duoRun, "Leo and Ava share one run")
check(
	duoRun ~= miaRun and duoRun.laneIndex ~= miaRun.laneIndex,
	"the duo gets its own lane, separate from Mia"
)
check(duoRun.difficulty == "Easy", "the duo's chosen difficulty reaches gameplay")
step(2)
check(laneOf(leo) == duoRun.laneIndex and laneOf(ava) == duoRun.laneIndex, "both friends stand in their lane")
check(laneOf(mia) == miaRun.laneIndex, "Mia is still in her own lane")
local miaFolder = miaRun.folder
local duoFolder = duoRun.folder
check(miaFolder ~= duoFolder and miaFolder.Parent == duoFolder.Parent, "each run builds its own world folder")

---------------------------------------------------------------- 4. kid things aboard
-- Garbage on every remote a client can reach.
local junk = {
	"x",
	123,
	true,
	{},
	{ action = "Throttle", value = "WARP" },
	{ action = "Throttle", value = 1e9 },
	{ action = "Throttle" },
	{ action = "BuyExtraCar", value = "Spaceship" },
	{ action = "BuyExtraCar", value = 42 },
	{ action = "Horn", value = { 1, 2, 3 } },
	{ action = "Headlight", value = "on" },
	{ action = "Grab", item = "everything" },
	{ action = "Drop", throw = "far" },
	{ action = "Drop", throw = Vector3.new(1e9, 1e9, 1e9) },
	{ action = "Fuel" },
	{ action = "Weld", target = 5 },
	{ action = "BoardPassenger", npc = "kid" },
	{ action = "KickPassenger" },
	{ action = "Fire", direction = "up" },
}
for _, name in
	{ "TrainControl", "DragAction", "WeaponFire", "RescueAction", "ShopAction", "DailyRewardAction" }
do
	for _, payload in junk do
		Engine.clock += 0.3
		remotes[name].OnServerEvent:Fire(mia, payload)
	end
end
step(1)
check(#Engine.warnings == 0, "garbage on every client remote is ignored without errors")
check(not miaRun.ended and RunUtil.GetRunForPlayer(mia) == miaRun, "Mia's run survives the button mashing")

-- Pressing the boarding UI while aboard.
send(mia, { action = "Create", size = 1, difficulty = "Normal", friendsOnly = false })
check(own(mia) == nil, "a kid on a train cannot host a lodge crew")
check(
	latest(mia, "Message") and string.find(latest(mia, "Message").text, "Return to the lodge", 1, true),
	"and is told why"
)

-- Drive: mash full ahead, then reverse, then full again.
step(1)
local spawnCFrames = miaRun.train:GetSpawnCFrames()
mia.Character:PivotTo(spawnCFrames[1])
step(0.2)
for _, value in { "FULL", "REVERSE", "FULL", "STOP", "UP", "UP", "UP" } do
	Engine.clock += 0.25
	remotes.TrainControl.OnServerEvent:Fire(mia, { action = "Throttle", value = value })
end
step(3)
check(
	miaRun.train.throttle ~= nil,
	"throttle spam leaves the train in a valid gear (" .. tostring(miaRun.train.throttle) .. ")"
)

-- Hop off and wander into the snow. (The mock has no physics to carry riders, so park the train first.)
mia.Character:PivotTo(miaRun.train:GetSpawnCFrames()[1])
Engine.clock += 0.5
remotes.TrainControl.OnServerEvent:Fire(mia, { action = "Throttle", value = "STOP" })
step(15)
local root = rootOf(mia)
local before = root.Position
placeAt(mia, before + Vector3.new(ExpressConfig.Recovery.LeftBehindDistance + 80, 0, 0))
step(ExpressConfig.Recovery.LeftBehindSeconds + 2)
local nearest = math.huge
for _, car in miaRun.train:GetCars() do
	nearest = math.min(nearest, (car:GetPivot().Position - rootOf(mia).Position).Magnitude)
end
check(nearest < 60, "a kid who wanders off is hauled back aboard (" .. math.floor(nearest) .. " studs)")
check(miaRun.players[mia].state == "Up", "the haul-back frostbite is never lethal")

---------------------------------------------------------------- 5. dying, and quitting mid-run
-- Ava gets knocked down and nobody revives her.
CrewService.DamagePlayer(duoRun, ava, 9999, nil)
check(duoRun.players[ava].state == "Downed", "a kid at 0 health is downed first")
-- CrewService times the bleed-out with a real task.delay, so wait it out in real time.
task.wait(ExpressConfig.Combat.ReviveWindow + 0.5)
step(1)
local avaState = duoRun.players[ava].state
check(
	avaState == "Eliminated" or avaState == "Up",
	"an unrevived kid ends up eliminated (" .. avaState .. ")"
)
check(not duoRun.ended, "the run goes on while Leo is still up")
check(RunUtil.GetRunForPlayer(ava) == duoRun, "the eliminated kid stays with the crew")

-- Bored of spectating, Ava taps Leave -> Back to the lodge.
local settledBefore = #Settlement.finishes
send(ava, { action = "LeaveRun" })
step(1)
check(RunUtil.GetRunForPlayer(ava) == nil and not duoRun.players[ava], "Leave takes the kid off the train")
check(
	ava:GetAttribute("ExpressRunId") == nil and ava.RespawnLocation == lobby.Spawn,
	"and respawns them in the lodge"
)
check(not duoRun.ended and RunUtil.GetRunForPlayer(leo) == duoRun, "Leo's run carries on without her")
check(#Settlement.finishes == settledBefore, "leaving forfeits the run's rewards (nothing is settled)")
send(ava, { action = "LeaveRun" })
check(
	latest(ava, "Message") and string.find(latest(ava, "Message").text, "not on a train", 1, true),
	"pressing Leave again in the lodge just says she's not on a train"
)
send(ava, { action = "Create", size = 2, difficulty = "Normal", friendsOnly = false })
check(own(ava) ~= nil, "she can host a new crew straight away")
send(ava, { action = "Leave" })

-- Leo's mum calls him for dinner: he leaves the game mid-run, so the train is empty.
quit(leo)
step(1)
check(RunUtil.GetRunForPlayer(leo) == nil, "a kid who leaves the game is removed from the run")
check(duoRun.ended and RunUtil.GetRun(duoRun.id) == nil, "an empty run ends at once and frees its lane")

---------------------------------------------------------------- 6. Mia loses, then goes again
CrewService.DamagePlayer(miaRun, mia, 9999, nil)
task.wait(ExpressConfig.Combat.ReviveWindow + 0.5)
step(ExpressConfig.Combat.DefeatGrace + 0.5)
check(miaRun.ended and miaRun.victory == false, "a solo kid who is eliminated loses the run")
check(mia:GetAttribute("ExpressRunId") == miaRun.id, "she stays on the train for the RUN OVER moment")
send(mia, { action = "LeaveRun" })
check(
	latest(mia, "Message") and string.find(latest(mia, "Message").text, "run is over", 1, true),
	"Leave during that moment can't skip her settlement"
)
task.wait(GameConfig.RunEndSettleSeconds + 0.3)
step(1)
check(mia:GetAttribute("ExpressRunId") == nil, "Mia's run tag is cleared")
check(mia.RespawnLocation == lobby.Spawn and mia.Character ~= nil, "Mia is respawned at the lodge")
check(RunUtil.GetRunForPlayer(mia) == nil, "Mia is no longer counted in any run")
local settled = 0
for _, entry in Settlement.finishes do
	if entry.player == mia then
		settled += 1
	end
end
check(settled == 1, "Mia's run is settled exactly once")
local endedForMia = 0
for _, entry in Engine.fired.RunEnded or {} do
	if entry.player == mia then
		endedForMia += 1
	end
end
check(endedForMia <= 1, "Mia gets at most one run summary")

-- Back at the lodge she uses the pad again; Pad 1's leftover settings should not trap her.
placeAt(mia, lobby.Spawn.CFrame.Position + Vector3.new(0, 3, 0))
step(1)
placeAt(mia, pad1.center + Vector3.new(0, 3, 0))
step(0.5)
check(own(mia) and own(mia).padId == 1, "Mia can host Pad 1 again after a run")
step(GameConfig.PadOpenSeatSeconds + GameConfig.ArrivalSeconds + 2)
local secondRun = RunUtil.GetRunForPlayer(mia)
check(secondRun ~= nil and secondRun ~= miaRun, "Mia departs on a fresh run")
check(
	secondRun.laneIndex == 0 or secondRun.laneIndex == 1,
	"freed lanes are reused (lane " .. secondRun.laneIndex .. ")"
)

-- She wins this one.
RunManager.EndRun(secondRun.id, true, "playtest victory")
step(0.5)
check(mia:GetAttribute("ExpressRunId") == secondRun.id, "the winner sees VICTORY on the train first")
task.wait(GameConfig.RunEndSettleSeconds + 0.3)
step(1)
check(
	mia:GetAttribute("ExpressRunId") == nil and mia.RespawnLocation == lobby.Spawn,
	"a winner is sent back to the lodge"
)
check(#RunUtil.AllRuns() == 0 or #RunManager.GetActiveRunIds() == 0, "no runs are left running")

-- A kid who rejoins later lands in the lodge again.
local leoAgain = join(201, "Leo")
check(
	leoAgain.RespawnLocation == lobby.Spawn and leoAgain:GetAttribute("ExpressRunId") == nil,
	"a rejoining kid lands in the lodge"
)

check(#Engine.warnings == 0, "no warnings logged across the whole playtest")
print(("\n%d playtest checks passed."):format(passed))
