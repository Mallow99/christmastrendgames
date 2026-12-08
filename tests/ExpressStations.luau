--!nocheck
-- Safe Stops (World/SafeStopBuilder, World/SafeZoneService; docs/plans/STOPS-OVERHAUL.md steps 1-5):
--   1. Every station theme builds a walled compound with no clipping parts, under the part budget.
--   2. Every service is there, with a keeper, and its prompt (or pad) is reachable on foot from the sleigh; the
--      yard's services only through a gate (block the gates and they are cut off).
--   3. Eight Station Guards: six on the corner towers (two of them across the line), two on the gate walks.
--   6. Both sides of the line (playtest 1): the store side (+X) has the General Store, Infirmary, Sell Counter
--      and Workshop Presents; the workshop side (-X) has its own platform, the Repair Yard, Coal Bunker and the
--      boards. Level crossings join them.
--   8. The Hiring and Quest Boards are grounded notice boards (posts, roof, paper notices); hands wait at a table.
--   7. Workshop Presents refill on every dock (not once per stop); an empty sack says "Restocks when you return".
--   4. In a run: guards kill enemies at the wall, never shoot a player, and enemies inside are not made to vanish.
--   5. Stops come at most ~12 minutes apart at the ends of the line (4 km and 55 km stops).
--   lune run tests/ExpressStations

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
local SafeZoneService = Engine.require(SSS.World.SafeZoneService)
local SafeStopBuilder = Engine.require(SSS.World.SafeStopBuilder)
local L = SafeStopBuilder.Layout

local PART_BUDGET = 1150 -- Dec 8: both sides of the line, real shop goods (PLAN.md decisions log)

local items = {}
for _, entry in SafeZoneService.ShopEntries do
	table.insert(items, SafeZoneService.ShopItemOf(entry))
end

local function enumName(value)
	return if value == nil then nil else string.match(tostring(value), "([%w]+)$")
end

---------------------------------------------------------------- clipping

-- Same oriented-box test as tests/ExpressTowns and DreamTown: block-shaped visible parts, 15 separating axes, fail
-- past 0.3 studs. An NPC's own body parts may overlap; so may composites that overlap on purpose.
local allowedPairs = {}
for _, pair in
	{
		{ "TreeTier", "TreeTier" },
		{ "TreeTier", "TreeTrunk" },
		{ "TreeSnow", "TreeTier" },
		{ "TreeTier", "Star" },
		-- StationDecor composites: a glow inside its tent, a lantern post set in its footing.
		{ "Tent", "TentGlow" },
		{ "LanternPost", "LanternFooting" },
		{ "Crystal", "Crystal" }, -- a crystal cluster's shards
	}
do
	allowedPairs[pair[1] .. "|" .. pair[2]] = true
	allowedPairs[pair[2] .. "|" .. pair[1]] = true
end

-- An NPC's body, or a shop display (the real item's dressing wraps its own root on purpose): parts of one group
-- may overlap each other.
local function characterOf(part, model)
	local node = part
	local group = nil
	while node and node ~= model do
		if node:FindFirstChild("HumanoidRootPart") or node:GetAttribute("ShopDisplay") then
			group = node
		end
		node = node.Parent
	end
	return group
end

local function clipsIn(model)
	local boxes = {}
	for _, d in model:GetDescendants() do
		if
			d:IsA("BasePart")
			and (d.__props.Transparency or 0) < 0.95
			and (enumName(d.__props.Shape) or "Block") == "Block"
		then
			local half = d.Size / 2
			table.insert(boxes, {
				name = d.Name,
				cf = d.CFrame,
				half = half,
				reach = half.Magnitude,
				character = characterOf(d, model),
			})
		end
	end
	local function planted(ground, upright)
		return (
			ground == "Platform"
			or ground == "YardPath"
			or string.find(ground, "Floor$") ~= nil
			or string.find(ground, "Deck$") ~= nil
		) and (string.find(upright, "Post$") ~= nil or string.find(upright, "Leg$") ~= nil)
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
				(a.cf.Position - b.cf.Position).Magnitude <= a.reach + b.reach
				and not allowedPairs[a.name .. "|" .. b.name]
				and not (a.character and a.character == b.character)
				and not planted(a.name, b.name)
				and not planted(b.name, a.name)
			then
				local overlap = depth(a, b)
				if overlap > 0.3 then
					local at = (a.cf.Position + b.cf.Position) / 2
					table.insert(
						clips,
						string.format(
							"%s <-> %s (%.2f at %.1f, %.1f, %.1f)",
							a.name,
							b.name,
							overlap,
							at.X,
							at.Y,
							at.Z
						)
					)
				end
			end
		end
	end
	return clips, #boxes
end

---------------------------------------------------------------- walking

-- A 1-stud grid over the compound. A cell's floor is the highest walkable surface over it (platform, ramp, yard
-- path, building floors; the snow at y 0 otherwise). Any other colliding part whose height overlaps a player's
-- body above that floor blocks the cell. Walking may step up at most 1 stud between cells (the ramps climb 0.27 a
-- stud) and may drop any height.
local WALKABLE = { Platform = true, Ramp = true, YardPath = true, ShopFloor = true, LevelCrossing = true }
local GRID = { x0 = -50, x1 = 122, z0 = -197, z1 = 197 }

local function localPoint(part, point)
	return part.CFrame:PointToObjectSpace(point)
end

local function topAt(part, x, z)
	-- Height of the part's top face over (x, z), or nil if (x, z) is off it.
	local cf, half = part.CFrame, part.Size / 2
	local up = cf.UpVector
	local p0 = cf.Position + up * half.Y
	if math.abs(up.Y) < 0.5 then
		return nil
	end
	local y = p0.Y - (up.X * (x - p0.X) + up.Z * (z - p0.Z)) / up.Y
	local lp = localPoint(part, Vector3.new(x, y, z))
	if math.abs(lp.X) <= half.X and math.abs(lp.Z) <= half.Z then
		return y
	end
	return nil
end

local function worldBox(part)
	local cf, half = part.CFrame, part.Size / 2
	local ex = math.abs(cf.RightVector.X) * half.X
		+ math.abs(cf.UpVector.X) * half.Y
		+ math.abs(cf.LookVector.X) * half.Z
	local ey = math.abs(cf.RightVector.Y) * half.X
		+ math.abs(cf.UpVector.Y) * half.Y
		+ math.abs(cf.LookVector.Y) * half.Z
	local ez = math.abs(cf.RightVector.Z) * half.X
		+ math.abs(cf.UpVector.Z) * half.Y
		+ math.abs(cf.LookVector.Z) * half.Z
	local p = cf.Position
	return p.X - ex, p.X + ex, p.Y - ey, p.Y + ey, p.Z - ez, p.Z + ez
end

local function walkGrid(model, blockedZ)
	local floors, blocked = {}, {}
	local function key(x, z)
		return x * 100000 + z
	end
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide ~= false and d.__props.CanCollide ~= false then
			table.insert(parts, d)
		end
	end
	for _, part in parts do
		if WALKABLE[part.Name] then
			local x0, x1, _, _, z0, z1 = worldBox(part)
			for x = math.ceil(x0), math.floor(x1) do
				for z = math.ceil(z0), math.floor(z1) do
					local y = topAt(part, x, z)
					if y then
						local k = key(x, z)
						floors[k] = math.max(floors[k] or 0, y)
					end
				end
			end
		end
	end
	for _, part in parts do
		if not WALKABLE[part.Name] then
			local x0, x1, y0, y1, z0, z1 = worldBox(part)
			for x = math.ceil(x0 - 0.5), math.floor(x1 + 0.5) do
				for z = math.ceil(z0 - 0.5), math.floor(z1 + 0.5) do
					local floor = floors[key(x, z)] or 0
					if y1 > floor + 0.6 and y0 < floor + 5.5 then
						blocked[key(x, z)] = true
					end
				end
			end
		end
	end
	for _, z in blockedZ or {} do
		for x = L.frontX - 2, L.frontX + 2 do
			for dz = -L.gateHalf, L.gateHalf do
				blocked[key(x, z + dz)] = true
			end
		end
	end
	-- Flood fill from the platform's trackside edge, where the crew steps off the sleigh.
	local reached = {}
	local queue = {}
	for z = -140, 140, 10 do
		local x = math.ceil(L.platformX - L.platformWidth / 2 + 1)
		local k = key(x, z)
		if not blocked[k] then
			reached[k] = floors[k] or 0
			table.insert(queue, { x, z })
		end
	end
	local head = 1
	while head <= #queue do
		local cell = queue[head]
		head += 1
		local x, z = cell[1], cell[2]
		local here = reached[key(x, z)]
		for _, step in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local nx, nz = x + step[1], z + step[2]
			if nx >= GRID.x0 and nx <= GRID.x1 and nz >= GRID.z0 and nz <= GRID.z1 then
				local k = key(nx, nz)
				local floor = floors[k] or 0
				if reached[k] == nil and not blocked[k] and floor - here <= 1 then
					reached[k] = floor
					table.insert(queue, { nx, nz })
				end
			end
		end
	end
	return function(point, distance)
		-- Can someone standing on a reached cell get within `distance` of `point` (from chest height)?
		local r = math.ceil(distance)
		for x = math.floor(point.X) - r, math.ceil(point.X) + r do
			for z = math.floor(point.Z) - r, math.ceil(point.Z) + r do
				local floor = reached[key(x, z)]
				if floor and (Vector3.new(x, floor + 2.5, z) - point).Magnitude <= distance then
					return true
				end
			end
		end
		return false
	end
end

---------------------------------------------------------------- 1-3: every theme

local themes = {}
for name in ExpressConfig.StationThemes do
	table.insert(themes, name)
end
table.sort(themes)
local walkedOnce = false
local clipReport = {}
for _, themeName in themes do
	local layout = SafeStopBuilder.Build(CFrame.new(0, 0, 0), {
		name = themeName,
		theme = ExpressConfig.StationThemes[themeName],
		items = items,
		healCost = 40,
		repairCost = 150,
		rng = Engine.Random.new(7),
	})
	local model = layout.model
	local clips, scanned = clipsIn(model)
	check(scanned > 300, `{themeName}: the clipping check scans the compound ({scanned} parts)`)
	if #clips == 0 then
		check(true, `{themeName}: no station parts clip into each other`)
	else
		table.insert(clipReport, `{themeName}:\n  {table.concat(clips, "\n  ")}`)
	end
	local count = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			count += 1
		end
	end
	check(count <= PART_BUDGET, `{themeName}: {count} parts, within the {PART_BUDGET} budget`)

	if not walkedOnce then
		walkedOnce = true
		-- Services, keepers and prompts.
		for _, service in { "Store", "Sell", "Infirmary", "Repair", "Coal", "Armory" } do
			local npc = layout.keepers[service]
			check(
				npc and npc:IsDescendantOf(model) and npc:FindFirstChildOfClass("Humanoid") == nil,
				`{service} has a keeper (anchored, no Humanoid)`
			)
		end
		local keys = {}
		for _, prompt in layout.shopPrompts do
			keys[prompt:GetAttribute("ShopKey")] = (keys[prompt:GetAttribute("ShopKey")] or 0) + 1
		end
		for _, entry in SafeZoneService.ShopEntries do
			check(keys[entry.key] ~= nil, `the General Store stocks {entry.key}`)
		end
		check(
			keys.Coal == 2 and keys.RepairPlanks == 2,
			"coal at the bunker and planks at the repair yard too"
		)
		check(
			model:FindFirstChild("SellPad") and model:FindFirstChild("KidDeliveryZone"),
			"sell and delivery pads"
		)

		-- Reachable on foot from the sleigh, the yard only through a gate.
		local canReach = walkGrid(model)
		local cutOff = walkGrid(model, L.gates)
		local function reachPrompt(prompt)
			return canReach(prompt.Parent.Position, prompt.MaxActivationDistance)
		end
		for _, prompt in layout.shopPrompts do
			check(
				reachPrompt(prompt),
				`{prompt.Parent.Name} ({prompt:GetAttribute("ShopKey")}) reachable on foot`
			)
		end
		check(reachPrompt(layout.healPrompt), "the Infirmary's heal prompt is reachable")
		check(reachPrompt(layout.repairPrompt), "the Repair Yard's prompt is reachable")
		check(canReach(layout.sellPad.Position, 4), "the Sell Counter's pad is reachable")
		check(canReach(layout.deliveryPad.Position, 4), "the Kid Delivery Zone is reachable")
		check(canReach(layout.spawnCFrame.Position, 3), "the Infirmary's respawn point is reachable")
		-- The Outfitter counter is built at outfitterOrigin; its customers stand on the counter's +X side.
		local counterFront = layout.outfitterOrigin.Position + Vector3.new(3.5, 2.5, 0)
		check(
			layout.outfitterOrigin.Position.X > L.frontX and canReach(counterFront, 2),
			"the Outfitter & Armory counter is inside the yard and reachable"
		)
		check(not cutOff(counterFront, 2), "and only through a gate")
		check(
			not cutOff(layout.healPrompt.Parent.Position, layout.healPrompt.MaxActivationDistance)
				and not cutOff(layout.sellPad.Position, 4),
			"with the gates shut the yard is cut off: the palisade is closed"
		)
		local yardPrompts = 0
		for _, prompt in layout.shopPrompts do
			if
				prompt.Parent.Position.X > L.frontX
				and not cutOff(prompt.Parent.Position, prompt.MaxActivationDistance)
			then
				yardPrompts += 1
			end
		end
		check(
			yardPrompts == #SafeZoneService.ShopEntries,
			"every General Store prompt is reached through a gate"
		)

		-- Guards.
		check(#layout.guards == 8, "eight Station Guards")
		local onTowers, onGates = 0, 0
		for _, guard in layout.guards do
			check(
				guard.model:FindFirstChildOfClass("Humanoid") == nil,
				"guards have no Humanoid: nothing can hurt them"
			)
			local p = guard.root.Position
			if math.abs(math.abs(p.Z) - L.endZ) < 1 then
				onTowers += 1
			elseif p.X > L.frontX - 3 and p.X < L.frontX + 4 then
				onGates += 1
			end
			check(p.Y > 14, "guards stand above the wall")
		end
		check(
			onTowers == 6 and onGates == 2,
			"six guards on the corner towers (two across the line), two over the gates"
		)

		-- 6. Both sides of the line.
		local platforms = {}
		for _, d in model:GetChildren() do
			if d.Name == "Platform" then
				table.insert(platforms, d)
			end
		end
		table.sort(platforms, function(a, b)
			return a.Position.X < b.Position.X
		end)
		check(
			#platforms == 2
				and math.abs(platforms[1].Position.X + platforms[2].Position.X) < 0.01
				and platforms[1].Size == platforms[2].Size,
			"a real platform on each side of the line, mirrored"
		)
		local function sideOf(part)
			return if part.Position.X > 0 then 1 else -1
		end
		check(
			sideOf(layout.healPrompt.Parent) == 1 and sideOf(layout.sellPad) == 1,
			"store side (+X): the Infirmary and Sell Counter"
		)
		check(sideOf(model.Stand_Coal) == 1, "store side: the General Store")
		check(layout.pileOrigin.Position.X > 0, "store side: the Workshop Presents pile")
		check(sideOf(layout.repairPrompt.Parent) == -1, "workshop side (-X): the Repair Yard")
		check(sideOf(model.CoalHeap) == -1, "workshop side: the Coal Bunker")
		check(sideOf(layout.keepers.Repair.HumanoidRootPart) == -1, "Mechanic Bolt on the far side")
		check(
			layout.boardAnchor.Position.X < 0 and layout.boardAnchor.RightVector.X < -0.99,
			"the boards' anchor is on the far platform, in the mirrored frame"
		)
		check(
			reachPrompt(layout.repairPrompt) and canReach(model.CoalHeap.Position, 9),
			"the far side is reachable on foot over a level crossing"
		)
		local crossingCount = 0
		for _, d in model:GetChildren() do
			if d.Name == "LevelCrossing" then
				crossingCount += 1
				check(math.abs(d.Position.X) < 0.01 and d.Size.X > 30, "a level crossing spans the line")
			end
		end
		check(crossingCount == 2, "a level crossing past each platform end")
		local farGuards = 0
		for _, guard in layout.guards do
			if guard.root.Position.X < 0 then
				farGuards += 1
			end
		end
		check(farGuards == 2, "two guards on the far trackside towers")
	end
	model:Destroy()
end

check(#clipReport == 0, `station parts clip into each other:\n{table.concat(clipReport, "\n")}`)

---------------------------------------------------------------- 4: in a run

local RunManager = Engine.require(SSS.Gameplay.RunManager)
local RunUtil = Engine.require(SSS.Gameplay.RunUtil)
RunManager.Start()
local p1 = Engine.newPlayer(game, 301, "Gwen")
local runId = RunManager.StartRun({ p1 }, { difficulty = "normal" })
local run = RunUtil.GetRun(runId)
frames(5)
local stationConfig = ExpressConfig.SafeZones.Stations[2]
run.train.z = stationConfig.Z + 10
run.train.speed = 0
run.train:_layout(true)
frames(60)
local station = run.safeZones:GetDockedStation()
check(
	station ~= nil and station.model ~= nil and #station.guards == 8,
	"a docked station has its eight guards"
)
local laneX, z = run.laneX, station.z

local function root(player)
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end
local humanoid = p1.Character:FindFirstChildOfClass("Humanoid")

-- A quiet station: no enemies, a player right next to a gate guard. Nobody shoots.
for _, enemy in run.enemies.enemies do
	run.enemies:_despawn(enemy)
end
p1.Character:PivotTo(CFrame.new(laneX + 33.5, 14 + 3, z + 40 + 3))
local shotsBefore = run.safeZones.guardShots
local healthBefore = humanoid.Health
frames(90)
check(run.safeZones.guardShots == shotsBefore, "with no enemies about, the guards hold fire")
check(humanoid.Health == healthBefore, "a player beside a guard is never shot")

-- An elf comes at the south wall: the guards shoot it down.
local elf = run.enemies:Spawn("ElfZombie", CFrame.new(laneX + 60, 3, z - 190), { forced = true })
check(elf ~= nil, "an enemy can come at the wall")
local before = run.safeZones.guardShots
for _ = 1, 20 do
	frames(15)
	if
		not elf.Parent
		or (elf:FindFirstChildOfClass("Humanoid") and elf:FindFirstChildOfClass("Humanoid").Health <= 0)
	then
		break
	end
end
check(run.safeZones.guardShots > before, "the guards fire at an enemy outside the wall")
local elfHumanoid = elf:FindFirstChildOfClass("Humanoid")
check(not elf.Parent or (elfHumanoid and elfHumanoid.Health <= 0), "and kill it")
check(humanoid.Health == healthBefore, "the player still takes no guard fire")

-- An elf that gets inside is not made to vanish (the old rule): the guards deal with it.
local intruder = run.enemies:Spawn("ElfZombie", CFrame.new(laneX + 70, 3, z), { forced = true })
check(intruder ~= nil, "an enemy can be inside the walls")
frames(3)
check(intruder.Parent ~= nil, "an enemy inside a Safe Stop no longer poofs on contact")
for _ = 1, 20 do
	frames(15)
	if not intruder.Parent then
		break
	end
	local h = intruder:FindFirstChildOfClass("Humanoid")
	if h and h.Health <= 0 then
		break
	end
end
local ih = intruder:FindFirstChildOfClass("Humanoid")
check(not intruder.Parent or (ih and ih.Health <= 0), "the guards kill an enemy inside the walls")
check(
	not run.enemies:Spawn("ElfZombie", CFrame.new(laneX + 70, 3, z + 20)),
	"nothing spawns inside SafeRadius"
)

-- The Outfitter counter stands inside the Armory: no second counter outside the walls, across the track.
local outfitter = run.shopShelves.folder:FindFirstChild(`ShopShelf_{station.index}`)
check(outfitter ~= nil, "the station's Outfitter counter is built with the station")
local counter = outfitter.ShelfCounter
check(
	counter.Position.X > laneX + L.frontX
		and math.abs(counter.Position.Z - station.outfitterOrigin.Position.Z) < 0.01,
	"the Outfitter counter stands inside the Armory, behind the walls"
)
for _, shelf in run.shopShelves.folder:GetChildren() do
	if shelf.Name ~= "ShopShelf_Depot" and shelf.PrimaryPart then
		check(shelf.PrimaryPart.Position.X > laneX, `{shelf.Name} is not across the track`)
	end
end
check(outfitter:FindFirstChild("SheriffBoard") ~= nil, "the Sheriff's bounty board is in the Armory")

-- Keepers talk: their lines in turn, then what they do, then from the top (Contracts/KeeperDialogue).
local KeeperDialogue = Engine.require(game:GetService("ReplicatedStorage").Contracts.KeeperDialogue)
for _, service in { "Store", "Sell", "Infirmary", "Repair", "Coal", "Armory" } do
	local npc
	for _, d in station.model:GetDescendants() do
		if d.Name == KeeperDialogue[service].Name and d:FindFirstChild("HumanoidRootPart") then
			npc = d
		end
	end
	check(
		npc ~= nil and npc.HumanoidRootPart:FindFirstChild("TalkPrompt") ~= nil,
		`{service}: the keeper has a Talk prompt`
	)
	local said = {}
	for _ = 1, #KeeperDialogue[service].Lines + 2 do
		Engine.clock += 1
		table.insert(said, run.safeZones:Talk(p1, service, npc))
	end
	local lines = KeeperDialogue[service].Lines
	check(
		said[1] == lines[1]
			and said[#lines] == lines[#lines]
			and said[#lines + 1] == KeeperDialogue[service].Service
			and said[#lines + 2] == lines[1],
		`{KeeperDialogue[service].Name} says {#lines} lines, then their service, then starts over`
	)
	check(
		npc.Head:FindFirstChild("Speech") ~= nil,
		`{KeeperDialogue[service].Name}'s line shows over their head`
	)
end

-- Services work in a run.
local stand = station.model:FindFirstChild("Stand_Coal", true)
check(stand ~= nil, "the General Store has a coal stand")

-- Playtest: pressing E at the coal stand bought the Passenger Car (29 stands sat 1.9 studs apart, each reaching
-- 8 studs). Sweep the store floor at a player's root height: no spot may have two buy prompts in reach, and every
-- stand must be reachable on its own. Big buys need a deliberate hold.
local stands = {}
for _, descendant in station.model:GetChildren() do
	if string.sub(descendant.Name, 1, 6) == "Stand_" and descendant:FindFirstChild("ShopPrompt") then
		table.insert(stands, descendant)
	end
end
check(#stands == #SafeZoneService.ShopEntries, "every shop item has its own General Store display")
-- The displays are the real goods, not gold cubes: an item's own dressing, a weapon's, or a car catalogue.
local looks = { item = 0, tool = 0, catalogue = 0 }
for _, s in stands do
	check(s:GetAttribute("ShopDisplay") == true and s.Anchored, `{s.Name} is an anchored display`)
	check(
		s:GetAttribute("ItemId") == nil
			and s:GetAttribute("Draggable") == nil
			and s:GetAttribute("FuelValue") == nil,
		`{s.Name} can't be grabbed, burned or sold`
	)
	check(s:FindFirstChildWhichIsA("BillboardGui", true) == nil, `{s.Name} has no floating label`)
	check(enumName(s.__props.Material) ~= "Neon", `{s.Name} is not a glowing cube`)
	if s:FindFirstChild("CataloguePage") then
		looks.catalogue += 1
	elseif #s:GetChildren() > 2 then
		if
			string.find(s.Name, "Rifle")
			or string.find(s.Name, "Shotgun")
			or string.find(s.Name, "Cannon")
		then
			looks.tool += 1
		else
			looks.item += 1
		end
	end
end
check(
	looks.catalogue == 2 and looks.tool == 3 and looks.item >= 6,
	`cars from the catalogue, guns on the rack, goods on the tables ({looks.catalogue}/{looks.tool}/{looks.item})`
)
check(
	station.model.Stand_CandyCaneRifle.Position.Z > station.model.GunRack.Position.Z - 2,
	"the rifle hangs on the gun rack"
)
-- Sweep the store floor at a player's root height. Any colliding part inside the store blocks a character
-- (about 2 x 1 studs, so half a stud of clearance).
local storeFloor, bestDistance = nil, math.huge
for _, descendant in station.model:GetChildren() do
	if descendant.Name == "ShopFloor" then
		local distance = (descendant.Position - stands[1].Position).Magnitude
		if distance < bestDistance then
			storeFloor, bestDistance = descendant, distance
		end
	end
end
local rootY = storeFloor.Position.Y + storeFloor.Size.Y / 2 + 3
local minX = storeFloor.Position.X - storeFloor.Size.X / 2 + 1
local maxX = storeFloor.Position.X + storeFloor.Size.X / 2 - 1
local minZ = storeFloor.Position.Z - storeFloor.Size.Z / 2 + 1
local maxZ = storeFloor.Position.Z + storeFloor.Size.Z / 2 - 1
local blockers = {}
for _, descendant in station.model:GetDescendants() do
	if descendant:IsA("BasePart") and descendant.CanCollide and descendant ~= storeFloor then
		local x0, x1, y0, y1, z0, z1 = worldBox(descendant)
		if x1 > minX and x0 < maxX and z1 > minZ and z0 < maxZ and y1 > rootY - 2.5 and y0 < rootY + 2.5 then
			table.insert(blockers, { x0 - 0.5, x1 + 0.5, z0 - 0.5, z1 + 0.5 })
		end
	end
end
local function blocked(point)
	for _, box in blockers do
		if point.X > box[1] and point.X < box[2] and point.Z > box[3] and point.Z < box[4] then
			return true
		end
	end
	return false
end
local crowded, soloReach = 0, {}
for x = minX, maxX, 0.25 do
	for sweepZ = minZ, maxZ, 0.25 do
		local point = Vector3.new(x, rootY, sweepZ)
		if not blocked(point) then
			local inReach = {}
			for _, s in stands do
				if (s.Position - point).Magnitude <= s.ShopPrompt.MaxActivationDistance then
					table.insert(inReach, s)
				end
			end
			if #inReach > 1 then
				crowded += 1
			elseif #inReach == 1 then
				soloReach[inReach[1]] = true
			end
		end
	end
end
check(crowded == 0, `no spot in the store has two buy prompts in reach ({crowded} crowded spots)`)
local unreachable = {}
for _, s in stands do
	if not soloReach[s] then
		table.insert(unreachable, s.Name)
	end
end
check(#unreachable == 0, "every stand can be reached on its own: " .. table.concat(unreachable, ", "))
local bigBuysHeld = true
for _, s in stands do
	local price = tonumber(string.match(s.ShopPrompt.ActionText, "%((%d+) JB%)")) or 0
	if price >= 150 and s.ShopPrompt.HoldDuration < 0.75 then
		bigBuysHeld = false
	end
end
check(bigBuysHeld, "items of 150 JB or more need a deliberate hold to buy")
run.jingleBucks = 1000
humanoid.Health = humanoid.MaxHealth / 2
p1.Character:PivotTo(station.spawnCFrame)
check(run.safeZones:Heal(p1), "the Infirmary heals for a fee")
check(
	humanoid.Health == humanoid.MaxHealth and run.jingleBucks == 1000 - ExpressConfig.SafeZones.HealCost,
	"healed to full, fee paid"
)
check(
	(root(p1).Position - station.spawnCFrame.Position).Magnitude < 8,
	"the crew stands in the Infirmary (respawn point)"
)

---------------------------------------------------------------- 8: grounded notice boards on the workshop side

local platformTop = ExpressConfig.Track.GroundY + L.platformHeight
local questBoard = station.model:FindFirstChild("QuestBoard")
check(
	questBoard ~= nil and questBoard.Position.X < laneX - 20,
	"the Quest Board stands on the workshop platform"
)
local posts, grounded = 0, true
for _, d in station.model:GetChildren() do
	if d.Name == "BoardPost" then
		posts += 1
		grounded = grounded and math.abs(d.Position.Y - d.Size.Y / 2 - platformTop) < 0.05
	end
end
check(posts >= 2 and grounded, `board posts stand on the platform ({posts} posts)`)
check(station.model:FindFirstChild("BoardRoof") ~= nil, "the boards have a roof")
local questNotes = 0
for _, d in station.model:GetChildren() do
	if d.Name == "QuestNote" then
		questNotes += 1
		check(
			d:FindFirstChild("QuestPrompt") ~= nil and d:FindFirstChild("Sign") ~= nil,
			"a paper quest notice with its job"
		)
		check(
			d.Size.X <= 0.15 and enumName(d.__props.Material) ~= "Neon",
			"the notice is thin paper on the board"
		)
	end
end
check(questNotes >= 1, "the Quest Board offers jobs")
local hiringBoard = station.model:FindFirstChild("HiringBoard")
if hiringBoard then
	local hiringTable = station.model:FindFirstChild("HiringTable")
	check(hiringTable ~= nil, "the hired hands have a table beside the Hiring Board")
	check(
		math.abs(hiringTable.Position.Y - hiringTable.Size.Y / 2 - platformTop) < 0.05,
		"the hiring table stands on the platform"
	)
	local hands = 0
	for _, d in station.model:GetChildren() do
		if d:GetAttribute("RecruitNpc") then
			hands += 1
			local r = d.HumanoidRootPart.Position
			check(
				r.X < hiringTable.Position.X
					and math.abs(r.Z - hiringTable.Position.Z) <= hiringTable.Size.Z / 2,
				`{d.Name} waits behind the hiring table`
			)
			check(math.abs(r.Y - 3 - platformTop) < 0.05, `{d.Name} stands on the platform`)
		end
	end
	check(hands >= 1, "hands wait at the Hiring Board")
end

---------------------------------------------------------------- 7: Workshop Presents restock on every dock

local function presentCount()
	local n = 0
	for _, item in run.itemsFolder:GetChildren() do
		if item:GetAttribute("ItemId") == "Present" then
			n += 1
		end
	end
	return n
end
local pile = station.model:FindFirstChild("PresentPile")
local function pileText()
	return pile.Label.Text.Text
end
check(
	pile ~= nil and pile:FindFirstChild("PresentPrompt") ~= nil and pileText() == "Workshop Presents",
	"a full Workshop Presents sack waits at the dock"
)
local presentsBefore = presentCount()
check(run.safeZones:UnloadPresents(p1, station), "the crew unloads the sack")
check(
	presentCount() == presentsBefore + ExpressConfig.Presents.RestockCount,
	`the workshop sends {ExpressConfig.Presents.RestockCount} presents`
)
check(
	pile:FindFirstChild("PresentPrompt") == nil and pileText() == "Restocks when you return",
	"the empty sack has no dead prompt and says when it comes back"
)
check(not run.safeZones:UnloadPresents(p1, station), "an empty sack gives nothing")
check(presentCount() == presentsBefore + ExpressConfig.Presents.RestockCount, "no extra presents")
-- Stopping and starting again at the same platform is not a new visit.
run.train.speed = 0
run.train.z = station.z + 400
run.train:_layout(true)
frames(10)
check(run.safeZones:GetDockedStation() == nil, "the train pulls out of the station")
run.train.z = station.z + 10
run.train:_layout(true)
frames(10)
check(run.safeZones:GetDockedStation() == station, "and docks again")
check(
	not station.presentsReady and pileText() == "Restocks when you return",
	"a quick re-dock does not refill it"
)
-- A real return (the cooldown has passed): every dock refills the sack, not just the first.
for visit = 1, 2 do
	station.presentsTakenAt -= ExpressConfig.Presents.RestockCooldown + 1
	run.train.z = station.z + 400
	run.train:_layout(true)
	frames(10)
	run.train.z = station.z + 10
	run.train:_layout(true)
	frames(10)
	check(
		station.presentsReady
			and pile:FindFirstChild("PresentPrompt") ~= nil
			and pileText() == "Workshop Presents",
		`docking again refills the sack (return {visit})`
	)
	local count = presentCount()
	check(run.safeZones:UnloadPresents(p1, station), `and it unloads again (return {visit})`)
	check(presentCount() == count + ExpressConfig.Presents.RestockCount, `with a full load (return {visit})`)
end

RunManager.EndRun(runId, "test")
frames(5)

---------------------------------------------------------------- 5: frequency

local stops = { 0 }
for _, s in ExpressConfig.SafeZones.Stations do
	table.insert(stops, s.Z)
end
table.insert(stops, ExpressConfig.Track.FinishZ)
for index = 2, #stops do
	check(stops[index] > stops[index - 1], `stops are in route order ({stops[index]})`)
end
check(stops[2] <= 5000, "the first Safe Stop comes within the first 5 km")
check(stops[#stops] - stops[#stops - 1] <= 6000, "the last Safe Stop is within 6 km of the Sanctuary")

check(
	#Engine.warnings == 0,
	`zero warnings during ExpressStations\n  {table.concat(Engine.warnings, "\n  ")}`
)
print(`\n{passed} station checks passed.`)
