--!nocheck
-- Regression checks for car selection, actual damage feedback, and recoverable Sack cargo.
local Engine = require("./support/ExpressEngine")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, require("@lune/process").cwd)

local modules = game:GetService("ServerScriptService").Gameplay
local manager = Engine.require(modules.RunManager)
local crew = Engine.require(modules.CrewService)
local drag = Engine.require(modules.ItemDragService)
local factory = Engine.require(modules.ItemFactory)
local combat = Engine.require(modules.CombatService)
local p = Engine.newPlayer(game, 1250, "Conductor")
local run = manager.GetRun(manager.StartRun({ p }, { difficulty = "Normal" }))
assert(run, "crew starts")
task.wait()

local caboose = run.train:GetCars()[2]
local wall = assert(caboose:FindFirstChild("EndWall"))
local panel = factory.Spawn(run, "RepairPlanks", wall.CFrame * roblox.CFrame.new(0, 0, 0.6))
p.Character:PivotTo(panel.CFrame)
assert(drag.Weld(p, panel) and caboose:FindFirstChild("Fortification"), "planks select the car at a coupler")

local enemy = assert(run.enemies:Spawn("ElfZombie", roblox.CFrame.new(run.laneX + 25, 4, 400), {
	forced = true,
	elite = false,
}))
run.enemies.DamageFilter = function(_, amount)
	return amount / 4
end
local function lastHit()
	for index = #Engine.fired.ExpressFx, 1, -1 do
		local entry = Engine.fired.ExpressFx[index]
		if entry.player == p and entry.payload.kind == "Hitmarker" then
			return entry.payload
		end
	end
	return nil
end
combat.DamageEnemy(run, p, enemy, 40, "CandyCaneRifle", enemy.PrimaryPart.Position)
local impact = assert(lastHit(), "the shot reports a confirmed hit")
assert(impact.amount == 10, "damage popup reflects enemy mitigation")
run.enemies.DamageFilter = function()
	return 0
end
combat.DamageEnemy(run, p, enemy, 40, "CandyCaneRifle", enemy.PrimaryPart.Position)
assert(lastHit() == impact, "an immune enemy produces no damage popup")

local carRoot = caboose.PrimaryPart
local bandit = assert(run.enemies:Spawn("NightBandit", carRoot.CFrame * roblox.CFrame.new(-36, 1, 0), {
	forced = true,
	elite = false,
}))
local banditActor = run.enemies:GetEnemy(bandit)
local target = assert(run.enemies:_chooseTarget(banditActor))
assert(target.car == caboose, "bandit picks the caboose even with crew nearby")
local health = caboose:GetAttribute("Health")
run.enemies:_attack(banditActor, target, 5)
task.wait(0.65)
assert(caboose:GetAttribute("Health") < health, "unobstructed bandit fire damages the car")
local cover = Engine.Mock.new("Part", "BanditCover")
cover.Size = roblox.Vector3.new(1, 16, 16)
cover.CFrame = carRoot.CFrame * roblox.CFrame.new(-20, 0, 0)
cover.Parent = run.worldFolder
health = caboose:GetAttribute("Health")
run.enemies:_attack(banditActor, target, 15)
task.wait(0.65)
assert(caboose:GetAttribute("Health") == health, "terrain blocks the bandit's shot")
cover:Destroy()

local cargo = factory.Spawn(run, "CoalCrate", p.Character.PrimaryPart.CFrame * roblox.CFrame.new(0, 0, -2))
assert(drag.Grab(p, cargo) and p.Character.Humanoid.WalkSpeed < 16, "heavy crate slows its carrier")
assert(drag.Store(p) and p:GetAttribute("SackContents") == "Coal Crate", "Sack publishes named cargo")
local looseCount = #run.itemsFolder:GetChildren()
crew.Eliminate(run, p, "test")
assert(
	#run.itemsFolder:GetChildren() == looseCount + 1 and p:GetAttribute("SackCount") == 0,
	"death spills Sack contents"
)
crew.Eliminate(run, p, "again")
assert(#run.itemsFolder:GetChildren() == looseCount + 1, "repeat elimination does not duplicate items")
local heartbeat = game:GetService("RunService").Heartbeat
local function advanceTo(front)
	run.train.z = front
	run.train:_layout(true)
	for _ = 1, 3 do
		Engine.clock += 0.1
		heartbeat:Fire(0.1)
	end
end
advanceTo(4400)
assert(
	run.folder:GetAttribute("CrossingName") == "Frostwater Creek"
		and run.folder:GetAttribute("CrossingMetres") > 0,
	"run publishes the approaching bridge"
)
advanceTo(4700)
assert(run.folder:GetAttribute("CrossingMetres") == 0, "crossing is active over the river")
advanceTo(4900)
assert(run.folder:GetAttribute("CrossingName") == nil, "crossing clears after the bridge")
assert(#Engine.warnings == 0, table.concat(Engine.warnings, "\n"))
print("13 trail polish checks passed")
