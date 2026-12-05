--!nocheck
-- Snow Towns (World/TownService): six-building main streets on the vault sites and between them, set back from
-- the line behind a trackside halt and a road, the Toy Bank shell around BankVaultService's vault, per-building
-- loot tables and guard packs, and footprints that keep the rest of the route's features out of town.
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
local bankSite = TownService.Sites[1]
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
check(stairs ~= nil and stairs.ClassName == "WedgePart", "saloon has a wedge staircase")
check(saloon:FindFirstChild("UpperFloor") ~= nil, "saloon has an upper floor")
check(
	town:FindFirstChild("ArchSign") ~= nil and town:FindFirstChild("TreeStar") ~= nil,
	"welcome arch and town tree"
)

-- The town stands back from the line: a trackside halt (boardwalk, sign, lantern) and a 40-60 stud road to the gate
-- (owner, Dec 4; the gate used to be 9 studs from the sleigh).
local halt, gate, street = TownService.Halt, TownService.Gate, TownService.Street
local deck, haltSign, road =
	town:FindFirstChild("HaltBoardwalk"), town:FindFirstChild("HaltSign"), town:FindFirstChild("TownRoad")
check(
	deck ~= nil and haltSign ~= nil and haltSign:FindFirstChild("Sign") ~= nil,
	"trackside halt with a signed boardwalk"
)
check(town:FindFirstChild("HaltLanternPost") ~= nil, "the halt has a lantern")
check(deck.Position.X - deck.Size.X / 2 > 7, "the halt clears the sleds (x -7..7)")
local walk = gate.x - halt.x1
check(walk >= 40 and walk <= 60, `the road from the halt to the gate is 40-60 studs ({walk})`)
check(
	road ~= nil
		and math.abs(road.Position.X - road.Size.X / 2 - halt.x1) < 0.01
		and math.abs(road.Position.X + road.Size.X / 2 - street.x0) < 0.01,
	"the road runs from the halt to the main street"
)
check(road.Position.Z > gate.zMin and road.Position.Z < gate.zMax, "the road runs through the gate")
local fpBuilt = TownService.Footprint
check(
	fpBuilt.xMin <= halt.x0 and fpBuilt.xMax >= TownService.Wall.x1,
	"the footprint covers the halt, road and wall"
)

-- No friendly NPCs and nothing for sale in a town (owner, Dec 4: those belong to Safe Stops).
for _, d in town:GetDescendants() do
	check(not d:IsA("Humanoid"), `no NPC in town ({d:GetFullName()})`)
	check(not d:IsA("ProximityPrompt"), `no shop or keeper prompt in town ({d:GetFullName()})`)
end

local post, postBuilt = TownService.Build(TownService.Sites[2], origin)
check(
	post:FindFirstChild("PostOffice") ~= nil and post:FindFirstChild("Bank") == nil,
	"bankless town gets a post office"
)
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
check(#towns:GetTowns() >= 2, "at least the two vault towns are planned")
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
local firstTown = towns:GetTowns()[1]
check(firstTown.site.bankName ~= nil, "first town is a vault town")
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
check(math.abs(door.Position.X - bankCF.Position.X) < 6, "bank door lines up with the vault door")

-- 7. Spawning filled the shops and registered a guard pack per building plus the street.
local townItems = 0
for _, item in run.itemsFolder:GetChildren() do
	if
		item:IsA("BasePart")
		and item.Position.Z > firstTown.site.z + fp.zMin
		and item.Position.Z < firstTown.site.z + fp.zMax
		and item.Position.X > run.laneX + fp.xMin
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
-- The street pack still stands in the street after the setback, and only springs once the crew is off the halt.
local streetPack = run.enemies.ambushes[`{firstTown.feature.id}_Street`]
check(streetPack ~= nil, "street ambush registered")
for index, cf in streetPack.points do
	local x, z = cf.Position.X - run.laneX, cf.Position.Z - firstTown.site.z
	check(
		x > street.x0 and x < street.x1 and z > street.zMin and z < street.zMax,
		`street ambush point {index} in the street ({x}, {z})`
	)
end
local haltCentre =
	Vector3.new(run.laneX + (halt.x0 + halt.x1) / 2, streetPack.position.Y, firstTown.site.z + halt.z)
check(
	(streetPack.position - haltCentre).Magnitude > streetPack.radius,
	"the street ambush cannot spring on a crew still at the halt"
)
check(streetPack.position.X - run.laneX > TownService.Wall.x0, "the street ambush triggers inside the gate")
check((run.folder:GetAttribute("TownsVisited") or 0) >= 1, "the run card counts the town as reached")

RunManager.EndRun(runId, true, "towns visited")
task.wait(8.5)
frames(2)

-- The palisade rings every building, and nothing solid stands in the gate (owner, Dec 5: walled like Dead Rails'
-- forts, one way in from the line).
do
	local wall = TownService.Wall
	local walled = TownService.Build(TownService.Sites[1], CFrame.new(0, 0, 0))
	local panels = 0
	for _, child in walled:GetChildren() do
		if child:IsA("Model") then
			local cf, size = child:GetBoundingBox()
			check(
				cf.Position.X - size.X / 2 > wall.x0
					and cf.Position.X + size.X / 2 < wall.x1
					and cf.Position.Z - size.Z / 2 > wall.z0
					and cf.Position.Z + size.Z / 2 < wall.z1,
				`{child.Name} stands inside the palisade`
			)
		end
	end
	for _, d in walled:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide then
			if d.Name == "WallPanel" then
				panels += 1
			end
			local p, half = d.Position, d.Size / 2
			local inGate = p.X - half.X < gate.x + 1
				and p.X + half.X > gate.x - 1
				and p.Z - half.Z < gate.zMax - 2
				and p.Z + half.Z > gate.zMin + 2
				and p.Y - half.Y < 7
			check(not inGate or d.Name == "MainStreet", `{d.Name} leaves the gate open`)
		end
	end
	local perimeter = 2 * (wall.x1 - wall.x0 + wall.z1 - wall.z0)
	check(
		panels >= math.ceil(perimeter / wall.bay) - 4,
		`the palisade runs all the way round ({panels} panels)`
	)
	walled:Destroy()
end

-- No two town parts may clip into each other (Dec 4: the headless build had 257 pairs: walls overlapping at
-- every corner, posts sunk into walls and roofs). Same oriented-box test as DreamTown's lobby check: block-shaped
-- visible parts, 15 separating axes, fail past 0.3 studs. Composites that overlap on purpose are allowed.
local function clipsIn(model): { string }
	local allowedPairs = {}
	for _, pair in
		{
			{ "JailBar", "JailBarTop" },
			{ "RackRifle", "Shelf" },
			{ "HitchPost", "HitchRail" },
			{ "TreeTier", "TreeTier" },
			{ "TreeSnow", "TreeTier" },
			{ "TreeTier", "TreeTrunk" },
			{ "SignGunBarrel", "SignGunGrip" },
			{ "Boardwalk", "MainStreet" },
		}
	do
		allowedPairs[pair[1] .. "|" .. pair[2]] = true
		allowedPairs[pair[2] .. "|" .. pair[1]] = true
	end
	local function planted(ground, upright)
		return (ground == "MainStreet" or ground == "Boardwalk" or string.find(ground, "Floor$") ~= nil)
			and (string.find(upright, "Post$") ~= nil or string.find(upright, "Footing$") ~= nil)
	end
	local boxes = {}
	for _, d in model:GetDescendants() do
		local shape = d.__props and d.__props.Shape
		if
			d:IsA("BasePart")
			and (d.__props.Transparency or 0) < 0.95
			and (shape == nil or string.match(tostring(shape), "([%w]+)$") == "Block")
		then
			table.insert(boxes, { name = d.Name, cf = d.CFrame, half = d.Size / 2 })
		end
	end
	local function depth(a, b)
		local ra = { a.cf.RightVector, a.cf.UpVector, a.cf.LookVector }
		local rb = { b.cf.RightVector, b.cf.UpVector, b.cf.LookVector }
		local ea, eb = { a.half.X, a.half.Y, a.half.Z }, { b.half.X, b.half.Y, b.half.Z }
		local axes = { ra[1], ra[2], ra[3], rb[1], rb[2], rb[3] }
		for i = 1, 3 do
			for j = 1, 3 do
				local c = ra[i]:Cross(rb[j])
				if c.Magnitude > 1e-6 then
					table.insert(axes, c.Unit)
				end
			end
		end
		local offset = b.cf.Position - a.cf.Position
		local best = math.huge
		for _, axis in axes do
			local reach = 0
			for k = 1, 3 do
				reach += ea[k] * math.abs(axis:Dot(ra[k])) + eb[k] * math.abs(axis:Dot(rb[k]))
			end
			local overlap = reach - math.abs(offset:Dot(axis))
			if overlap <= 0 then
				return 0
			end
			best = math.min(best, overlap)
		end
		return best
	end
	local clips = {}
	for i = 1, #boxes do
		local a = boxes[i]
		for j = i + 1, #boxes do
			local b = boxes[j]
			if
				(a.cf.Position - b.cf.Position).Magnitude <= a.half.Magnitude + b.half.Magnitude
				and not allowedPairs[a.name .. "|" .. b.name]
				and not planted(a.name, b.name)
				and not planted(b.name, a.name)
			then
				local overlap = depth(a, b)
				if overlap > 0.3 then
					table.insert(clips, string.format("%s <-> %s (%.2f)", a.name, b.name, overlap))
				end
			end
		end
	end
	return clips
end
for _, site in TownService.Sites do
	local clipModel = TownService.Build(site, CFrame.new(0, 0, 0))
	local clips = clipsIn(clipModel)
	check(#clips == 0, `{site.name}: no town parts clip into each other\n  {table.concat(clips, "\n  ")}`)
	clipModel:Destroy()
end
check(#Engine.warnings == 0, "zero warnings during ExpressTowns")
print(`\n{passed} town checks passed.`)
