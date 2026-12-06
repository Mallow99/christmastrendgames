--!nocheck
-- Reserved run servers: mode switch, crew manifest write/read/validation, lobby departure teleports with
-- retry and rollback, run-server admission (strangers and missing manifests go back to the lobby), crew wait,
-- and the grouped, save-first return to a public lobby.
--   lune run tests/ExpressReservedServers

local serde = require("@lune/serde")
local Engine = require("./support/ExpressEngine")

local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")
local game = Engine.newGame()
Engine.game = game
local server = Engine.Mock.new("Folder", "Server")
server.Parent = game:GetService("ServerScriptService")
Engine.mount(ROOT .. "/src/server", server)
Engine.mount(ROOT .. "/src/shared", game:GetService("ReplicatedStorage"))
local Players = game:GetService("Players")

local passed = 0
local function check(condition: any, message: string)
	if not condition then
		error("FAIL: " .. message, 2)
	end
	passed += 1
	print("ok  " .. message)
end

local ServerMode = Engine.require(server.Core.ServerMode)
local RunManifest = Engine.require(server.Core.RunManifest)
local RunTeleport = Engine.require(server.Core.RunTeleport)
local RunServer = Engine.require(server.Core.RunServer)
local GameConfig = Engine.require(game:GetService("ReplicatedStorage").Contracts.GameConfig)

---------------------------------------------------------------- deterministic scheduler
local clock = 0
local jobs: { { thread: thread, due: number } } = {}
local function schedule(callback: () -> (), due: number)
	table.insert(jobs, { thread = coroutine.create(callback), due = due })
end
local function sleep(seconds: number)
	coroutine.yield(seconds)
end
local function run(seconds: number)
	local finish = clock + seconds
	while true do
		local first = nil
		for index, job in jobs do
			if job.due <= finish and (not first or job.due < jobs[first].due) then
				first = index
			end
		end
		if not first then
			break
		end
		local job = table.remove(jobs, first)
		clock = math.max(clock, job.due)
		local ok, result = coroutine.resume(job.thread)
		assert(ok, result)
		if coroutine.status(job.thread) ~= "dead" then
			table.insert(jobs, { thread = job.thread, due = clock + (result or 0) })
		end
	end
	clock = finish
end
local function spawnJob(callback: () -> ())
	schedule(callback, clock)
end
local function delayJob(seconds: number, callback: () -> ())
	schedule(callback, clock + seconds)
end
local function reset()
	clock = 0
	table.clear(jobs)
end

local function newSignal()
	local listeners = {}
	return {
		Connect = function(_self, callback)
			table.insert(listeners, callback)
			return {}
		end,
		Fire = function(_self, ...)
			for _, callback in listeners do
				callback(...)
			end
		end,
	}
end

-- A MemoryStore hash map stand-in that stores JSON, like the real one.
local function newStore()
	local store = { data = {}, sets = 0, gets = 0, removes = 0, failSets = 0, failGets = 0 }
	function store:SetAsync(key, value, expiration)
		self.sets += 1
		if self.failSets > 0 then
			self.failSets -= 1
			error("MemoryStore throttled")
		end
		assert(expiration == GameConfig.RunManifestTtlSec, "manifest expiry should come from GameConfig")
		self.data[key] = serde.encode("json", value)
		return true
	end
	function store:GetAsync(key)
		self.gets += 1
		if self.failGets > 0 then
			self.failGets -= 1
			error("MemoryStore unavailable")
		end
		local raw = self.data[key]
		return if raw then serde.decode("json", raw) else nil
	end
	function store:RemoveAsync(key)
		self.removes += 1
		self.data[key] = nil
	end
	return store
end

local nextUserId = 100
local function newPlayer(name: string)
	nextUserId += 1
	return Engine.newPlayer(game, nextUserId, name)
end
local function isPresent(player)
	return player.Parent == Players
end

---------------------------------------------------------------- mode switch
check(
	ServerMode.Detect({ isStudio = false, privateServerId = "", privateServerOwnerId = 0 }) == "Lobby",
	"a public server is a lobby"
)
check(
	ServerMode.Detect({ isStudio = false, privateServerId = "abc", privateServerOwnerId = 0 }) == "Run",
	"a reserved server (private id, no owner) is a run server"
)
check(
	ServerMode.Detect({ isStudio = false, privateServerId = "abc", privateServerOwnerId = 77 }) == "Lobby",
	"a purchased VIP server stays a lobby"
)
check(
	ServerMode.Detect({ isStudio = true, privateServerId = "abc", privateServerOwnerId = 0 }) == "Lobby",
	"Studio is always a lobby with in-server lanes"
)
check(
	ServerMode.TeleportsDepartures({ isStudio = false, privateServerId = "", privateServerOwnerId = 0 }),
	"a published lobby teleports departures"
)
check(
	not ServerMode.TeleportsDepartures({ isStudio = true, privateServerId = "", privateServerOwnerId = 0 }),
	"Studio never teleports departures"
)
check(
	not ServerMode.TeleportsDepartures({ isStudio = false, privateServerId = "abc", privateServerOwnerId = 0 }),
	"a run server does not run departures"
)
check(GameConfig.ReservedRunServers == true, "reserved run servers are switched on for launch")

---------------------------------------------------------------- manifest
local options = {
	difficulty = "Hard",
	classes = { [501] = "Medic", [502] = "Engineer" },
	startingPassengerCars = 1,
	armoredCaboose = true,
}
local manifest = RunManifest.FromCrew("RUN-1", 7, { 501, 502 }, options, 1234)
check(manifest.leaderUserId == 501 and manifest.partyId == 7, "the manifest records the leader and party")
local roundTrip = serde.decode("json", serde.encode("json", manifest))
local valid, problem = RunManifest.Validate(roundTrip, "RUN-1")
check(valid ~= nil, "a manifest survives the JSON round trip: " .. tostring(problem))
local runOptions = RunManifest.ToRunOptions(valid)
check(
	runOptions.difficulty == "Hard"
		and runOptions.classes[501] == "Medic"
		and runOptions.classes[502] == "Engineer"
		and runOptions.startingPassengerCars == 1
		and runOptions.armoredCaboose == true,
	"run options come back from the manifest with classes keyed by user id"
)
check(RunManifest.Allows(valid, 502) and not RunManifest.Allows(valid, 999), "only listed users are allowed")

local function mutated(edit)
	local copy = serde.decode("json", serde.encode("json", manifest))
	edit(copy)
	return copy
end
local rejects = {
	{ "wrong server id", manifest, "RUN-2" },
	{ "not a table", "nope", "RUN-1" },
	{
		"duplicate user",
		mutated(function(m)
			m.userIds = { 501, 501 }
		end),
	},
	{
		"too many users",
		mutated(function(m)
			m.userIds = { 501, 502, 503, 504, 505 }
		end),
	},
	{
		"empty crew",
		mutated(function(m)
			m.userIds = {}
		end),
	},
	{
		"fractional user id",
		mutated(function(m)
			m.userIds = { 501.5 }
			m.leaderUserId = 501.5
		end),
	},
	{
		"leader not first",
		mutated(function(m)
			m.leaderUserId = 502
		end),
	},
	{
		"unknown difficulty",
		mutated(function(m)
			m.difficulty = "Godmode"
		end),
	},
	{
		"class for a stranger",
		mutated(function(m)
			m.classes["999"] = "Medic"
		end),
	},
	{
		"too many starting cars",
		mutated(function(m)
			m.startingPassengerCars = 9
		end),
	},
	{
		"stale version",
		mutated(function(m)
			m.version = 0
		end),
	},
}
for _, case in rejects do
	check(RunManifest.Validate(case[2], case[3] or "RUN-1") == nil, "manifest rejected: " .. case[1])
end

reset()
local store = newStore()
check(RunManifest.Write(store, manifest, sleep), "the manifest writes under the reserved server id")
check(store.data["RUN-1"] ~= nil, "the store key is the reserved server id")
local read = RunManifest.Read(store, "RUN-1", sleep)
check(read and read.leaderUserId == 501, "the run server reads the manifest back")
local missingResult, missingReason
spawnJob(function()
	missingResult, missingReason = RunManifest.Read(store, "RUN-404", sleep)
end)
run(5)
check(
	missingResult == nil and missingReason == "missing" and store.gets == 4,
	"a missing manifest is retried, then reported"
)
store.data["RUN-BAD"] = serde.encode(
	"json",
	mutated(function(m)
		m.id = "RUN-BAD"
		m.classes["999"] = "Medic"
	end)
)
local before = store.gets
check(
	RunManifest.Read(store, "RUN-BAD", sleep) == nil and store.gets == before + 1,
	"a malformed manifest is not retried"
)
store.failSets = 1
local wroteAfterRetry
spawnJob(function()
	wroteAfterRetry = RunManifest.Write(store, RunManifest.FromCrew("RUN-3", 8, { 501 }, options, 0), sleep)
end)
run(2)
check(wroteAfterRetry == true, "a throttled manifest write is retried once")

---------------------------------------------------------------- lobby departure
local function departureHarness(teleportBehaviour)
	reset()
	local h = { store = newStore(), calls = {}, notices = {}, ids = 0 }
	local deps = {
		placeId = 4242,
		store = h.store,
		teleport = function(placeId, players, teleportOptions)
			table.insert(
				h.calls,
				{ placeId = placeId, players = table.clone(players), options = teleportOptions }
			)
			return teleportBehaviour(#h.calls, players, teleportOptions)
		end,
		newOptions = function(reservedServerId, teleportData)
			return { ReservedServerId = reservedServerId, data = teleportData }
		end,
		generateId = function()
			h.ids += 1
			return "GUID-" .. h.ids
		end,
		now = function()
			return clock
		end,
		wait = sleep,
		delay = delayJob,
		notify = function(player, text)
			table.insert(h.notices, { player = player, text = text })
		end,
		kick = function(player, text)
			h.kicked = h.kicked or {}
			table.insert(h.kicked, { player = player, text = text })
		end,
		isPresent = isPresent,
	}
	h.deps = deps
	h.departure = RunTeleport.NewDeparture(deps)
	return h
end

local lead, mate = newPlayer("Lead"), newPlayer("Mate")
local crewOptions = {
	difficulty = "Normal",
	classes = { [lead.UserId] = "Traveler", [mate.UserId] = "Medic" },
	startingPassengerCars = 0,
	armoredCaboose = false,
}

local h = departureHarness(function()
	return { PrivateServerId = "GUID-1" }
end)
local ok, reason
spawnJob(function()
	ok, reason = h.departure:Launch({ lead, mate }, crewOptions, 3)
end)
run(0)
check(ok == true and reason == nil, "a crew departure succeeds")
check(#h.calls == 1 and #h.calls[1].players == 2, "the whole crew goes in one TeleportAsync call")
check(h.calls[1].placeId == 4242, "the crew teleports within this place")
check(
	h.calls[1].options.ReservedServerId == "GUID-1",
	"the teleport routes by ReservedServerId = a fresh GUID"
)
local stored = RunManifest.Validate(serde.decode("json", h.store.data["GUID-1"]), "GUID-1")
check(
	stored and stored.partyId == 3 and stored.userIds[1] == lead.UserId,
	"the manifest is keyed by that GUID"
)
check(
	lead:GetAttribute(RunTeleport.BoardingAttribute) == "GUID-1",
	"boarders are marked while the hop completes"
)

-- A late TeleportInitFailed is retried once with the same destination, then the player is released.
spawnJob(function()
	h.departure:OnInitFailed(mate, "Failure", "network")
end)
run(GameConfig.TeleportRetryDelaySec + 0.1)
check(#h.calls == 2 and h.calls[2].players[1] == mate, "a failed boarder is retried on their own")
check(h.calls[2].options.ReservedServerId == "GUID-1", "the retry goes to the crew's server")
spawnJob(function()
	h.departure:OnInitFailed(mate, "Failure", "network")
end)
run(0)
check(#h.calls == 2, "a boarder is retried only once")
check(mate:GetAttribute(RunTeleport.BoardingAttribute) == nil, "a released boarder is free to board again")
check(
	#h.notices == 1 and h.notices[1].text == RunTeleport.BoardingFailedMessage,
	"a released boarder sees the could-not-finish-boarding message"
)
spawnJob(function()
	h.departure:OnInitFailed(lead, "Unauthorized", "denied")
end)
run(0)
check(
	#h.calls == 2 and lead:GetAttribute(RunTeleport.BoardingAttribute) == nil,
	"a non-retryable failure releases at once"
)

-- Anyone still in the lodge long after the hop began is released.
local stuck = newPlayer("Stuck")
h = departureHarness(function()
	return {}
end)
spawnJob(function()
	h.departure:Launch(
		{ stuck },
		{ difficulty = "Easy", classes = {}, startingPassengerCars = 0, armoredCaboose = false },
		4
	)
end)
run(GameConfig.BoardingTeleportTimeoutSec - 1)
check(
	stuck:GetAttribute(RunTeleport.BoardingAttribute) ~= nil,
	"the boarding mark holds while the hop is under way"
)
run(2)
check(
	stuck:GetAttribute(RunTeleport.BoardingAttribute) == nil and #h.notices == 1,
	"a boarder still here after the timeout is released with a message"
)

-- TeleportAsync itself fails twice: the call reports failure and nothing is left marked.
h = departureHarness(function()
	error("HTTP 500")
end)
spawnJob(function()
	ok, reason = h.departure:Launch({ lead, mate }, crewOptions, 5)
end)
run(GameConfig.TeleportRetryDelaySec + 0.1)
check(
	ok == false and reason == nil,
	"a crew teleport that fails twice reports failure (default boarding message)"
)
check(#h.calls == 2, "the crew teleport is retried exactly once")
check(
	lead:GetAttribute(RunTeleport.BoardingAttribute) == nil
		and mate:GetAttribute(RunTeleport.BoardingAttribute) == nil,
	"a failed departure leaves nobody marked as boarding"
)
check(h.store.data["GUID-1"] == nil and h.store.removes == 1, "a failed departure removes its manifest")
check(not h.departure:IsBoarding(lead), "a failed departure keeps no pending teleports")

-- The manifest cannot be written: nobody is teleported without one.
h = departureHarness(function()
	return {}
end)
h.store.failSets = 5
spawnJob(function()
	ok, reason = h.departure:Launch({ lead }, crewOptions, 6)
end)
run(3)
check(ok == false and #h.calls == 0, "no manifest, no teleport")

---------------------------------------------------------------- run server
local function runServerHarness(serverId: string, manifestValue, readyAt: { [any]: number }?)
	reset()
	local r = {
		store = newStore(),
		started = {},
		added = {},
		sent = {},
		players = {},
		playerAdded = newSignal(),
		playerRemoving = newSignal(),
		startResult = true,
	}
	if manifestValue then
		r.store.data[serverId] = serde.encode("json", manifestValue)
	end
	r.handle = RunServer.Start({
		serverId = serverId,
		store = r.store,
		getPlayers = function()
			return table.clone(r.players)
		end,
		playerAdded = r.playerAdded,
		playerRemoving = r.playerRemoving,
		isPresent = function(player)
			return table.find(r.players, player) ~= nil
		end,
		isReady = function(player)
			return clock >= ((readyAt and readyAt[player]) or 0)
		end,
		startRun = function(crew, startOptions)
			table.insert(r.started, { crew = table.clone(crew), options = startOptions, at = clock })
			return r.startResult, if r.startResult then nil else "boom"
		end,
		addToRun = function(player, classId)
			table.insert(r.added, { player = player, classId = classId })
			return true
		end,
		sendToLobby = function(players, why)
			table.insert(r.sent, { players = table.clone(players), reason = why })
		end,
		now = function()
			return clock
		end,
		wait = sleep,
		spawn = spawnJob,
	})
	function r.arrive(player)
		table.insert(r.players, player)
		r.playerAdded:Fire(player)
	end
	return r
end

local leader, second, stranger = newPlayer("Leader"), newPlayer("Second"), newPlayer("Stranger")
local crewManifest = RunManifest.FromCrew("SRV-1", 9, { leader.UserId, second.UserId }, {
	difficulty = "Hard",
	classes = { [leader.UserId] = "Traveler", [second.UserId] = "Medic" },
	startingPassengerCars = 1,
	armoredCaboose = false,
}, 0)

-- Whole crew present and loaded: the run starts at once, leader first.
local r = runServerHarness("SRV-1", crewManifest)
r.players = { second, leader }
run(0.5)
check(#r.started == 1 and r.started[1].at < 1, "a full, loaded crew starts without waiting out the timer")
check(r.started[1].crew[1] == leader and r.started[1].crew[2] == second, "the crew starts leader first")
check(
	r.started[1].options.difficulty == "Hard" and r.started[1].options.classes[second.UserId] == "Medic",
	"the run uses the manifest's options"
)
check(r.handle:Phase() == "Running", "the run server is running")

-- A stranger who reaches the reserved server goes back to the lobby; a late crew member joins the run.
r.arrive(stranger)
check(
	#r.sent == 1 and r.sent[1].players[1] == stranger and r.sent[1].reason == RunServer.NotOnCrewMessage,
	"a stranger is sent back to the lobby"
)
check(#r.started == 1 and #r.added == 0, "a stranger never joins the run")

r = runServerHarness("SRV-1", crewManifest)
r.arrive(leader)
r.arrive(stranger)
run(1)
check(#r.started == 0, "the run waits for the rest of the crew")
check(#r.sent == 1 and r.sent[1].players[1] == stranger, "a stranger waiting at the depot is turned away")
run(GameConfig.RunServerWaitSec)
check(#r.started == 1 and #r.started[1].crew == 1, "after the wait, the run starts with whoever arrived")
r.arrive(second)
check(
	#r.added == 1 and r.added[1].player == second and r.added[1].classId == "Medic",
	"a crew member who arrives after departure joins the run with their class"
)

-- Profiles still loading hold the start until they are ready.
r = runServerHarness("SRV-1", crewManifest, { [second] = 6 })
r.players = { leader, second }
run(4)
check(#r.started == 0, "the run waits while a crew member's save loads")
run(3)
check(
	#r.started == 1 and r.started[1].at >= 6 and r.started[1].at < 7,
	"the run starts once every save has loaded"
)

-- No manifest (expired, or never written): everyone goes back to the lobby.
r = runServerHarness("SRV-404", nil)
r.players = { leader, stranger }
run(5)
check(r.handle:Phase() == "NoManifest", "a missing manifest is detected")
check(
	#r.sent == 1 and #r.sent[1].players == 2 and r.sent[1].reason == RunServer.NoManifestMessage,
	"a missing manifest sends everyone back to the lobby"
)
check(#r.started == 0, "no run starts without a manifest")
r.arrive(second)
check(#r.sent == 2 and r.sent[2].players[1] == second, "later arrivals at a manifest-less server go back too")

-- A manifest for another server id is treated as missing.
r = runServerHarness("SRV-2", nil)
r.store.data["SRV-2"] = serde.encode("json", crewManifest)
r.players = { leader }
run(5)
check(
	r.handle:Phase() == "NoManifest" and #r.started == 0,
	"a manifest written for another server is refused"
)

-- RunManager refuses to start: the crew goes back rather than idling in an empty world.
r = runServerHarness("SRV-1", crewManifest)
r.startResult = false
r.players = { leader, second }
run(1)
check(r.handle:Phase() == "Failed", "a failed start is detected")
check(
	#r.sent == 1 and #r.sent[1].players == 2 and r.sent[1].reason == RunServer.DepartFailedMessage,
	"a failed start sends the crew back to the lobby"
)

---------------------------------------------------------------- return to a public lobby
reset()
local returned = {}
local saveDone = {}
local queue = RunServer.NewReturnQueue({
	saveFirst = function(player, receiptId)
		sleep(if player == second then 3 else 0.1)
		saveDone[player] = receiptId
	end,
	reportFor = function(player)
		return { kind = "RunResult", result = { distanceKm = 12, owner = player.UserId } }
	end,
	send = function(players, data)
		table.insert(returned, { players = table.clone(players), data = data, at = clock })
	end,
	isPresent = isPresent,
	wait = sleep,
	spawn = spawnJob,
	gatherSeconds = 0.5,
})
queue(leader, "receipt-a")
queue(second, "receipt-b")
queue(leader, "receipt-a")
run(1)
check(#returned == 0, "the crew does not leave before every settlement has saved")
run(3)
check(#returned == 1 and #returned[1].players == 2, "the crew returns together in one teleport")
check(
	saveDone[leader] == "receipt-a" and saveDone[second] == "receipt-b",
	"each player's settlement saved first"
)
check(returned[1].at >= 3, "the teleport waited for the slowest save")
local reports = returned[1].data.runReports
check(
	reports[tostring(leader.UserId)].result.owner == leader.UserId
		and reports[tostring(second.UserId)].result.owner == second.UserId,
	"each player's run report rides along for the lodge to reopen"
)

local function returnHarness(behaviour)
	reset()
	local t = { calls = {}, kicked = {} }
	t.back = RunTeleport.NewReturn({
		placeId = 4242,
		teleport = function(placeId, players, teleportOptions)
			table.insert(
				t.calls,
				{ placeId = placeId, players = table.clone(players), options = teleportOptions }
			)
			return behaviour(#t.calls)
		end,
		newOptions = function(reservedServerId, teleportData)
			return { ReservedServerId = reservedServerId, data = teleportData }
		end,
		generateId = function()
			return "unused"
		end,
		now = function()
			return clock
		end,
		wait = sleep,
		delay = delayJob,
		notify = function() end,
		kick = function(player, text)
			table.insert(t.kicked, { player = player, text = text })
		end,
		isPresent = isPresent,
	})
	return t
end

local t = returnHarness(function()
	return {}
end)
local sent
spawnJob(function()
	sent = t.back:Send({ leader, second }, { runReports = {} })
end)
run(0)
check(sent == true and #t.calls == 1 and #t.calls[1].players == 2, "the return is one group teleport")
check(t.calls[1].options.ReservedServerId == nil, "the return sets no routing field (public lobby)")
check(t.calls[1].options.data.runReports ~= nil, "the return carries the run reports")
spawnJob(function()
	t.back:OnInitFailed(second, "GameFull", "full")
end)
run(GameConfig.TeleportRetryDelaySec + 0.1)
check(#t.calls == 2 and t.calls[2].players[1] == second, "a failed return is retried once")
spawnJob(function()
	t.back:OnInitFailed(second, "GameFull", "full")
end)
run(0)
check(
	#t.kicked == 1 and t.kicked[1].player == second and t.kicked[1].text == RunTeleport.ReturnFailedMessage,
	"a player who still cannot leave is kicked with a saved-progress note, not stranded"
)

t = returnHarness(function()
	error("teleport service down")
end)
spawnJob(function()
	sent = t.back:Send({ leader }, nil)
end)
run(GameConfig.TeleportRetryDelaySec + 0.1)
check(
	sent == false and #t.calls == 2 and #t.kicked == 1,
	"a return that fails twice kicks rather than strands"
)

print(string.format("\nExpressReservedServers: %d checks passed", passed))
