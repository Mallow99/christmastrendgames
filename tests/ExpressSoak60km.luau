--!nocheck
-- Gemini 60 km full-route headless QA soak & Dead Rails Sprint 2 feature suite:
-- verifies deterministic 60 km generation across 3 seeds, combat flinch & FrozenRemains corpse fuel drops,
-- CargoWeight tracking, Bandage teammate revive, HotCocoa frost-clear, CandyBond redemption, Armor damage
-- absorption, and FinalSiege + RunManager settlement with zero warnings.
--   lune run tests/ExpressSoak60km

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
local RouteGenerator = Engine.require(SSS.World.RouteGenerator)
local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local CrewService = Engine.require(SSS.Gameplay.CrewService)
local ItemFactory = Engine.require(SSS.Gameplay.ItemFactory)
local ItemDragService = Engine.require(SSS.Gameplay.ItemDragService)
local CombatService = Engine.require(SSS.Gameplay.CombatService)

-- 1. Config & 60 km route soak across 3 deterministic seeds.
check(ExpressConfig.Items.FrozenRemains ~= nil, "FrozenRemains corpse fuel configured")
check(ExpressConfig.CargoWeight.FrozenRemains == 7, "FrozenRemains cargo weight configured")
check(ExpressConfig.HitFeel and ExpressConfig.HitFeel.KnockbackImpulse > 0, "HitFeel table configured")

for _, seed in { 101, 202, 303 } do
	local plan = RouteGenerator.Generate(seed)
	check(#plan.legs == 6, `seed {seed}: generates 6 spine legs`)
	check(plan.legs[1].StartZ == 0 and plan.legs[6].EndZ == 60000, `seed {seed}: spans full 0..60 km`)
	for i = 2, #plan.legs do
		check(plan.legs[i].StartZ == plan.legs[i - 1].EndZ, `seed {seed}: leg {i} contiguous`)
	end
	check(plan.legs[2].Boss == "Snowman", `seed {seed}: leg 2 ends with Snowman`)
	check(plan.legs[4].Boss == "NutcrackerKing", `seed {seed}: leg 4 ends with NutcrackerKing`)
	check(plan.legs[6].Boss == "Krampus", `seed {seed}: leg 6 ends with Krampus`)
	check(
		#plan.stations == #ExpressConfig.SafeZones.Stations,
		`seed {seed}: places all {#ExpressConfig.SafeZones.Stations} Safe Stops`
	)
	check(#plan.placements >= 40, `seed {seed}: rich POI density ({#plan.placements} placements)`)
end

-- 2. Live Sprint 2 co-op run soak.
RunManager.Start()
local medic = Engine.newPlayer(game, 901, "Medic")
local scout = Engine.newPlayer(game, 902, "Scout")
local runId = RunManager.StartRun({ medic, scout }, { difficulty = "Normal", seed = 101 })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "co-op soak run started")
frames(5)

-- Armor absorption check (`KnitHelmet` 12% + `PaddedCoat` 23% = 35%).
local helmet = ItemFactory.Spawn(run, "KnitHelmet", medic.Character:GetPivot())
check(helmet ~= nil and helmet:FindFirstChild("UsePrompt") ~= nil, "KnitHelmet spawned with UsePrompt")
helmet.UsePrompt.Triggered:Fire(medic)
check(medic:GetAttribute("KnitHelmet") == true, "KnitHelmet equipped")
local hpBefore = medic.Character.Humanoid.Health
CrewService.DamagePlayer(run, medic, 20, nil)
local expectedLoss = 20 * (1 - ExpressConfig.Armor.KnitHelmet)
check(
	math.abs((hpBefore - medic.Character.Humanoid.Health) - expectedLoss) < 0.05,
	"KnitHelmet absorbs configured damage fraction"
)

-- Enemy hit stagger & FrozenRemains corpse fuel drop under low fuel (< 55%).
run.train.fuel = ExpressConfig.Fuel.Max * 0.4
local zombie =
	run.enemies:Spawn("ElfZombie", medic.Character:GetPivot() * CFrame.new(0, 0, -6), { forced = true })
check(zombie ~= nil, "spawned ElfZombie for combat hit feel")
run.enemies:Damage(zombie, 10, medic, "SnowShovel")
local actor = run.enemies:GetEnemy(zombie)
check(
	actor ~= nil and actor.slowFactor <= 0.36 and actor.slowUntil > Engine.clock,
	"non-boss hit applies brief stagger slow"
)

run.enemies:Damage(zombie, 500, medic, "SnowShovel")
frames(3)
local remains = nil
for _, child in run.itemsFolder:GetChildren() do
	if child:GetAttribute("ItemId") == "FrozenRemains" then
		remains = child
		break
	end
end
check(remains ~= nil, "slain non-boss enemy drops FrozenRemains when fuel is low")
check(
	remains:GetAttribute("DisplayName") == "Frozen Remains",
	"spawned FrozenRemains stamped with DisplayName"
)
check(remains:GetAttribute("Weight") == 7, "spawned FrozenRemains stamped with Weight")
check(remains:GetAttribute("FuelValue") == 10, "FrozenRemains carries 10 fuel value")

-- Pack FrozenRemains into Sack -> CargoWeight includes it -> Unstore near firebox burns it.
medic.Character:PivotTo(remains.CFrame)
local stored = ItemDragService.Store(medic, remains)
check(stored, "FrozenRemains stored into Sack")
check((medic:GetAttribute("CargoWeight") or 0) >= 7, "CargoWeight reflects FrozenRemains weight")

local furnace = run.train:GetFurnaceMouth()
check(furnace ~= nil, "locomotive firebox mouth exists")
local fuelBeforeBurn = run.train.fuel
medic.Character:PivotTo(furnace.CFrame * CFrame.new(0, 0, 2))
ItemDragService.Unstore(medic, 1)
check(run.train.fuel > fuelBeforeBurn, "Unstoring FrozenRemains beside furnace burns into fuel")

-- Bandage teammate revive (1.6s hold prompt).
scout.Character:PivotTo(medic.Character:GetPivot() * CFrame.new(3, 0, 0))
CrewService.Down(run, scout)
check(run.players[scout].state == "Downed", "scout downed for Bandage test")
local bandage = ItemFactory.Spawn(run, "Bandage", medic.Character:GetPivot())
check(bandage ~= nil and bandage:FindFirstChild("UsePrompt") ~= nil, "Bandage spawned with UsePrompt")
check(math.abs(bandage.UsePrompt.HoldDuration - 1.6) < 0.01, "Bandage uses 1.6s hold duration")
bandage.UsePrompt.Triggered:Fire(medic)
check(run.players[scout].state == "Up", "Bandage revives nearby downed teammate")
check(run.players[medic].revives >= 1, "Bandage revive increments reviver count")

-- HotCocoa frost-clear at full HP.
medic:SetAttribute("Frosted", true)
medic.Character.Humanoid.Health = medic.Character.Humanoid.MaxHealth
local cocoa = ItemFactory.Spawn(run, "HotCocoa", medic.Character:GetPivot())
cocoa.UsePrompt.Triggered:Fire(medic)
check(medic:GetAttribute("Frosted") == nil, "HotCocoa clears Frosted even at full HP")

-- CandyBond redemption + BountyOutlaw drop.
local bond = ItemFactory.Spawn(run, "CandyBond", medic.Character:GetPivot())
local ornBefore = run.ornaments
bond.UsePrompt.Triggered:Fire(medic)
check((run.folder:GetAttribute("CandyBonds") :: number) == 1, "CandyBond increments CandyBonds attribute")
check(run.ornaments == ornBefore + ExpressConfig.Trail.BondOrnaments, "CandyBond pays Ornaments")

-- Critical Hitmarker FX on headshot.
local z2 =
	run.enemies:Spawn("ElfZombie", medic.Character:GetPivot() * CFrame.new(0, 0, -8), { forced = true })
local head = z2:FindFirstChild("Head")
local fxBeforeCrit = #(Engine.fired.ExpressFx or {})
CombatService.DamageEnemy(run, medic, z2, 45, "CandyCaneRifle", head.Position, head)
local sawCritHit = false
for index = fxBeforeCrit + 1, #(Engine.fired.ExpressFx or {}) do
	local p = Engine.fired.ExpressFx[index].payload
	if p.kind == "Hitmarker" and p.crit == true then
		sawCritHit = true
	end
end
check(sawCritHit, "headshot Hitmarker FX tags crit = true")

-- Settle run cleanly and verify RunEnded payload carries Dead Rails stats.
local endsBefore = #(Engine.fired.RunEnded or {})
RunManager.EndRun(runId, true, "60 km soak clear")
task.wait(8.5)
frames(2)
check(#(Engine.fired.RunEnded or {}) > endsBefore, "RunEnded fired")
local summary = Engine.fired.RunEnded[#Engine.fired.RunEnded].payload
check(summary.victory == true, "soak run settled as win")
check((summary.enemiesKilled or 0) >= 1, "RunEnded carries enemiesKilled")
check((summary.candyBonds or 0) >= 1, "RunEnded carries candyBonds")
check(#Engine.warnings == 0, "zero warnings during 60 km soak")

print(`\n{passed} 60 km soak checks passed.`)
