--!nocheck
-- Sprint 12 tests: 5-digit Toy Bank combo dial vaults, hidden VaultClueNote clue notes,
-- wrong-code guard alarms, CyclePrompt dialing, vault unlocking, treasure hoard spill, and /vault command.
--   lune run tests/ExpressBankVault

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
local DebugCommands = Engine.require(SSS.Gameplay.DebugCommands)

RunManager.Start()

local player = Engine.newPlayer(game, 996, "Safecracker")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "bank vault run started")
frames(5)

local bankVaults = (run :: any).bankVaults
check(bankVaults ~= nil, "BankVaultService attached to run")

-- Spawn explicit 5-digit vault "48219".
local vault = bankVaults:SpawnAt(
	Vector3.new(run.laneX + 38, ExpressConfig.Track.GroundY, 220),
	"Frostbite Toy Bank",
	"48219"
)
check(
	vault ~= nil and vault:GetAttribute("VaultCode") == "48219",
	"ToyBankVault spawned with explicit 5-digit code"
)

local clueFound = false
for _, desc in run.folder:GetDescendants() do
	if desc.Name == "VaultClueNote" and desc:GetAttribute("VaultCode") == "48219" then
		clueFound = true
		break
	end
end
check(clueFound, "hidden VaultClueNote spawned with matching code")

-- Try wrong combo ("00000") -> fails & trips guard alarm.
local handle = vault:FindFirstChild("VaultHandle")
check(handle ~= nil and handle:FindFirstChild("UnlockPrompt") ~= nil, "VaultHandle has UnlockPrompt")
local enemiesBefore = run.enemies:GetCount(false)
handle.UnlockPrompt.Triggered:Fire(player)
check(vault:GetAttribute("Opened") == false, "wrong code keeps vault locked")
check(run.enemies:GetCount(false) >= enemiesBefore + 2, "wrong code trips guard alarm")

-- Dial 4-8-2-1-9 using each dial's CyclePrompt.
local targetDigits = { 4, 8, 2, 1, 9 }
for idx, targetDigit in targetDigits do
	local dial = vault:FindFirstChild(`Dial{idx}`)
	check(dial ~= nil and dial:FindFirstChild("CyclePrompt") ~= nil, `Dial{idx} has CyclePrompt`)
	for _ = 1, targetDigit do
		dial.CyclePrompt.Triggered:Fire(player)
	end
	check(dial:GetAttribute("Digit") == targetDigit, `Dial{idx} cycled cleanly to {targetDigit}`)
end

-- Unlock vault -> spills GoldIngot (x2), CandyBond (x2), FrostChestplate, AmmoBox + sets VaultsOpened.
handle.UnlockPrompt.Triggered:Fire(player)
check(vault:GetAttribute("Opened") == true, "matching combo opens ToyBankVault")
check((run.folder:GetAttribute("VaultsOpened") :: number) == 1, "VaultsOpened attribute incremented")

local counts: { [string]: number } = {}
for _, child in run.itemsFolder:GetChildren() do
	local id = child:GetAttribute("ItemId")
	if type(id) == "string" then
		counts[id] = (counts[id] or 0) + 1
	end
end
check((counts.GoldIngot or 0) >= 2, "vault hoard spills 2+ GoldIngot")
check((counts.CandyBond or 0) >= 2, "vault hoard spills 2+ CandyBond")
check((counts.FrostChestplate or 0) >= 1, "vault hoard includes FrostChestplate")
check((counts.AmmoBox or 0) >= 1, "vault hoard includes AmmoBox")

-- /vault dev command succeeds in Studio mode.
Engine.method("IsStudio", function()
	return true
end, "RunService")
local res = DebugCommands.Execute(player, "/vault")
check(
	type(res) == "string" and string.find(res, "Toy Bank Vault", 1, true) ~= nil,
	"/vault dev command succeeds"
)

RunManager.EndRun(runId, true, "bank vault clear")
task.wait(8.5)
frames(2)
check(#Engine.warnings == 0, "zero warnings during ExpressBankVault")
print(`\n{passed} bank vault checks passed.`)
