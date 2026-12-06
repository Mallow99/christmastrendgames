--!nocheck
-- The optional departure walkthrough: Load presents -> Put coal in Magic Stove -> Drive.
local Engine = require("./support/ExpressEngine")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, require("@lune/process").cwd)
local RunService = game:GetService("RunService")
local modules = game:GetService("ServerScriptService").Gameplay
local manager = Engine.require(modules.RunManager)
local drag = Engine.require(modules.ItemDragService)
local guide = Engine.require(modules.StarterGuide)
local config = Engine.require(modules.ExpressConfig)
local p = Engine.newPlayer(game, 4420, "GuideTester")
local run = assert(manager.GetRun(manager.StartRun({ p }, { difficulty = "Normal" })))
task.wait()
local function step()
	return run.folder:GetAttribute("StarterStep")
end
assert(step() == "Load", "departure starts with loading presents onto the sleigh")
assert(run.presents:CountAboard() == 0, "starting presents wait on the depot loading dock")

local gift: any = nil
for _, item in run.itemsFolder:GetChildren() do
	if item:GetAttribute("ItemId") == "Present" then
		gift = item
		break
	end
end
assert(gift ~= nil, "staged present spawned at depot")
p.Character:PivotTo(gift.CFrame)
assert(drag.Grab(p, gift), "staged present can be grabbed with physics")
local caboose = run.train:GetCars()[2]
gift.Position = caboose.PrimaryPart.Position + roblox.Vector3.new(0, 1.5, 0)
p.Character:PivotTo(caboose.PrimaryPart.CFrame)
assert(drag.Drop(p), "dropping a present onto the sleigh welds it aboard")
assert(step() == "Fuel" and run.presents:CountAboard() == 1, "loading a present advances guide to Fuel")

local coal = assert(run.itemsFolder:FindFirstChild(config.StarterGuide.FuelItem))
local oldFuel = 1
run.train.fuel = oldFuel
p.Character:PivotTo(coal.CFrame)
assert(drag.Grab(p, coal), "starter coal can be grabbed with physics")
coal.Position = run.train:GetFurnaceMouth().Position
p.Character:PivotTo(run.train:GetFurnaceMouth().CFrame * roblox.CFrame.new(0, 0, -2))
RunService.Heartbeat:Fire(1 / 30)
assert(
	coal.Parent == nil and run.train.fuel > oldFuel and step() == "Drive",
	"putting held coal into the Magic Stove burns automatically without a button and advances to Drive"
)

run.train.speed = config.StarterGuide.DepartureSpeed
guide.Step(run)
assert(step() == nil, "moving ends the walkthrough")

local q = Engine.newPlayer(game, 4422, "SecondCrew")
local waiting = assert(manager.GetRun(manager.StartRun({ q }, { difficulty = "Normal" })))
Engine.clock += config.StarterGuide.Duration + 1
guide.Step(waiting)
assert(waiting.folder:GetAttribute("StarterStep") == nil, "waiting out the guide clears StarterStep")
assert(#Engine.warnings == 0, table.concat(Engine.warnings, "\n"))
print("8 starter walkthrough checks passed")
