--!nocheck
-- Sprint 6 tests: Dead Rails contextual hints (Storm, CorpseFuel, Reindeer, Siege) in HintService.
--   lune run tests/ExpressHintsAndJuice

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

local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local HintService = Engine.require(SSS.Gameplay.HintService)
local FinalSiegeService = Engine.require(SSS.Gameplay.FinalSiegeService)

RunManager.Start()
HintService.Reset()

local player = Engine.newPlayer(game, 991, "HintTester")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "hints test run started")
frames(5)

local function hasTip(substring)
	for _, entry in Engine.fired.ExpressFx or {} do
		local p = entry.payload
		if p and p.kind == "Toast" and p.tone == "Tip" and string.find(p.text or "", substring, 1, true) then
			return true
		end
	end
	return false
end

-- 1. Fuel then CorpseFuel trigger cleanly across GAP cooldown when fuel <= 30%.
run.hints:Show(player, "Drive")
run.train.fuel = ExpressConfig.Fuel.Max * 0.25
Engine.clock += 25
run.hints:Step(1) -- fires Fuel first
Engine.clock += 25
run.hints:Step(1) -- then fires CorpseFuel
check(hasTip("Frozen Remains"), "CorpseFuel hint fires when fuel <= 30%")

-- 2. Reindeer hint fires when a mount is near an up player.
local mount = run.reindeer:SpawnAt(player.Character:GetPivot() * CFrame.new(12, 0, 0), false)
check(mount ~= nil, "Reindeer spawned near player")
Engine.clock += 25
run.hints:Step(1)
check(hasTip("Wild Reindeer nearby"), "Reindeer hint fires near wild mount")

-- 3. Siege hint fires when FrozenDrawbridge gate crank is within 350 studs ahead of the train.
if run.siege then
	run.siege:Destroy()
end
run.siege = FinalSiegeService.new(run, run.train:FrontZ() + 180)
Engine.clock += 25
run.hints:Step(1)
check(hasTip("Frozen Drawbridge ahead"), "Siege hint fires ahead of Frozen Drawbridge")

-- 4. Storm hint fires on CracklingStorm night event.
Engine.clock += 25
run.hints:Show(player, "Storm")
check(hasTip("Lightning Rod"), "Storm hint delivers Lightning Rod guidance")

RunManager.EndRun(runId, true, "hints clear")
task.wait(8.5)
frames(2)
check(#Engine.warnings == 0, "zero warnings during ExpressHintsAndJuice")
print(`\n{passed} hints & juice checks passed.`)
