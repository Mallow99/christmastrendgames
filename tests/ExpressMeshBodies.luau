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
