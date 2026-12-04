--!nocheck
-- Dropped Sack piles (Gameplay/SackPile via ItemDragService's EmptySack hook): an eliminated player's Sack spills
-- into one marked heap at their feet; on a car it rides with the train; the marker counts down as items are
-- carried off and clears with a toast; a ground heap left far behind loses its marker; an empty Sack drops
-- nothing.
--   lune run tests/ExpressSackPile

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

local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local CrewService = Engine.require(SSS.Gameplay.CrewService)
local ItemDragService = Engine.require(SSS.Gameplay.ItemDragService)
local ItemFactory = Engine.require(SSS.Gameplay.ItemFactory)
local SackPile = Engine.require(SSS.Gameplay.SackPile)

RunManager.Start()
local ground = Engine.newPlayer(game, 993, "Packrat")
local rider = Engine.newPlayer(game, 992, "Stowaway")
local empty = Engine.newPlayer(game, 991, "Lightfoot")
local runId = RunManager.StartRun({ ground, rider, empty }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "sack pile run started")
frames(5)

local toasts = {}
local realToast = RunUtil.Toast
RunUtil.Toast = function(r, text, tone)
	table.insert(toasts, text)
	return realToast(r, text, tone)
end
local function toastWith(fragment)
	for _, text in toasts do
		if string.find(text, fragment, 1, true) then
			return true
		end
	end
	return false
end

local function pack(player, ids)
	local root = player.Character.PrimaryPart
	for _, id in ids do
		local item = ItemFactory.Spawn(run, id, root.CFrame * CFrame.new(0, 0, -2))
		check(ItemDragService.Store(player, item), `{player.Name} packs a {id}`)
	end
	check(player:GetAttribute("SackCount") == #ids, `{player.Name}'s Sack holds {#ids}`)
end
local function pileOf(player)
	for _, child in run.folder:GetChildren() do
		if child.Name == "SackPile" and child:GetAttribute("OwnerUserId") == player.UserId then
			return child
		end
	end
	return nil
end
local function droppedBy(player)
	local list = {}
	for _, item in run.itemsFolder:GetChildren() do
		if item:GetAttribute("DroppedBy") == player.UserId then
			table.insert(list, item)
		end
	end
	return list
end

-- 1. Off the train: a marked, anchored heap at the player's feet.
local laneX = run.laneX
local frontZ = run.train:FrontZ()
ground.Character:PivotTo(CFrame.new(laneX + 40, 3, frontZ - 10))
local ids = { "Coal", "AmmoBox", "Medkit", "GiftCrate", "Firewood", "Bandage", "HotCocoa" }
pack(ground, ids)
local feet = ground.Character.PrimaryPart.Position - Vector3.new(0, 3, 0)
CrewService.Eliminate(run, ground, "tripped over a reindeer")
check(ground:GetAttribute("SackCount") == 0, "the Sack is emptied")
local pile = pileOf(ground)
check(pile ~= nil, "a SackPile marker appears")
check(
	pile:FindFirstChild("PileBeam") ~= nil and pile:FindFirstChild("EmptySack") ~= nil,
	"marker: open sack and light beam"
)
local label = pile.PileAnchor:FindFirstChildOfClass("BillboardGui")
check(
	label ~= nil and label.AlwaysOnTop and label.MaxDistance >= 500,
	"label readable from far down the line"
)
check(
	string.find(label:FindFirstChildOfClass("TextLabel").Text, "Packrat's Sack · 7 items", 1, true) ~= nil,
	"label names the owner and count"
)
check(pile:GetAttribute("OnCar") == false, "ground heap is not on a car")
local items = droppedBy(ground)
check(#items == #ids, "every packed item spilled")
for _, item in items do
	local flat = Vector3.new(item.Position.X - feet.X, 0, item.Position.Z - feet.Z).Magnitude
	check(flat < 4, `{item.Name} lands in the heap ({string.format("%.1f", flat)} studs)`)
	check(item.Anchored, `{item.Name} rests as anchored loot`)
	check(
		item.Position.Y > feet.Y and item.Position.Y < feet.Y + 4,
		`{item.Name} sits on the ground, not in the air`
	)
end
check(toastWith("Packrat's Sack spilled 7 items"), "the crew is told where to look")

-- Carry items off: the count drops; carrying the last one away clears the marker.
items[1]:Destroy()
items[2].CFrame = items[2].CFrame + Vector3.new(30, 0, 0)
frames(20)
check(pile:GetAttribute("Remaining") == 5, "marker counts what is left")
check(string.find(label:FindFirstChildOfClass("TextLabel").Text, "5 items", 1, true) ~= nil, "label updates")
for index = 3, #items do
	items[index]:Destroy()
end
frames(20)
check(pile.Parent == nil, "marker clears once the heap is recovered")
check(toastWith("Packrat's Sack was recovered"), "recovery is announced")

-- 2. Aboard: the heap welds to the car and rides with the train.
local car = run.train:GetCars()[2]
local floorTop = car.PrimaryPart.Position
rider.Character:PivotTo(CFrame.new(floorTop.X, floorTop.Y + 3, floorTop.Z))
check(
	run.train:GetCarAtPosition(rider.Character.PrimaryPart.Position - Vector3.new(0, 1.5, 0), 1.5) == car,
	"rider stands on a car"
)
pack(rider, { "Coal", "RepairPlanks", "AmmoBox" })
CrewService.Eliminate(run, rider, "fell asleep on the roof")
local carPile = pileOf(rider)
check(
	carPile ~= nil and carPile:GetAttribute("OnCar") == true,
	"a heap that falls aboard is marked as on the car"
)
local aboard = droppedBy(rider)
check(#aboard == 3, "all three items spilled aboard")
for _, item in aboard do
	local weld = item:FindFirstChild("ItemWeld")
	check(
		not item.Anchored and weld ~= nil and weld.Part0 == car.PrimaryPart,
		`{item.Name} is welded to the car`
	)
end
check(
	carPile.PileAnchor:FindFirstChild("PileWeld") ~= nil or carPile.PileBeam:FindFirstChild("PileWeld") ~= nil,
	"marker rides with the car"
)
local before = carPile.PileAnchor.Position
run.train.z += 120
run.train:_layout(true)
frames(3)
check((carPile.PileAnchor.Position - before).Magnitude > 100, "the marker moves with the train")
check(math.abs((aboard[1].Position - carPile.PileAnchor.Position).Magnitude) < 6, "the heap moves with it")

-- 3. A ground heap the train leaves far behind loses its marker.
empty.Character:PivotTo(CFrame.new(laneX - 50, 3, run.train:RearZ() - 30)) -- on the snow, off the train
local leftBehind = SackPile.Drop(run, empty, { { itemId = "Coal" } }, function(entry, cf)
	return ItemFactory.Spawn(run, entry.itemId, cf)
end)
check(leftBehind ~= nil, "a direct drop makes a marker")
local spot = leftBehind.PileAnchor.Position
run.train.z = spot.Z + SackPile.LEFT_BEHIND + 400
run.train:_layout(true)
frames(20)
check(
	leftBehind:GetAttribute("OnCar") == false and leftBehind.Parent == nil,
	"a ground heap far behind the train loses its marker"
)

-- 4. An empty Sack drops nothing.
check(SackPile.Drop(run, empty, {}, function()
	return nil
end) == nil, "an empty Sack makes no pile")
local markersBefore = 0
for _, child in run.folder:GetChildren() do
	if child.Name == "SackPile" then
		markersBefore += 1
	end
end
CrewService.Eliminate(run, empty, "had nothing on them")
local markersAfter = 0
for _, child in run.folder:GetChildren() do
	if child.Name == "SackPile" then
		markersAfter += 1
	end
end
check(markersAfter == markersBefore, "eliminating someone with an empty Sack adds no marker")

RunUtil.Toast = realToast
RunManager.EndRun(runId, true, "piles checked")
task.wait(8.5)
frames(30)
check(carPile.Parent == nil, "markers are cleaned up when the run ends")
check(#Engine.warnings == 0, "zero warnings during ExpressSackPile")
print(`\n{passed} sack pile checks passed.`)
