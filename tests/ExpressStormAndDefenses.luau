--!nocheck
-- Headless tests for LightningStormService, TurretService supercharge/repair, BarricadeService, and Core stats forwarding.
--   lune run tests/ExpressStormAndDefenses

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

local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local BuildUtil = Engine.require(SSS.Gameplay.BuildUtil)
local BarricadeService = Engine.require(SSS.Gameplay.BarricadeService)
local LightningStormService = Engine.require(SSS.Gameplay.LightningStormService)

RunManager.Start()

local player = Engine.newPlayer(game, 802, "Spark")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "run started")
frames(5)

-- Deploy a turret and verify Damage -> Repair -> Supercharge.
local loco = run.train:GetLocomotive()
local turretModel =
	run.turrets:Deploy(loco.PrimaryPart.CFrame * CFrame.new(0, 6, 0), loco.PrimaryPart, player)
check(turretModel ~= nil, "turret deployed")
local fullHp = turretModel:GetAttribute("Health") :: number
run.turrets:DamageTurret(turretModel, 45)
check((turretModel:GetAttribute("Health") :: number) == fullHp - 45, "turret takes damage")
check(turretModel.Base.RepairPrompt.Enabled == true, "repair prompt enables when damaged")
turretModel.Base.RepairPrompt.Triggered:Fire(player)
check((turretModel:GetAttribute("Health") :: number) > fullHp - 45, "repair prompt restores turret HP")

-- BarricadeService: BarbedWire slows & damages touching enemy, Plank takes chew damage.
local barricades = BarricadeService.new(run)
local wirePart = BuildUtil.Part({
	Name = "BarbedWire",
	Size = Vector3.new(4, 1, 1),
	CFrame = CFrame.new(run.laneX + 40, 2, 120),
	Anchored = true,
	Parent = run.itemsFolder,
})
local plankPart = BuildUtil.Part({
	Name = "Plank",
	Size = Vector3.new(4, 3, 0.5),
	CFrame = CFrame.new(run.laneX + 80, 2, 120),
	Anchored = true,
	Parent = run.itemsFolder,
})
check(barricades:Register(wirePart, loco, "BarbedWire"), "registered BarbedWire barricade")
check(barricades:Register(plankPart, loco, "Plank"), "registered Plank barricade")
check(barricades:Count() == 2, "two barricades tracked")

local z1 = run.enemies:Spawn("ElfZombie", CFrame.new(wirePart.Position), { forced = true })
local z1Before = z1.Humanoid.Health
barricades:Step(0.6)
check(z1.Humanoid.Health < z1Before, "BarbedWire damages touching enemy")
check((wirePart:GetAttribute("BarricadeHP") :: number) < 70, "BarbedWire takes wear")

local z2 = run.enemies:Spawn("ElfZombie", CFrame.new(plankPart.Position), { forced = true })
barricades:Step(0.6)
check((plankPart:GetAttribute("BarricadeHP") :: number) < 90, "Plank absorbs enemy chew damage")
barricades:DamageBarricade(plankPart, 200)
check(barricades:Count() == 1, "destroyed barricade removed from count")
z1:Destroy()
z2:Destroy()

-- LightningStormService: exposed strike hurts player after telegraph; LightningRod diverts & supercharges turrets.
local storm = LightningStormService.new(run, {
	interval = 10,
	telegraph = 1.0,
	damage = 25,
	rodRadius = 50,
	superchargeRadius = 50,
	superchargeDuration = 15,
})
storm:SetForceActive(true)
check(storm:IsActive(), "storm forced active")

-- Move player away from any LightningRod, force strike at player.
local awayPos = Vector3.new(run.laneX + 200, 3, 200)
player.Character:PivotTo(CFrame.new(awayPos))
local hpBefore = player.Character.Humanoid.Health
local status1 = storm:TriggerStrike(awayPos)
check(status1 == "Telegraphed", "exposed strike telegraphs first")
storm:Step(1.2)
check(player.Character.Humanoid.Health < hpBefore, "exposed player damaged by lightning strike")

-- Under a roof the storm leaves you alone (playtest 1: strikes felt arbitrary).
do
	local roofPart = BuildUtil.Part({
		Name = "TestRoof",
		Size = Vector3.new(12, 1, 12),
		CFrame = CFrame.new(awayPos + Vector3.new(0, 10, 0)),
		Anchored = true,
		Parent = run.folder,
	})
	local hpSheltered = player.Character.Humanoid.Health
	check(storm:TriggerStrike(nil) == "Skipped", "the storm picks nobody when every player is under cover")
	check(storm:TriggerStrike(awayPos) == "Telegraphed", "a forced strike still telegraphs")
	storm:Step(1.2)
	check(
		player.Character.Humanoid.Health == hpSheltered,
		"a sheltered player is not hurt by a strike beside them"
	)
	roofPart:Destroy()
end

-- Place a LightningRod near the turret and verify strike diversion + turret Supercharge.
local rodPart = BuildUtil.Part({
	Name = "LightningRod",
	Size = Vector3.new(0.6, 5, 0.6),
	CFrame = turretModel.Base.CFrame * CFrame.new(2, 2, 0),
	Anchored = true,
	Parent = run.itemsFolder,
})
rodPart:SetAttribute("LightningRod", true)
local status2 = storm:TriggerStrike(turretModel.Base.Position + Vector3.new(4, 0, 0))
check(status2 == "Diverted", "LightningRod diverts nearby lightning strike")
check(turretModel:GetAttribute("Supercharged") == true, "diverted strike supercharges nearby turret")

storm:Destroy()
barricades:Destroy()
RunManager.EndRun(runId, true, "storm test")
task.wait(8.5)
frames(2)

-- Verify RunSettlement forwards Dead Rails stats fields in ShopAction RunResult.
local coreGame = Engine.newGame()
Engine.game = coreGame
local server = Engine.Mock.new("Folder", "Server")
server.Parent = coreGame:GetService("ServerScriptService")
Engine.mount(ROOT .. "/src/server", server)
Engine.mount(ROOT .. "/src/shared", coreGame:GetService("ReplicatedStorage"))

local savedProfile = Engine.require(server.Core.ProfileSchema).New()
local lastFunnelStep: string? = nil
local oldReq = Engine.require
function Engine.require(mod)
	if mod == server.Core.DataService then
		return {
			BecameWritable = Engine.Signal.new("BecameWritable"),
			Saved = Engine.Signal.new("Saved"),
			Get = function()
				return savedProfile
			end,
			Edit = function(_, fn)
				return fn(savedProfile)
			end,
			EditEarned = function(_, fn)
				return fn(savedProfile)
			end,
			RecordOnboarding = function(_, step: string)
				lastFunnelStep = step
			end,
			SaveUntil = function()
				return true
			end,
		}
	end
	return oldReq(mod)
end

local RunSettlement = Engine.require(server.Core.RunSettlement)
local statPlayer = Engine.newPlayer(coreGame, 803, "BountyTester")
statPlayer:SetAttribute("ExpressRunId", "run-stats-1")

local shopBefore = #(Engine.fired.ShopAction or {})
local settled = RunSettlement.Finish(statPlayer, "run-stats-1", "receipt-stats-1", {
	victory = true,
	distanceKm = 60,
	kidsRescued = 8,
	ornamentsEarned = 120,
	presentsDelivered = 15,
	enemiesKilled = 42,
	candyBonds = 3,
	bountiesCollected = 2,
	revives = 4,
})
check(settled == true, "RunSettlement.Finish succeeds with extended stats")
assert(lastFunnelStep == "FirstRunSettled", "accepted settlement marks the onboarding milestone")
local firedResults = {}
for index = shopBefore + 1, #(Engine.fired.ShopAction or {}) do
	local entry = Engine.fired.ShopAction[index]
	if entry.player == statPlayer and entry.payload and entry.payload.kind == "RunResult" then
		table.insert(firedResults, entry.payload.result)
	end
end
check(#firedResults == 1, "RunResult sent to client")
local res = firedResults[1]
check(
	res.enemiesKilled == 42 and res.candyBonds == 3 and res.bountiesCollected == 2 and res.revives == 4,
	"RunResult forwards enemiesKilled, candyBonds, bountiesCollected, and revives"
)

check(#Engine.warnings == 0, "no warnings during StormAndDefenses test")
print(`\n{passed} storm & defense checks passed.`)
