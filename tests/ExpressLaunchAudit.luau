--!strict
-- Deterministic launch audit of the server journey from the lodge through the Frozen Drawbridge.
-- The mock supplies time, profiles, and Roblox primitives. The production handlers decide outcomes.
--   lune run tests/ExpressLaunchAudit
-- Lune supplies these modules at runtime and the Roblox sourcemap cannot resolve their paths.
local requireLune: (string) -> any = require
local roblox = requireLune("@lune/roblox")
local Engine: any = require("./support/ExpressEngine")

local ROOT = string.gsub(requireLune("@lune/process").cwd, "/$", "")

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
		local first: number? = nil
		local earliest = math.huge
		for index, job in jobs do
			if job.due <= Engine.clock and job.due < earliest then
				first = index
				earliest = job.due
			end
		end
		if not first then
			return
		end
		local job = assert(table.remove(jobs, first), "the next scheduled job exists")
		local ok, result = coroutine.resume(job.thread)
		assert(ok, result)
		if coroutine.status(job.thread) ~= "dead" then
			assert(type(result) == "number" and result > 0, "lodge tasks must yield a duration")
			table.insert(jobs, { thread = job.thread, due = Engine.clock + result })
		end
	end
end

local originalEnv = Engine.makeEnv
function Engine.makeEnv(scriptInstance)
	local environment = originalEnv(scriptInstance)
	environment.task = taskMock
	environment.Random = {
		new = function(seed)
			return Engine.Random.new(seed or 15017)
		end,
	}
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
local function step(seconds: number)
	local count = math.max(1, math.ceil(seconds * 30))
	for _ = 1, count do
		Engine.clock += 1 / 30
		runDueJobs()
		RunService.Heartbeat:Fire(1 / 30)
		Engine.stepPhysics(1 / 30)
	end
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
local returnToLobby = PartyService.Start(lobby, function(player): any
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
local function own(player): any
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

local failures = {}
local function expect(condition, message)
	if condition then
		check(true, message)
	else
		table.insert(failures, message)
		print("FAIL " .. message)
	end
end

local function fire(remote, player, payload)
	remotes[remote].OnServerEvent:Fire(player, payload)
	runDueJobs()
end

local function finished(run, player)
	local count = 0
	for _, entry in Settlement.finishes do
		if entry.runId == run.id and entry.player == player then
			count += 1
		end
	end
	return count
end

local CFrame = roblox.CFrame
local Drag = Engine.require(server.Gameplay.ItemDragService)
local Items = Engine.require(server.Gameplay.ItemFactory)
local function itemAt(run, id, position)
	return assert(Items.Spawn(run, id, CFrame.new(position)))
end

local function findItem(run, id)
	for _, item in run.itemsFolder:GetChildren() do
		if item:GetAttribute("ItemId") == id then
			return item
		end
	end
	return nil
end

local function cargoPile(run, player)
	for _, instance in run.folder:GetDescendants() do
		if instance:GetAttribute("OwnerUserId") == player.UserId then
			return instance
		end
	end
	return nil
end

local function exit(player)
	send(player, { action = "LeaveRun" })
end

local function create(player, size)
	send(player, { action = "Create", size = size, difficulty = "Normal", friendsOnly = false })
	return assert(own(player)).id
end

local function board(player, id)
	send(player, { action = "Join", id = id })
end

local function depart(player)
	send(player, { action = "Depart" })
	step(GameConfig.ArrivalSeconds + 1)
end

local baseHeartbeats = #RunService.Heartbeat._connections
local solo = join(201, "Solo")
local extra = join(205, "WaitList")
placeAt(solo, lobby.Pads[1].center)
step(0.6)
check(own(solo).padId == 1, "the solo player boards from a physical pad")
step(GameConfig.PadOpenSeatSeconds + GameConfig.ArrivalSeconds + 1)
local soloRun = assert(RunManager.GetRunForPlayer(solo))
check(
	own(solo) == nil and soloRun.folder:GetAttribute("StarterStep") == "Load",
	"departure opens the starter guide on Load"
)

local gift = assert(findItem(soloRun, "Present"))
placeAt(solo, gift.Position)
fire("DragAction", solo, { action = "Grab", target = gift })
local soloCaboose = soloRun.train:GetCars()[2]
gift.Position = soloCaboose.PrimaryPart.Position + Vector3.new(0, 1.5, 0)
placeAt(solo, soloCaboose.PrimaryPart.Position)
fire("DragAction", solo, { action = "Drop" })
check(
	soloRun.presents:CountAboard() >= 1 and soloRun.folder:GetAttribute("StarterStep") == "Fuel",
	"loading a present onto the sleigh advances guide to Fuel"
)
check(findItem(soloRun, ExpressConfig.StarterGuide.FuelItem) == nil, "no free coal waits at the depot")
local coalStand = soloRun.folder.ShopShelves.ShopShelf_Depot.Display_Coal
local bucksBeforeCoal = soloRun.jingleBucks
coalStand.BuyPrompt.Triggered:Fire(solo)
check(
	soloRun.jingleBucks == bucksBeforeCoal - ExpressConfig.Depot.CoalPrice,
	"the crew buys its first coal at the depot Coal Bin"
)
local coal = assert(findItem(soloRun, ExpressConfig.StarterGuide.FuelItem))
placeAt(solo, coal.Position)
fire("DragAction", solo, { action = "Grab", target = coal })
check(
	Drag.GetHeld(solo) == coal and solo:GetAttribute("CarrySpeedFactor") < 1,
	"coal pickup applies cargo weight"
)
local furnace = assert(soloRun.train:GetFurnaceMouth())
soloRun.train.fuel = 1
coal.Position = furnace.Position
placeAt(solo, furnace.Position)
fire("DragAction", solo, { action = "Drop" })
check(
	coal.Parent == nil and soloRun.train.fuel > 1 and soloRun.folder:GetAttribute("StarterStep") == "Drive",
	"coal dropped at the furnace adds fuel and advances the guide"
)

local mountedAt = rootOf(solo).Position
local malformedDrop = itemAt(soloRun, "Coal", mountedAt + Vector3.new(0, 0, 6))
placeAt(solo, malformedDrop.Position)
check(Drag.Grab(solo, malformedDrop), "a second coal pile can be carried")
Drag.Drop(solo, Vector3.new(math.huge, 0, 0))
local releasedVelocity = malformedDrop.AssemblyLinearVelocity
expect(math.abs(releasedVelocity.X) < math.huge, "a non-finite throw falls back to a normal drop")

CrewService.Down(soloRun, solo)
local downedHumanoid = solo.Character:FindFirstChildOfClass("Humanoid")
local oldLoad = solo.LoadCharacterAsync
-- One platform load is delayed. The departing character must be safe during the handoff.
Engine.method("LoadCharacterAsync", function(player)
	taskMock.wait(0.5)
	oldLoad(player)
end, "Player")
exit(solo)
expect(
	not downedHumanoid.PlatformStand and not solo:GetAttribute("Downed"),
	"leaving while downed releases movement before the new lobby character loads"
)
step(0.75)
Engine.method("LoadCharacterAsync", oldLoad, "Player")
check(
	soloRun.ended and RunManager.GetRun(soloRun.id) == nil,
	"abandoning the solo run frees the lane immediately"
)

local leader = join(202, "Leader")
local leaving = join(203, "Leaving")
local late = join(204, "Late")
local fourth = join(206, "Fourth")
local fifth = join(207, "Fifth")
local padCenter = lobby.Pads[2].center
placeAt(leader, padCenter)
placeAt(leaving, padCenter)
step(0.6)
local partyId = assert(own(leader)).id
check(own(leaving).id == partyId, "two players share a pad countdown")
step(2)
quit(leaving)
check(
	own(leader).size == 4 and own(leader).id == partyId,
	"a disconnect during countdown preserves the remaining pad crew"
)
board(late, partyId)
placeAt(fourth, padCenter)
step(0.6)
board(fifth, partyId)
board(extra, partyId)
check(own(extra) == nil and latest(extra, "Message") ~= nil, "a late fifth rider receives a full-crew notice")
step(GameConfig.PadOpenSeatSeconds + GameConfig.ArrivalSeconds + 1)
local coop = assert(RunManager.GetRunForPlayer(leader))
check(
	RunManager.GetRunForPlayer(late) == coop
		and RunManager.GetRunForPlayer(fourth) == coop
		and RunManager.GetRunForPlayer(fifth) == coop,
	"the full mixed pad and menu crew boards the same run"
)
check(
	coop.laneIndex == soloRun.laneIndex and #RunService.Heartbeat._connections == baseHeartbeats + 1,
	"the next run reuses the lane and registers one run heartbeat"
)

-- A valid burst can exceed the rate limiter on a phone. Confirm that the player sees why the last tap did nothing.
for _ = 1, 12 do
	fire("PartyAction", extra, { action = "Sync" })
end
local queueNotice = latest(extra, "Message")
expect(queueNotice and string.find(queueNotice.text, "slow", 1, true), "boarding reports rate-limited input")

-- Finite in-range numeric throttle is a supported control form.
placeAt(leader, coop.train:GetSpawnCFrames()[1].Position)
fire("TrainControl", leader, { action = "Throttle", value = 0 })
for _, value in { math.huge, 0 / 0, -2, 2 } do
	fire("TrainControl", leader, { action = "Throttle", value = value })
	expect(
		coop.train.throttle == "STOP",
		"a non-finite or out-of-range throttle leaves the current gear unchanged"
	)
end
fire("TrainControl", leader, { action = "Throttle", value = "STOP" })
for _ = 1, 8 do
	fire("TrainControl", leader, { action = "Headlight", value = true })
end
local controlsNotice = false
for _, event in Engine.fired.ExpressFx or {} do
	if
		event.player == leader
		and event.payload.kind == "Toast"
		and string.find(event.payload.text, "slow", 1, true)
	then
		controlsNotice = true
	end
end
expect(controlsNotice, "the sleigh controls explain when repeated presses are rate limited")

local activeDrag = itemAt(coop, "Coal", rootOf(late).Position + Vector3.new(0, 0, 2))
check(Drag.Grab(late, activeDrag), "the late boarder can handle cargo")
for _ = 1, ExpressConfig.Drag.ActionsPerSecond + 2 do
	fire("DragAction", late, { action = "Unstore" })
end
local feedback = false
for _, event in Engine.fired.ExpressFx or {} do
	if
		event.player == late
		and event.payload.kind == "Toast"
		and string.find(event.payload.text, "slow", 1, true)
	then
		feedback = true
	end
end
expect(feedback, "drag actions give feedback when a burst is rate limited")
fire("DragAction", late, { action = "Drop" })
expect(Drag.GetHeld(late) == nil, "a rate-limited rider can still release cargo")

local itemPosition = rootOf(fourth).Position + Vector3.new(0, 0, 2)
local packed = itemAt(coop, "Coal", itemPosition)
check(
	Drag.Store(fourth, packed) and fourth:GetAttribute("SackCount") == 1,
	"a co-op rider packs coal in a sack"
)
local held = itemAt(coop, "Coal", itemPosition)
check(Drag.Grab(fourth, held), "the same rider drags a second piece")
quit(fourth)
check(
	Drag.GetHeld(fourth) == nil
		and held:GetAttribute("HeldBy") == 0
		and held:FindFirstChild("DragAlign") == nil,
	"disconnect releases the shared world item and its drag constraints"
)
expect(
	cargoPile(coop, fourth) ~= nil,
	"disconnect drops the packed sack where the remaining crew can recover it"
)

local function park(run, z)
	run.train.z = z
	run.train.speed = 0
	run.train:SetThrottle("STOP", nil)
	run.train:_layout(true)
	run.world:Step()
end

local function exerciseCargoAndRevives(run: any, rescuer, wearer, other)
	local carPosition = run.train:GetSpawnCFrames()[1].Position
	placeAt(wearer, carPosition)
	check(Drag.Store(wearer, itemAt(run, "Coal", carPosition)), "the second crew member packs cargo aboard")
	CrewService.Eliminate(run, wearer, "fell aboard")
	local aboardPile = assert(cargoPile(run, wearer))
	check(aboardPile:GetAttribute("OnCar"), "death aboard makes a sack pile that rides with the car")
	local loadCharacter = wearer.LoadCharacterAsync
	Engine.method("LoadCharacterAsync", function()
		error("synthetic transient character load failure")
	end, "Player")
	check(
		CrewService.RespawnPlayer(run, wearer, CFrame.new(carPosition)),
		"the eliminated rider requests respawn"
	)
	runDueJobs()
	local loadWarning = table.remove(Engine.warnings)
	check(
		loadWarning and string.find(loadWarning, "synthetic transient", 1, true),
		"the failed respawn is logged"
	)
	expect(
		run.players[wearer].state == "Eliminated",
		"a failed character load leaves an eliminated rider eligible for retry"
	)
	Engine.method("LoadCharacterAsync", loadCharacter, "Player")
	check(
		CrewService.RespawnPlayer(run, wearer, CFrame.new(carPosition)),
		"the eliminated rider can retry respawn"
	)
	runDueJobs()
	check(
		run.players[wearer].state == "Up"
			and not rootOf(wearer).Anchored
			and not wearer:GetAttribute("Downed"),
		"respawning clears downed, spectator and anchored state"
	)
	local ground = carPosition + Vector3.new(20, 0, 15)
	placeAt(wearer, ground)
	check(
		Drag.Store(wearer, itemAt(run, "Coal", ground)),
		"the respawned crew member packs cargo off the train"
	)
	CrewService.Eliminate(run, wearer, "fell in the snow")
	local total = 0
	for _, item in run.itemsFolder:GetChildren() do
		if item:GetAttribute("DroppedBy") == wearer.UserId then
			placeAt(rescuer, item.Position)
			if Drag.Store(rescuer, item) then
				total += 1
			end
		end
	end
	check(total == 2, "a teammate recovers both the on-train and off-train sack drops")
	check(
		CrewService.RespawnPlayer(run, wearer, CFrame.new(carPosition)),
		"an off-train death also allows respawn"
	)
	runDueJobs()
	placeAt(rescuer, carPosition)
	placeAt(other, carPosition)
	placeAt(wearer, carPosition)
	CrewService.Down(run, wearer)
	local prompt = assert(rootOf(wearer):FindFirstChild("ExpressRevivePrompt"))
	prompt.Triggered:Fire(other)
	quit(other)
	check(
		run.players[wearer].state == "Downed" and run.players[other] == nil,
		"disconnecting mid-revive leaves a valid revive for the remaining teammate"
	)
	local revives = run.players[rescuer].revives
	for _ = 1, 5 do
		prompt.Triggered:Fire(rescuer)
	end
	check(
		run.players[wearer].state == "Up" and run.players[rescuer].revives == revives + 1,
		"the teammate completes one revive and duplicate triggers award no more"
	)
end

local function exercisePresents(run: any, courier, helper)
	local house = run.houses:GetHouses()[1]
	park(run, house.origin.Position.Z + 10)
	check(house.model ~= nil, "a delivery house streams in near the crew")
	house.wants = math.max(house.wants, 2)
	local wrapped = itemAt(run, "GiftCrate", run.train:GetSpawnCFrames()[1].Position + Vector3.new(10, 0, 0))
	placeAt(courier, wrapped.Position)
	local unwrap = assert(wrapped:FindFirstChild("UnwrapPrompt"))
	local inventory = #run.itemsFolder:GetChildren()
		+ #courier:FindFirstChildOfClass("Backpack"):GetChildren()
	unwrap.Triggered:Fire(courier)
	unwrap.Triggered:Fire(helper)
	step(ExpressConfig.Presents.Unwrap.RevealDelay + 0.05)
	check(
		wrapped.Parent == nil
			and #run.itemsFolder:GetChildren()
					+ #courier:FindFirstChildOfClass("Backpack"):GetChildren()
				== inventory,
		"one wrapped present produces one prize even with two prompt attempts"
	)

	local treePosition = house.treeBase + Vector3.new(0, 1, 0)
	local giftAtTree = itemAt(run, "Present", treePosition)
	placeAt(courier, treePosition)
	check(
		Drag.Grab(courier, giftAtTree) and Drag.Drop(courier),
		"a player carries and leaves a gift under the tree"
	)
	local chimneyPosition = house.chimneyTop + Vector3.new(0, 2, 0)
	local giftAtChimney = itemAt(run, "GiftCrate", chimneyPosition)
	placeAt(helper, chimneyPosition)
	check(
		Drag.Grab(helper, giftAtChimney) and Drag.Drop(helper),
		"a teammate drops a present at the chimney mouth"
	)
	local previousDeliveries = run.presentsDelivered
	step(0.07)
	check(
		giftAtTree.Parent == nil
			and giftAtChimney.Parent == nil
			and run.presentsDelivered == previousDeliveries + 2,
		"the tree and chimney each deliver once"
	)
end

local function exerciseStation(run: any, player, helper, disconnected)
	local station = run.route.stations[1]
	park(run, station.z + 10)
	run.safeZones:Step(0.25)
	check(run.safeZones:GetDockedStation() ~= nil, "the crew docks at a real Safe Stop")
	local shelf = assert(run.shopShelves.folder:FindFirstChild("ShopShelf_1"))
	local display = shelf.Display_LightningRod
	placeAt(player, display.Position)
	RunUtil.AddBucks(run, 5000)
	local before = run.jingleBucks
	display.BuyPrompt.Triggered:Fire(disconnected)
	check(run.jingleBucks == before, "a disconnected rider's pending shelf prompt leaves the wallet intact")
	display.BuyPrompt.Triggered:Fire(player)
	check(run.jingleBucks < before, "the Outfitter sells gear from its shelf")
	local rod = assert(findItem(run, "LightningRod"))
	placeAt(player, rod.Position)
	check(Drag.Grab(player, rod) and Drag.Drop(player), "the purchased gear can be hauled out")
	local sellRegion = assert(run.safeZones:GetDockedStation().sellRegion, "the Safe Stop has a sell counter")
	local tradeGood = itemAt(run, "GoldIngot", sellRegion.Position + Vector3.new(0, 0, 8))
	placeAt(helper, tradeGood.Position)
	check(Drag.Grab(helper, tradeGood), "a rider drags a trade good to the sell counter")
	tradeGood.Position = sellRegion.Position
	Drag.Drop(helper)
	local preSellBucks = run.jingleBucks
	run.safeZones:Step(0.25)
	run.safeZones:Step(0.25)
	check(
		tradeGood.Parent == nil
			and run.jingleBucks == preSellBucks + RunUtil.Payout(run, ExpressConfig.Items.GoldIngot.Sell),
		"the sell counter consumes a dropped trade good and awards its price once"
	)
	local boardPart = shelf.SheriffBoard
	placeAt(helper, boardPart.Position)
	itemAt(run, "OutlawBadge", boardPart.Position)
	local beforeBounty = run.ornaments
	boardPart.TurnInPrompt.Triggered:Fire(helper)
	boardPart.TurnInPrompt.Triggered:Fire(player)
	check(
		run.ornaments == beforeBounty + RunUtil.Payout(run, 5),
		"the Sheriff Board consumes each badge for one payout"
	)
	local handId = station.hires[1]
	assert(handId, "station advertises a hire")
	check(
		run.hands:Hire(player, handId, ExpressConfig.Hands[handId].Cost) and run.hands:IsHired(handId),
		"a station hire boards and charges the crew"
	)
	local job = assert(run.sideQuests:_make("Courier", station.z + 1, Engine.Random.new(7)))
	check(run.sideQuests:Accept(player, job), "a crew member accepts a courier job")
	expect(
		not run.sideQuests:Accept(helper, job),
		"overlapping crew attempts can accept a given side quest only once"
	)
	local deliveryStation = run.route.stations[job.station]
	job.item.Position = Vector3.new(run.laneX + 17, 5, deliveryStation.z + 25)
	park(run, deliveryStation.z + 10)
	run.safeZones:Step(0.25)
	check(job.state == "Done", "delivering the quest cargo at the next station completes the side quest")
	expect(#run.sideQuests:GetActive() == 0, "a finished courier job frees its active quest slot")
end

local function exerciseQuarantine(run: any, rider, isolator)
	local trainZ = 9000
	park(run, trainZ)
	if run.dayNight:IsNight() then
		run.dayNight:Advance()
	end
	check(
		run.extraCars:Attach("MimicQuarantineCar", { charge = false, player = rider }),
		"the crew couples a quarantine car"
	)
	local position = Vector3.new(run.laneX + 14, 0, trainZ - 20)
	local function passenger(isMimic)
		local record = run.passengers:_spawnPassenger(
			run.passengers.Archetypes[1],
			isMimic,
			CFrame.new(position),
			nil,
			Engine.Random.new(11)
		)
		placeAt(isolator, record.root.Position)
		fire("RescueAction", isolator, { action = "BoardPassenger", npc = record.npc })
		check(record.state == "Aboard", "the stopped train boards a stranded passenger")
		return record
	end
	local kid = passenger(false)
	local mimic = passenger(true)
	placeAt(isolator, mimic.root.Position)
	local prompt = assert(mimic.root:FindFirstChild("QuarantinePrompt"))
	prompt.Triggered:Fire(isolator)
	local cage = mimic.car
	check(cage:GetAttribute("QuarantineLocked"), "isolating a passenger locks the quarantine cage")
	quit(isolator)
	local exposed = run.mimicsExposed
	run.dayNight:Advance()
	runDueJobs()
	check(
		mimic.state == "Mutated"
			and cage:GetAttribute("QuarantineLocked")
			and run.mimicsExposed == exposed + 1,
		"the cage reveals and contains the Mimic at nightfall after its operator disconnects"
	)
	check(kid.state == "Aboard", "the Mimic test keeps the real passenger aboard")
end

local function exerciseHazardsAndMount(run: any, rider)
	park(run, 15800)
	local loco = run.train:GetLocomotive().PrimaryPart
	local wire = itemAt(run, "BarbedWire", loco.Position + Vector3.new(0, 2, 0))
	local rod = itemAt(run, "LightningRod", loco.Position + Vector3.new(2, 2, 0))
	placeAt(rider, wire.Position)
	check(
		Drag.Weld(rider, wire) and run.barricades:Count() >= 1,
		"barbed wire welds to a car and registers as a barricade"
	)
	placeAt(rider, rod.Position)
	check(Drag.Weld(rider, rod), "a lightning rod can be welded onto the sleigh")
	run.lightning:SetForceActive(true)
	check(
		run.lightning:TriggerStrike(rod.Position + Vector3.new(0, 0, 4)) == "Diverted",
		"lightning diverts to the welded rod"
	)
	run.lightning:SetForceActive(false)

	run.derailments:Step()
	local wreck = assert(run.derailments.folder:GetChildren()[1], "route approach spawns a wreck")
	local chest = wreck.SalvageChest
	placeAt(rider, chest.Position)
	chest.SalvagePrompt.Triggered:Fire(rider)
	check(
		wreck:GetAttribute("Salvaged") and not run.derailments:SalvageChest(wreck, rider),
		"a derailment chest awards salvage once"
	)

	local reindeer = run.reindeer:SpawnAt(CFrame.new(loco.Position + Vector3.new(32, 0, 0)))
	placeAt(rider, reindeer.PrimaryPart.Position)
	reindeer.PrimaryPart.TetherPrompt.Triggered:Fire(rider)
	check(reindeer:GetAttribute("Tethered"), "a rider can tether reindeer to the sleigh")
	local seat = reindeer.MountSeat
	reindeer.PrimaryPart.MountPrompt.Triggered:Fire(rider)
	run.reindeer:Step(0)
	check(
		rider:GetAttribute("MountedReindeer") and not reindeer:GetAttribute("Tethered"),
		"mounting releases the tether"
	)
	seat.Occupant = nil
	run.reindeer:Step(0)
	check(not rider:GetAttribute("MountedReindeer"), "dismounting clears mounted state")
end

Engine.method("Sit", function(seat, humanoid)
	seat.Occupant = humanoid
end, "VehicleSeat")
Engine.method("GetPlayerFromCharacter", function(players, character)
	for _, player in players:GetPlayers() do
		if player.Character == character then
			return player
		end
	end
	return nil
end, "Players")

exerciseCargoAndRevives(coop, leader, late, fifth)
exercisePresents(coop, leader, late)
exerciseStation(coop, leader, late, fourth)
exerciseQuarantine(coop, leader, late)
exerciseHazardsAndMount(coop, leader)
local returningRider = join(late.UserId, "ReturningRider")
check(
	RunManager.AddPlayerToRun(coop.id, returningRider, "Traveler"),
	"the gameplay late-join API reconnects a rider to the live crew"
)
runDueJobs()
check(
	coop.players[returningRider].state == "Up" and not rootOf(returningRider).Anchored,
	"the reconnected rider spawns ready to move"
)

-- The live run is evaluated at the actual duration and with the train trying to cross a closed bridge.
local siege = coop.siege
expect(siege.duration == 240, "the live finale requires four minutes of hold time")
for id in coop.train.blockers do
	if string.find(id, "Boss_", 1, true) then
		coop.train:SetBlocker(id, nil)
	end
end
coop.train.z = siege.gateZ - 55
coop.train.speed = 16
coop.train:SetThrottle("FULL", nil)
coop.train.fuel = 100
for _ = 1, 300 do
	coop.train:Step(1 / 30)
end
expect(
	coop.train:FrontZ() < siege.gateZ,
	"a closed Frozen Drawbridge stops the locomotive before the crossing"
)

local crank = siege.model.GateCrank
placeAt(leader, crank.Position)
crank.CrankPrompt.Triggered:Fire(leader)
check(siege.active and siege.wave == 1, "the crank starts the real siege and first wave")
placeAt(leader, crank.Position + Vector3.new(200, 0, 0))
siege:Step(5)
check(siege.paused and siege.elapsed == 0, "the hold clock pauses while nobody guards the drawbridge")
placeAt(returningRider, crank.Position)
local reward = coop.ornaments
for _ = 1, 239 do
	siege:Step(1)
	coop.enemies:ClearNonBosses()
end
check(
	not siege:IsOpened() and siege.supplyDropped and siege.wave > 1,
	"waves and supplies arrive before the bridge opens"
)
siege:Step(1)
siege:Step(1)
check(
	siege:IsOpened() and coop.ornaments == reward + 25 and coop.train.blockers.FrozenDrawbridge == nil,
	"four minutes opens the bridge, clears the blocker, and awards the bonus once"
)
coop.bossesDefeated.Krampus = true -- stage the already-completed boss leg
coop.train:SetThrottle("FULL", nil)
for _ = 1, 400 do
	coop.train:Step(1 / 30)
end
check(coop.train:FrontZ() > siege.gateZ, "the sleigh crosses under power once the gate opens")
park(coop, ExpressConfig.Track.FinishZ + 10)
coop.safeZones:Step(0.25)
step(GameConfig.RunEndSettleSeconds + 2.5)
check(coop.ended and coop.victory, "docking at the Sanctuary after the siege wins")
check(
	finished(coop, leader) == 1 and finished(coop, returningRider) == 1 and finished(coop, fourth) == 0,
	"victory settles each remaining rider once"
)
step(6)
check(
	RunManager.GetRun(coop.id) == nil and #RunService.Heartbeat._connections == baseHeartbeats,
	"back-to-back runs release their folder and heartbeat connections"
)
local menuId = create(solo, 2)
send(solo, { action = "Depart" })
check(
	latest(solo, "Message").text == "Fill every crew seat before departing.",
	"a menu crew departs only with every seat filled"
)
board(extra, menuId)
send(solo, { action = "Depart" })
check(own(solo).phase == "Arrival", "the full menu crew sees the sleigh arrival before departure")
quit(extra)
step(GameConfig.ArrivalSeconds + 0.4)
check(
	own(solo).phase == "Lobby" and not RunManager.GetRunForPlayer(solo),
	"a disconnect during menu arrival reopens boarding for the remaining player"
)
extra = join(extra.UserId, "ReturningMenuRider")
board(extra, menuId)
depart(solo)
local duo = assert(RunManager.GetRunForPlayer(solo))
check(RunManager.GetRunForPlayer(extra) == duo, "a two-player menu crew boards after the previous victory")
park(duo, duo.siege.gateZ - 35)
local losingCrank = duo.siege.model.GateCrank
placeAt(solo, losingCrank.Position)
placeAt(extra, losingCrank.Position)
losingCrank.CrankPrompt.Triggered:Fire(solo)
check(duo.siege.active, "a later two-player crew reaches the siege")
CrewService.Down(duo, solo)
CrewService.Down(duo, extra)
step(
	ExpressConfig.Combat.ReviveWindow
		+ ExpressConfig.Combat.DefeatGrace
		+ GameConfig.RunEndSettleSeconds
		+ 1.5
)
check(
	duo.ended and not duo.victory and not duo.siege:IsOpened(),
	"losing the whole crew during siege settles defeat"
)
check(
	finished(duo, solo) == 1 and finished(duo, extra) == 1 and not solo:GetAttribute("Downed"),
	"defeat settles both teammates once and resets their lobby state"
)
step(6)
check(
	#RunService.Heartbeat._connections == baseHeartbeats
		and #RunUtil.AllRuns() == 0
		and #solo.CharacterAdded._connections == 1
		and #extra.CharacterAdded._connections == 1
		and #game:GetService("Workspace").ExpressRuns:GetChildren() == 0,
	"victory and defeat reclaim all run worlds, heartbeats and player-spawn listeners"
)
local function exerciseReceipts()
	local marketplace = Engine.Mock.new("MarketplaceService", "MarketplaceService")
	marketplace.PromptProductPurchaseFinished = Engine.Signal.new("PromptProductPurchaseFinished")
	marketplace.PromptGamePassPurchaseFinished = Engine.Signal.new("PromptGamePassPurchaseFinished")
	game.__services.MarketplaceService = marketplace
	game.__services.PolicyService = Engine.Mock.new("PolicyService", "PolicyService")
	Engine.method("GetPlayerByUserId", function(players, id)
		for _, player in players:GetPlayers() do
			if player.UserId == id then
				return player
			end
		end
		return nil
	end, "Players")
	local previousRequire = Engine.require
	local config = table.clone(previousRequire(RS.Contracts.MonetizationConfig))
	config.DevProducts = table.clone(config.DevProducts)
	config.DevProducts.Revive = { Id = 2017, Revives = 1 }
	local active = {}
	local durable = { ProcessedReceipts = {}, ReviveTokens = 0 }
	local commits = 0
	local function newProfile()
		return {
			ProcessedReceipts = table.clone(durable.ProcessedReceipts),
			ReviveTokens = durable.ReviveTokens,
			Ornaments = 0,
			DonatedRobux = 0,
			ExtraCarCredits = 0,
		}
	end
	local adapter = {
		Saved = Engine.Signal.new("DataService.Saved"),
		BecameWritable = Engine.Signal.new("DataService.BecameWritable"),
		Get = function(player)
			return active[player]
		end,
		Edit = function(player, change)
			local profile = active[player]
			return profile ~= nil and change(profile)
		end,
		HasSaved = function(_, predicate)
			return predicate(durable)
		end,
		SaveUntil = function(player, predicate)
			taskMock.wait(0.3)
			local profile = active[player]
			if player.Parent ~= Players or not profile then
				return false
			end
			if not predicate(durable) then
				durable = {
					ProcessedReceipts = table.clone(profile.ProcessedReceipts),
					ReviveTokens = profile.ReviveTokens,
				}
				commits += 1
			end
			return predicate(durable)
		end,
	}
	function Engine.require(module)
		if module == server.Core.DataService then
			return adapter
		elseif module == RS.Contracts.MonetizationConfig then
			return config
		end
		return previousRequire(module)
	end
	Engine.require(server.Core.MonetizationService).Start()
	local customer = join(222, "ReceiptCustomer")
	local receipt = { PlayerId = customer.UserId, ProductId = 2017, PurchaseId = "synthetic-purchase" }
	local decision = roblox.Enum.ProductPurchaseDecision
	active[customer] = newProfile()
	local attempts = {}
	local function request(index)
		taskMock.spawn(function()
			attempts[index] = marketplace.ProcessReceipt(receipt)
		end)
		runDueJobs()
	end
	request(1)
	check(
		attempts[1] == nil and active[customer].ReviveTokens == 1 and durable.ReviveTokens == 0,
		"ProcessReceipt withholds acknowledgment while persistence is pending"
	)
	quit(customer)
	active[customer] = nil
	step(0.4)
	check(
		attempts[1] == decision.NotProcessedYet and commits == 0,
		"disconnect before save defers the receipt"
	)
	customer = join(receipt.PlayerId, "ReturningReceiptCustomer")
	active[customer] = newProfile()
	request(2)
	request(3)
	check(
		active[customer].ReviveTokens == 1 and attempts[2] == nil and attempts[3] == nil,
		"concurrent callbacks apply a receipt once and wait for its save"
	)
	step(0.4)
	check(
		attempts[2] == decision.PurchaseGranted
			and attempts[3] == decision.PurchaseGranted
			and durable.ReviveTokens == 1
			and commits == 1,
		"both callbacks acknowledge one durable receipt"
	)
	request(4)
	check(
		attempts[4] == decision.PurchaseGranted and commits == 1 and durable.ReviveTokens == 1,
		"a replay acknowledges the saved receipt without granting again"
	)
	quit(customer)
	Engine.require = previousRequire
end

exerciseReceipts()

check(#Engine.warnings == 0, "audit produced no mock-engine warnings")
assert(#failures == 0, table.concat(failures, "\n"))
print("Express launch audit passed " .. passed .. " checks.")
