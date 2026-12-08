--!nocheck
-- Frozen Remains as icy ragdolls (Gameplay/RagdollRemains; playtest 1: "a plain wooden block"):
--   1. A slain enemy that leaves remains keeps its body: Motor6Ds become BallSocketConstraints, the body is Ice and
--      pale blue, and its torso is the draggable FrozenRemains item with the block's fuel and sell value.
--   2. A run keeps at most HitFeel.RagdollCap ragdolls: the oldest loose one is compacted into the block item
--      (fuel kept); when every kept ragdoll is carried, a new kill drops the block instead.
--   3. Burning (destroying) the torso takes the whole body with it.
--   lune run tests/ExpressRagdollRemains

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
local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local RagdollRemains = Engine.require(SSS.Gameplay.RagdollRemains)

RunManager.Start()
local player = Engine.newPlayer(game, 411, "Holly")
local runId = RunManager.StartRun({ player }, { difficulty = "normal" })
local run = RunUtil.GetRun(runId)
frames(5)
-- Low fuel: every non-boss kill leaves remains.
run.train.fuel = ExpressConfig.Fuel.Max * 0.3
local CAP = ExpressConfig.HitFeel.RagdollCap
check(CAP >= 4 and CAP <= 8, `the ragdoll cap is about six ({CAP})`)

local function remainsList()
	local ragdolls, blocks = {}, {}
	for _, child in run.itemsFolder:GetChildren() do
		if child:GetAttribute("ItemId") == "FrozenRemains" then
			table.insert(if child:GetAttribute("Ragdoll") then ragdolls else blocks, child)
		end
	end
	return ragdolls, blocks
end

local spawnAt = player.Character:GetPivot() * CFrame.new(0, 0, -12)
local function kill(offset)
	local enemy = run.enemies:Spawn("ElfZombie", spawnAt * CFrame.new(offset, 0, 0), { forced = true })
	check(enemy ~= nil, "an enemy to fight")
	run.enemies:Damage(enemy, 9999, player, "SnowShovel")
	frames(3)
	return enemy
end

---------------------------------------------------------------- 1: the body stays, frozen

local first = kill(0)
local ragdolls, blocks = remainsList()
check(#ragdolls == 1 and #blocks == 0, "the slain enemy's body stays as remains (no block)")
local torso = ragdolls[1]
check(
	torso.Name == "FrozenRemains" and torso.Parent == run.itemsFolder,
	"its torso is the FrozenRemains item"
)
check(torso:GetAttribute("Draggable") == true and torso:GetAttribute("HeldBy") == 0, "the torso is draggable")
local def = ExpressConfig.Items.FrozenRemains
check(
	torso:GetAttribute("FuelValue") == def.Fuel and torso:GetAttribute("SellValue") == def.Sell,
	`same fuel value as the old block ({def.Fuel})`
)
check(
	torso:GetAttribute("Weight") == ExpressConfig.CargoWeight.FrozenRemains,
	"stamped like any spawned item"
)
local body = torso:FindFirstChild("RagdollBody")
check(body ~= nil and first == body, "the rest of the body hangs under the torso")
local motors, sockets, collisionOff = 0, 0, 0
for _, d in torso:GetDescendants() do
	if d:IsA("Motor6D") then
		motors += 1
	elseif d:IsA("BallSocketConstraint") then
		sockets += 1
		check(d.Attachment0 ~= nil and d.Attachment1 ~= nil, `{d.Name} joins two attachments`)
	elseif d:IsA("NoCollisionConstraint") then
		collisionOff += 1
	end
end
check(motors == 0, "no Motor6D is left")
check(
	sockets == 5 and collisionOff == 5,
	"neck, shoulders and hips are ball sockets that don't fight each other"
)
check(body:FindFirstChild("HumanoidRootPart") == nil, "the root part is gone")
local icy, unanchored = true, true
for _, part in { torso, body:FindFirstChild("Head"), body:FindFirstChild("Left Leg") } do
	icy = icy and part.Material == roblox.Enum.Material.Ice and part.Color.B > part.Color.R
	unanchored = unanchored and not part.Anchored and part.CanCollide
end
check(icy, "the body is tinted icy: Ice material, pale blue")
check(unanchored, "the limbs are loose, colliding physics parts")
check(torso:FindFirstChildOfClass("BillboardGui") ~= nil, "it reads 'Frozen Remains'")
frames(90)
check(torso.Parent == run.itemsFolder and body.Parent == torso, "the ragdoll does not fade away")

---------------------------------------------------------------- 2: the cap

for index = 2, CAP do
	kill(index * 4)
end
ragdolls, blocks = remainsList()
check(#ragdolls == CAP and RagdollRemains.Count(run) == CAP, `{CAP} ragdolls are kept`)
local fuelBefore = 0
for _, item in run.itemsFolder:GetChildren() do
	if item:GetAttribute("ItemId") == "FrozenRemains" then
		fuelBefore += item:GetAttribute("FuelValue")
	end
end
kill(-6)
ragdolls, blocks = remainsList()
check(#ragdolls == CAP, "one more kill does not grow past the cap")
check(torso.Parent == nil, "the oldest ragdoll is the one compacted")
check(#blocks == 1, "it becomes the compact Frozen Remains block")
local fuelAfter = 0
for _, item in run.itemsFolder:GetChildren() do
	if item:GetAttribute("ItemId") == "FrozenRemains" then
		fuelAfter += item:GetAttribute("FuelValue")
	end
end
check(fuelAfter == fuelBefore + def.Fuel, "no fuel is lost to the cap")

-- Every kept ragdoll is being carried: the next kill falls back to the block.
for _, ragdoll in ragdolls do
	ragdoll:SetAttribute("HeldBy", player.UserId)
end
kill(-10)
local ragdollsNow, blocksNow = remainsList()
check(#ragdollsNow == CAP and #blocksNow == 2, "with every ragdoll carried, the next remains are a block")
for _, ragdoll in ragdolls do
	ragdoll:SetAttribute("HeldBy", 0)
end

---------------------------------------------------------------- 3: burning takes the body

local victim = ragdollsNow[1]
local victimBody = victim:FindFirstChild("RagdollBody")
victim:Destroy()
check(victimBody.Parent == nil, "destroying the torso takes the whole body")
check(RagdollRemains.Count(run) == CAP - 1, "and frees its place under the cap")

RunManager.EndRun(runId, "test")
frames(5)
check(#Engine.warnings == 0, `zero warnings\n  {table.concat(Engine.warnings, "\n  ")}`)
print(`\n{passed} ragdoll remains checks passed.`)
