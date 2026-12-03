--!nocheck
-- Headless checks for the route's systems on a live run: themed stations with Hiring and Quest Boards, hired
-- hands (cap, passive modifiers, all five abilities), side quests (Courier, Bounty, NightWatch, a failure),
-- Santa's Lost Vault (crack, waves, pause, open), the Aurora Shrine, hand knock-outs, Fragile Express,
-- House Calls, Silent Night, the leg danger ramp, Elites, Lob / Aura / Stealth enemies,
-- and the Nutcracker King.
--   lune run tests/ExpressRouteSystems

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

local function fxSince(mark, kind)
	local list = {}
	local log = Engine.fired.ExpressFx or {}
	for index = mark + 1, #log do
		if log[index].payload.kind == kind then
			table.insert(list, log[index].payload)
		end
	end
	return list
end
local function fxMark()
	return #(Engine.fired.ExpressFx or {})
end

local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local ItemFactory = Engine.require(SSS.Gameplay.ItemFactory)
local CrewService = Engine.require(SSS.Gameplay.CrewService)
RunManager.Start()

local p1 = Engine.newPlayer(game, 501, "Ivy")
local p2 = Engine.newPlayer(game, 502, "Oak")
local runId = RunManager.StartRun({ p1, p2 }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "run started")
frames(5)
local function park(z)
	run.enemies:ClearNonBosses()
	run.train.z = z
	run.train.speed = 0
	run.train:SetThrottle("STOP", nil)
	run.train:_layout(true)
	frames(40)
end
run.jingleBucks = 20000

---------------------------------------------------------------- themed stations and boards
local stationIndex = 2
local plannedStation = run.route.stations[stationIndex]
for _, encounter in run.bosses.encounters do
	if encounter.key == "Snowman" then
		encounter.defeated = true
		run.train:SetBlocker("Boss_Snowman", nil)
	end
end
park(plannedStation.z + 10)
local station = run.safeZones:GetDockedStation()
check(station and station.name == plannedStation.name, `docks at the themed {plannedStation.name}`)
check(station.model:GetAttribute("StationTheme") == plannedStation.theme, "station carries its theme")
local decorParts = 0
for _, part in station.model:GetChildren() do
	if
		part.Name == "Hut"
		or part.Name == "Crystal"
		or part.Name == "CaneBand"
		or part.Name == "StationWall"
		or part.Name == "Tent"
		or part.Name == "Lantern"
		or part.Name == "Tombstone"
		or part.Name == "LighthouseBand"
		or part.Name == "TreeTier"
		or part.Name == "Gumdrop"
	then
		decorParts += 1
	end
end
check(decorParts >= 4, `theme decor is built ({decorParts} parts)`)
check(station.model:FindFirstChild("HiringBoard") ~= nil, "station has a Hiring Board")
check(station.model:FindFirstChild("QuestBoard") ~= nil, "station has a Quest Board")
local hirePrompts, questPrompts = {}, {}
for _, descendant in station.model:GetDescendants() do
	if descendant.Name == "HirePrompt" then
		table.insert(hirePrompts, descendant)
	elseif descendant.Name == "QuestPrompt" then
		table.insert(questPrompts, descendant)
	end
end
check(#hirePrompts == #plannedStation.hires and #hirePrompts == 2, "two hands on the Hiring Board")
check(#questPrompts == 2, "two jobs on the Quest Board")

---------------------------------------------------------------- hiring through a prompt
local firstKey = hirePrompts[1]:GetAttribute("HandKey")
local bucksBefore = run.jingleBucks
hirePrompts[1].Triggered:Fire(p1)
check(run.hands:IsHired(firstKey), `hired {firstKey} from the board`)
check(run.jingleBucks == bucksBefore - ExpressConfig.Hands[firstKey].Cost, "hiring charges the crew wallet")
check(
	string.find(
		run.folder:GetAttribute("HiredHands") or "",
		ExpressConfig.Hands[firstKey].DisplayName,
		1,
		true
	) ~= nil,
	"HiredHands attribute lists the hand"
)
local riders = 0
for _, npc in run.npcFolder:GetChildren() do
	if npc:GetAttribute("HiredHand") == firstKey then
		riders += 1
	end
end
check(riders == 1, "the hand rides the train")
check(run.hands:Hire(p1, firstKey, 0) == false, "a hand can only be hired once")

-- Fill the crew to the cap with known hands (skipping one already aboard).
local wanted =
	{ "SharpshooterHolly", "TinkerTobias", "QuartermasterBertie", "ScoutWren", "StokerSam", "NurseNoelle" }
for _, key in wanted do
	if #run.hands:GetHired() < ExpressConfig.Route.MaxHands and not run.hands:IsHired(key) then
		Engine.clock += 1
		run.hands:Hire(nil, key, 0)
	end
end
check(#run.hands:GetHired() == ExpressConfig.Route.MaxHands, "crew fills up to the cap")
local extra
for _, key in wanted do
	if not run.hands:IsHired(key) then
		extra = key
		break
	end
end
check(run.hands:Hire(nil, extra, 0) == false, "no hiring past the cap")

---------------------------------------------------------------- hand abilities (second run, one at a time)
local function withHands(keys, body)
	local p = Engine.newPlayer(game, 600 + math.random(1, 300), "Hand Tester")
	local id = RunManager.StartRun({ p }, { difficulty = "Normal" })
	local r = RunUtil.GetRun(id)
	frames(5)
	r.train.z = 2400
	r.train.speed = 0
	r.train:_layout(true)
	frames(10)
	for _, key in keys do
		r.hands:Hire(nil, key, 0)
	end
	body(r, p)
	RunManager.EndRun(id, false, "test over")
	task.wait()
end

withHands({ "SharpshooterHolly", "TinkerTobias", "QuartermasterBertie" }, function(r, _p)
	check(math.abs(RunUtil.Modifier(r, "Sell") - 1.2) < 1e-6, "Quartermaster: sell modifier")
	check(math.abs(RunUtil.Modifier(r, "ShopPrice") - 0.85) < 1e-6, "Quartermaster: shop modifier")
	local target =
		r.enemies:Spawn("ElfZombie", CFrame.new(r.laneX + 25, 0, r.train:FrontZ() - 20), { forced = true })
	local humanoid = target:FindFirstChildOfClass("Humanoid")
	local before = humanoid.Health
	local mark = fxMark()
	for _ = 1, 10 do
		r.hands:Step(0.25)
	end
	check(
		humanoid.Health < before or target:GetAttribute("Dead"),
		"Sharpshooter Holly hits the nearest enemy"
	)
	check(#fxSince(mark, "Tracer") >= 1, "her shots draw tracers")
	local car = r.train:GetCars()[1]
	car:SetAttribute("Health", 100)
	r.hands:Step(1)
	check(car:GetAttribute("Health") > 100, "Tinker Tobias repairs the most damaged car")
end)

withHands({ "ScoutWren", "StokerSam", "NurseNoelle", "EngineerIda" }, function(r, p)
	check(#r.hands:GetHired() == 3, "Engineer Ida is turned away when the crew is full")
	check(math.abs(RunUtil.Modifier(r, "FuelBurn") - 0.85) < 1e-6, "Stoker Sam: fuel burn modifier")
	-- The rolled route can be quiet around 2.4 km. Approach an actual point of interest.
	for _, placement in r.route.placements do
		if placement.z > 300 and placement.category ~= "Quiet" and placement.category ~= "Stop" then
			r.train.z = placement.z - 100
			r.train:_layout(true)
			break
		end
	end
	local mark = fxMark()
	for _ = 1, 4 do
		r.hands:Step(1)
	end
	local calls = 0
	for _, payload in fxSince(mark, "Toast") do
		if string.find(payload.text, "Scout Wren", 1, true) then
			calls += 1
		end
	end
	check(calls >= 1, "Scout Wren calls out what lies ahead")
	r.train.fuel = 40
	local mouth = r.train:GetFurnaceMouth()
	ItemFactory.Spawn(r, "Coal", CFrame.new(mouth.Position + Vector3.new(0, 0, 4)))
	for _ = 1, 4 do
		r.hands:Step(1)
	end
	check(r.train.fuel > 40, "Stoker Sam shovels loose coal into the furnace")
	local humanoid = p.Character:FindFirstChildOfClass("Humanoid")
	humanoid.Health = 50
	p.Character:PivotTo(r.train:GetCars()[1].PrimaryPart.CFrame * CFrame.new(0, 4, 0))
	r.hands:Step(2)
	check(humanoid.Health > 50, "Nurse Noelle heals the crew near the train")
	check(math.abs(r.hands:ReviveMultiplier() - 0.65) < 1e-6, "Nurse Noelle speeds up revives")
	-- Knock-outs: monsters in contact hurt a hand; it stops working until the next Safe Zone.
	local noelle = r.hands:GetHand("NurseNoelle")
	local sam = r.hands:GetHand("StokerSam")
	local rider = noelle.npc.PrimaryPart
	r.enemies:Spawn(
		"ElfZombie",
		CFrame.new(rider.Position + Vector3.new(1, 0, 0)),
		{ forced = true, elite = false }
	)
	for _ = 1, 50 do
		r.hands:_stepDamage(0.25)
	end
	check(noelle.knockedOut, "a hand swarmed by monsters is knocked out")
	check(r.hands:ReviveMultiplier() == 1, "a knocked-out Medic does nothing")
	check(
		string.find(r.folder:GetAttribute("HiredHands") or "", "(KO)", 1, true) ~= nil,
		"the HUD shows the knock-out"
	)
	sam.health = 0
	r.hands:_knockOut(sam)
	check(math.abs(RunUtil.Modifier(r, "FuelBurn") - 1) < 1e-6, "a knocked-out Stoker stops saving fuel")
	r.enemies:ClearNonBosses()
	r.hands:OnDock()
	check(not noelle.knockedOut and not sam.knockedOut, "hands recover at the next Safe Zone")
	check(math.abs(RunUtil.Modifier(r, "FuelBurn") - 0.85) < 1e-6, "...and their effects come back")
end)

---------------------------------------------------------------- side quests
run.train:SetBlocker("Boss_Snowman", nil)
park(plannedStation.z + 600) -- just past the station, heading for the next one
run.safeZones:Step(0.25)
local quests = run.sideQuests
local rng = Engine.Random.new(7)
local courier = quests:_make("Courier", run.train:FrontZ(), rng)
check(courier and courier.station == stationIndex + 1, "Courier targets the next station")
check(quests:Accept(p1, courier), "accept a Courier job")
check(courier.item and courier.item.Parent == run.itemsFolder, "the Mail Sack appears")
check(
	string.find(run.folder:GetAttribute("SideQuests") or "", "Special Delivery", 1, true) ~= nil,
	"HUD lists the quest"
)
Engine.clock += 1
local bounty = quests:_make("Bounty", run.train:FrontZ(), rng)
check(quests:Accept(p1, bounty), "accept a Bounty")
Engine.clock += 1
local watch = quests:_make("NightWatch", run.train:FrontZ(), rng)
check(quests:Accept(p1, watch), "accept a Night Watch")
Engine.clock += 1
local fourth = quests:_make("Scout", run.train:FrontZ(), rng)
check(fourth == nil or quests:Accept(p1, fourth) == false, "no more than three side quests at once")

for _ = 1, bounty.count do
	local enemy = run.enemies:Spawn(
		bounty.enemy,
		CFrame.new(run.laneX + 40, 0, run.train:FrontZ() + 60),
		{ forced = true }
	)
	run.enemies:Damage(enemy, 1e6, p1)
	frames(2)
end
check(bounty.state == "Done", "Bounty completes after enough kills")

if run.dayNight:IsNight() then
	run.dayNight:Advance()
end
run.dayNight:Advance()
CrewService.HealAll(run)
frames(5)
run.dayNight:Advance()
frames(5)
check(watch.state == "Done", "Night Watch completes at dawn with nobody downed")
check(run.folder:GetAttribute("FreeHires") == 1, "Night Watch also pays a free hire")

-- The Mail Sack rides the train to the next station.
local bucks = run.jingleBucks
local nextStation = run.route.stations[stationIndex + 1]
-- Stand-in for the crew carrying it: the sack is waiting on the next platform when the train docks.
courier.item.Anchored = true
courier.item.CFrame = CFrame.new(run.laneX + 17, 5, nextStation.z + 30)
park(nextStation.z + 10)
check(courier.state == "Done" and run.jingleBucks > bucks, "Courier pays out on delivery")

Engine.clock += 1
local lost = quests:_make("Courier", run.train:FrontZ() + 200, rng)
check(quests:Accept(p1, lost), "accept another Courier job")
lost.item:Destroy()
quests:Step(0.5)
check(lost.state == "Failed", "a lost Mail Sack fails the job")

park(run.train:FrontZ() + 400) -- off the platform: cargo can't be "left behind" while docked
run.safeZones:Step(0.25)
Engine.clock += 1
local fragile = quests:_make("FragileExpress", run.train:FrontZ() + 200, rng)
check(quests:Accept(p1, fragile), "accept Fragile Express")
check(fragile.item and fragile.item:GetAttribute("ItemId") == "FragileParcel", "the Fragile Parcel appears")
fragile.item.Anchored = true
fragile.item.CFrame = CFrame.new(
	run.laneX + 40,
	2,
	run.train:FrontZ() + ExpressConfig.SideQuests.ParcelLeftBehindDistance + 200
)
for _ = 1, 2 * ExpressConfig.SideQuests.ParcelLeftBehindSeconds do
	quests:Step(0.5)
end
check(fragile.state == "Failed", "leaving the parcel behind breaks the job")

Engine.clock += 1
local calls = quests:_make("HouseCalls", run.train:FrontZ(), rng)
check(calls and quests:Accept(p1, calls), "accept House Calls")
local delivered = 0
for _, house in run.houses:GetHouses() do
	if delivered < calls.count then
		house.delivered += 1
		delivered += 1
	end
end
quests:Step(0.5)
check(calls.state == "Done", "House Calls completes once enough houses get presents")

Engine.clock += 1
local silent = quests:_make("SilentNight", run.train:FrontZ(), rng)
check(silent and quests:Accept(p1, silent), "accept Silent Night")
run.presentsDelivered += 1
run.housesSpoiled += 1
quests:Step(0.5)
check(silent.state == "Failed", "a night owl catching the crew fails Silent Night")

---------------------------------------------------------------- Santa's Lost Vault
local vaultZ = run.train:FrontZ() + 400
local feature = run.world:AddFeature("Vault", vaultZ, 1, { x = 70, leg = 3 }, {
	xMin = 50,
	xMax = 90,
	zMin = vaultZ - 20,
	zMax = vaultZ + 20,
})
run.world:_spawnFeature(feature)
local vault = run.rareFinds:GetVaults()[feature.id]
check(vault and vault.state == "Sealed", "the vault spawns sealed")
run.enemies:ClearNonBosses()
check(run.rareFinds:Crack(feature.id, p1), "crack the vault")
check(run.enemies:GetCount(false) >= 3, "the alarm brings the first wave")
p1.Character:PivotTo(CFrame.new(vault.position + Vector3.new(0, 3, -12)))
p2.Character:PivotTo(CFrame.new(run.laneX, 4, run.train:FrontZ()))
for _ = 1, 20 do
	run.rareFinds:Step(1)
end
local remaining = vault.remaining
check(remaining <= ExpressConfig.Vault.DefendSeconds - 19, "the timer runs while someone holds the area")
check(vault.wavesSent >= 2, "more waves arrive")
p1.Character:PivotTo(CFrame.new(run.laneX, 4, run.train:FrontZ()))
run.rareFinds:Step(5)
check(
	vault.remaining == remaining and run.folder:GetAttribute("VaultPaused") == true,
	"the timer pauses if the area is abandoned"
)
p1.Character:PivotTo(CFrame.new(vault.position + Vector3.new(0, 3, -12)))
local itemsBefore = #run.itemsFolder:GetChildren()
for _ = 1, ExpressConfig.Vault.DefendSeconds do
	run.rareFinds:Step(1)
end
check(vault.state == "Open", "the vault opens")
local golden, shards = 0, 0
for _, item in run.itemsFolder:GetChildren() do
	if item:GetAttribute("ItemId") == "GoldenGift" then
		golden += 1
	elseif item:GetAttribute("ItemId") == "StarShard" then
		shards += 1
	end
end
check(
	golden >= ExpressConfig.Vault.GoldenGifts[1] and shards >= 1,
	`vault hoard spills out ({golden} gifts, {shards} shards)`
)
check(#run.itemsFolder:GetChildren() > itemsBefore, "loot is physical")
local starlight = 0
for _, item in run.itemsFolder:GetChildren() do
	if item:GetAttribute("ItemId") == "StarlightCoal" then
		starlight += 1
	end
end
check(starlight >= ExpressConfig.Vault.StarlightCoal[1], "the hoard includes Starlight Coal")

---------------------------------------------------------------- the Aurora Shrine
local shrineZ = run.train:FrontZ() + 300
local shrineFeature = run.world:AddFeature(
	"Poi",
	shrineZ,
	-1,
	{ kind = "AuroraShrine", offsetX = -60, leg = 3 },
	{
		xMin = -75,
		xMax = -45,
		zMin = shrineZ - 15,
		zMax = shrineZ + 15,
	}
)
run.world:_spawnFeature(shrineFeature)
check(run.rareFinds:GetShrines()[shrineFeature.id] ~= nil, "the Aurora Shrine is ready to pray at")
local tail = run.train:GetCars()[#run.train:GetCars()]
tail:SetAttribute("Health", 10)
run.hazards:StartWhiteout(30)
check(run.rareFinds:Pray(shrineFeature.id, p1), "pray at the Aurora Shrine")
check(tail:GetAttribute("Health") == tail:GetAttribute("MaxHealth"), "the shrine repairs the train")
check(not run.hazards:IsWhiteout(), "...and lifts the whiteout")
check(not run.rareFinds:Pray(shrineFeature.id, p1), "a shrine answers once")
run.enemies:ClearNonBosses()

---------------------------------------------------------------- danger ramp, Elites, abilities
local early =
	run.enemies:Spawn("ElfZombie", CFrame.new(run.laneX + 40, 0, 1000), { forced = true, elite = false })
local late =
	run.enemies:Spawn("ElfZombie", CFrame.new(run.laneX + 40, 0, 55000), { forced = true, elite = false })
local ratio = late:FindFirstChildOfClass("Humanoid").MaxHealth
	/ early:FindFirstChildOfClass("Humanoid").MaxHealth
check(
	math.abs(ratio - 1.8 / 0.6) < 0.05,
	`the last leg's enemies are tougher ({string.format("%.2f", ratio)}x)`
)
local elite = run.enemies:Spawn("Yeti", CFrame.new(run.laneX + 40, 0, 30000), { forced = true, elite = true })
check(elite:GetAttribute("Elite") == true, "Elites are marked")
check(
	run.enemies:GetEnemy(elite).bounty
		== ExpressConfig.Enemies.Yeti.Bounty * ExpressConfig.Spawning.EliteBounty,
	"Elites pay more"
)
run.enemies:ClearNonBosses()

local here = run.train:FrontZ()
p1.Character:PivotTo(CFrame.new(run.laneX + 10, 3, here))
local yeti = run.enemies:Spawn("Yeti", CFrame.new(run.laneX + 50, 0, here), { forced = true, elite = false })
local yetiRecord = run.enemies:GetEnemy(yeti)
yetiRecord.lastLob = -1e6
yetiRecord.lastAttack = -1e6
local mark = fxMark()
run.enemies:Step(0.2)
check(#fxSince(mark, "Telegraph") >= 1, "the Yeti telegraphs its throw")
local humanoid = p1.Character:FindFirstChildOfClass("Humanoid")
humanoid.Health = humanoid.MaxHealth
Engine.clock += 2
run.enemies:Step(0.2)
check(humanoid.Health < humanoid.MaxHealth, "standing in the ring hurts")
run.enemies:ClearNonBosses()

run.enemies:Spawn("ToyDrummer", CFrame.new(run.laneX + 60, 0, here + 100), { forced = true })
local buddy = run.enemies:Spawn(
	"ElfZombie",
	CFrame.new(run.laneX + 70, 0, here + 100),
	{ forced = true, elite = false }
)
run.enemies:Step(0.2)
check(run.enemies:GetEnemy(buddy).auraSpeed > 1, "the Drummer's aura speeds up nearby enemies")
run.enemies:ClearNonBosses()

local shadow = run.enemies:Spawn("ShadowElf", CFrame.new(run.laneX + 120, 0, here + 200), { forced = true })
local torso = shadow:FindFirstChild("Torso")
check(torso and torso.Transparency > 0.8, "Shadow Elves start nearly invisible")
p1.Character:PivotTo(CFrame.new(shadow.PrimaryPart.Position + Vector3.new(0, 0, -10)))
run.enemies:Step(0.2)
check(torso.Transparency < 0.5, "and are revealed up close")
run.enemies:ClearNonBosses()

---------------------------------------------------------------- the Nutcracker King
local king = ExpressConfig.Bosses.NutcrackerKing
park(king.SpawnAtTrainZ + 50)
local encounter = run.bosses:GetActive()
check(
	encounter and encounter.key == "NutcrackerKing",
	"the Nutcracker King appears at the end of the Deep Woods"
)
check(run.folder:GetAttribute("BossName") == "The Nutcracker King", "his boss bar is published")
local kingRoot = encounter.model.PrimaryPart
p1.Character:PivotTo(CFrame.new(kingRoot.Position + Vector3.new(0, 3, -30)))
mark = fxMark()
for _ = 1, 30 do
	Engine.clock += 0.5
	run.bossMechanics:Step(0.5)
	run.bosses:Step(0.5)
end
check(#fxSince(mark, "Telegraph") >= 1, "his volleys are telegraphed")
local kingHumanoid = encounter.model:FindFirstChildOfClass("Humanoid")
run.enemies:Damage(encounter.model, kingHumanoid.MaxHealth * 0.55, p1)
run.bosses:Step(0.5)
check(run.folder:GetAttribute("BossPhase") == 2, "phase two at half health")
run.enemies:Damage(encounter.model, 1e7, p1)
frames(10)
check(run.bossesDefeated.NutcrackerKing, "the Nutcracker King falls and the line clears")

RunManager.EndRun(runId, false, "test over")
task.wait()
print(string.format("ExpressRouteSystems: %d checks passed", passed))
