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

-- There is no free coal: the crew buys its first sack at the depot's Coal Bin.
local function buyCoal(r, buyer)
	assert(
		r.itemsFolder:FindFirstChild(config.StarterGuide.FuelItem) == nil,
		"no free coal waits at the depot"
	)
	r.folder.ShopShelves.ShopShelf_Depot.Display_Coal.BuyPrompt.Triggered:Fire(buyer)
	return assert(r.itemsFolder:FindFirstChild(config.StarterGuide.FuelItem), "bought coal lands in the bin")
end
local coal = buyCoal(run, p)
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

local stoker = Engine.newPlayer(game, 4423, "Stoker")
local loader = Engine.newPlayer(game, 4424, "Loader")
local coop = assert(manager.GetRun(manager.StartRun({ stoker, loader }, { difficulty = "Normal" })))
task.wait()
local earlyCoal = buyCoal(coop, stoker)
local stove = assert(coop.train:GetFurnaceMouth())
stoker.Character:PivotTo(earlyCoal.CFrame)
assert(drag.Grab(stoker, earlyCoal))
earlyCoal.Position = stove.Position
stoker.Character:PivotTo(stove.CFrame * roblox.CFrame.new(0, 0, -2))
RunService.Heartbeat:Fire(1 / 30)
assert(earlyCoal.Parent == nil, "the first crew member fuels the stove")
assert(
	coop.folder:GetAttribute("StarterStep") == "Load",
	"fueling first keeps the outstanding loading objective"
)

local lateGift = assert(coop.itemsFolder:FindFirstChild("Present"))
loader.Character:PivotTo(lateGift.CFrame)
assert(drag.Grab(loader, lateGift))
local coopCab = coop.train:GetCars()[2].PrimaryPart
lateGift.Position = coopCab.Position + roblox.Vector3.new(0, 1.5, 0)
loader.Character:PivotTo(coopCab.CFrame)
assert(
	drag.Drop(loader) and coop.presents:CountAboard() == 1,
	"the second crew member loads the first present"
)
assert(coop.folder:GetAttribute("StarterStep") == "Drive", "the crew is ready to drive after both objectives")

local tips = Engine.require(modules.HintService).Tips
assert(string.find(tips.Fuel, "Magic Stove", 1, true), "the fuel tip points new players to the working stove")
assert(not string.find(tips.Fuel, "Sack", 1, true), "the fuel tip works without a starting sack")
assert(#Engine.warnings == 0, table.concat(Engine.warnings, "\n"))
print("Starter walkthrough passed for solo and co-op in both objective orders")
