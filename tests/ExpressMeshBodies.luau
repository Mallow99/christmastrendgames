--!nocheck
-- Uploaded sleigh meshes (Gameplay/MeshLoader) against the Part-built cars (Train/TrainBuilder). The headless engine
-- can't load assets, so each mesh is rebuilt from its pieces' bounds, measured from assets/Meshes/*.fbx by Blender
-- into tests/support/MeshPieces.json (regenerate after changing tools/blender/sleigh.py or sled_cars.py).
--   1. Each mesh is applied, fitted inside its car (sleds) or with its tail on its car (the lead sleigh).
--   2. Collision follows what you see: no hidden Part-body piece collides except the chassis floor and gangways,
--      and every wall, bench and roof piece of the mesh has a collider.
--   3. The crew can stand inside each car; the sides hold them in.
--   4. A mesh that lands wrong (floor off the car floor) is dropped for the Part body; one imported across the car
--      is turned to run along it.
--   lune run tests/ExpressMeshBodies

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")
local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, ROOT)

local Instance = Engine.makeEnv(nil).Instance

local passed = 0
local function check(condition, message)
	if not condition then
		error("FAIL: " .. message, 2)
	end
	passed += 1
	print("ok  " .. message)
end

local SSS = game:GetService("ServerScriptService")
local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local MeshLoader = Engine.require(SSS.Gameplay.MeshLoader)
Engine.require(SSS.Train.ExtraCarManager).RegisterCars()
local TrainBuilder = Engine.require(SSS.Train.TrainBuilder)

local pieces = serde.decode("json", fs.readFile(ROOT .. "/tests/support/MeshPieces.json"))

local function fakeMesh(key, lift, across)
	local model = Instance.new("Model")
	model.Name = key
	local pivot = Instance.new("Part")
	pivot.Name = "Pivot"
	pivot.Size = Vector3.new(0.2, 0.2, 0.2)
	pivot.CFrame = CFrame.new()
	pivot.Parent = model
	for _, piece in pieces[key] do
		local lo = Vector3.new(piece.min[1], piece.min[2] + (lift or 0), piece.min[3])
		local hi = Vector3.new(piece.max[1], piece.max[2] + (lift or 0), piece.max[3])
		local part = Instance.new("Part")
		part.Name = piece.name
		local size = (hi - lo):Max(Vector3.new(0.05, 0.05, 0.05))
		local centre = (lo + hi) / 2
		if across then
			-- Imported a quarter-turn off: the layout turned -90 degrees about Y (sizes swap X and Z).
			centre = CFrame.Angles(0, -math.pi / 2, 0):PointToWorldSpace(centre)
			size = Vector3.new(size.Z, size.Y, size.X)
		end
		part.Size = size
		part.CFrame = CFrame.new(centre)
		part.Parent = model
	end
	return model
end

local function inside(point, part)
	local p = part.CFrame:PointToObjectSpace(point)
	local h = part.Size / 2
	return math.abs(p.X) <= h.X and math.abs(p.Y) <= h.Y and math.abs(p.Z) <= h.Z
end

-- Does a player-sized box (2 wide, 5 tall, 1 deep) standing at (x, floorTop, z) touch anything that collides?
local function blockedAt(car, x, z)
	local root = car.PrimaryPart
	local floorTop = root.Size.Y / 2
	for _, d in car:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide == true and d ~= root and d.Name ~= "Gangway" then
			for _, dy in { 0.6, 2.5, 4.5 } do
				for _, dx in { -0.9, 0, 0.9 } do
					if inside(root.CFrame:PointToWorldSpace(Vector3.new(x + dx, floorTop + dy, z)), d) then
						return d.Name
					end
				end
			end
		end
	end
	return nil
end

local CARS = {
	{ carType = "Locomotive", key = "SantaSleigh", lead = true },
	{ carType = "PassengerCar", key = "Sleigh_PassengerCar" },
	{ carType = "Caboose", key = "Sleigh_Caboose" },
}

for _, entry in CARS do
	MeshLoader.Prime(entry.key, fakeMesh(entry.key))
	local car = TrainBuilder.Build(entry.carType, CFrame.new(0, 10, 0))
	local root = car.PrimaryPart
	local name = entry.carType
	check(car:GetAttribute("MeshBody") == entry.key, `{name}: the {entry.key} mesh is applied`)

	-- 1. Fit.
	local body = car:FindFirstChild("MeshBody")
	local lo, hi = math.huge, -math.huge
	for _, d in body:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Pivot" then
			local c = root.CFrame:PointToObjectSpace(d.Position)
			lo = math.min(lo, c.Z - d.Size.Z / 2)
			hi = math.max(hi, c.Z + d.Size.Z / 2)
		end
	end
	local limit = root.Size.Z / 2 + ExpressConfig.Train.CouplingGap / 2
	check(
		lo >= -limit - 0.01,
		`{name}: the mesh's tail stays on the car ({string.format("%.2f", lo)} >= {-limit})`
	)
	if not entry.lead then
		check(
			hi <= limit + 0.01,
			`{name}: the mesh's front stays on the car ({string.format("%.2f", hi)} <= {limit})`
		)
	else
		check(hi > limit, "the lead sleigh's reindeer team runs out ahead of the car")
	end

	-- 2. Collision follows what you see.
	local ghosts = {}
	for _, d in car:GetDescendants() do
		if
			d:IsA("BasePart")
			and d.CanCollide == true
			and (d.Transparency or 0) >= 1
			and not d:IsDescendantOf(body)
			and not (d.Parent and d.Parent.Name == "MeshColliders")
			and d.Name ~= "Chassis"
			and d.Name ~= "Gangway"
		then
			table.insert(ghosts, d.Name)
		end
	end
	check(#ghosts == 0, `{name}: no invisible Part-body piece collides ({table.concat(ghosts, ", ")})`)
	local colliders = car:FindFirstChild("MeshColliders")
	local have = {}
	for _, c in colliders and colliders:GetChildren() or {} do
		have[string.gsub(c.Name, "^Collider_", "")] = true
		check(c.CanCollide and c.Transparency == 1, `{name}: {c.Name} is an invisible collider`)
	end
	for _, wanted in MeshLoader.Profiles[entry.key].colliders do
		check(have[wanted], `{name}: the mesh's {wanted} collides`)
	end
	local chassis = car:FindFirstChild("Chassis")
	check(
		chassis.CanCollide and chassis.Transparency == 1,
		`{name}: the chassis still carries the crew, hidden`
	)
	for _, d in body:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide == true then
			error(`FAIL: {name}: mesh piece {d.Name} collides`)
		end
	end
	car:Destroy()
end

-- 3. Standing room and walls.
MeshLoader.Prime("SantaSleigh", fakeMesh("SantaSleigh"))
local sleigh = TrainBuilder.Build("Locomotive", CFrame.new(0, 10, 0))
for _, spot in { { -4, -12 }, { -4, -10 }, { 0, -12 }, { -2, -13 } } do
	local hit = blockedAt(sleigh, spot[1], spot[2])
	check(
		hit == nil,
		`the sleigh has standing room at ({spot[1]}, {spot[2]}){if hit then " - blocked by " .. hit else ""}`
	)
end
check(blockedAt(sleigh, 6.4, -10) ~= nil, "the sleigh's sides hold the crew in")
local front = sleigh.MeshColliders:FindFirstChild("Collider_SleighFront")
local frontZ = sleigh.PrimaryPart.CFrame:PointToObjectSpace(front.Position).Z
check(blockedAt(sleigh, 0, frontZ) ~= nil, "the sleigh's front keeps the crew out of the reindeer")
check(front.Size.Y >= 7, "the front collider is head-high, so nobody steps over it")
local bench = sleigh.MeshColliders.Collider_Bench
local benchFront = bench.Position.Z + bench.Size.Z / 2
local railBack = front.Position.Z - front.Size.Z / 2
for _, name in
	{
		"DashboardConsole",
		"FuelGauge",
		"SpeedGauge",
		"DistanceGauge",
		"TimeGauge",
		"DriverSeat",
		"DriverSeatBack",
		"DriverSeatPedestal",
		"Furnace",
		"FurnaceMouth",
		"FurnaceHopper",
	}
do
	local part = sleigh[name]
	local cf, size = part.CFrame, part.Size
	local reach = (
		math.abs(cf.RightVector.Z) * size.X
		+ math.abs(cf.UpVector.Z) * size.Y
		+ math.abs(cf.LookVector.Z) * size.Z
	) / 2
	check(
		part.Position.Z - reach > benchFront and part.Position.Z + reach < railBack,
		`{name} fits between the bench and front rail`
	)
end
local hopper = sleigh.FurnaceHopper.Position
for _, z in { -12, -10, -8, hopper.Z } do
	check(blockedAt(sleigh, hopper.X, z) == nil, `the approach to the Magic Stove is clear at Z={z}`)
end
check(
	blockedAt(sleigh, 0.4, sleigh.DriverSeat.Position.Z) == nil,
	"the aisle between the stove and seat is clear"
)
-- Playtest: this aisle is the only walkway between the front of the cab and the rest of the sleigh, and at ~2.7
-- studs a player got boxed in. A character is 2 studs wide; keep at least 3.5 studs between stove and seat.
do
	local rootCF = sleigh.PrimaryPart.CFrame
	local stoveRight = rootCF:PointToObjectSpace(sleigh.Furnace.Position).X + sleigh.Furnace.Size.X / 2
	local seatLeft = math.huge
	for _, name in { "DriverSeat", "DriverSeatPedestal", "DriverSeatBack" } do
		seatLeft =
			math.min(seatLeft, rootCF:PointToObjectSpace(sleigh[name].Position).X - sleigh[name].Size.X / 2)
	end
	check(
		seatLeft - stoveRight >= 3.5,
		`the stove-to-seat aisle is at least 3.5 studs wide ({string.format("%.2f", seatLeft - stoveRight)})`
	)
	local clearWidth = 0
	for x = -1, 3, 0.25 do
		if blockedAt(sleigh, x, sleigh.DriverSeat.Position.Z) == nil then
			clearWidth += 0.25
		end
	end
	check(clearWidth >= 1.5, "a player can walk the aisle with room to spare, not only dead centre")
end

-- 3a. Playtest: the sleigh's rear bench back and the caboose's platform rail walled off the cars behind them. Each
-- full-width piece keeps an aisle open down the middle, and Santa's sack gifts are solid.
do
	local function centreLineClear(car, pieceName)
		local root = car.PrimaryPart
		local blockers = 0
		for _, c in car.MeshColliders:GetChildren() do
			if c.Name == `Collider_{pieceName}` then
				local local_ = root.CFrame:PointToObjectSpace(c.Position)
				if math.abs(local_.X) < c.Size.X / 2 then
					blockers += 1
				end
			end
		end
		return blockers == 0
	end
	check(
		centreLineClear(sleigh, "BenchBack"),
		"the sleigh's rear bench back leaves an aisle to the cars behind"
	)
	check(
		sleigh.MeshColliders:FindFirstChild("Collider_SackGift") ~= nil,
		"the gifts in Santa's sack collide"
	)
	MeshLoader.Prime("Sleigh_Caboose", fakeMesh("Sleigh_Caboose"))
	local caboose = TrainBuilder.Build("Caboose", CFrame.new(0, 10, 0))
	if caboose.MeshColliders:FindFirstChild("Collider_PlatformRail") then
		check(centreLineClear(caboose, "PlatformRail"), "the caboose's platform rail leaves an aisle")
	end
	check(
		caboose:FindFirstChild("LadderRung", true) == nil,
		"no dead ladder rungs on the caboose's rear wall"
	)
	caboose:Destroy()
end

-- 3b. The driving cab inside the sleigh: no cab pieces clip each other (levers, seat, stove, gauges), nothing pokes
-- through the sleigh's sides, and respawns land on open floor (not in Santa's sack or on the rear bench).
local CAB = {
	"Furnace",
	"FurnaceHopper",
	"FurnaceMouth",
	"ThrottleUp",
	"ThrottleDown",
	"HornCord",
	"HeadlightSwitch",
	"DashboardConsole",
	"FuelGauge",
	"SpeedGauge",
	"DistanceGauge",
	"TimeGauge",
	"DriverSeat",
	"DriverSeatPedestal",
	"DriverSeatBack",
}
-- Pieces built to sit in or on each other: the stove's hopper and glowing mouth, the console resting on the stove
-- with its gauges, and the seat on its pedestal against its back.
local NESTED = {
	["Furnace+FurnaceHopper"] = true,
	["Furnace+FurnaceMouth"] = true,
	["FurnaceHopper+FurnaceMouth"] = true,
	["DashboardConsole+Furnace"] = true,
	["DriverSeat+DriverSeatPedestal"] = true,
	["DriverSeat+DriverSeatBack"] = true,
}
for _, gauge in { "FuelGauge", "SpeedGauge", "DistanceGauge", "TimeGauge" } do
	NESTED["DashboardConsole+" .. gauge] = true
	NESTED[gauge .. "+DashboardConsole"] = true
end
local function box(car, part)
	local cf = car.PrimaryPart.CFrame:ToObjectSpace(part.CFrame)
	local h = part.Size / 2
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local p = cf:PointToWorldSpace(Vector3.new(sx * h.X, sy * h.Y, sz * h.Z))
				lo = lo:Min(p)
				hi = hi:Max(p)
			end
		end
	end
	return lo, hi
end
local function overlaps(aLo, aHi, bLo, bHi)
	local d = aHi:Min(bHi) - aLo:Max(bLo)
	return d.X > 0.02 and d.Y > 0.02 and d.Z > 0.02
end
local cabBoxes = {}
for _, name in CAB do
	local part = sleigh:FindFirstChild(name)
	check(part ~= nil and part.Transparency < 1, `the sleigh shows its cab {name}`)
	local lo, hi = box(sleigh, part)
	cabBoxes[name] = { lo, hi }
end
for i, a in CAB do
	for j = i + 1, #CAB do
		local b = CAB[j]
		if not NESTED[a .. "+" .. b] and not NESTED[b .. "+" .. a] then
			local A, B = cabBoxes[a], cabBoxes[b]
			check(not overlaps(A[1], A[2], B[1], B[2]), `the sleigh cab's {a} and {b} don't clip`)
		end
	end
end
local sideInner = math.huge
for _, c in sleigh.MeshColliders:GetChildren() do
	if c.Name == "Collider_SleighSide" then
		local lo, hi = box(sleigh, c)
		sideInner = math.min(sideInner, if lo.X > 0 then lo.X else -hi.X)
	end
end
for _, name in CAB do
	local lo, hi = cabBoxes[name][1], cabBoxes[name][2]
	check(
		math.max(-lo.X, hi.X) <= sideInner,
		`the sleigh cab's {name} stays inside the sleigh's sides ({string.format(
			"%.2f",
			math.max(-lo.X, hi.X)
		)} <= {string.format("%.2f", sideInner)})`
	)
end
for index = 1, 3 do
	local attachment = sleigh.PrimaryPart:FindFirstChild(`Spawn{index}`)
	local p = attachment.CFrame.Position
	local hit = blockedAt(sleigh, p.X, p.Z)
	check(
		hit == nil,
		`sleigh respawn point {index} is on open floor{if hit then " - blocked by " .. hit else ""}`
	)
	local feet = Vector3.new(p.X - 1, p.Y, p.Z - 0.5)
	local head = Vector3.new(p.X + 1, p.Y + 5, p.Z + 0.5)
	for _, name in CAB do
		local lo, hi = cabBoxes[name][1], cabBoxes[name][2]
		check(not overlaps(feet, head, lo, hi), `sleigh respawn point {index} is clear of the cab's {name}`)
	end
	for _, c in sleigh.MeshColliders:GetChildren() do
		local lo, hi = box(sleigh, c)
		check(not overlaps(feet, head, lo, hi), `sleigh respawn point {index} is clear of {c.Name}`)
	end
end
local console = sleigh.DashboardConsole
check(console.Size.X / 2 < 5.7, "DashboardConsole fits cleanly inside the sleigh side walls")
for _, gName in { "TimeGauge", "FuelGauge", "SpeedGauge", "DistanceGauge" } do
	local gauge = sleigh[gName]
	local above = (gauge.Position - console.Position):Dot(console.CFrame.UpVector)
	check(
		above >= (console.Size.Y + gauge.Size.Y) / 2 - 0.02,
		`{gName} sits cleanly atop DashboardConsole without sinking into the wood`
	)
end
sleigh:Destroy()

MeshLoader.Prime("Sleigh_PassengerCar", fakeMesh("Sleigh_PassengerCar"))
local sled = TrainBuilder.Build("PassengerCar", CFrame.new(0, 10, 0))
for _, spot in { { 0, -10 }, { 0, 0 }, { 0, 10 }, { 2, 4 } } do
	local hit = blockedAt(sled, spot[1], spot[2])
	check(
		hit == nil,
		`the passenger sled has standing room at ({spot[1]}, {spot[2]}){if hit
			then " - blocked by " .. hit
			else ""}`
	)
end
check(blockedAt(sled, 6.7, 3) ~= nil, "the passenger sled's sides hold the crew in")
sled:Destroy()

-- 4. A mesh that lands wrong is dropped.
MeshLoader.Prime("SantaSleigh", fakeMesh("SantaSleigh", 3))
local lifted = TrainBuilder.Build("Locomotive", CFrame.new(0, 10, 0))
check(lifted:GetAttribute("MeshBody") == nil, "a mesh floating off the car floor is dropped")
local boiler = lifted:FindFirstChild("Boiler", true)
check(
	boiler and (boiler.Transparency or 0) < 1 and boiler.CanCollide == true,
	"and the Part body stays as it was"
)
lifted:Destroy()
MeshLoader.Prime("Sleigh_PassengerCar", fakeMesh("Sleigh_PassengerCar", 0, true))
local turned = TrainBuilder.Build("PassengerCar", CFrame.new(0, 10, 0))
check(
	turned:GetAttribute("MeshBody") == "Sleigh_PassengerCar",
	"a mesh imported across the car is turned to run along it"
)
turned:Destroy()

-- 5. 100x cm-scaled FBX upload with a 90-degree X-rotated Pivot and default grey MeshParts.
local cmSleigh = Instance.new("Model")
cmSleigh.Name = "SantaSleigh"
local cmPivot = Instance.new("Part")
cmPivot.Name = "Pivot"
cmPivot.Size = Vector3.new(20, 20, 20)
cmPivot.CFrame = CFrame.Angles(math.pi / 2, 0, 0)
cmPivot.Parent = cmSleigh
for _, piece in pieces.SantaSleigh do
	local lo = Vector3.new(piece.min[1], piece.min[2], piece.min[3]) * 100
	local hi = Vector3.new(piece.max[1], piece.max[2], piece.max[3]) * 100
	local part = Instance.new("Part")
	part.Name = piece.name
	part.Size = ((hi - lo):Max(Vector3.new(5, 5, 5)))
	part.CFrame = CFrame.new((lo + hi) / 2)
	part.Color = roblox.Color3.fromRGB(163, 162, 165)
	part.Material = roblox.Enum.Material.Plastic
	part.Parent = cmSleigh
end
MeshLoader.Prime("SantaSleigh", cmSleigh)
local fixedSleigh = TrainBuilder.Build("Locomotive", CFrame.new(0, 10, 0))
check(
	fixedSleigh:GetAttribute("MeshBody") == "SantaSleigh",
	"cm-scaled sleigh with rotated Pivot still applies"
)
local meshBody = fixedSleigh:FindFirstChild("MeshBody")
local bodyBox = meshBody and meshBody:GetExtentsSize() or Vector3.new()
check(
	bodyBox.Y > 0 and bodyBox.Y < 18 and bodyBox.Z > 38 and bodyBox.Z < 46,
	`cm-scaled sleigh stays upright and ~42 studs long ({bodyBox.X}, {bodyBox.Y}, {bodyBox.Z})`
)
check(blockedAt(fixedSleigh, 0, -5) == nil, "cm-scaled sleigh keeps interior standing room")
local rudolphNose = meshBody and meshBody:FindFirstChild("RudolphNose", true)
local sleighSide = meshBody and meshBody:FindFirstChild("SleighSide", true)
check(
	rudolphNose and rudolphNose.Material == roblox.Enum.Material.Neon and rudolphNose.Color.R > 0.9,
	"RudolphNose receives glowing Neon red palette"
)
check(
	sleighSide and sleighSide.Color.R > 0.6 and sleighSide.Color.G < 0.1,
	"SleighSide receives crimson palette"
)
fixedSleigh:Destroy()

for _, entry in CARS do
	MeshLoader.Prime(entry.key, nil)
end

check(#Engine.warnings == 0, `no engine warnings\n  {table.concat(Engine.warnings, "\n  ")}`)
print(`\n{passed} mesh body checks passed.`)
