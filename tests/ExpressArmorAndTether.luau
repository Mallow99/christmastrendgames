--!nocheck
-- Sprint 5 tests: FrostChestplate armor tier (55% combined mitigation), visible 3D ExpressArmor_* models on equip
-- and cleanup on elimination, Reindeer TetherPrompt follow & despawn immunity, and NightBandit sightline FX.
--   lune run tests/ExpressArmorAndTether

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
local ItemFactory = Engine.require(SSS.Gameplay.ItemFactory)
local CrewService = Engine.require(SSS.Gameplay.CrewService)
local DebugCommands = Engine.require(SSS.Gameplay.DebugCommands)

RunManager.Start()
check(ExpressConfig.Items.FrostChestplate ~= nil, "FrostChestplate defined in ExpressConfig.Items")
check(ExpressConfig.Armor.FrostChestplate == 0.20, "FrostChestplate gives 20% mitigation")
check(ExpressConfig.Outfitter.FrostChestplate == 220, "FrostChestplate priced in Outfitter")

local player = Engine.newPlayer(game, 988, "ArmoredRider")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "Sprint 5 test run started")
frames(5)

-- Equip all 3 armor tiers via UsePrompt -> attaches visible 3D ExpressArmor_* models + absorbs 55%.
for _, slot in { "KnitHelmet", "PaddedCoat", "FrostChestplate" } do
	local item = ItemFactory.Spawn(run, slot, player.Character:GetPivot())
	check(item ~= nil and item:FindFirstChild("UsePrompt") ~= nil, `{slot} spawned with UsePrompt`)
	item.UsePrompt.Triggered:Fire(player)
	check(player:GetAttribute(slot) == true, `{slot} attribute set`)
	check(
		player.Character:FindFirstChild("ExpressArmor_" .. slot) ~= nil,
		`visible ExpressArmor_{slot} attached to character`
	)
end

local hpBefore = player.Character.Humanoid.Health
CrewService.DamagePlayer(run, player, 100, nil)
local loss = hpBefore - player.Character.Humanoid.Health
check(math.abs(loss - 45) < 0.05, `full armor set mitigates 55% damage (took {loss})`)

-- Eliminating player clears armor attributes and 3D armor models.
CrewService.Eliminate(run, player, "soak test")
for _, slot in { "KnitHelmet", "PaddedCoat", "FrostChestplate" } do
	check(player:GetAttribute(slot) == nil, `{slot} cleared on elimination`)
	check(player.Character:FindFirstChild("ExpressArmor_" .. slot) == nil, `ExpressArmor_{slot} removed`)
end

-- Tether a wild Reindeer -> follows advancing train and survives past rearCutoff.
local mount = run.reindeer:SpawnAt(CFrame.new(run.laneX + 18, ExpressConfig.Track.GroundY, 20), false)
local tetherPrompt = mount.PrimaryPart:FindFirstChild("TetherPrompt")
check(tetherPrompt ~= nil, "Reindeer spawns with TetherPrompt")
local teammate = Engine.newPlayer(game, 989, "Wrangler")
RunManager.EndRun(runId, true, "cleanup 1")
task.wait(8.5)
frames(2)

local runId2 = RunManager.StartRun({ teammate }, { difficulty = "Normal" })
local run2 = RunUtil.GetRun(runId2)
frames(5)
local mount2 = run2.reindeer:SpawnAt(CFrame.new(run2.laneX + 18, ExpressConfig.Track.GroundY, -600), false)
local tether2 = mount2.PrimaryPart:FindFirstChild("TetherPrompt")
tether2.Triggered:Fire(teammate)
check(mount2:GetAttribute("Tethered") == true, "TetherPrompt sets Tethered = true")
local beforeZ = mount2.PrimaryPart.Position.Z
run2.train.z = 200
run2.reindeer:Step(0.5)
check(mount2.Parent ~= nil, "tethered reindeer does not despawn past rearCutoff")
check(mount2.PrimaryPart.Position.Z > beforeZ + 10, "tethered reindeer trots forward toward train")

-- NightBandit musket telegraph emits a sightline Tracer alongside red Telegraph.
local bandit = run2.enemies:Spawn(
	"NightBandit",
	teammate.Character:GetPivot() * CFrame.new(0, 0, -25),
	{ forced = true }
)
check(bandit ~= nil, "NightBandit spawned")
local actor = run2.enemies:GetEnemy(bandit)
local fxBefore = #(Engine.fired.ExpressFx or {})
run2.enemies:_fireMusket(actor, {
	kind = "Player",
	player = teammate,
	car = nil,
	position = teammate.Character:GetPivot().Position,
	distance = 25,
})
local sawTracer, sawTelegraph = false, false
for index = fxBefore + 1, #(Engine.fired.ExpressFx or {}) do
	local kind = Engine.fired.ExpressFx[index].payload.kind
	if kind == "Tracer" then
		sawTracer = true
	elseif kind == "Telegraph" then
		sawTelegraph = true
	end
end
check(sawTracer and sawTelegraph, "NightBandit _fireMusket emits sightline Tracer + Telegraph")

-- Sprint 10 Dead Rails dev commands (/armor, /reindeer, /rudolph, /bounty, /storm).
Engine.method("IsStudio", function()
	return true
end, "RunService")
for _, cmd in { "/armor", "/reindeer", "/rudolph", "/bounty", "/storm" } do
	local res = DebugCommands.Execute(teammate, cmd)
	check(type(res) == "string" and string.find(res, "failed", 1, true) == nil, `{cmd} succeeds: {res}`)
end
check(teammate:GetAttribute("FrostChestplate") == true, "/armor equips FrostChestplate")
check(
	teammate.Character:FindFirstChild("ExpressArmor_FrostChestplate") ~= nil,
	"/armor attaches 3D FrostChestplate"
)

RunManager.EndRun(runId2, true, "sprint 5 complete")
task.wait(8.5)
frames(2)
check(#Engine.warnings == 0, "zero warnings during ExpressArmorAndTether")
print(`\n{passed} armor & tether checks passed.`)
