--!nocheck
-- The optional first thirty seconds use real run actions, not UI observations.
local Engine = require("./support/ExpressEngine")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, require("@lune/process").cwd)
local modules = game:GetService("ServerScriptService").Gameplay
local manager = Engine.require(modules.RunManager)
local drag = Engine.require(modules.ItemDragService)
local factory = Engine.require(modules.ItemFactory)
local guide = Engine.require(modules.StarterGuide)
local config = Engine.require(modules.ExpressConfig)
local util = Engine.require(modules.RunUtil)
local p = Engine.newPlayer(game, 4420, "GuideTester")
local stranger = Engine.newPlayer(game, 4421, "Visitor")
stranger:LoadCharacterAsync()
local run = assert(manager.GetRun(manager.StartRun({ p }, { difficulty = "Normal" })))
task.wait()
local function step()
	return run.folder:GetAttribute("StarterStep")
end
assert(step() == "Sell", "departure starts with the starter sale")
local gift = assert(run.itemsFolder:FindFirstChild("StarterSale", true)).Parent
local sale = gift.StarterSale
local before = run.jingleBucks
p.Character:PivotTo(gift.CFrame + roblox.Vector3.new(100, 0, 0))
sale.Triggered:Fire(p)
stranger.Character:PivotTo(gift.CFrame)
sale.Triggered:Fire(stranger)
assert(gift.Parent and run.jingleBucks == before, "sale enforces crew ownership and reach")
p.Character:PivotTo(gift.CFrame)
sale.Triggered:Fire(p)
sale.Triggered:Fire(p)
assert(
	step() == "Pack"
		and not gift.Parent
		and run.jingleBucks == before + util.Payout(run, config.Items.Present.Sell),
	"sale pays once"
)
local coal = assert(run.itemsFolder:FindFirstChild(config.StarterGuide.FuelItem))
assert(drag.Store(p, coal) and step() == "Burn", "sacking coal advances the guide")
local present = factory.Spawn(run, "Present", p.Character.PrimaryPart.CFrame)
assert(drag.Store(p, present), "gift can be packed above the coal")
local oldFuel = run.train:GetFuelPercent()
assert(
	not drag.Fuel(p) and step() == "Burn" and p:GetAttribute("SackCount") == 2,
	"remote refueling leaves the Sack intact"
)
p.Character:PivotTo(run.train:GetFurnaceMouth().CFrame * roblox.CFrame.new(0, 0, -2))
assert(
	drag.Fuel(p) and step() == "Drive" and run.train:GetFuelPercent() > oldFuel,
	"Fuel burns packed coal near the stove"
)
assert(
	p:GetAttribute("SackCount") == 1 and not drag.Fuel(p),
	"quick fueling leaves the delivery gift in the Sack"
)
run.train.speed = config.StarterGuide.DepartureSpeed
guide.Step(run)
assert(step() == nil, "moving ends the walkthrough")

local q = Engine.newPlayer(game, 4422, "SecondCrew")
local waiting = assert(manager.GetRun(manager.StartRun({ q }, { difficulty = "Normal" })))
Engine.clock += config.StarterGuide.Duration + 1
guide.Step(waiting)
assert(
	waiting.folder:GetAttribute("StarterStep") == nil
		and not waiting.itemsFolder:FindFirstChild("StarterSale", true),
	"waiting out the guide removes its prompt"
)
assert(#Engine.warnings == 0, table.concat(Engine.warnings, "\n"))
print("10 starter walkthrough checks passed")
