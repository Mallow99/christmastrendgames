--!nocheck
-- The Aurora Reindeer (World/AuroraReindeer, owned by RareFindService): rolled per run, grazes, flees anyone
-- close, tires and rests, is caught with a hold prompt into heavy AuroraReindeer cargo worth a fortune, refuses
-- a catch from out of reach, keeps off the line / rivers / ridge rock, and fades once the train leaves it behind.
--   lune run tests/ExpressAurora

local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Enum = roblox.Enum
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
local CrossingBuilder = Engine.require(SSS.World.CrossingBuilder)
local Config = ExpressConfig.Aurora

-- 1. Config: a cargo item worth a fortune, and heavy.
local def = ExpressConfig.Items.AuroraReindeer
check(def ~= nil and def.Sell >= 1000, "AuroraReindeer cargo is worth a fortune")
check(ExpressConfig.Items.StarShard.Sell < def.Sell, "worth more than a Star Shard")
check((ExpressConfig.CargoWeight.AuroraReindeer or 0) >= 10, "AuroraReindeer is heavy cargo")
check(
	Config.FleeSpeed > 16 and Config.FleeSpeed < 16 * 1.45,
	"flees faster than walking, slower than sprinting"
)

RunManager.Start()
local player = Engine.newPlayer(game, 994, "Wrangler")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "aurora run started")
frames(5)

local aurora = run.rareFinds:GetAurora()
check(aurora ~= nil, "RareFindService owns an Aurora Reindeer roller")
local state = aurora:GetState()
check(state == "Planned" or state == "None", `rolled at run start ({state})`)
if state == "Planned" then
	local z = aurora:GetPlannedZ()
	check(z >= Config.MinZ and z <= Config.MaxZ, "planned inside the configured stretch")
	check(not run.safeZones:IsSafeZoneNearby(z, 450), "planned away from stations")
end

local function rootOf()
	return player.Character:FindFirstChild("HumanoidRootPart")
end
local function placePlayer(position)
	player.Character:PivotTo(CFrame.new(position))
end
local function flatDistance(a, b)
	return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
end

-- 2. Spawn one beside the train and look it over.
local laneX = run.laneX
local trainZ = run.train:FrontZ()
local home = Vector3.new(laneX + 80, 0, trainZ + 150)
placePlayer(Vector3.new(laneX - 60, 3, trainZ - 200)) -- far away for now
local model = aurora:SpawnAt(home)
check(model ~= nil and model.Parent ~= nil, "SpawnAt builds the reindeer in the world")
check(aurora:GetState() == "Graze", "it starts grazing")
local root = model.PrimaryPart
check(root.Anchored, "scripted root is anchored")
local prompt = root:FindFirstChild("CatchPrompt")
check(prompt ~= nil and prompt.HoldDuration == Config.CatchHold, "catch prompt is a hold")
check(
	model:FindFirstChild("SaddlePad", true) == nil and model:FindFirstChild("Collar", true) == nil,
	"no saddle or harness"
)
local neon = 0
for _, part in model:GetDescendants() do
	if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
		neon += 1
	end
end
check(neon >= 6, "neon antlers and aurora mane")
check(
	root:FindFirstChildOfClass("PointLight") ~= nil and root:FindFirstChild("AuroraSparkles") ~= nil,
	"it glows and sparkles"
)

-- 3. Grazing stays near home.
frames(60)
check(aurora:GetState() == "Graze", "still grazing with nobody near")
check(flatDistance(root.Position, home) < 20, "grazing stays near where it was found")

-- 4. Walk up: it bolts away, keeps off the line, tires, rests, then settles.
local start = root.Position
placePlayer(start + Vector3.new(-12, 3, -6))
frames(3)
check(aurora:GetState() == "Flee", "it bolts when someone comes close")
frames(45) -- 1.5 s
local afterBolt = root.Position
check(
	flatDistance(afterBolt, rootOf().Position) > flatDistance(start, rootOf().Position) + 15,
	"it runs away from the player"
)
check(afterBolt.X - laneX >= 19.9, "it stays off the line")
frames(math.ceil((Config.RunSeconds - 1.5) * 30) + 6)
check(aurora:GetState() == "Rest", "it tires and rests after RunSeconds")
local restAt = root.Position
frames(30)
check(flatDistance(root.Position, restAt) < 0.5, "resting means standing still")
-- (The player stood still, so it is out of FleeRadius by now and settles back to grazing.)
frames(math.ceil(Config.RestSeconds * 30) + 6)
check(aurora:GetState() == "Graze", "rested and back to grazing once nobody is close")
check(flatDistance(root.Position, home) <= Config.LeashRadius + 1, "never strays past its leash")

-- 5. A catch from out of reach is refused.
placePlayer(root.Position + Vector3.new(-30, 3, 0))
check(aurora:Catch(player) == false, "can't catch it from 30 studs away")
check(aurora:GetState() ~= "Caught", "still free")

-- 6. Catch it: cargo appears, the model goes, the run records who caught it.
local itemsBefore = #run.itemsFolder:GetChildren()
placePlayer(root.Position + Vector3.new(-4, 3, 0))
local catchAt = root.Position
prompt.Triggered:Fire(player)
check(aurora:GetState() == "Caught", "the hold prompt catches it")
check(model.Parent == nil and aurora:GetModel() == nil, "the live reindeer is gone")
check(run.folder:GetAttribute("AuroraCaughtBy") == player.UserId, "run records who caught it")
check(#run.itemsFolder:GetChildren() == itemsBefore + 1, "one cargo item appears")
local cargo
for _, item in run.itemsFolder:GetChildren() do
	if item:GetAttribute("ItemId") == "AuroraReindeer" then
		cargo = item
	end
end
check(cargo ~= nil, "it becomes AuroraReindeer cargo")
check(cargo:GetAttribute("SellValue") == def.Sell, "cargo sells for its full value")
check(cargo:GetAttribute("Draggable") == true, "cargo can be dragged to the train")
check(flatDistance(cargo.Position, catchAt) < 1, "cargo lies where it was caught")
check(
	cargo:FindFirstChild("Antler") ~= nil and cargo:FindFirstChild("Rope") ~= nil,
	"cargo looks like a tied-up reindeer"
)
check(aurora:Catch(player) == false, "can't catch it twice")
-- The run card picks the catch up, and Jingle Bucks earned only ever counts income.
local BetaRunReport = Engine.require(SSS.Gameplay.BetaRunReport)
check(BetaRunReport.Build(run).auroraCaught == true, "run report records the Aurora Reindeer catch")
local earnedBefore = BetaRunReport.Count(run, "BucksEarned")
RunUtil.AddBucks(run, 300)
RunUtil.SpendBucks(run, 100)
check(BetaRunReport.Build(run).bucksEarned == earnedBefore + 300, "bucks earned counts income, not spending")

-- 7. It keeps out of rivers and ridge rock while fleeing.
local riverSite, tunnelSite
for _, site in CrossingBuilder.Sites do
	if site.kind == "River" and not riverSite then
		riverSite = site
	elseif site.kind == "Tunnel" and not tunnelSite then
		tunnelSite = site
	end
end
local g0 = CrossingBuilder.RiverGap(riverSite)
aurora:SpawnAt(Vector3.new(laneX + 70, 0, g0 - 6))
root = aurora:GetModel().PrimaryPart
placePlayer(Vector3.new(laneX + 70, 3, g0 - 20)) -- chase it toward the water
frames(60)
check(root.Position.Z <= g0, "fleeing doesn't take it onto the river ice")
aurora:SpawnAt(Vector3.new(laneX + 30, 0, tunnelSite.z - CrossingBuilder.RIDGE_HALF - 8))
root = aurora:GetModel().PrimaryPart
placePlayer(Vector3.new(laneX + 30, 3, tunnelSite.z - CrossingBuilder.RIDGE_HALF - 22)) -- chase it at the ridge
for _ = 1, 4 do
	frames(15)
	check(
		not run.world:IsInsideRock(Vector3.new(root.Position.X, 0, root.Position.Z)),
		"fleeing never takes it into ridge rock"
	)
end

-- 8. Left behind, it fades into the northern lights.
aurora:SpawnAt(Vector3.new(laneX + 80, 0, run.train:RearZ() - Config.VanishBehind - 40))
local left = aurora:GetModel()
aurora:Step(0.25)
check(aurora:GetState() == "Gone", "it vanishes once the train is well past")
check(aurora:GetModel() == nil, "its model is released (fading out)")
task.wait(2)
check(left.Parent == nil, "the faded model is cleaned up")

RunManager.EndRun(runId, true, "aurora checked")
task.wait(8.5)
frames(2)
check(#Engine.warnings == 0, "zero warnings during ExpressAurora")
print(`\n{passed} aurora checks passed.`)
