--!nocheck
-- Headless tests for ReindeerMountService, DefenseSupplies config + BarricadeService weld integration,
-- Vehicle nouns/Brake FX, and SafeZones StationArrival FX.
--   lune run tests/ExpressReindeerAndFeel

local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")
local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, ROOT)

local SSS = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")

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

local function frames(count, dt)
	dt = dt or 1 / 30
	for index = 1, count do
		Engine.clock += dt
		RunService.Heartbeat:Fire(dt)
		Engine.stepPhysics(dt)
		if index % 15 == 0 then
			task.wait()
		end
	end
	task.wait()
end

local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local ItemFactory = Engine.require(SSS.Gameplay.ItemFactory)
local ItemDragService = Engine.require(SSS.Gameplay.ItemDragService)

RunManager.Start()

check(ExpressConfig.Items.LightningRod ~= nil, "LightningRod exists in ExpressConfig.Items")
check(ExpressConfig.Items.BarbedWire ~= nil, "BarbedWire exists in ExpressConfig.Items")

local player = Engine.newPlayer(game, 811, "Rider")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "run started")
frames(5)

-- Vehicle attributes published cleanly.
check(
	run.folder:GetAttribute("VehicleNoun") == ExpressConfig.Vehicle.Nouns.Vehicle,
	"VehicleNoun attribute published"
)
check(run.folder:GetAttribute("FuelNoun") == ExpressConfig.Vehicle.Nouns.Fuel, "FuelNoun attribute published")

-- Brake FX emitted when slamming STOP from high speed.
local fxBeforeBrake = #(Engine.fired.ExpressFx or {})
run.train.speed = 40
run.train:SetThrottle("FULL", player)
run.train:SetThrottle("STOP", player)
local brakeSeen = false
for index = fxBeforeBrake + 1, #(Engine.fired.ExpressFx or {}) do
	if Engine.fired.ExpressFx[index].payload.kind == "Brake" then
		brakeSeen = true
	end
end
check(brakeSeen, "Brake FX fires when stopping from speed")

-- Welding BarbedWire registers it in run.barricades.
local loco = run.train:GetLocomotive()
local wireItem = ItemFactory.Spawn(run, "BarbedWire", loco.PrimaryPart.CFrame * CFrame.new(0, 2, 0))
check(wireItem ~= nil, "BarbedWire item spawned via ItemFactory")
check(wireItem:GetAttribute("ItemId") == "BarbedWire", "BarbedWire ItemId preserved")
local rodItem = ItemFactory.Spawn(run, "LightningRod", loco.PrimaryPart.CFrame * CFrame.new(1, 2, 0))
check(rodItem and rodItem:GetAttribute("LightningRod") == true, "LightningRod attribute set by dress")
player.Character:PivotTo(wireItem.CFrame * CFrame.new(0, 0, -2))
local welded = ItemDragService.Weld(player, wireItem)
check(welded, "BarbedWire welded onto car")
check(run.barricades:Count() == 1, "ItemDragService.Weld registered BarbedWire in BarricadeService")

-- Playtest: presents were welded floating beside the caboose and on its roof while the HUD counted them aboard.
-- A present welded from beside a wall or above the roof is pulled inside the hull and settled on the deck.
local cars = run.train:GetCars()
local caboose = cars[#cars]
local hull, hullSize = run.train:GetHull(caboose)
check(hull ~= nil and hullSize ~= nil, "the train reports a car's hull box")
local function insideHull(part)
	local offset = hull:PointToObjectSpace(part.Position)
	return math.abs(offset.X) <= hullSize.X / 2 - 1
		and math.abs(offset.Z) <= hullSize.Z / 2 - 1
		and offset.Y <= hullSize.Y / 2 - 1
end
for _, spot in
	{
		{ name = "beside the wall", offset = Vector3.new(hullSize.X / 2 + 2, 0, 0) },
		{ name = "above the roof", offset = Vector3.new(0, hullSize.Y / 2 + 2, 0) },
	}
do
	local present = ItemFactory.Spawn(run, "Present", hull * CFrame.new(spot.offset))
	check(present and present:GetAttribute("DeliverValue") ~= nil, `a present spawns {spot.name}`)
	check(not insideHull(present), `the present starts outside the hull ({spot.name})`)
	player.Character:PivotTo(present.CFrame * CFrame.new(0, 0, -2))
	check(ItemDragService.Weld(player, present), `a present held {spot.name} can still be loaded`)
	check(present:GetAttribute("Welded") == true, `the present is welded ({spot.name})`)
	check(insideHull(present), `a present loaded {spot.name} ends up inside the car`)
end

-- ReindeerMountService: spawn, gallop forward, deliver Rare Rudolph to SafeZone.
local mountService = run.reindeer
check(mountService ~= nil, "ReindeerMountService attached to run")
local buckBefore = run.jingleBucks
local ornBefore = run.ornaments
local rudolph = mountService:SpawnAt(CFrame.new(run.laneX + 40, ExpressConfig.Track.GroundY, 220), true)
check(rudolph ~= nil and rudolph:GetAttribute("Reindeer") == true, "Rudolph mount built via ReindeerModel")
check(rudolph.PrimaryPart:FindFirstChild("MountPrompt") ~= nil, "Reindeer has MountPrompt")
local startZ = rudolph.PrimaryPart.Position.Z
mountService:SetInput(rudolph, 1, 0)
mountService:Step(0.5)
check(rudolph.PrimaryPart.Position.Z < startZ - 10, "Reindeer gallops forward along -Z")

-- Deliver Rudolph into station 1 SafeZone -> bounty & ornament payout.
local station1 = run.route.stations[1]
run.train.z = station1.z + 5
run.train.speed = 0
run.train:SetThrottle("STOP", nil)
run.train:_layout(true)
frames(15)
local station = run.safeZones:GetDockedStation()
check(station ~= nil, "docked at station 1")
local arrivalSeen = false
for _, entry in Engine.fired.ExpressFx or {} do
	if entry.payload.kind == "StationArrival" then
		arrivalSeen = true
	end
end
check(arrivalSeen, "StationArrival FX emitted upon docking")

local deliveryRudolph =
	mountService:SpawnAt(CFrame.new(run.laneX + 16, ExpressConfig.Track.GroundY, station1.z), true)
check(deliveryRudolph ~= nil, "delivery Rudolph spawned near station")
mountService:Step(0.1)
check(
	run.jingleBucks >= buckBefore + ExpressConfig.StormDefenses.RudolphBounty,
	"Rudolph pays Safe Zone JB bounty"
)
check(
	run.ornaments >= ornBefore + ExpressConfig.StormDefenses.RudolphOrnaments,
	"Rudolph pays Ornaments bounty"
)

RunManager.EndRun(runId, true, "reindeer feel test")
task.wait(8.5)
frames(2)

check(#Engine.warnings == 0, "no warnings during ExpressReindeerAndFeel")
print(`\n{passed} reindeer & feel checks passed.`)
