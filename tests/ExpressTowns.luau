--!nocheck
-- Snow Towns (World/TownService): six-building main streets on the vault sites and between them, the Toy Bank
-- shell around BankVaultService's vault, per-building loot tables and guard packs, and footprints that keep the
-- rest of the route's features out of town.
--   lune run tests/ExpressTowns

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
local TownService = Engine.require(SSS.World.TownService)

-- Axis-aligned box of a part (town parts are built axis-aligned or turned by multiples of 90 degrees).
local function box(part)
	local p, s = part.Position, part.Size
	local cf = part.CFrame
	-- Size along world axes: swap X/Z if the part is turned a quarter.
	local right = cf.RightVector
	local sx, sz = s.X, s.Z
	if math.abs(right.Z) > 0.7 then
		sx, sz = s.Z, s.X
	end
	return {
		min = Vector3.new(p.X - sx / 2, p.Y - s.Y / 2, p.Z - sz / 2),
		max = Vector3.new(p.X + sx / 2, p.Y + s.Y / 2, p.Z + sz / 2),
	}
end
local function inside(point, b, pad)
	pad = pad or 0
	return point.X > b.min.X + pad
		and point.X < b.max.X - pad
		and point.Y > b.min.Y + pad
		and point.Y < b.max.Y - pad
		and point.Z > b.min.Z + pad
		and point.Z < b.max.Z - pad
end
local function overlaps(a, b, pad)
	pad = pad or 0
	return a.min.X < b.max.X - pad
		and a.max.X > b.min.X + pad
		and a.min.Y < b.max.Y - pad
		and a.max.Y > b.min.Y + pad
		and a.min.Z < b.max.Z - pad
		and a.max.Z > b.min.Z + pad
end
local function solidParts(model)
	local list = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide then
			table.insert(list, d)
		end
	end
	return list
end

-- 1. Config: every town loot table exists, is non-empty, and names only real items.
for name in ExpressConfig.TownLoot do
	local weights = ExpressConfig.LootTables[name]
	check(weights ~= nil and next(weights) ~= nil, `{name} loot table merged and non-empty`)
	for itemId in ExpressConfig.TownLoot[name] do
		check(ExpressConfig.Items[itemId] ~= nil, `{name} item {itemId} exists`)
	end
	check(ExpressConfig.LootCounts[name] ~= nil, `{name} has a loot count`)
end

-- 2. A standalone town: six buildings with titles, a two-storey saloon with stairs, signs, arch and tree.
local origin = CFrame.new(0, 0, 0)
local bankSite = TownService.Sites[2]
local town, built = TownService.Build(bankSite, origin)
check(town:GetAttribute("TownName") == bankSite.name, "town model carries its name")
check(#built == 6, "town has six buildings")
local keys = {}
for _, entry in built do
	keys[entry.spec.key] = true
	local group = town:FindFirstChild(entry.spec.key)
	check(
		group ~= nil and group:GetAttribute("Title") == entry.spec.title,
		`{entry.spec.key} grouped with its title`
	)
	local board = group:FindFirstChild("SignBoard")
	check(board ~= nil and board:FindFirstChild("Sign") ~= nil, `{entry.spec.key} has a sign`)
	check(#entry.loot >= 5, `{entry.spec.key} has 5+ loot spots`)
	check(#entry.guards >= 2, `{entry.spec.key} has 2+ guard spots`)
end
for _, key in { "Bank", "Sheriff", "Store", "Gunsmith", "Clinic", "Saloon" } do
	check(keys[key], `vault town builds a {key}`)
end
local saloon = town:FindFirstChild("Saloon")
local stairs = saloon and saloon:FindFirstChild("Stairs")
check(stairs ~= nil and stairs.Size.X >= 4, "saloon has walkable steps")
check(saloon:FindFirstChild("UpperFloor") ~= nil, "saloon has an upper floor")
check(
	town:FindFirstChild("ArchSign") ~= nil and town:FindFirstChild("TreeStar") ~= nil,
	"welcome arch and town tree"
)
local post, postBuilt = TownService.Build(TownService.Sites[1], origin)
check(
	post:FindFirstChild("PostOffice") ~= nil and post:FindFirstChild("Bank") == nil,
	"bankless town gets a post office"
)
local checkGeometry = require("./support/StopGeometry")
checkGeometry(post, 600)
checkGeometry(town, 600)
local lamp = town.Bank:FindFirstChild("Lamp")
local position = lamp.CFrame
lamp.CFrame = town.Bank.SignBoard.CFrame
local survived, reason = pcall(checkGeometry, town, 600)
lamp.CFrame = position
check(
	not survived and string.find(tostring(reason), "SignBoard") ~= nil,
	"lamp inside sign fails clipping check"
)
checkGeometry(town, 600)
post:Destroy()
local _ = postBuilt

-- 3. Loot and guard spots are not buried in any solid part of their building (stairs, counters, shelves).
for _, entry in built do
	local group = town:FindFirstChild(entry.spec.key)
	for _, part in solidParts(group) do
		local b = box(part)
		for index, cf in entry.loot do
			check(not inside(cf.Position, b, 0.05), `{entry.spec.key} loot {index} clear of {part.Name}`)
		end
		for index, cf in entry.guards do
			check(
				not inside(cf.Position + Vector3.new(0, 1.5, 0), b, 0.05),
				`{entry.spec.key} guard {index} clear of {part.Name}`
			)
		end
	end
end

-- 4. Buildings do not overlap each other, and every one stays inside the town footprint.
local fp = TownService.Footprint
local groups = {}
for _, entry in built do
	table.insert(groups, town:FindFirstChild(entry.spec.key))
end
for i = 1, #groups do
	local cf, size = groups[i]:GetBoundingBox()
	check(
		cf.Position.X - size.X / 2 >= fp.xMin and cf.Position.X + size.X / 2 <= fp.xMax,
		`{groups[i].Name} inside footprint X`
	)
	check(
		cf.Position.Z - size.Z / 2 >= fp.zMin and cf.Position.Z + size.Z / 2 <= fp.zMax,
		`{groups[i].Name} inside footprint Z`
	)
	for j = i + 1, #groups do
		for _, a in solidParts(groups[i]) do
			for _, b in solidParts(groups[j]) do
				check(
					not overlaps(box(a), box(b), 0.05),
					`{groups[i].Name}.{a.Name} clear of {groups[j].Name}.{b.Name}`
				)
			end
		end
	end
end
town:Destroy()

-- 5. In a run: towns registered as features, vault sites line up, nothing else plans inside a town.
RunManager.Start()
local player = Engine.newPlayer(game, 997, "TownCrier")
local runId = RunManager.StartRun({ player }, { difficulty = "Normal" })
local run = RunUtil.GetRun(runId)
check(run ~= nil, "town run started")
frames(5)

local towns = run.towns
check(towns ~= nil, "TownService attached to run")
check(#towns:GetTowns() == #ExpressConfig.Stops.TownSites, "all six service towns are planned")
check(#run.world:GetFeatures("Town") == #towns:GetTowns(), "each town registered as a world feature")

local vaultZs = {}
for _, site in run.bankVaults:GetPlannedSites() do
	vaultZs[site.z] = site.name
end
local vaultTowns = 0
for _, site in TownService.Sites do
	if site.bankName then
		vaultTowns += 1
		check(vaultZs[site.z] == site.bankName, `{site.name} sits on BankVaultService's {site.bankName} site`)
	end
end
check(vaultTowns == 2, "two towns carry a Toy Bank")

for _, townFeature in run.world:GetFeatures("Town") do
	local tfp = townFeature.footprint
	for _, other in run.world:GetFeatures() do
		if other.kind == "FieldNote" then
			-- Notes are a single small part (their footprint is just the default box): check the note itself.
			local x, z = other.data.x, other.z
			local inTown = x > tfp.xMin and x < tfp.xMax and z > tfp.zMin and z < tfp.zMax
			check(not inTown, `{other.id} note placed outside {townFeature.id}`)
		elseif other ~= townFeature and other.kind ~= "Town" then
			local ofp = other.footprint
			local hit = ofp.xMin < tfp.xMax
				and ofp.xMax > tfp.xMin
				and ofp.zMin < tfp.zMax
				and ofp.zMax > tfp.zMin
			check(not hit, `{other.id} planned clear of {townFeature.id}`)
		end
	end
end

-- 6. The Toy Bank wraps the vault: vault parts inside the bank, none clipping the bank's own solid parts.
local firstTown = towns:GetTowns()[2]
check(firstTown.site.bankName ~= nil, "Frostbite is the first vault town")
run.train.z = firstTown.site.z - 450 -- inside both the town (900) and vault (500) spawn ranges
run.train:_layout(true)
frames(10)
run.world:Step()
run.bankVaults:Step()
local townModel = firstTown.feature.instance
check(townModel ~= nil and townModel.Parent ~= nil, "first town streamed in ahead of the train")
local vaultModel
for _, child in run.folder.BankVaults:GetChildren() do
	if child:GetAttribute("BankName") == firstTown.site.bankName then
		vaultModel = child
	end
end
check(vaultModel ~= nil, "its vault streamed in too")
local bank = townModel:FindFirstChild("Bank")
local bankCF, bankSize = bank:GetBoundingBox()
local bankBox = { min = bankCF.Position - bankSize / 2, max = bankCF.Position + bankSize / 2 }
for _, part in vaultModel:GetDescendants() do
	if part:IsA("BasePart") then
		local b = box(part)
		check(b.min.X >= bankBox.min.X and b.max.X <= bankBox.max.X, `vault {part.Name} inside the bank (X)`)
		check(b.min.Z >= bankBox.min.Z and b.max.Z <= bankBox.max.Z, `vault {part.Name} inside the bank (Z)`)
		if part.CanCollide then
			for _, bankPart in solidParts(bank) do
				if bankPart.Name ~= "Floor" then
					check(
						not overlaps(b, box(bankPart), 0.05),
						`vault {part.Name} clear of bank {bankPart.Name}`
					)
				end
			end
		end
	end
end
-- The bank's door opens straight onto the vault door.
local door = vaultModel:FindFirstChild("VaultDoor")
check(math.abs(door.Position.X - (run.laneX + 39)) < 6, "bank door lines up with the vault door")

-- 7. Spawning filled the shops and registered a guard pack per building plus the street.
local townItems = 0
for _, item in run.itemsFolder:GetChildren() do
	if
		item:IsA("BasePart")
		and math.abs(item.Position.Z - firstTown.site.z) < 80
		and item.Position.X > run.laneX + 10
	then
		townItems += 1
	end
end
check(townItems >= 15, `town shops stocked ({townItems} items)`)
local packs = 0
for id in run.enemies.ambushes do
	if string.find(id, firstTown.feature.id, 1, true) == 1 then
		packs += 1
	end
end
check(packs == 7, `six building packs and a street pack registered ({packs})`)
check((run.folder:GetAttribute("TownsVisited") or 0) >= 1, "the run card counts the town as reached")

local guards = 0
for _, child in townModel:GetChildren() do
	if child:GetAttribute("Defender") == "Town" then
		guards += 1
	end
end
check(guards == ExpressConfig.Stops.Defenders.Town.Count, "deputies man the sheriff porch")
checkGeometry(townModel, 600)
-- Exercise the real enemy registry, raycast and firing path on an isolated watch post.
local field = CFrame.new(run.laneX, 120, firstTown.site.z)
local instance = Engine.makeEnv(SSS.World.TownService).Instance
local testRig = instance.new("Model")
testRig.Parent = run.folder
run.turrets:Watch(testRig, field, "Town", "test-post")
local watch = run.turrets.watches["test-post"]
local mob = run.enemies:Spawn("Yeti", field * CFrame.new(0, 0, -25), { forced = true })
local health = mob:FindFirstChildOfClass("Humanoid")
local wall = instance.new("Part")
wall.Size = Vector3.new(20, 20, 2)
wall.CFrame = field * CFrame.new(0, 4, -12)
wall.Anchored = true
wall.Parent = testRig
local beforeHit = health.Health
run.turrets:Step(1)
check(health.Health == beforeHit, "deputy holds fire through a wall")
wall:Destroy()
run.turrets:Step(1)
check(health.Health == beforeHit - ExpressConfig.Stops.Defenders.Town.Damage, "deputy fires on a visible mob")
run.turrets:Step(0.1)
check(health.Health == beforeHit - ExpressConfig.Stops.Defenders.Town.Damage, "deputy respects cooldown")
mob:PivotTo(field * CFrame.new(0, 3, -4))
run.turrets:Step(10)
check(watch.health == 0 and watch.model == nil, "nearby mob defeats a deputy")
run.turrets:RecoverDeputies()
check(
	watch.model ~= nil and watch.health == ExpressConfig.Stops.Defenders.Town.HP,
	"docking restores a defeated deputy"
)
testRig:Destroy()
local store = townModel.Store
local coal = store.Stand_Coal
local root = RunUtil.GetRoot(player)
local cost = math.floor(ExpressConfig.Shop.Coal * ExpressConfig.Stops.TownPriceRatio + 0.5)
run.jingleBucks = cost * 10
root.CFrame = coal.CFrame * CFrame.new(50, 0, 0)
coal.ShopPrompt.Triggered:Fire(player)
check(run.jingleBucks == cost * 10, "distant purchase rejected")
root.CFrame = coal.CFrame * CFrame.new(0, 0, -2)
for _ = 1, ExpressConfig.Stops.Stock.Coal + 1 do
	Engine.clock += 1
	coal.ShopPrompt.Triggered:Fire(player)
end
check(
	firstTown.stock.Coal == 0 and run.jingleBucks == cost * (10 - ExpressConfig.Stops.Stock.Coal),
	"town price and finite stock enforced"
)
local patient = RunUtil.GetHumanoid(player)
local bed = townModel.Clinic:FindFirstChild("SickBed")
root.CFrame = bed.CFrame
patient.Health = 1
local before = run.jingleBucks
bed.ClinicHeal.Triggered:Fire(player)
check(
	patient.Health == patient.MaxHealth and run.jingleBucks == before - ExpressConfig.Stops.ClinicHeal,
	"clinic charges for full healing"
)
bed.ClinicHeal.Triggered:Fire(player)
check(run.jingleBucks == before - ExpressConfig.Stops.ClinicHeal, "healthy crew pays nothing")
local itemFactory = Engine.require(SSS.Gameplay.ItemFactory)
local gift = itemFactory.Spawn(run, "GoldenGift", store.TownSellPad.CFrame * CFrame.new(0, 1, 0))
local payout = RunUtil.Payout(run, gift:GetAttribute("SellValue") * ExpressConfig.Stops.TownSellRatio)
before = run.jingleBucks
towns:Step()
check(gift.Parent == nil and run.jingleBucks == before + payout, "town sell pad uses the town multiplier")
RunManager.EndRun(runId, true, "towns visited")
task.wait(8.5)
frames(2)
check(#Engine.warnings == 0, "zero warnings during ExpressTowns")
print(`\n{passed} town checks passed.`)
