--!nocheck
-- Integration: Agent 2's real Core RunBridge driving the real gameplay RunManager (save layer stubbed).
-- Skips cleanly on branches that do not contain Core yet.
--   lune run tests/ExpressBridge

local fs = require("@lune/fs")
local task = require("@lune/task")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")
if not fs.isFile(ROOT .. "/src/server/Core/RunBridge.luau") then
	print("Core RunBridge not present on this branch; bridge integration skipped.")
	return
end

local CFrame = roblox.CFrame
local game = Engine.newGame()
Engine.game = game
local SSS = game:GetService("ServerScriptService")
local RS = game:GetService("ReplicatedStorage")
local server = Engine.Mock.new("Folder", "Server")
server.Parent = SSS
Engine.mount(ROOT .. "/src/server", server)
Engine.mount(ROOT .. "/src/shared", RS)
server.Core.RunSettlement.__path = ROOT .. "/tests/support/RunSettlementStub.luau"

local profiles = {}
local loadModule = Engine.require
function Engine.require(module)
	if module == server.Core.DataService then
		return {
			Get = function(player)
				return profiles[player]
			end,
		}
	end
	return loadModule(module)
end

local passed = 0
local function check(condition, message)
	if not condition then
		for _, w in Engine.warnings do
			print("  warn: " .. w)
		end
		error("FAIL: " .. message, 2)
	end
	passed += 1
	print("ok  " .. message)
end

local RunService = game:GetService("RunService")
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

local RunBridge = Engine.require(server.Core.RunBridge)
local Settlement = Engine.require(server.Core.RunSettlement)
local lobbyReturns = {}
RunBridge.Start(function(player)
	table.insert(lobbyReturns, player)
	player:SetAttribute("ExpressRunId", nil)
end)
local RunManager = Engine.require(server.Gameplay.RunManager)
local RunUtil = Engine.require(server.Gameplay.RunUtil)
local CrewService = Engine.require(server.Gameplay.CrewService)
local ExpressConfig = Engine.require(server.Gameplay.ExpressConfig)
local Cars = Engine.require(RS.Contracts.CarUpgradeConfig)
local Commerce = Engine.require(RS.Contracts.MonetizationConfig)
local CombatService = Engine.require(server.Gameplay.CombatService)
local cosmetics = Engine.Mock.new("Folder", "Cosmetics")
local assets = Engine.Mock.new("Folder", "Assets")
assets.Parent = RS
cosmetics.Parent = assets
local auroraId = Commerce.AuroraLineId
local lanternTemplate = Engine.Mock.new("Model", Commerce.TrainLiveries[auroraId].LanternModel)
function lanternTemplate.Clone()
	local model = Engine.Mock.new("Model", lanternTemplate.Name)
	local grip = Engine.Mock.new("Part", "TestGrip")
	grip.Parent = model
	model.PrimaryPart = grip
	return model
end
lanternTemplate.Parent = cosmetics
check(
	ExpressConfig.Cars.PassengerCar.Cost == Cars.PassengerCar.JingleBucks,
	"Core's Passenger Car price reaches gameplay"
)

local p1 = Engine.newPlayer(game, 701, "Ada")
local p2 = Engine.newPlayer(game, 702, "Bo")
profiles[p1] = {
	StarterPackBought = true,
	SelectedTrainLivery = "GoldenPolar",
	OwnedTrainLiveries = { GoldenPolar = true },
}
profiles[p2] = {
	StarterPackBought = true,
	SelectedTrainLivery = auroraId,
	OwnedTrainLiveries = { [auroraId] = true },
}
local ok, reason = RunBridge.StartRun({ p1, p2 }, {
	difficulty = "Hard",
	classes = { [701] = "KrampusHunter", [702] = "ElfMedic" },
	startingPassengerCars = 1,
	armoredCaboose = true,
	finish = function()
		return true
	end,
	recordNight = function()
		return true
	end,
})
check(ok == true, "RunBridge.StartRun departs (" .. tostring(reason) .. ")")
local run = RunUtil.GetRunForPlayer(p1)
check(run ~= nil and p1:GetAttribute("ExpressRunId") == run.id, "crew is tagged with the gameplay run id")
check(
	run.train.fuel == ExpressConfig.Fuel.Start + Commerce.WelcomeStartingFuel,
	"crew starting fuel perk applies once"
)
local engine = run.train:GetLocomotive()
check(
	engine:GetAttribute("TrainLivery") == "GoldenPolar"
		and engine.Boiler.Color == roblox.Color3.fromHex(Commerce.TrainLiveries.GoldenPolar.Body),
	"leader's owned livery changes the live locomotive paint"
)

local namePlate = engine:FindFirstChild("NamePlate"):FindFirstChildOfClass("SurfaceGui")
check(
	namePlate:FindFirstChild("EnamelArtwork") and engine.Boiler.Reflectance > 0,
	"selected livery uses a metallic finish and patterned name plates"
)

frames(5)
check(
	CombatService.GiveTool(run, p1, "WarmthLantern") and CombatService.GiveTool(run, p2, "WarmthLantern"),
	"crew can pick up a native Warmth Lantern"
)
frames(1)
local classicLantern = p1.Backpack:FindFirstChild("Warmth Lantern")
local auroraLantern = p2.Backpack:FindFirstChild("Warmth Lantern")
local skin = auroraLantern and auroraLantern:FindFirstChild("LanternSkin")
local weld = skin and skin.PrimaryPart:FindFirstChildOfClass("WeldConstraint")
check(
	weld
		and weld.Part0 == auroraLantern.Handle
		and auroraLantern.Handle.Transparency == 1
		and auroraLantern.Handle:FindFirstChildOfClass("PointLight").Range == classicLantern.Handle:FindFirstChildOfClass(
			"PointLight"
		).Range
		and not classicLantern:FindFirstChild("LanternSkin"),
	"the non-leader's owned skin dresses only their lantern and preserves its light"
)
check(
	run.players[p1].className == "KrampusHunter" and run.players[p2].className == "ElfMedic",
	"Core class ids reach gameplay classes"
)
local cars = run.train:GetCars()
local armored = cars[#cars] -- the caboose always rides last
check(
	armored:GetAttribute("CarType") == "ArmoredCaboose" and armored:GetAttribute("Seats") == 4,
	"Core's armored caboose entitlement fits the native Armored Caboose"
)
check(
	cars[2] and cars[2]:GetAttribute("CarType") == "PassengerCar",
	"starting passenger car coupled ahead of it"
)
local seats = run.passengers:GetCapacity()
check(seats == 4 + 4, "capacity counts the armored caboose and starting car (" .. seats .. ")")
check(run.turrets:Count() == 1, "armored caboose turret mounted")

-- Paid revive through the bridge.
CrewService.DamagePlayer(run, p1, 9999, nil)
local revived = RunBridge.RevivePlayer(p1)
check(revived == true and run.players[p1].state == "Up", "RunBridge.RevivePlayer revives a downed player")
check(RunBridge.RevivePlayer(p1) == false, "RunBridge.RevivePlayer refuses when not downed")

-- Car credit through the bridge.
local before = #run.train:GetCars()
check(
	RunBridge.AttachExtraCar(p2) == true and #run.train:GetCars() == before + 1,
	"RunBridge.AttachExtraCar couples a car"
)

-- Jingle Bucks purchase at Core's price.
RunUtil.AddBucks(run, 1000)
local bucks = run.jingleBucks
frames(2)
p1.Character:PivotTo(run.train:GetSpawnCFrames()[1])
RS.Remotes.TrainControl.OnServerEvent:Fire(p1, { action = "BuyExtraCar", value = "PassengerCar" })
check(bucks - run.jingleBucks == Cars.PassengerCar.JingleBucks, "BuyExtraCar charges Core's price")

-- Mobile throttle packets.
RS.Remotes.TrainControl.OnServerEvent:Fire(p1, { action = "Throttle", value = "UP" })
check(run.train.throttle == "HALF", "mobile UP steps the throttle")

-- Nights.
if run.dayNight:IsNight() then
	run.dayNight:Advance()
end
run.dayNight:Advance()
run.dayNight:Advance()
task.wait()
check(
	#Settlement.nights == 2 and Settlement.nights[1].night == 1,
	"Core records night 1 for each surviving player"
)

-- Settlement.
local runId = run.id
RunManager.EndRun(runId, true, "bridge victory")
-- The crew stays aboard for the end-of-run moment before Core settles them.
task.wait(require("../src/shared/Contracts/GameConfig").RunEndSettleSeconds + 0.2)
task.wait()
check(#Settlement.finishes == 2, "Core settles each crew member")
check(
	Settlement.finishes[1].tagged == runId and Settlement.finishes[1].runId == runId,
	"settlement sees the matching run tag"
)
check(
	Settlement.finishes[1].result.victory == true and Settlement.finishes[1].result.ornamentsEarned > 0,
	"settlement gets the result"
)
check(
	#lobbyReturns == 2 and RunUtil.GetRunForPlayer(p1) == nil,
	"crew returns to the lodge and leaves the run"
)
check(p1:GetAttribute("ExpressRunId") == nil, "run tag cleared")
local endedFired = 0
for _, entry in Engine.fired.RunEnded or {} do
	if entry.player == p1 then
		endedFired += 1
	end
end
check(endedFired == 1, "RunEnded reaches the client exactly once")

print(("\n%d bridge checks passed. %d warnings."):format(passed, #Engine.warnings))
for _, w in Engine.warnings do
	print("  warn: " .. w)
end
assert(#Engine.warnings == 0, "bridge warnings were logged")
