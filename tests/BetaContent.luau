--!strict

local task = require("@lune/task")
local process = require("@lune/process")
local Roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local folder = string.gsub(process.cwd, "/$", "")
local game = Engine.newGame()
Engine.game = game
local replicated = game:GetService("ReplicatedStorage")
local server = Engine.Mock.new("Folder", "Server")
server.Parent = game:GetService("ServerScriptService")
Engine.mount(folder .. "/src/server", server)
Engine.mount(folder .. "/src/shared", replicated)
server.Core.RunSettlement.__path = folder .. "/tests/support/RunSettlementStub.luau"

local Classes = Engine.require(replicated.Contracts.ClassConfig)
local Passes = Engine.require(replicated.Contracts.MonetizationConfig).Gamepasses
local Arsenal = Engine.require(replicated.Contracts.ArsenalConfig)
local Cars = Engine.require(replicated.Contracts.CarUpgradeConfig)
local Config = Engine.require(server.Gameplay.ExpressConfig)
local Combat = Engine.require(server.Gameplay.CombatService)
local ItemFactory = Engine.require(server.Gameplay.ItemFactory)
local Drag = Engine.require(server.Gameplay.ItemDragService)
local Manager = Engine.require(server.Gameplay.RunManager)
local Bridge = Engine.require(server.Core.RunBridge)
local Settlement = Engine.require(server.Core.RunSettlement)
local Remotes = Engine.require(replicated.Contracts.Remotes).Get()
local CFrame, Vector3 = Roblox.CFrame, Roblox.Vector3

local group: { any } = {}
local selected: { [number]: string } = {}
assert(#Classes.Order == 22, "expected 22 catalog entries")
for index, id in Classes.Order do
	local entry = Classes.ById[id]
	local live = Config.ClassCatalog[id]
	for _, field in { "DisplayName", "Rarity", "Description", "Ornaments", "Robux" } do
		assert(entry[field] == live[field], id .. " differs in " .. field)
	end
	assert(
		if entry.Robux then Passes[id].Id > 0 and Passes[id].Robux == entry.Robux else Passes[id] == nil,
		"every direct class offer should carry its live pass ID, and only those classes are sold directly"
	)
	local member = Engine.newPlayer(game, 6000 + index, id)
	table.insert(group, member)
	selected[member.UserId] = id
end
Bridge.Start(function(player: any)
	player:SetAttribute("ExpressRunId", nil)
end)
local started, reason = Bridge.StartRun(group, {
	difficulty = "Nightmare",
	classes = selected,
	startingPassengerCars = 0,
	armoredCaboose = false,
})
assert(started, tostring(reason))
task.wait()
local player = group[1]
local run = Manager.GetRunForPlayer(player)
for _, member in group do
	assert(run.players[member].className == selected[member.UserId], "Bridge did not preserve class id")
end

local function teleport(movePlayer: any, position: any)
	movePlayer.Character:PivotTo(CFrame.new(position))
end

local function fire(id: string, origin: any, direction: any)
	Remotes.WeaponFire.OnServerEvent:Fire(player, { weaponId = id, origin = origin, direction = direction })
end

local function toolById(id: string): any
	for _, tool in player:FindFirstChildOfClass("Backpack"):GetChildren() do
		if tool:GetAttribute("WeaponId") == id then
			return tool
		end
	end
	error("missing tool " .. id)
end

for _, id in Arsenal.Order do
	assert(Combat.GiveTool(run, player, id), "arsenal item was not granted")
	assert(
		toolById(id):GetAttribute("Cooldown") == Arsenal.ById[id].Cooldown,
		"tool must inherit its configured cooldown"
	)
end

local revolver = toolById("PeppermintRevolver")
local origin = player.Character.Head.Position
fire("PeppermintRevolver", origin, Vector3.zAxis)
assert(revolver:GetAttribute("Ammo") == 6, "a backpack tool cannot fire")
revolver.Parent = player.Character
fire("PeppermintRevolver", origin, Vector3.zero)
assert(revolver:GetAttribute("Ammo") == 6, "zero direction must be rejected")
local ammoBefore = revolver:GetAttribute("Ammo")
fire("PeppermintRevolver", origin + Vector3.new(5000, 0, 0), Vector3.zAxis)
fire("PeppermintRevolver", origin, Vector3.zAxis)
assert(revolver:GetAttribute("Ammo") == ammoBefore - 1, "server enforces exact cooldown")
run.players[player].state = "Downed"
Engine.clock += 1
fire("PeppermintRevolver", origin, Vector3.zAxis)
assert(revolver:GetAttribute("Ammo") == ammoBefore - 1, "downed crew cannot use gear")
run.players[player].state = "Up"

local hp = player.Character.Humanoid
hp.Health = 60
local cocoa = toolById("HotCocoaThermos")
cocoa.Parent = player.Character
fire("HotCocoaThermos", origin, Vector3.zAxis)
assert(
	cocoa.Parent == nil and hp.Health == 95 and run.players[player].perks.FrostImmune,
	"cocoa should be consumed, heal, and give frost immunity"
)
local flamer = toolById("FurnaceFlamer")
flamer.Parent = player.Character
run.train.fuel = 0
fire("FurnaceFlamer", origin, Vector3.zAxis)
assert(run.train.fuel == 0, "flamer cannot fire with an empty furnace")
Engine.clock += 1
run.train.fuel = 20
fire("FurnaceFlamer", origin, Vector3.zAxis)
assert(
	math.abs(run.train.fuel - (20 - Arsenal.ById.FurnaceFlamer.FuelCost)) < 1e-6,
	"a flamer burst should consume the configured fuel"
)

run.jingleBucks = 2000
local before = 0
for _, id in Cars.SpecialOrder do
	local def = Cars.Special[id]
	Engine.clock += 2
	before = run.jingleBucks
	assert(run.extraCars:Attach(id, { charge = true, player = player }), "specialty car should attach")
	assert(before - run.jingleBucks == def.Cost, "car should charge the contract price")
	assert(not run.extraCars:CanAttach(id, true), "duplicate specialty cars must be rejected")
end
local tender = run.extraCars.special.CoalTender
local hopper = tender.TenderHopper
local load = hopper:FindFirstChildOfClass("ProximityPrompt")
teleport(player, hopper.Position + Vector3.new(0, 2, 1))
local coal = ItemFactory.Spawn(run, "Coal", CFrame.new(hopper.Position + Vector3.new(0, 3, 0)))
assert(Drag.Grab(player, coal), "crew should be able to hold tinder fuel")
load.Triggered:Fire(player)
assert(
	tender:GetAttribute("ReserveFuel") == Config.Items.Coal.Fuel and coal.Parent == nil,
	"tender should consume held fuel into its reserve"
)
run.extraCars:Step(2)
assert(
	tender:GetAttribute("ReserveFuel") == Config.Items.Coal.Fuel - 4 and run.train.fuel > 20,
	"reserve should transfer to the furnace"
)

local workshop = run.extraCars.special.WorkshopCar
local ammoFixture = workshop.Recipe1
local craftAmmo = ammoFixture:FindFirstChildOfClass("ProximityPrompt")
before = run.jingleBucks
craftAmmo.Triggered:Fire(player)
assert(run.jingleBucks == before, "workshop requests must come from within reach")
teleport(player, ammoFixture.Position + Vector3.new(0, 1, 1))
craftAmmo.Triggered:Fire(player)
assert(run.jingleBucks == before - Cars.Recipes[1].Cost, "workshop should charge the recipe price")
local ammo = run.itemsFolder:FindFirstChild("AmmoBox")
assert(ammo and ammo:GetAttribute("Welded") == true, "crafted supply rides with workshop")

local quarantine = run.extraCars.special.MimicQuarantineCar
local seat = quarantine.PrimaryPart.QuarantineSeat
teleport(player, quarantine.PrimaryPart.Position + Vector3.new(0, 2.6, -4))
hp.Health = 75
run.extraCars:Step(1)
assert(hp.Health == 78, "medbay heals crew standing in the car")
local services = Engine.require(server.Gameplay.PassengerRescueService)
local function isolate(isMimic: boolean): any
	local rider = run.passengers:_spawnPassenger(
		services.Archetypes[1],
		isMimic,
		CFrame.new(run.laneX + 12, 0, run.train:FrontZ() - 12),
		nil,
		Engine.Random.new(24)
	)
	local caboose = run.train:GetTail() -- the caboose always rides last
	run.passengers:_seat(rider, caboose, 1, caboose.PrimaryPart.PassengerSeat1)
	teleport(player, rider.root.Position + Vector3.new(1, 0, 0))
	local isolatePrompt = rider.root.QuarantinePrompt
	isolatePrompt.Triggered:Fire(player)
	assert(
		rider.car == quarantine and quarantine:GetAttribute("QuarantineLocked"),
		"selected rider should be isolated in the locked cage"
	)
	assert((seat.WorldPosition - rider.root.Position).Magnitude < 4, "rider should be seated inside the cage")
	assert(not run.passengers:Kick(player, rider.npc), "locked rider cannot be ejected")
	return rider
end

local human = isolate(false)
run.dayNight:Advance()
assert(
	human.state == "Aboard" and human.car ~= quarantine and not quarantine:GetAttribute("QuarantineLocked"),
	"nightfall should release a human rider and unlock the cage"
)
run.dayNight:Advance()
local mimic = isolate(true)
run.dayNight:Advance()
assert(
	mimic.state == "Mutated" and human.health == 100 and run.mimicsExposed == 1,
	"mutation must leave neighboring passengers unharmed"
)
local contained
for _, enemy in run.enemies.enemies do
	if enemy.kind == "MimicHorror" then
		contained = enemy
		break
	end
end
assert(
	contained and contained.root:FindFirstChild("ContainmentWeld") and contained.stunnedUntil == math.huge,
	"mutated Mimic must stay trapped and unable to attack"
)
assert(
	contained.humanoid.Health == contained.humanoid.MaxHealth * Cars.Medbay.ContainedHealth,
	"contained Mimic should be weakened"
)

-- World pickups use per-run collection guards and can be collected separately by both crew members.
local noteFolder = run.world:GetFeatureFolder()
local note = noteFolder:FindFirstChild("LastDispatch")
assert(note, "depot note spawns on departure")
local notePrompt = note:FindFirstChildOfClass("ProximityPrompt")
local outsider = Engine.newPlayer(game, 8000, "Visitor")
local companion = Engine.newPlayer(game, 8001, "Companion")
local collected: { [number]: number } = {}
local standaloneId = Manager.StartRun({ outsider, companion }, {
	discoverNote = function(reader: any, id: string, noteId: string): boolean
		assert(
			reader:GetAttribute("ExpressRunId") == id and noteId == "LastDispatch",
			"pickup should grant only the selected note in the active run"
		)
		collected[reader.UserId] = (collected[reader.UserId] or 0) + 1
		return true
	end,
})
task.wait()
local standalone = Manager.GetRun(standaloneId)
local otherNote = standalone.world:GetFeatureFolder():FindFirstChild("LastDispatch")
local otherPrompt = otherNote:FindFirstChildOfClass("ProximityPrompt")
teleport(outsider, note.Position)
notePrompt.Triggered:Fire(outsider)
assert(collected[outsider.UserId] == nil, "other-run prompt requests are rejected")
teleport(outsider, otherNote.Position + Vector3.new(0, 0, 30))
otherPrompt.Triggered:Fire(outsider)
assert(collected[outsider.UserId] == nil, "long-range prompt requests are rejected")
for _, reader in { outsider, companion } do
	teleport(reader, otherNote.Position + Vector3.new(0, 2, 0))
	otherPrompt.Triggered:Fire(reader)
	otherPrompt.Triggered:Fire(reader)
	assert(collected[reader.UserId] == 1, "each player can collect a note once in the run")
end
teleport(player, note.Position + Vector3.new(0, 2, 0))
notePrompt.Triggered:Fire(player)
assert(
	not Engine.require(server.Core.DataService).Get(player),
	"bridge fixture should have no profile session"
)
local lastFx = Engine.fired.ExpressFx[#Engine.fired.ExpressFx].payload
assert(
	lastFx.text == "The journal could not be saved. Try again.",
	"failed persistence should leave the note retryable"
)

run.folder:SetAttribute("RouteLeg", 1)
run.folder:SetAttribute("RouteLegName", "Pinewood Foothills")
run.folder:SetAttribute("RouteVariant", "Frosted Caverns")
run.bossesDefeated.Snowman = true
run.presentsDelivered = 7
Engine.clock += 22
assert(Manager.EndRun(run.id, true, "Beta report check"), "run should end successfully")
-- The crew stays aboard for the end-of-run moment before Core settles them.
task.wait(require("../src/shared/Contracts/GameConfig").RunEndSettleSeconds + 0.2)
task.wait()
local report
for _, entry in Settlement.finishes do
	if entry.player == player then
		report = entry.result
	end
end
assert(
	report and report.routeSeed == run.seed and report.classId == selected[player.UserId],
	"report should include the actual seed and selected class"
)
assert(
	report.durationSec >= 22 and report.presentsDelivered == 7,
	"report should include elapsed time and presents delivered"
)
assert(
	report.routeVisited[1].variant == "Frosted Caverns" and report.bossesDefeated[1] == "Abominable Snowman",
	"report should name the rolled variant and defeated boss"
)

Manager.Destroy()
assert(#Engine.warnings == 0, table.concat(Engine.warnings, "\n"))
print(
	"Beta content: 22 class departures, arsenal validation, specialty cars, field-note prompts and summary payload passed"
)

local saves = process.exec("lune", { "run", "src/server/Core/tests/CommerceStress.luau" })
assert(saves.ok, saves.stderr)
print(saves.stdout)
