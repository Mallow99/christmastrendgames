--!nocheck
-- Regression tests for physics-first carry, drop-in Magic Stove fueling (no burn button),
-- and the North Pole Starting Depot (platform spawn, starting cash shop shelf, un-welded presents).
--   lune run tests/ExpressPhysicsDepot

local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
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
local ItemDragService = Engine.require(SSS.Gameplay.ItemDragService)
local ItemFactory = Engine.require(SSS.Gameplay.ItemFactory)

check(
	table.find(ExpressConfig.BaseLoadout, "Sack") ~= nil
		and table.find(ExpressConfig.BaseLoadout, "SnowShovel") ~= nil,
	'BaseLoadout starts with the Sack inventory bag and the SnowShovel (playtest 1: "no bag?")'
)

RunManager.Start()
local player = Engine.newPlayer(game, 998, "DepotTester")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "Starting depot test run created")
frames(5)

local backpack = player:FindFirstChildOfClass("Backpack")
check(
	backpack ~= nil and backpack:FindFirstChild("Sack") ~= nil,
	"Player spawns with the Sack in their Backpack"
)

local mouth = assert(run.train:GetFurnaceMouth())
check(mouth:FindFirstChild("StokePrompt") == nil, "Magic Stove FurnaceMouth has no StokePrompt button")
check(
	run.train:GetLocomotive():FindFirstChild("FurnaceHopper") ~= nil,
	"Locomotive builds FurnaceHopper collar around Magic Stove"
)

local depot = run.world.featuresFolder:FindFirstChild("StartDepot")
check(
	depot ~= nil
		and depot:FindFirstChild("DepotPlatform") ~= nil
		and depot:FindFirstChild("PresentDock") ~= nil
		and depot:FindFirstChild("CoalBin") ~= nil
		and depot:FindFirstChild("BoardingBridge") ~= nil
		and depot:FindFirstChild("DepartureArch") ~= nil,
	"StartDepot builds platform, dock, coal bin, boarding bridges, and departure arch"
)

local root = RunUtil.GetRoot(player)
check(
	root ~= nil and root.Position.X > run.laneX + 10 and root.Position.Y >= 3.5,
	"Player spawns on the Starting Depot platform"
)
run.enemies:Step(30)
check(run.enemies.count == 0, "Starting Depot stays safe from ambient enemy spawns before departure")
check(
	run.jingleBucks == ExpressConfig.Difficulty.Normal.StartBucks,
	"Player starts with full Normal difficulty starting cash ($200 JB)"
)

local shelves = run.folder:FindFirstChild("ShopShelves")
local depotShelf = shelves and shelves:FindFirstChild("ShopShelf_Depot")
local coalDisplay = depotShelf and depotShelf:FindFirstChild("Display_Coal")
check(
	depotShelf ~= nil and coalDisplay ~= nil and coalDisplay:FindFirstChild("BuyPrompt") ~= nil,
	"Depot Outfitter shelf sells starter Coal on the platform"
)

-- Fuel is bought, never free: no coal waits at the depot, and the starting fuel alone can't reach the first stop.
local freeCoal = 0
for _, child in run.itemsFolder:GetChildren() do
	local id = child:GetAttribute("ItemId")
	if id == "Coal" or id == "Firewood" or id == "StarlightCoal" then
		freeCoal += 1
	end
end
check(freeCoal == 0, "No free fuel waits at the depot")
check(
	run.train.fuel <= ExpressConfig.Fuel.Start and run.train.fuel > ExpressConfig.Fuel.Start - 2,
	`The train starts with only its starting fuel ({run.train.fuel})`
)
local fullSpeed = ExpressConfig.Train.Speeds.FULL
local studsPerFuel = fullSpeed / ExpressConfig.Fuel.BurnPerSecond.FULL
local firstStopZ = ExpressConfig.SafeZones.Stations[1].Z
local sackFuel = ExpressConfig.Items.Coal.Fuel
check(
	ExpressConfig.Fuel.Start * studsPerFuel < firstStopZ,
	`starting fuel ({ExpressConfig.Fuel.Start}) can't reach the first stop at {firstStopZ / 1000} km without buying coal`
)
check(
	(ExpressConfig.Fuel.Start + sackFuel) * studsPerFuel > firstStopZ,
	"one bought sack of coal is enough to reach the first stop"
)
check(
	(ExpressConfig.Fuel.Start + 2 * sackFuel) * studsPerFuel / ExpressConfig.Difficulty.Nightmare.FuelBurn
		> firstStopZ,
	"on Nightmare (faster burn) two bought sacks reach the first stop"
)
check(
	ExpressConfig.Difficulty.Nightmare.StartBucks >= 2 * ExpressConfig.Depot.CoalPrice,
	"even Nightmare's starting cash buys two sacks of coal"
)

-- Buying coal at the Coal Bin drops it into the bin and charges the crew.
local coalBin = depot:FindFirstChild("CoalBin")
local itemsBeforeBuy = #run.itemsFolder:GetChildren()
local bucksBeforeBuy = run.jingleBucks
coalDisplay.BuyPrompt.Triggered:Fire(player)
local boughtCoal = nil
for _, child in run.itemsFolder:GetChildren() do
	if child:GetAttribute("ItemId") == "Coal" then
		boughtCoal = child
	end
end
check(
	run.jingleBucks == bucksBeforeBuy - ExpressConfig.Depot.CoalPrice
		and #run.itemsFolder:GetChildren() == itemsBeforeBuy + 1,
	"Buying coal at the depot charges the coal price and spawns one sack"
)
check(
	boughtCoal ~= nil
		and math.abs(boughtCoal.Position.X - coalBin.Position.X) < 2.2
		and math.abs(boughtCoal.Position.Z - coalBin.Position.Z) < 2.7,
	"Bought coal lands in the Coal Bin"
)
-- ...and burning it in the Magic Stove adds its fuel.
local fuelBeforeBurn = run.train.fuel
check(ItemDragService.Grab(player, boughtCoal), "Player picks up the bought coal")
boughtCoal.Position = run.train:GetFurnaceMouth().Position
frames(3)
check(
	boughtCoal.Parent == nil and math.abs(run.train.fuel - (fuelBeforeBurn + sackFuel)) < 1,
	`Burning a bought sack adds {sackFuel} fuel ({fuelBeforeBurn} -> {run.train.fuel})`
)
local broke = run.jingleBucks
run.jingleBucks = 10
local itemsWhenBroke = #run.itemsFolder:GetChildren()
coalDisplay.BuyPrompt.Triggered:Fire(player)
check(
	run.jingleBucks == 10 and #run.itemsFolder:GetChildren() == itemsWhenBroke,
	"A crew that can't afford coal is refused"
)
run.jingleBucks = broke

-- Nothing bought at the depot sells back for more than it costs.
for _, display in depotShelf:GetChildren() do
	local id, price = display:GetAttribute("ShopItemId"), display:GetAttribute("ShopPrice")
	if id then
		check(ExpressConfig.Items[id].Sell < price, `{id} sells for less than its {price} JB price`)
	end
end

-- Only one buy prompt is in reach anywhere on the depot platform.
local platform = depot:FindFirstChild("DepotPlatform")
local counter = depotShelf:FindFirstChild("ShelfCounter")
local buyPrompts = {}
for _, d in depotShelf:GetDescendants() do
	if d:IsA("ProximityPrompt") and d.Name == "BuyPrompt" then
		table.insert(buyPrompts, d)
	end
end
check(#buyPrompts >= 7, "the depot has coal plus six supplies for sale")
local crowded = 0
local top = platform.Position.Y + platform.Size.Y / 2 + 3
for x = platform.Position.X - platform.Size.X / 2, platform.Position.X + platform.Size.X / 2, 0.5 do
	for z = platform.Position.Z - platform.Size.Z / 2, platform.Position.Z + platform.Size.Z / 2, 0.5 do
		local d = Vector3.new(x, top, z) - counter.Position
		local insideCounter = math.abs(d.X) < counter.Size.X / 2 + 0.5
			and math.abs(d.Z) < counter.Size.Z / 2 + 0.5
		if not insideCounter then
			local inReach = 0
			for _, prompt in buyPrompts do
				if
					(prompt.Parent.Position - Vector3.new(x, top, z)).Magnitude
					<= prompt.MaxActivationDistance
				then
					inReach += 1
				end
			end
			if inReach > 1 then
				crowded += 1
			end
		end
	end
end
check(crowded == 0, `no spot on the depot platform has two buy prompts in reach ({crowded} crowded)`)

-- The depot sell pad buys loot like a station's.
local sellPad = depot:FindFirstChild("DepotSellPad")
check(sellPad ~= nil, "The depot has a sell pad")
local loot = assert(ItemFactory.Spawn(run, "Firewood", CFrame.new(sellPad.Position + Vector3.new(0, 1.5, 0))))
loot.Anchored = true
local bucksBeforeSale = run.jingleBucks
frames(30)
check(
	loot.Parent == nil and run.jingleBucks > bucksBeforeSale,
	`Loot dropped on the depot sell pad is sold ({bucksBeforeSale} -> {run.jingleBucks} JB)`
)

local depotPresents = 0
local firstPresent = nil
for _, child in run.itemsFolder:GetChildren() do
	if child:GetAttribute("DepotCargo") == true then
		depotPresents += 1
		if not firstPresent then
			firstPresent = child
		end
	end
end
check(
	depotPresents == ExpressConfig.Presents.StartAboard and run.presents:CountAboard() == 0,
	"All starting presents begin un-welded on the depot Gift Loading Dock"
)
check(
	firstPresent ~= nil and not firstPresent.Anchored and firstPresent:FindFirstChild("ItemWeld") == nil,
	"Staged presents are unanchored physical objects"
)

player.Character:PivotTo(firstPresent.CFrame)
check(ItemDragService.Grab(player, firstPresent), "Player grabs staged present with physics")
local caboose = run.train:GetCars()[2]
firstPresent.Position = caboose.PrimaryPart.Position + Vector3.new(0, 1.5, 0)
player.Character:PivotTo(caboose.PrimaryPart.CFrame)
check(ItemDragService.Drop(player), "Dropping carried present onto the sleigh welds it aboard")
check(
	run.presents:CountAboard() == 1 and firstPresent:GetAttribute("Welded") == true,
	"Dropped present registers aboard and stays welded"
)

-- Shoving held coal into Magic Stove burns automatically via Heartbeat without any Drop/Fuel call.
run.train.fuel = 10
local heldCoal = assert(ItemFactory.Spawn(run, "Coal", player.Character.PrimaryPart.CFrame))
check(ItemDragService.Grab(player, heldCoal), "Player grabs coal for held stove test")
heldCoal.Position = mouth.Position
player.Character:PivotTo(mouth.CFrame * CFrame.new(0, 0, -2))
frames(3)
check(
	heldCoal.Parent == nil and run.train.fuel > 10 and ItemDragService.GetHeld(player) == nil,
	"Held coal placed into Magic Stove burns automatically with zero button press"
)

-- Throwing or dropping loose coal into Magic Stove mouth also burns automatically.
local afterHeldBurn = run.train.fuel
local looseCoal = assert(ItemFactory.Spawn(run, "Coal", mouth.CFrame * CFrame.new(0, 0, -0.5)))
looseCoal.Anchored = false
looseCoal:SetAttribute("LastHeldBy", player.UserId)
frames(5)
check(
	looseCoal.Parent == nil and run.train.fuel > afterHeldBurn,
	"Loose/tossed coal entering Magic Stove burns automatically"
)

-- Drive it: on starting fuel alone the train runs dry before the first stop; with one bought sack it gets there.
local function driveFrom(fuel)
	local train = run.train
	local savedBlockers = table.clone(train.blockers)
	table.clear(train.blockers)
	train.z = ExpressConfig.Track.StartZ
	train.speed = 0
	train.fuel = fuel
	train:SetThrottle("FULL", player)
	local seconds = 0
	while train.fuel > 0 and train:FrontZ() < firstStopZ and seconds < 600 do
		train:Step(0.25)
		seconds += 0.25
	end
	local reached = train:FrontZ()
	train:SetThrottle("STOP", nil)
	train.speed = 0
	for id, z in savedBlockers do
		train.blockers[id] = z
	end
	return reached
end
local dryAt = driveFrom(ExpressConfig.Fuel.Start)
check(
	dryAt < firstStopZ,
	`driving on starting fuel alone runs dry at {math.floor(dryAt)} studs, before the first stop`
)
local withCoal = driveFrom(ExpressConfig.Fuel.Start + sackFuel)
check(
	withCoal >= firstStopZ,
	`with one bought sack the train reaches the first stop ({math.floor(withCoal)} studs)`
)
for _, message in Engine.warnings do
	check(false, "unexpected warning while driving: " .. message)
end

RunManager.EndRun(runId, false, "depot test complete")
check(#Engine.warnings == 0, "Zero warnings during ExpressPhysicsDepot")
print(`\n{passed} physics-depot checks passed.`)
