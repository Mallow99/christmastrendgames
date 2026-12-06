--!strict
-- Run in the combined tree with Agent 1's ExpressEngine. Rojo excludes these headless checks.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

if not fs.isFile("tests/support/ExpressEngine.luau") then
	print("Dream-town smoke test requires the combined tree.")
	return
end

local Engine: any = require("../../../../tests/support/ExpressEngine")
local game = Engine.newGame()
Engine.game = game
local server = Engine.Mock.new("Folder", "Server")
server.Parent = game:GetService("ServerScriptService")
local shared = game:GetService("ReplicatedStorage")
Engine.mount(process.cwd .. "/src/server", server)
Engine.mount(process.cwd .. "/src/shared", shared)
local workspace = game:GetService("Workspace")
local players = game:GetService("Players")

type Job = { thread: thread, due: number }
local jobs: { Job } = {}
local taskMock = {
	spawn = function(callback: () -> ())
		table.insert(jobs, { thread = coroutine.create(callback), due = Engine.clock })
	end,
	wait = function(seconds: number)
		coroutine.yield(seconds)
	end,
}
local function advance(seconds: number)
	local finish = Engine.clock + seconds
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
		Engine.clock = job.due
		local ok, result = coroutine.resume(job.thread)
		assert(ok, result)
		if coroutine.status(job.thread) ~= "dead" then
			assert(type(result) == "number" and result > 0, "mock tasks must yield a duration")
			table.insert(jobs, { thread = job.thread, due = Engine.clock + result })
		end
	end
	Engine.clock = finish
end

local launches: { { crew: { any }, options: any } } = {}
local bridgeAllowsDeparture = true
local function mockStartRun(crew: { any }, options: any): (boolean, string?)
	if not bridgeAllowsDeparture then
		return false, "Test run unavailable."
	end
	table.insert(launches, { crew = crew, options = options })
	for _, player in crew do
		player:SetAttribute("ExpressRunId", "test-run")
	end
	return true
end
-- Set to a RunTeleport departure to board crews the way a published lobby does.
local teleportDeparture: any = nil
local builderModule = server.Core.LobbyBuilder
local partyModule = server.Core.PartyService
local originalEnv = Engine.makeEnv
function Engine.makeEnv(scriptInstance: any)
	local environment = originalEnv(scriptInstance)
	if
		scriptInstance == builderModule
		or scriptInstance == partyModule
		or scriptInstance == server.Core.SeasonalLobby
	then
		environment.task = taskMock
	end
	if scriptInstance == builderModule then
		local create = environment.Instance.new
		environment.Instance.new = function(class: string)
			local instance = create(class)
			if class == "CFrameValue" then
				-- The engine mock applies tweens immediately and does not expose ValueBase.Changed.
				instance.Changed = Engine.Signal.new("CFrameValue.Changed")
			end
			return instance
		end
	end
	if scriptInstance == partyModule then
		local load = environment.require
		environment.require = function(module: any)
			if module ~= "./RunBridge" then
				return load(module)
			end
			return {
				StartRun = function(crew: { any }, options: any)
					return mockStartRun(crew, options)
				end,
			}
		end
	end
	return environment
end

local holidayOffset: number? = nil
local rockets = 0
Engine.method("GetServerTimeNow", function()
	return Engine.clock + (holidayOffset or 0)
end, "Workspace")
Engine.method("Emit", function(emitter: any, count: number)
	if emitter.Name == "MidnightFirework" then
		rockets += count
	end
end, "ParticleEmitter")

Engine.method("IsFriendsWithAsync", function(player: any, leaderId: number)
	return player.UserId == 3 and leaderId == 2
end, "Player")

Engine.method("Create", function(_: any, target: any, _info: any, goals: { [string]: any })
	return {
		Play = function()
			for property, value in goals do
				target[property] = value
				if property == "Value" then
					target.Changed:Fire(value)
				end
			end
		end,
		Cancel = function() end,
		Destroy = function() end,
	}
end, "TweenService")

local builder = Engine.require(builderModule)
local lobby = builder.Build()
local town = lobby.Model
local config = Engine.require(shared.Contracts.GameConfig)
local origin = roblox.Vector3.new(config.LobbyX, 0, config.LobbyZ)
local function at(x: number, y: number, z: number): Vector3
	return origin + roblox.Vector3.new(x, y, z)
end
assert(town.Name == "Midnight Dream Town" and town.Parent == workspace, "town should be visible in Workspace")
assert(lobby.Spawn.Parent.Name == "Warming Lodge", "players should spawn inside the warming lodge")
assert(lobby.Spawn.CFrame.LookVector.Z < -0.99, "spawn should face toward the station")
assert(
	town:FindFirstChild("Crew Classes") and town:FindFirstChild("Train Shop"),
	"both shops must be physical destinations"
)
assert(town:FindFirstChild("Dream Skyline"), "the lobby needs its own skyline")

local lighting = game:GetService("Lighting")
local assets = Engine.require(shared.Contracts.AssetIds)
assert(assets.LobbyMusic >= 0, "lobby music config should be non-negative")
assert(lighting:FindFirstChild("ExpressAtmosphere"), "lobby should configure an Atmosphere")
assert(lighting:FindFirstChild("ExpressBloom"), "lobby should configure a BloomEffect")
assert(town:FindFirstChild("Classes Elf"), "Crew Classes should have an Elf NPC")
assert(town:FindFirstChild("Train Shop Conductor"), "Train Shop should have a Conductor NPC")
assert(town:FindFirstChild("Donation Spot"), "lobby should have a Donation Spot")
assert(lobby.DonationGoalLabel ~= nil, "lobby should expose the Donation Goals board label")
assert(lobby.Pads and #lobby.Pads == 3, "Boarding Station should have 3 physical queue pads")

local solids = {}
local promptNames: { [string]: boolean } = {}
local sceneryParts = 0
local bulbs, wreaths, stars, gifts = 0, 0, 0, 0
for _, descendant in town:GetDescendants() do
	if descendant:IsA("BasePart") then
		sceneryParts += 1
		if descendant.CanCollide and descendant.CanQuery then
			table.insert(solids, descendant)
		end
	elseif descendant:IsA("ProximityPrompt") then
		promptNames[descendant.Name] = true
	end
	if descendant.Name == "Christmas Bulb" then
		bulbs += 1
		assert(descendant.Position.Y > 6.5 and not descendant.CanQuery, "strings must clear the walkways")
	elseif descendant.Name == "Christmas Wreath" then
		wreaths += 1
	elseif descendant.Name == "Tree Star" then
		stars += 1
	elseif descendant.Name == "Wrapped Gift" then
		gifts += 1
		assert(descendant.CanCollide, "gifts should have collision")
	end
end
-- About 1,200 for the town itself (its three roofs are solid stepped VoxelRoofs, ~40 parts each), ~200 for the
-- arrival vehicle and ~260+ for the backdrop around it (snowfields, 5-part pines, layered mountains, the track
-- running on): all anchored, no collision outside the fence, no queries. Lobby overhaul budget: 1800.
assert(sceneryParts < 1800, `the town should stay within its decorative part budget ({sceneryParts})`)
-- Lobby-local helpers add the lobby origin; a part that skips it lands near the world origin (Dec 3: every fir's
-- branch tiers, the building gables and the plaza benches did). Everything built near the ground must sit in
-- the lobby or its backdrop.
local lobbyCentre = origin + roblox.Vector3.new(0, 0, -11)
local function under(instance, name)
	local node = instance.Parent
	while node do
		if node.Name == name then
			return true
		end
		node = node.Parent
	end
	return false
end
for _, descendant in town:GetDescendants() do
	if descendant:IsA("BasePart") and descendant.Position.Y < 30 then
		local flat = roblox.Vector3.new(
			descendant.Position.X - lobbyCentre.X,
			0,
			descendant.Position.Z - lobbyCentre.Z
		)
		local inLobby = math.abs(flat.X) < 130 and math.abs(flat.Z) < 130
		local backdrop = under(descendant, "Lobby Surroundings")
			or under(descendant, "Dream Skyline") -- aurora, stars and moon belong out in the sky
			or under(descendant, "Midnight Arrival Sleigh")
			or under(descendant, "Midnight Arrival Train")
		assert(
			inLobby or backdrop,
			`{descendant.Name} must be built in the lobby, not at {descendant.Position}`
		)
	end
end
-- No two lobby parts may clip into each other (Dec 3: 213 pairs, roofs through gables, lamps inside signs). Same
-- oriented-box test as tools/preview/clip_scan.py: block-shaped, visible parts within 140 studs of the plaza,
-- 15 separating axes, fail past 0.3 studs. Composites that overlap on purpose are allowed below.
local clipDepth = 0.3
local allowedPairs: { [string]: boolean } = {}
for _, pair in
	{
		{ "Gift Ribbon", "Wrapped Gift" },
		{ "Gift Ribbon", "Gift Ribbon" },
		{ "Ribbon", "Wrapped Stock" },
		{ "Window Frame", "Window Glow" },
		{ "Perimeter Fence Post", "Perimeter Fence Rail" },
		{ "Tree Star", "Tree Topper" },
	}
do
	allowedPairs[pair[1] .. "|" .. pair[2]] = true
	allowedPairs[pair[2] .. "|" .. pair[1]] = true
end
local function enumName(value: any): string?
	return if value == nil then nil else string.match(tostring(value), "([%w]+)$")
end
-- The character an NPC body part belongs to (its rig has a HumanoidRootPart), so a body's own parts may overlap.
local function characterOf(instance: any): any
	local node = instance.Parent
	while node and node ~= town do
		if node:FindFirstChild("HumanoidRootPart") then
			return node
		end
		node = node.Parent
	end
	return nil
end
type Box = { name: string, part: any, cf: any, half: any, reach: number, character: any }
local boxes: { Box } = {}
local plaza = roblox.Vector3.new(-240, 0, -175)
for _, descendant in town:GetDescendants() do
	if
		descendant:IsA("BasePart")
		and (descendant.__props.Transparency or 0) < 0.95
		and (enumName(descendant.__props.Shape) or "Block") == "Block"
		and not under(descendant, "Lobby Surroundings")
		and not under(descendant, "Midnight Arrival Sleigh")
		and not under(descendant, "Midnight Arrival Train")
	then
		local position = descendant.Position
		local flat = roblox.Vector3.new(position.X - plaza.X, 0, position.Z - plaza.Z)
		if flat.Magnitude <= 160 then
			local half = descendant.Size / 2
			table.insert(boxes, {
				name = descendant.Name,
				part = descendant,
				cf = descendant.CFrame,
				half = half,
				reach = half.Magnitude,
				character = characterOf(descendant),
			})
		end
	end
end
local function axesOf(cf: any): { any }
	return { cf.RightVector, cf.UpVector, cf.LookVector }
end
local function overlapDepth(a: Box, b: Box): number
	local ra, rb = axesOf(a.cf), axesOf(b.cf)
	local ea, eb = { a.half.X, a.half.Y, a.half.Z }, { b.half.X, b.half.Y, b.half.Z }
	local axes = { ra[1], ra[2], ra[3], rb[1], rb[2], rb[3] }
	for i = 1, 3 do
		for j = 1, 3 do
			local cross = ra[i]:Cross(rb[j])
			if cross.Magnitude > 1e-6 then
				table.insert(axes, cross.Unit)
			end
		end
	end
	local offset = b.cf.Position - a.cf.Position
	local best = math.huge
	for _, axis in axes do
		local reach = 0
		for k = 1, 3 do
			reach += ea[k] * math.abs(axis:Dot(ra[k])) + eb[k] * math.abs(axis:Dot(rb[k]))
		end
		local overlap = reach - math.abs(offset:Dot(axis))
		if overlap <= 0 then
			return 0
		end
		best = math.min(best, overlap)
	end
	return best
end
local function clipAllowed(a: Box, b: Box): boolean
	if allowedPairs[a.name .. "|" .. b.name] then
		return true
	end
	if a.character and a.character == b.character then
		return true
	end
	-- Posts are planted in the ground or stand in a floor.
	local function planted(ground: string, post: string): boolean
		return (ground == "Snowfield" or string.find(ground, "Floor$") ~= nil)
			and string.find(post, "Post$") ~= nil
	end
	return planted(a.name, b.name) or planted(b.name, a.name)
end
local clips: { string } = {}
for i = 1, #boxes do
	local a = boxes[i]
	for j = i + 1, #boxes do
		local b = boxes[j]
		if (a.cf.Position - b.cf.Position).Magnitude <= a.reach + b.reach and not clipAllowed(a, b) then
			local depth = overlapDepth(a, b)
			if depth > clipDepth then
				local where = (a.cf.Position + b.cf.Position) / 2 - origin
				table.insert(
					clips,
					string.format(
						"%s <-> %s (%.2f deep at lobby-local %.1f, %.1f, %.1f)",
						a.name,
						b.name,
						depth,
						where.X,
						where.Y,
						where.Z
					)
				)
			end
		end
	end
end
assert(#boxes > 600, `the clipping check should scan the lobby's parts ({#boxes})`)
assert(#clips == 0, `lobby parts clip into each other:\n  {table.concat(clips, "\n  ")}`)
local surroundings = town:FindFirstChild("Lobby Surroundings")
assert(surroundings, "the lobby has surroundings, not a square in the void")
local pines, peaks, fields = 0, 0, 0
for _, descendant in surroundings:GetDescendants() do
	if descendant.Name == "Backdrop Pine" then
		pines += 1
	elseif descendant.Name == "Mountain Snowcap" then
		peaks += 1
	elseif descendant.Name == "Far Snowfield" then
		fields += 1
		assert(
			descendant.CanCollide and not descendant.CanQuery,
			"far snowfields hold players up but block no rays"
		)
	end
end
assert(
	fields == 4 and pines >= 30 and peaks >= 10,
	"snowfields, a pine forest and mountains surround the lobby"
)
assert(
	bulbs >= 60 and wreaths == 3 and stars == 2 and gifts == 4,
	"Christmas lights, wreaths, tree stars, and gifts should dress the town"
)
local ribbons = 0
local tallestStripe = 0
for _, descendant in town:GetDescendants() do
	if descendant.Name == "Aurora Ribbon" then
		ribbons += 1
		assert(not descendant.CanCollide and not descendant.CanQuery, "the aurora should be decorative")
	elseif descendant.Name == "Peppermint Stripe" then
		tallestStripe = math.max(tallestStripe, descendant.Position.Y)
	end
end
assert(
	ribbons == 18 and tallestStripe > 21,
	"the skyline should have aurora ribbons and stretched candy canes"
)
local client = fs.readFile("src/client/UI/MainUiBootstrap.client.luau")
for name, action in
	{
		ExpressClasses = "openClasses",
		ExpressTrainShop = "openTrain",
		ExpressBoarding = "openLobby",
		ExpressPlatform = "openLobby",
		ExpressGuide = "openGuide",
		ExpressDonations = "openDonations",
		ExpressDaily = "openDaily",
		ExpressQuests = "openQuests",
		ExpressGifts = "openGifts",
		ExpressHoliday = "openHoliday",
	}
do
	assert(promptNames[name], "missing physical prompt " .. name)
	assert(string.find(client, name .. " = " .. action, 1, true), "missing client route for " .. name)
end

local query = { FilterType = roblox.Enum.RaycastFilterType.Include, FilterDescendantsInstances = solids }
local function clearRoute(start: Vector3, destination: Vector3, name: string)
	local result = workspace:Raycast(start, destination - start, query)
	assert(not result, name .. " blocked by " .. (if result then result.Instance.Name else "unknown"))
end
local eye = lobby.Spawn.CFrame.Position + roblox.Vector3.new(0, 2.7, 0)
clearRoute(eye, at(0, 8.4, -38.9), "station sightline")
clearRoute(at(0, 1.5, 68.5), at(0, 1.5, -36), "walk to the station")
for _, x in { -52, 52 } do
	clearRoute(at(0, 1.5, 13), at(x, 1.5, 13), "walk toward the storefront")
	clearRoute(at(x, 1.5, 13), at(x, 1.5, 4), "walk into the storefront")
end

local function add(id: number, name: string)
	local player = Engine.newPlayer(game, id, name)
	player:SetAttribute("ExpressDataReady", true)
	return player
end
local solo = add(1, "Solo")
local lead = add(2, "Leader")
local friend = add(3, "Friend")
local stranger = add(4, "Stranger")
local third = add(5, "Third")
local fourth = add(6, "Fourth")

local party = Engine.require(partyModule)
local returnToLobby = party.Start(
	lobby,
	function(player: any)
		if player.Parent == players and player:GetAttribute("ExpressDataReady") then
			return { classId = "Traveler", startingCar = false, armoredCaboose = false }
		end
		return nil
	end,
	nil,
	function(crew: { any }, options: any, partyId: number)
		if teleportDeparture then
			return teleportDeparture:Launch(crew, options, partyId)
		end
		return mockStartRun(crew, options)
	end
)
advance(0)
assert(solo.Character and solo.RespawnLocation == lobby.Spawn, "joining players should load at the lodge")
local remote = Engine.require(shared.Contracts.Remotes).Get().PartyAction
local function send(player: any, request: any)
	Engine.clock += 0.25
	remote.OnServerEvent:Fire(player, request)
	advance(0)
end
local function create(player: any, size: number, friendsOnly: boolean)
	send(player, { action = "Create", size = size, friendsOnly = friendsOnly, difficulty = "Hard" })
end
local function latest(player: any, kind: string): any
	local events = Engine.fired.PartyAction
	for index = #events, 1, -1 do
		local event = events[index]
		if event.player == player and event.payload.kind == kind then
			return event.payload
		end
	end
	return nil
end
local function own(player: any): any
	local view = latest(player, "Parties")
	for _, entry in view.parties do
		if entry.id == view.ownId then
			return entry
		end
	end
	return nil
end
local station = town:FindFirstChild("Boarding Station")
local gate = station:FindFirstChild("Boarding Gate")
-- Santa's sleigh in the default sleigh mode, the midnight train when Vehicle.Kind is "Train".
local train = town:FindFirstChild("Midnight Arrival Sleigh") or town:FindFirstChild("Midnight Arrival Train")
assert(train, "the lobby builds an arrival vehicle")
local parked = train:GetPivot()
if train.Name == "Midnight Arrival Sleigh" then
	assert(parked.Position.Y > 30, "the sleigh waits up in the sky before a run boards")
end

create(solo, 1, false)
create(lead, 2, true)
local duoId = own(lead).id
assert(own(lead).departureBlocker == "Seats", "empty seats should block departure")
send(stranger, { action = "Join", id = duoId })
assert(not own(stranger) and latest(stranger, "Message"), "nonfriend should be denied by the server")
send(friend, { action = "Join", id = duoId })
assert(own(friend).id == duoId, "friend should join the same-server crew")
send(friend, { action = "Depart" })
assert(#launches == 0 and own(lead).phase == "Lobby", "only the leader can depart")

send(solo, { action = "Depart" })
assert(
	own(solo).phase == "Arrival" and latest(solo, "Arrival").seconds == 5,
	"solo departure runs the five-second arrival"
)
assert(own(lead).departureBlocker == "Platform", "full crew should see that the platform is occupied")
send(lead, { action = "Depart" })
advance(3.5)
assert(not gate.CanCollide and train:GetPivot() ~= parked, "train should reach the station and open the gate")
if train.Name == "Midnight Arrival Sleigh" then
	assert(train:GetPivot().Position.Y < 5, "the sleigh lands on Track 01")
end
assert(#launches == 0, "departure must wait until the arrival finishes")
advance(1.25)
assert(#launches == 1 and #launches[1].crew == 1, "the competing request must not depart")
assert(gate.CanCollide and train:GetPivot() == parked, "the station resets after an accepted run")
assert(own(lead).departureBlocker == nil, "a full crew should become eligible when the platform clears")
returnToLobby(solo)
advance(0)
assert(
	solo:GetAttribute("ExpressRunId") == nil and solo.RespawnLocation == lobby.Spawn,
	"returned crew can board again"
)

send(lead, { action = "Depart" })
friend:SetAttribute("ExpressDataReady", false)
advance(5)
assert(
	#launches == 1 and own(lead).phase == "Lobby" and own(lead).departureBlocker == "Profile",
	"a mid-arrival save outage should reopen boarding"
)
assert(
	gate.CanCollide and train:GetPivot() == parked and latest(lead, "Message").reopenBoarding == true,
	"interrupted arrivals should reset and explain the reason"
)
friend:SetAttribute("ExpressDataReady", true)
assert(own(lead).departureBlocker == nil, "save recovery should refresh the crew's availability")

send(lead, { action = "Depart" })
players.PlayerRemoving:Fire(friend)
friend.Parent = nil
advance(5)
assert(
	#launches == 1 and own(lead).departureBlocker == "Seats",
	"an arriving crew must wait again after a disconnect"
)
assert(gate.CanCollide, "disconnect should reset the boarding gate")
local rejoined = add(3, "Friend")
players.PlayerAdded:Fire(rejoined)
advance(0)
send(rejoined, { action = "Join", id = duoId })
send(lead, { action = "Depart" })
advance(5)
assert(#launches == 2 and #launches[2].crew == 2, "a reunited friends-only duo should depart together")

create(stranger, 4, false)
local fourId = own(stranger).id
for _, player in { solo, third, fourth } do
	send(player, { action = "Join", id = fourId })
end
bridgeAllowsDeparture = false
send(stranger, { action = "Depart" })
advance(5)
assert(
	#launches == 2 and own(stranger).phase == "Lobby" and gate.CanCollide,
	"failed run startup should reopen boarding and reset the platform"
)
bridgeAllowsDeparture = true

-- Published lobby: the crew teleports to its own reserved server. TeleportAsync failing twice puts the crew back
-- on the pads with the boarding message, and nobody is left marked as boarding.
local RunTeleport = Engine.require(server.Core.RunTeleport)
local teleportCalls: { { players: { any }, options: any } } = {}
local teleportFails = true
local manifests: { [string]: any } = {}
local publishedDeparture = RunTeleport.NewDeparture({
	placeId = 4242,
	store = {
		SetAsync = function(_self: any, key: string, value: any)
			manifests[key] = value
			return true
		end,
		GetAsync = function(_self: any, key: string)
			return manifests[key]
		end,
		RemoveAsync = function(_self: any, key: string)
			manifests[key] = nil
		end,
	},
	teleport = function(_placeId: number, crew: { any }, options: any)
		table.insert(teleportCalls, { players = table.clone(crew), options = options })
		if teleportFails then
			error("HTTP 503 (Service Unavailable)")
		end
		return {}
	end,
	newOptions = function(reservedServerId: string?)
		return { ReservedServerId = reservedServerId }
	end,
	generateId = function()
		return "RESERVED-" .. tostring(#teleportCalls + 1)
	end,
	now = function()
		return Engine.clock
	end,
	wait = taskMock.wait,
	delay = function() end,
	notify = function() end,
	isPresent = function(player: any)
		return player.Parent == players
	end,
})
teleportDeparture = publishedDeparture
send(stranger, { action = "Depart" })
advance(5 + config.TeleportRetryDelaySec + 0.5)
assert(#teleportCalls == 2 and #teleportCalls[1].players == 4, "a failing crew teleport is retried once")
assert(
	#launches == 2 and own(stranger).phase == "Lobby" and gate.CanCollide,
	"a crew whose teleport fails goes back to phase Lobby with the platform reset"
)
assert(
	latest(stranger, "Message").text == "The station could not finish boarding. Try again."
		and latest(stranger, "Message").reopenBoarding == true,
	"a failed teleport shows the could-not-finish-boarding message"
)
for _, member in { stranger, solo, third, fourth } do
	assert(
		member:GetAttribute("ExpressBoarding") == nil,
		"a failed teleport leaves nobody marked as boarding"
	)
end
assert(next(manifests) == nil, "a failed teleport removes its manifest")
local teleportWarnings = 0
for index = #Engine.warnings, 1, -1 do
	local text = Engine.warnings[index]
	if
		string.find(text, "Teleport failed, retrying", 1, true)
		or string.find(text, "Crew teleport failed", 1, true)
	then
		table.remove(Engine.warnings, index)
		teleportWarnings += 1
	end
end
assert(teleportWarnings == 2, "a failed crew teleport is logged for the retry and the rollback")
teleportDeparture = nil

bridgeAllowsDeparture = true
send(stranger, { action = "Depart" })
advance(5)
assert(
	#launches == 3 and #launches[3].crew == 4 and launches[3].options.difficulty == "Hard",
	"a full four-player crew should depart with its selected difficulty"
)
assert(gate.CanCollide and train:GetPivot() == parked, "station must be reusable after each departure")

-- Physical Boarding Pad: step in, configure max players & Nightmare difficulty, and depart
returnToLobby(solo)
advance(0)
local pad1 = lobby.Pads[1]
solo.Character:FindFirstChild("HumanoidRootPart").Position = pad1.center + roblox.Vector3.new(0, 3, 0)
advance(0.3)
assert(
	own(solo) and own(solo).padId == 1,
	"stepping onto an empty Boarding Pad should host a crew on that pad"
)
assert(latest(solo, "PadEntered") and latest(solo, "PadEntered").padId == 1, "host should get PadEntered cue")
send(solo, { action = "Configure", size = 1, difficulty = "Nightmare", friendsOnly = true })
assert(
	own(solo).size == 1 and own(solo).difficulty == "Nightmare" and own(solo).friendsOnly == true,
	"leader should be able to configure square size, difficulty, and privacy live"
)
assert(string.find(pad1.label.Text, "Nightmare", 1, true), "pad overhead sign should show live difficulty")
send(solo, { action = "Depart" })
advance(5)
assert(
	#launches == 4 and launches[4].options.difficulty == "Nightmare",
	"pad-hosted crew should depart with its configured difficulty"
)

-- A successful published departure: one teleport to a fresh reserved server id, with a manifest under that id.
returnToLobby(third)
returnToLobby(fourth)
advance(0)
teleportFails = false
teleportDeparture = publishedDeparture
create(third, 2, false)
local teleportPartyId = own(third).id
send(fourth, { action = "Join", id = teleportPartyId })
send(third, { action = "Depart" })
advance(5)
local hop = teleportCalls[#teleportCalls]
assert(#teleportCalls == 3 and #launches == 4, "a published crew boards by teleport, not a lane run")
assert(#hop.players == 2 and hop.players[1] == third, "the crew teleports together, leader first")
local reservedId = hop.options.ReservedServerId
local written = manifests[reservedId]
assert(
	type(reservedId) == "string"
		and written
		and written.id == reservedId
		and written.partyId == teleportPartyId
		and written.userIds[1] == third.UserId
		and written.userIds[2] == fourth.UserId
		and written.difficulty == "Hard",
	"the crew manifest is written under the reserved server id with the party and its leader"
)
assert(
	third:GetAttribute("ExpressBoarding") == reservedId
		and fourth:GetAttribute("ExpressBoarding") == reservedId,
	"boarders are marked until the teleport takes them"
)
assert(latest(third, "Parties").ownId == nil, "a teleported crew's party closes in the lodge")
send(third, { action = "Create", size = 2, friendsOnly = false, difficulty = "Normal" })
assert(
	latest(third, "Message").text == "Your train is boarding. Hold on a moment.",
	"a boarder cannot host another crew mid-teleport"
)
teleportDeparture = nil

local calendar = Engine.require(shared.Contracts.MonetizationConfig).Calendar
local holidaySign = town:FindFirstChild("Holiday Calendar Board", true)
assert(
	holidaySign and holidaySign.Material == roblox.Enum.Material.Metal,
	"holiday board uses a proper metal face"
)
local seasonFace = holidaySign:FindFirstChildOfClass("SurfaceGui")
local seasonText = seasonFace:FindFirstChildOfClass("TextLabel")
assert(
	seasonFace:FindFirstChild("EnamelArtwork") and string.find(seasonText.Text, "CHRISTMAS ADVENT", 1, true),
	"Advent board displays the patterned Christmas face"
)
workspace.DescendantRemoving = Engine.Signal.new("Workspace.DescendantRemoving")
local particleBudget = Engine.require(shared.Utils.ParticleBudget)
local stopFireworks = particleBudget.StartLobbyFireworks()
holidayOffset = calendar.NewYearStartsAt - Engine.clock
advance(1.1)
assert(
	string.find(seasonText.Text, "UNTIL 2027", 1, true) and rockets == 0,
	"New Year signage starts at the scheduled countdown with fireworks idle"
)
holidayOffset = calendar.Midnight - Engine.clock
advance(1.1)
assert(
	string.find(seasonText.Text, "HAPPY NEW YEAR", 1, true) and rockets > 0,
	"the midnight boundary displays the New Year greeting and emits fireworks"
)
advance(10)
local completedBursts = rockets
advance(5)
assert(rockets == completedBursts, "each lobby only runs the midnight fireworks once")
local emitters = 0
for _, descendant in town:GetDescendants() do
	if descendant:IsA("ParticleEmitter") and descendant.Name == particleBudget.LobbyEmitterName then
		emitters += 1
	end
end
assert(
	emitters > 0 and rockets == emitters * 4 * particleBudget.ScaleCount(26, 5),
	"clients render all four scaled volleys"
)
stopFireworks()

assert(#Engine.warnings == 0, table.concat(Engine.warnings, "\n"))
print(
	string.format(
		"Dream-town smoke passed (%d parts): lighting, Elf NPC, Donation Spot, queue pads, departure, Advent art, and midnight celebration",
		sceneryParts
	)
)
