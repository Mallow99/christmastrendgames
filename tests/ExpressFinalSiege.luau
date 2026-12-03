--!nocheck
-- Headless tests for FinalSiegeService (Frozen Drawbridge holdout finale) and LoreNoteService.SpawnVaultClue.
--   lune run tests/ExpressFinalSiege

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
local FinalSiegeService = Engine.require(SSS.Gameplay.FinalSiegeService)
local LoreNoteService = Engine.require(SSS.Gameplay.LoreNoteService)

RunManager.Start()

local player = Engine.newPlayer(game, 801, "Gale")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "run started")
frames(5)

if run.siege then
	run.siege:Destroy()
	run.siege = nil
end
local gateZ = 600
local openedCallbackCount = 0
local siege = FinalSiegeService.new(run, gateZ, {
	duration = 12,
	waveInterval = 5,
	holdRadius = 60,
	onOpened = function()
		openedCallbackCount += 1
	end,
})

check(run.folder:GetAttribute("SiegeActive") == false, "siege starts inactive")
check(not siege:IsOpened(), "drawbridge starts closed")
local bridgeModel = run.folder:FindFirstChild("FrozenDrawbridge")
check(bridgeModel ~= nil and bridgeModel:FindFirstChild("GateCrank") ~= nil, "drawbridge and crank built")

-- Position player near crank and trigger CrankPrompt.
local crank = bridgeModel:FindFirstChild("GateCrank")
player.Character:PivotTo(crank.CFrame * CFrame.new(0, 0, -4))
crank.CrankPrompt.Triggered:Fire(player)
check(run.folder:GetAttribute("SiegeActive") == true, "CrankPrompt starts the siege")
check((run.folder:GetAttribute("SiegeWave") :: number) == 1, "opening wave spawns")
check(run.enemies:GetCount(false) >= 2, "opening siege enemies spawned")

-- Advance 4s while holding the gate.
siege:Step(4)
check(siege:GetProgress() > 0.25 and siege:GetProgress() < 0.45, "bridge lowers while crew holds zone")

-- Leaving the zone pauses progress.
player.Character:PivotTo(crank.CFrame * CFrame.new(120, 0, -120))
local pausedAt = siege:GetProgress()
siege:Step(3)
check(run.folder:GetAttribute("SiegePaused") == true, "leaving gate pauses lowering")
check(math.abs(siege:GetProgress() - pausedAt) < 1e-6, "progress does not advance while paused")

-- Return to gate and cross 50% -> mid-siege supply cache + wave 2.
player.Character:PivotTo(crank.CFrame * CFrame.new(0, 0, -4))
siege:Step(2.5)
check(run.folder:GetAttribute("SiegePaused") == false, "returning resumes lowering")
check(siege:GetProgress() >= 0.5, "progress passes 50%")
check((run.folder:GetAttribute("SiegeWave") :: number) >= 2, "second wave spawns")
local spawnedSupplies = 0
for _, item in run.itemsFolder:GetChildren() do
	local id = item:GetAttribute("ItemId")
	if id == "Coal" or id == "AmmoBox" or id == "Medkit" then
		spawnedSupplies += 1
	end
end
check(spawnedSupplies >= 3, "50% supply cache drops Coal, AmmoBox & Medkit")

-- Finish lowering the drawbridge.
siege:Step(6)
check(siege:IsOpened(), "drawbridge opens at 100%")
check(run.folder:GetAttribute("SiegeOpened") == true, "SiegeOpened attribute published")
check(openedCallbackCount == 1, "onOpened callback invoked once")

-- Bank vault code clue note test.
local fxBefore = #(Engine.fired.ExpressFx or {})
local clue =
	LoreNoteService.SpawnVaultClue(run, crank.Position + Vector3.new(2, 0, 0), "48219", "North Pole Bank")
check(clue:GetAttribute("VaultCode") == "48219", "vault clue records code attribute")
local cluePrompt = clue:FindFirstChildOfClass("ProximityPrompt")
check(cluePrompt ~= nil, "vault clue has ProximityPrompt")
cluePrompt.Triggered:Fire(player)
local foundFieldNote = false
for index = fxBefore + 1, #(Engine.fired.ExpressFx or {}) do
	local entry = Engine.fired.ExpressFx[index]
	if entry.payload.kind == "FieldNote" and string.find(entry.payload.text or "", "48219") then
		foundFieldNote = true
	end
end
check(foundFieldNote, "triggering vault clue sends FieldNote with combination")

siege:Destroy()
RunManager.EndRun(runId, true, "siege test")
task.wait(8.5)
frames(2)

check(#Engine.warnings == 0, "no warnings during FinalSiege test")
print(`\n{passed} final siege checks passed.`)
