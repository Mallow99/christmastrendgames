--!nocheck
-- Regression tests for physics-first carry, drop-in Magic Stove fueling (no burn button),
-- and the North Pole Starting Depot (platform spawn, starting cash shop shelf, un-welded presents).
--   lune run tests/ExpressPhysicsDepot

local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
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

local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local ItemDragService = Engine.require(SSS.Gameplay.ItemDragService)
local ItemFactory = Engine.require(SSS.Gameplay.ItemFactory)

check(
	table.find(ExpressConfig.BaseLoadout, "Sack") == nil
		and table.find(ExpressConfig.BaseLoadout, "SnowShovel") ~= nil,
	"BaseLoadout starts without Sack inventory bag and includes SnowShovel"
)

RunManager.Start()
local player = Engine.newPlayer(game, 998, "DepotTester")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "Starting depot test run created")
frames(5)

local backpack = player:FindFirstChildOfClass("Backpack")
check(backpack ~= nil and backpack:FindFirstChild("Sack") == nil, "Player spawns without Sack in Backpack")

local mouth = assert(run.train:GetFurnaceMouth())
check(mouth:FindFirstChild("StokePrompt") == nil, "Magic Stove FurnaceMouth has no StokePrompt button")
check(
	run.train:GetLocomotive():FindFirstChild("FurnaceHopper") ~= nil,
	"Locomotive builds FurnaceHopper collar around Magic Stove"
)

local depot = run.world.featuresFolder:FindFirstChild("StartDepot")
check(
	depot ~= nil
		and depot:FindFirstChild("DepotPlatform") ~= nil
		and depot:FindFirstChild("PresentDock") ~= nil
		and depot:FindFirstChild("CoalBin") ~= nil
		and depot:FindFirstChild("BoardingBridge") ~= nil
		and depot:FindFirstChild("DepartureArch") ~= nil,
	"StartDepot builds platform, dock, coal bin, boarding bridges, and departure arch"
)

local root = RunUtil.GetRoot(player)
check(
	root ~= nil and root.Position.X > run.laneX + 10 and root.Position.Y >= 3.5,
	"Player spawns on the Starting Depot platform"
)
run.enemies:Step(30)
check(run.enemies.count == 0, "Starting Depot stays safe from ambient enemy spawns before departure")
check(
	run.jingleBucks == ExpressConfig.Difficulty.Normal.StartBucks,
	"Player starts with full Normal difficulty starting cash ($200 JB)"
)

local shelves = run.folder:FindFirstChild("ShopShelves")
local depotShelf = shelves and shelves:FindFirstChild("ShopShelf_Depot")
local coalDisplay = depotShelf and depotShelf:FindFirstChild("Display_Coal")
check(
	depotShelf ~= nil and coalDisplay ~= nil and coalDisplay:FindFirstChild("BuyPrompt") ~= nil,
	"Depot Outfitter shelf sells starter Coal on the platform"
)

local itemsBeforeBuy = #run.itemsFolder:GetChildren()
local bucksBeforeBuy = run.jingleBucks
coalDisplay.BuyPrompt.Triggered:Fire(player)
check(
	run.jingleBucks < bucksBeforeBuy and #run.itemsFolder:GetChildren() == itemsBeforeBuy + 1,
	"Spending starting cash at Depot Outfitter spawns a physical supply item"
)

local depotPresents = 0
local firstPresent = nil
for _, child in run.itemsFolder:GetChildren() do
	if child:GetAttribute("DepotCargo") == true then
		depotPresents += 1
		if not firstPresent then
			firstPresent = child
		end
	end
end
check(
	depotPresents == ExpressConfig.Presents.StartAboard and run.presents:CountAboard() == 0,
	"All starting presents begin un-welded on the depot Gift Loading Dock"
)
check(
	firstPresent ~= nil and not firstPresent.Anchored and firstPresent:FindFirstChild("ItemWeld") == nil,
	"Staged presents are unanchored physical objects"
)

player.Character:PivotTo(firstPresent.CFrame)
check(ItemDragService.Grab(player, firstPresent), "Player grabs staged present with physics")
local caboose = run.train:GetCars()[2]
firstPresent.Position = caboose.PrimaryPart.Position + Vector3.new(0, 1.5, 0)
player.Character:PivotTo(caboose.PrimaryPart.CFrame)
check(ItemDragService.Drop(player), "Dropping carried present onto the sleigh welds it aboard")
check(
	run.presents:CountAboard() == 1 and firstPresent:GetAttribute("Welded") == true,
	"Dropped present registers aboard and stays welded"
)

-- Shoving held coal into Magic Stove burns automatically via Heartbeat without any Drop/Fuel call.
run.train.fuel = 10
local heldCoal = assert(ItemFactory.Spawn(run, "Coal", player.Character.PrimaryPart.CFrame))
check(ItemDragService.Grab(player, heldCoal), "Player grabs coal for held stove test")
heldCoal.Position = mouth.Position
player.Character:PivotTo(mouth.CFrame * CFrame.new(0, 0, -2))
frames(3)
check(
	heldCoal.Parent == nil and run.train.fuel > 10 and ItemDragService.GetHeld(player) == nil,
	"Held coal placed into Magic Stove burns automatically with zero button press"
)

-- Throwing or dropping loose coal into Magic Stove mouth also burns automatically.
local afterHeldBurn = run.train.fuel
local looseCoal = assert(ItemFactory.Spawn(run, "Coal", mouth.CFrame * CFrame.new(0, 0, -0.5)))
looseCoal.Anchored = false
looseCoal:SetAttribute("LastHeldBy", player.UserId)
frames(5)
check(
	looseCoal.Parent == nil and run.train.fuel > afterHeldBurn,
	"Loose/tossed coal entering Magic Stove burns automatically"
)

RunManager.EndRun(runId, false, "depot test complete")
check(#Engine.warnings == 0, "Zero warnings during ExpressPhysicsDepot")
print(`\n{passed} physics-depot checks passed.`)
