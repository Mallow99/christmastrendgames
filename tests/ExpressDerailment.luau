--!nocheck
-- Sprint 14 tests: Abandoned Derailment & Ghost Sleigh Spurs (DerailmentService), salvage chest loot,
-- lurking guards, rear cleanup, /wreck command, and BankVaultService DeepRed/Black palette polish.
--   lune run tests/ExpressDerailment

local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local Vector3 = roblox.Vector3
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

local BuildUtil = Engine.require(SSS.Gameplay.BuildUtil)
local DebugCommands = Engine.require(SSS.Gameplay.DebugCommands)
local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)

RunManager.Start()

local player = Engine.newPlayer(game, 998, "WreckScavenger")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "derailment run started")
frames(5)

local derailments = (run :: any).derailments
local bankVaults = (run :: any).bankVaults
check(derailments ~= nil, "DerailmentService attached to run")
check(#derailments:GetPlannedSites() == 3, "3 planned derailment sites registered")
check(#bankVaults:GetPlannedSites() == 2, "BankVaultService GetPlannedSites returns 2 sites")

local wrecksFolder = run.folder:FindFirstChild("Derailments")
check(wrecksFolder ~= nil, "Derailments folder present under run folder")

-- Test 1: Approach 16.2 km -> streams "Frozen Timber Spur" on laneX - 42 with tilted geometry, guards & loot.
run.train.z = 15800
run.train:_layout(true)
derailments:Step()

local firstWreck: Model? = nil
for _, child in wrecksFolder:GetChildren() do
	if child:GetAttribute("WreckName") == "Frozen Timber Spur" then
		firstWreck = child :: Model
		break
	end
end
check(firstWreck ~= nil, "Frozen Timber Spur streamed at 15.8 km approach")
local wreck = firstWreck :: Model
local flat = wreck:FindFirstChild("WreckFlatbed") :: BasePart?
check(flat ~= nil and math.abs(flat.Position.X - (run.laneX - 42)) < 3, "wreck positioned on laneX - 42 spur")
check(wreck:FindFirstChild("WreckBoiler") ~= nil, "wreck builds tilted WreckBoiler")
check(wreck:FindFirstChild("WreckCab") ~= nil, "wreck builds WreckCab")
check(wreck:FindFirstChild("SpurRailLeft") ~= nil, "wreck builds SpurRailLeft")
check(wreck:FindFirstChild("SpurRailRight") ~= nil, "wreck builds SpurRailRight")

local chest = wreck:FindFirstChild("SalvageChest") :: BasePart?
local salvagePrompt = if chest then chest:FindFirstChild("SalvagePrompt") :: ProximityPrompt? else nil
check(chest ~= nil and salvagePrompt ~= nil, "SalvageChest has SalvagePrompt")
check(run.enemies:GetCount(false) >= 3, "first planned wreck spawned 3 lurking guards")
check(#run.itemsFolder:GetChildren() >= 4, "first planned wreck scattered salvage loot")

-- Test 2: Pry open SalvageChest -> sets Salvaged, increments WrecksSalvaged, spills bonus loot, idempotent.
local itemsBeforeChest = #run.itemsFolder:GetChildren()
salvagePrompt.Triggered:Fire(player)
check(wreck:GetAttribute("Salvaged") == true, "SalvagePrompt sets Salvaged = true")
check((run.folder:GetAttribute("WrecksSalvaged") :: number) == 1, "WrecksSalvaged attribute incremented")
check(salvagePrompt.Enabled == false, "SalvagePrompt disables after salvage")
check(#run.itemsFolder:GetChildren() >= itemsBeforeChest + 3, "SalvageChest spills 3+ bonus items")
local secondAttempt = derailments:SalvageChest(wreck, player)
check(secondAttempt == false, "second SalvageChest attempt returns false")

-- Test 3: /wreck command spawns Studio Derailment Spur.
Engine.method("IsStudio", function()
	return true
end, "RunService")
local cmdRes = DebugCommands.Execute(player, "/wreck")
check(
	type(cmdRes) == "string" and string.find(cmdRes, "derailment spur", 1, true) ~= nil,
	"/wreck dev command spawns spur"
)
local studioWreckFound = false
for _, child in wrecksFolder:GetChildren() do
	if child:GetAttribute("WreckName") == "Studio Derailment Spur" then
		studioWreckFound = true
		break
	end
end
check(studioWreckFound, "Studio Derailment Spur model created by /wreck")

-- Test 4: Rear cleanup removes passed wrecks behind RearZ() - 750, and remaining planned wrecks stream on approach.
run.train.z = 22000
run.train:_layout(true)
derailments:Step()
check(wreck.Parent == nil, "rear cleanup removes passed derailment wreck")

run.train.z = 29000
run.train:_layout(true)
derailments:Step()
run.train.z = 46400
run.train:_layout(true)
derailments:Step()

local allSpawned = true
for _, site in derailments:GetPlannedSites() do
	if not site.spawned then
		allSpawned = false
	end
end
check(allSpawned, "all 3 planned derailment sites stream across the route")

-- Test 5: BankVault palette polish (DeepRed roof + Black dials instead of undefined Palette keys).
local vault = bankVaults:SpawnAt(
	Vector3.new(run.laneX + 38, ExpressConfig.Track.GroundY, 46600),
	"Frostbite Toy Bank",
	"13579"
)
local vaultRoof = vault:FindFirstChild("VaultRoof") :: BasePart?
local dial1 = vault:FindFirstChild("Dial1") :: BasePart?
check(vaultRoof ~= nil and vaultRoof.Color == BuildUtil.Palette.DeepRed, "VaultRoof uses Palette.DeepRed")
check(dial1 ~= nil and dial1.Color == BuildUtil.Palette.Black, "Dial1 uses Palette.Black")

RunManager.EndRun(runId, true, "derailments salvaged")
task.wait(8.5)
frames(2)
check(#Engine.warnings == 0, "zero warnings during ExpressDerailment")
print(`\n{passed} derailment checks passed.`)
