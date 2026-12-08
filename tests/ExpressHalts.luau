--!nocheck
-- Stop variety (playtest 1, Phase 4 step 7): the mid-leg Halts and the new places.
--   1. Every seed puts one Halt (Ice-Fishing Camp or Reindeer Livery) near the middle of legs 2-5, across the line
--      from the Snow Town, so no stretch between stops (Safe Stops and Halts) is longer than about 10 minutes.
--   2. The three new templates build (FishingCamp, Stable, ToyWorkshop) with their working parts.
--   3. In a run: the camp's holes give one Frozen Fish each and its fisher trades fish for coal; the livery's
--      stablehand patches a stopped locomotive once; the toy workshop's ambush always has an Elite.
--   lune run tests/ExpressHalts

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
		for _, w in Engine.warnings do
			print("  warning: " .. w)
		end
		error("FAIL: " .. message, 2)
	end
	passed += 1
	print("ok  " .. message)
end

local function frames(count)
	for index = 1, count do
		Engine.clock += 1 / 30
		RunService.Heartbeat:Fire(1 / 30)
		Engine.stepPhysics(1 / 30)
		if index % 15 == 0 then
			task.wait()
		end
	end
	task.wait()
end

local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local RouteGenerator = Engine.require(SSS.World.RouteGenerator)
local PlaceBuilder = Engine.require(SSS.World.PlaceBuilder)
local HaltPlaces = Engine.require(SSS.World.HaltPlaces)

---------------------------------------------------------------- 1: a Halt mid-leg on every seed

local HALT_KINDS = { IceFishingCamp = true, ReindeerLivery = true }
-- About 10 minutes at the simulated pace (a 10 km leg runs 19-23 minutes, docs/plans/STOPS-OVERHAUL.md).
local MAX_GAP = 6200
local longest, seen = 0, {}
for seed = 1, 400 do
	local plan = RouteGenerator.Generate(seed)
	local stops = { 0, ExpressConfig.Track.FinishZ }
	for _, station in plan.stations do
		table.insert(stops, station.z)
	end
	local perLeg = {}
	for _, placement in plan.placements do
		if placement.category == "Halt" then
			assert(HALT_KINDS[placement.kind], `seed {seed}: unexpected halt {placement.kind}`)
			seen[placement.kind] = true
			perLeg[placement.leg] = (perLeg[placement.leg] or 0) + 1
			assert(placement.side == -1, `seed {seed}: halt on the town's side`)
			table.insert(stops, placement.z)
		end
	end
	for leg = 2, 5 do
		assert(perLeg[leg] == 1, `seed {seed}: leg {leg} has {perLeg[leg] or 0} halts`)
	end
	assert(perLeg[1] == nil and perLeg[6] == nil, `seed {seed}: halts only on the long middle legs`)
	table.sort(stops)
	for index = 2, #stops do
		longest = math.max(longest, stops[index] - stops[index - 1])
	end
end
check(true, "400 seeds: exactly one Halt on each of legs 2-5, across the line from the Snow Towns")
check(seen.IceFishingCamp and seen.ReindeerLivery, "both halt kinds roll")
check(
	longest <= MAX_GAP,
	`no stretch between stops is longer than {MAX_GAP} studs (~10 min; longest {longest})`
)
local workshops = 0
for seed = 1, 400 do
	for _, placement in RouteGenerator.Generate(seed).placements do
		if placement.kind == "AbandonedToyWorkshop" then
			workshops += 1
		end
	end
end
check(
	workshops > 0,
	`the Abandoned Toy Workshop rolls on the rough and haunted legs ({workshops} in 400 runs)`
)

---------------------------------------------------------------- 2: the templates

local function named(model, name)
	local list = {}
	for _, d in model:GetDescendants() do
		if d.Name == name then
			table.insert(list, d)
		end
	end
	return list
end

for _, kind in { "IceFishingCamp", "ReindeerLivery", "AbandonedToyWorkshop" } do
	local def = ExpressConfig.Places[kind]
	check(def ~= nil and PlaceBuilder.HasTemplate(def.Template), `{kind} has a template ({def.Template})`)
	local layout = PlaceBuilder.Build(kind, CFrame.new(0, 0, 0), Engine.Random.new(5))
	local count = #layout.model:GetDescendants()
	check(count > 20 and count < 400, `{kind} builds ({count} instances)`)
	check(#layout.lootPoints >= 1, `{kind} has loot points`)
	if def.Category == "Halt" then
		check(#named(layout.model, "HaltSign") == 1, `{kind} has a trackside halt sign`)
		check(#layout.guardPoints == 0, `{kind} is calm: no ambush`)
	end
	layout.model:Destroy()
end
check(ExpressConfig.Places.AbandonedToyWorkshop.Elites == 1, "the Toy Workshop always hides an Elite")
check(ExpressConfig.Items.FrozenFish ~= nil, "Frozen Fish is an item")

---------------------------------------------------------------- 3: in a run

local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
RunManager.Start()
local player = Engine.newPlayer(game, 512, "Finn")
local runId = RunManager.StartRun({ player }, { difficulty = "normal" })
local run = RunUtil.GetRun(runId)
frames(5)

local function countItems(id)
	local n = 0
	for _, item in run.itemsFolder:GetChildren() do
		if item:GetAttribute("ItemId") == id then
			n += 1
		end
	end
	return n
end

-- Ice-Fishing Camp.
local campOrigin = CFrame.new(run.laneX - 34, ExpressConfig.Track.GroundY, 2600)
local camp = PlaceBuilder.Build("IceFishingCamp", campOrigin, Engine.Random.new(3))
camp.model.Parent = run.world:GetFeatureFolder()
HaltPlaces.OnPlace(run, "IceFishingCamp", camp.model, campOrigin)
local holes = named(camp.model, "FishingHole")
check(#holes == 3 and holes[1]:FindFirstChild("FishPrompt") ~= nil, "three fishing holes with a Fish prompt")
check(#named(camp.model, "Fisher Finn") == 1, "Fisher Finn tends the camp")
local fishBefore = countItems("FrozenFish")
check(HaltPlaces.Fish(run, holes[1]) == ExpressConfig.Halts.FishPerHole, "a hole gives its fish")
check(countItems("FrozenFish") == fishBefore + ExpressConfig.Halts.FishPerHole, "a Frozen Fish appears")
check(
	HaltPlaces.Fish(run, holes[1]) == 0 and holes[1]:FindFirstChild("FishPrompt") == nil,
	"the hole is fished out"
)
HaltPlaces.Fish(run, holes[2])
local barrel = camp.model.BarterBarrel
local coalBefore = countItems("Coal")
check(HaltPlaces.Barter(run, barrel) == 0, "no fish by the barrel, no coal")
for _, item in run.itemsFolder:GetChildren() do
	if item:GetAttribute("ItemId") == "FrozenFish" then
		item.CFrame = barrel.CFrame * CFrame.new(2, 0, 0)
	end
end
local traded = HaltPlaces.Barter(run, barrel)
check(traded == 2 * ExpressConfig.Halts.CoalPerFish, "the fisher trades coal for the fish left by his barrel")
check(countItems("FrozenFish") == 0 and countItems("Coal") == coalBefore + traded, "fish out, coal in")
-- A rebuilt camp does not refill.
local rebuilt = PlaceBuilder.Build("IceFishingCamp", campOrigin, Engine.Random.new(3))
rebuilt.model.Parent = run.world:GetFeatureFolder()
HaltPlaces.OnPlace(run, "IceFishingCamp", rebuilt.model, campOrigin)
local offered = 0
for _, hole in named(rebuilt.model, "FishingHole") do
	if hole:FindFirstChild("FishPrompt") then
		offered += 1
	end
end
check(offered == 1, "a rebuilt camp remembers the holes already fished")

-- Reindeer Livery.
local loco = run.train:GetLocomotive()
local maxHealth = loco:GetAttribute("MaxHealth")
loco:SetAttribute("Health", maxHealth * 0.4)
run.train.speed = 0
local stableOrigin = CFrame.new(run.laneX - 35, ExpressConfig.Track.GroundY, run.train:FrontZ() - 20)
local stable = PlaceBuilder.Build("ReindeerLivery", stableOrigin, Engine.Random.new(4))
stable.model.Parent = run.world:GetFeatureFolder()
HaltPlaces.OnPlace(run, "ReindeerLivery", stable.model, stableOrigin)
check(#named(stable.model, "Reindeer") == 2, "reindeer in the paddock")
local forge = stable.model.StableForge
check(forge:FindFirstChild("PatchPrompt") ~= nil, "the stablehand's forge offers a patch-up")
local restored = HaltPlaces.PatchLocomotive(run, forge)
check(
	math.abs(restored - maxHealth * 0.6 * ExpressConfig.Halts.StableRepair) < 0.01
		and math.abs(loco:GetAttribute("Health") - (maxHealth * 0.4 + restored)) < 0.01,
	"the stablehand patches the stopped locomotive"
)
check(HaltPlaces.PatchLocomotive(run, forge) == 0, "once per run")
local farForge = stable.model.StableForge:Clone()
farForge.Position += Vector3.new(0, 0, 5000)
farForge.Parent = stable.model
loco:SetAttribute("Health", maxHealth * 0.4)
check(HaltPlaces.PatchLocomotive(run, farForge) == 0, "not when the locomotive is nowhere near")

-- Toy workshop ambush: the first guard is an Elite.
local workshopOrigin = CFrame.new(run.laneX - 70, ExpressConfig.Track.GroundY, run.train:FrontZ() + 60)
local def = ExpressConfig.Places.AbandonedToyWorkshop
local workshop = PlaceBuilder.Build("AbandonedToyWorkshop", workshopOrigin, Engine.Random.new(6))
run.enemies:RegisterAmbush(
	"ToyTest",
	workshopOrigin.Position,
	workshop.guardPoints,
	{ "ElfZombie" },
	130,
	def.Elites
)
player.Character:PivotTo(workshopOrigin * CFrame.new(0, 3, -20))
frames(5)
local elites = 0
for _, enemy in run.enemies.enemies do
	if enemy.elite then
		elites += 1
	end
end
check(elites >= def.Elites, `the toy workshop's ambush has its Elite ({elites})`)

RunManager.EndRun(runId, "test")
frames(5)
check(#Engine.warnings == 0, `zero warnings\n  {table.concat(Engine.warnings, "\n  ")}`)
print(`\n{passed} halt and place checks passed.`)
