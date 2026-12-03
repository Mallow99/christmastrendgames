--!nocheck
-- Verifies Sprint 4 Bounty Outlaw turn-in flow: OutlawBadge drop, UsePrompt claim payout,
-- Rudolph bounty ledger counting, and RunEnded.bountiesCollected reporting.
--   lune run tests/ExpressBountyTurnIn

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

RunManager.Start()
check(ExpressConfig.Items.OutlawBadge ~= nil, "OutlawBadge defined in ExpressConfig.Items")

local player = Engine.newPlayer(game, 977, "Sheriff")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "bounty test run started")
frames(5)

-- Defeat a BountyOutlaw and check CandyBond + BanditRifle + OutlawBadge drops.
local outlaw =
	run.enemies:Spawn("BountyOutlaw", player.Character:GetPivot() * CFrame.new(0, 0, -6), { elite = true })
check(outlaw ~= nil, "BountyOutlaw spawned")
run.enemies:Damage(outlaw, 9999, player, "PeppermintRevolver")
frames(3)

local foundBond, foundRifle, foundBadge = false, false, nil
for _, child in run.itemsFolder:GetChildren() do
	local id = child:GetAttribute("ItemId")
	if id == "CandyBond" then
		foundBond = true
	elseif id == "BanditRifle" then
		foundRifle = true
	elseif id == "OutlawBadge" then
		foundBadge = child
	end
end
check(foundBond, "BountyOutlaw drops CandyBond")
check(foundRifle, "BountyOutlaw drops BanditRifle")
check(foundBadge ~= nil, "BountyOutlaw drops OutlawBadge")
check(((run :: any).bountiesCollected or 0) == 1, "BountyOutlaw kill increments bountiesCollected")

-- Claim the OutlawBadge via its UsePrompt -> adds Jingle Bucks & fires Sold FX.
local prompt = foundBadge:FindFirstChild("UsePrompt")
check(prompt ~= nil, "OutlawBadge has UsePrompt")
local bucksBefore = run.jingleBucks
local fxBefore = #(Engine.fired.ExpressFx or {})
player.Character:PivotTo(foundBadge.CFrame * CFrame.new(0, 0, -2))
prompt.Triggered:Fire(player)
check(
	run.jingleBucks >= bucksBefore + ExpressConfig.Items.OutlawBadge.Sell,
	"OutlawBadge claim pays Jingle Bucks"
)

local soldSeen = false
for index = fxBefore + 1, #(Engine.fired.ExpressFx or {}) do
	if Engine.fired.ExpressFx[index].payload.kind == "Sold" then
		soldSeen = true
	end
end
check(soldSeen, "claiming OutlawBadge emits Sold FX")

-- Deliver a Rare Rudolph to Safe Zone 1 -> also increments bountiesCollected.
local station1 = run.route.stations[1]
run.train.z = station1.z + 5
run.train.speed = 0
run.train:SetThrottle("STOP", nil)
run.train:_layout(true)
frames(15)
run.reindeer:SpawnAt(CFrame.new(run.laneX + 16, ExpressConfig.Track.GroundY, station1.z), true)
run.reindeer:Step(0.1)
check(((run :: any).bountiesCollected or 0) == 2, "Safe Zone Rudolph delivery increments bountiesCollected")

-- End run and verify bountiesCollected reaches RunEnded.
local endsBefore = #(Engine.fired.RunEnded or {})
RunManager.EndRun(runId, true, "bounties clear")
task.wait(8.5)
frames(2)
check(#(Engine.fired.RunEnded or {}) > endsBefore, "RunEnded fired")
local summary = Engine.fired.RunEnded[#Engine.fired.RunEnded].payload
check((summary.bountiesCollected or 0) == 2, "RunEnded reports bountiesCollected == 2")
check(#Engine.warnings == 0, "zero warnings during ExpressBountyTurnIn")

print(`\n{passed} bounty turn-in checks passed.`)
