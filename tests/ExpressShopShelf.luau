--!nocheck
-- Sprint 11 tests: physical Safe Zone Outfitter shop shelves, floating price tags, station armor rotation,
-- Jingle Bucks purchase validation, CounterMat drop spawning, and /shelf dev command.
--   lune run tests/ExpressShopShelf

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

local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local ItemFactory = Engine.require(SSS.Gameplay.ItemFactory)
local DebugCommands = Engine.require(SSS.Gameplay.DebugCommands)

RunManager.Start()

local player = Engine.newPlayer(game, 995, "Shopper")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "shop shelf run started")
frames(5)

-- Dock at Station 1 -> auto-builds ShopShelf_1 under run.folder.ShopShelves.
local station1 = run.route.stations[1]
run.train.z = station1.z + 5
run.train.speed = 0
run.train:SetThrottle("STOP", nil)
run.train:_layout(true)
frames(15)

local shelvesFolder = run.folder:FindFirstChild("ShopShelves")
local shelf1 = shelvesFolder and shelvesFolder:FindFirstChild("ShopShelf_1")
check(shelf1 ~= nil, "Station 1 docking auto-builds ShopShelf_1")

local rodDisplay = shelf1:FindFirstChild("Display_LightningRod")
local ammoDisplay = shelf1:FindFirstChild("Display_AmmoBox")
local helmetDisplay = shelf1:FindFirstChild("Display_KnitHelmet")
local sheriffBoard = shelf1:FindFirstChild("SheriffBoard")
check(
	rodDisplay ~= nil and rodDisplay:FindFirstChild("BuyPrompt") ~= nil,
	"LightningRod displayed with BuyPrompt"
)
check(ammoDisplay ~= nil, "Gunsmith AmmoBox displayed on shelf")
check(helmetDisplay ~= nil, "Station 1 shelf rotates armor slot to KnitHelmet")
check(
	sheriffBoard ~= nil and sheriffBoard:FindFirstChild("TurnInPrompt") ~= nil,
	"SheriffBoard built with TurnInPrompt"
)

-- The longer counter (one buy prompt in reach at a time) must still stand clear of the station and the track.
local shelfCounter = shelf1:FindFirstChild("ShelfCounter")
local shelfBlockers = {}
for _, part in
	game:GetService("Workspace")
		:GetPartBoundsInBox(shelfCounter.CFrame, shelfCounter.Size + Vector3.new(2, 0, 2))
do
	if
		part.CanCollide
		and not part:IsDescendantOf(shelf1)
		and not part:IsDescendantOf(run.itemsFolder)
		and part.Name ~= "Terrain"
		and not string.find(part.Name, "Ground", 1, true)
		and not string.find(part.Name, "Snow", 1, true)
	then
		table.insert(shelfBlockers, part:GetFullName())
	end
end
check(
	#shelfBlockers == 0,
	"the station Outfitter counter is clear of other parts: " .. table.concat(shelfBlockers, ", ")
)
local shelfPrompts = {}
for _, display in shelf1:GetChildren() do
	local prompt = display:FindFirstChild("BuyPrompt")
	if prompt then
		table.insert(shelfPrompts, display)
	end
end
local closestPair = math.huge
for i, a in shelfPrompts do
	for j, b in shelfPrompts do
		if i < j then
			closestPair = math.min(closestPair, (a.Position - b.Position).Magnitude)
		end
	end
end
check(
	#shelfPrompts == 6 and closestPair >= 4.5 and shelfPrompts[1].BuyPrompt.MaxActivationDistance <= 3,
	`Outfitter stands are {string.format("%.1f", closestPair)} studs apart with a short reach (one prompt at a time)`
)

-- Try buying with 0 JB -> rejected cleanly.
run.jingleBucks = 0
local itemsBefore = #run.itemsFolder:GetChildren()
rodDisplay.BuyPrompt.Triggered:Fire(player)
check(run.jingleBucks == 0, "purchase rejected cleanly with insufficient JB")
check(#run.itemsFolder:GetChildren() == itemsBefore, "no item spawned on failed purchase")

-- Add 200 JB and buy LightningRod (85 JB) -> deducts JB and spawns physical LightningRod.
RunUtil.AddBucks(run, 200)
rodDisplay.BuyPrompt.Triggered:Fire(player)
check(
	run.jingleBucks == 200 - ExpressConfig.StormDefenses.LightningRodCost,
	"successful shelf purchase deducts exact JB price"
)
local spawnedRod = nil
for _, child in run.itemsFolder:GetChildren() do
	if child:GetAttribute("ItemId") == "LightningRod" then
		spawnedRod = child
		break
	end
end
check(
	spawnedRod ~= nil
		and spawnedRod:GetAttribute("Draggable") == true
		and spawnedRod:GetAttribute("LightningRod") == true,
	"purchased LightningRod spawns as draggable physical item"
)

-- Station 3 rotates armor tier to FrostChestplate (220 JB).
local shelf3 = (run :: any).shopShelves:EnsureStationShelf(
	3,
	Vector3.new(run.laneX - 24, ExpressConfig.Track.GroundY, 28000)
)
check(
	shelf3 ~= nil and shelf3:FindFirstChild("Display_FrostChestplate") ~= nil,
	"Station 3 shelf rotates to FrostChestplate"
)

-- SheriffBoard turn-in: 0 badges nearby -> no payout; with OutlawBadge -> 1.5x JB + 5 Ornaments.
local jbBeforeEmpty = run.jingleBucks
sheriffBoard.TurnInPrompt.Triggered:Fire(player)
check(run.jingleBucks == jbBeforeEmpty, "SheriffBoard ignores empty turn-in cleanly")

local badge = ItemFactory.Spawn(run, "OutlawBadge", sheriffBoard.CFrame)
check(badge ~= nil, "spawned OutlawBadge near SheriffBoard")
local jbBeforeTurnIn = run.jingleBucks
local ornBeforeTurnIn = run.ornaments
sheriffBoard.TurnInPrompt.Triggered:Fire(player)
check(
	run.jingleBucks == jbBeforeTurnIn + math.round(ExpressConfig.Items.OutlawBadge.Sell * 1.5),
	"SheriffBoard pays 1.5x JB bonus on OutlawBadge turn-in"
)
check(run.ornaments == ornBeforeTurnIn + 5, "SheriffBoard awards +5 Ornaments on turn-in")
check(badge.Parent == nil, "turned-in OutlawBadge consumed")

-- /shelf dev command creates custom ad-hoc counter.
Engine.method("IsStudio", function()
	return true
end, "RunService")
local cmdOut = DebugCommands.Execute(player, "/shelf")
check(
	type(cmdOut) == "string" and string.find(cmdOut, "Outfitter", 1, true) ~= nil,
	"/shelf dev command succeeds"
)

RunManager.EndRun(runId, true, "shelf clear")
task.wait(8.5)
frames(2)
check(#Engine.warnings == 0, "zero warnings during ExpressShopShelf")
print(`\n{passed} shop shelf checks passed.`)
