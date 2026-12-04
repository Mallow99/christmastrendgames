--!nocheck
-- NPC models and animation: the stock R6 rig contract, every enemy costume, the generated clip data and the
-- client NpcAnimator driven frame by frame (locomotion, a timed boss action, damage feedback, death).
--   lune run tests/NpcAnimation

local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")

local game = Engine.newGame()
Engine.game = game
local workspace = game:GetService("Workspace")
local SSS = game:GetService("ServerScriptService")
local RS = game:GetService("ReplicatedStorage")
Engine.mount(ROOT .. "/src/server", SSS)
Engine.mount(ROOT .. "/src/shared", RS)
local clientRoot = Engine.Mock.new("Folder", "Client")
clientRoot.Parent = game:GetService("ServerStorage")
Engine.mount(ROOT .. "/src/client", clientRoot)

local EnemyModels = Engine.require(SSS.Gameplay.EnemyModels)
local NpcBuilder = Engine.require(SSS.Gameplay.NpcBuilder)
local ExpressConfig = Engine.require(SSS.Gameplay.ExpressConfig)
local NpcClips = Engine.require(RS.Anim.NpcClips)
local NpcAnimSets = Engine.require(RS.Anim.NpcAnimSets)
local AnimSignal = Engine.require(RS.Anim.AnimSignal)
local NpcAnimator = Engine.require(clientRoot.Gameplay.NpcAnimator)

local passed, failed = 0, 0
local function check(ok, label)
	if ok then
		passed += 1
	else
		failed += 1
		print("FAIL  " .. label)
	end
end

local function near(a, b, eps)
	return math.abs(a - b) <= (eps or 1e-4)
end

local function sameCFrame(a, b, eps)
	local ca, cb = { a:GetComponents() }, { b:GetComponents() }
	for i = 1, 12 do
		if not near(ca[i], cb[i], eps) then
			return false
		end
	end
	return true
end

local function finite(cf)
	for _, v in { cf:GetComponents() } do
		if v ~= v or v == math.huge or v == -math.huge then
			return false
		end
	end
	return true
end

local BODY = {
	HumanoidRootPart = true,
	Torso = true,
	Head = true,
	["Left Arm"] = true,
	["Right Arm"] = true,
	["Left Leg"] = true,
	["Right Leg"] = true,
}

---------------------------------------------------------------- rig and costumes
local kinds = {}
for kind in ExpressConfig.Enemies do
	table.insert(kinds, kind)
end
table.sort(kinds)

local models = {}
for _, kind in kinds do
	local def = ExpressConfig.Enemies[kind]
	local model = EnemyModels.Build(kind, CFrame.new(0, 0, 0))
	models[kind] = model
	local s = def.Scale
	check(model:GetAttribute("RigScale") == s, kind .. ": RigScale matches the config Scale")
	check(
		model:GetAttribute("AnimSet") == kind and NpcAnimSets.All[kind] ~= nil,
		kind .. ": has its own clip set"
	)
	check(
		model:FindFirstChild("LeftEye") and model:FindFirstChild("RightEye"),
		kind .. ": keeps both eye parts"
	)

	local motors = {}
	for _, d in model:GetDescendants() do
		if d.ClassName == "Motor6D" then
			motors[d.Name] = d
		end
	end
	for _, joint in NpcBuilder.Joints do
		local motor = motors[joint.name]
		check(motor ~= nil, kind .. ": has Motor6D " .. joint.name)
		if motor then
			check(
				sameCFrame(motor.C0, CFrame.new(joint.c0 * s) * joint.rotation)
					and sameCFrame(motor.C1, CFrame.new(joint.c1 * s) * joint.rotation),
				kind .. ": " .. joint.name .. " uses the stock R6 frames at scale " .. s
			)
			check(motor.Part0 and motor.Part0.Name == joint.part0, kind .. ": " .. joint.name .. " Part0")
		end
	end

	local count, loose, colliding, touchable = 0, {}, {}, {}
	local weldsByPart = {}
	for _, d in model:GetDescendants() do
		if d.ClassName == "WeldConstraint" and d.Part1 then
			weldsByPart[d.Part1] = d.Part0
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			count += 1
			if d.Name ~= "HumanoidRootPart" and d.CanCollide then
				table.insert(colliding, d.Name)
			end
			if not BODY[d.Name] then
				if not weldsByPart[d] then
					table.insert(loose, d.Name)
				end
				if d.CanTouch then
					table.insert(touchable, d.Name)
				end
			end
		end
	end
	local budget = if def.IsBoss then 110 else 45
	check(count <= budget, `{kind}: {count} parts within the {budget}-part budget`)
	check(#loose == 0, kind .. ": every extra part is welded (" .. table.concat(loose, ", ") .. ")")
	check(#colliding == 0, kind .. ": only the root collides (" .. table.concat(colliding, ", ") .. ")")
	check(
		#touchable == 0,
		kind .. ": costume parts never fire Touched (" .. table.concat(touchable, ", ") .. ")"
	)
end

-- Elf Zombies roll one of several outfits per spawn; each builds on the same rig and reads differently.
do
	local variants = EnemyModels.Variants("ElfZombie")
	check(variants ~= nil and #variants >= 4, "ElfZombie: has at least four outfit variants")
	local looks = {}
	for _, variant in variants or {} do
		local model = EnemyModels.Build("ElfZombie", CFrame.new(0, 0, 0), { variant = variant })
		check(model:GetAttribute("Variant") == variant, `ElfZombie:{variant}: carries its Variant attribute`)
		local count, names = 0, {}
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				count += 1
				names[d.Name] = true
			end
		end
		check(count <= 45, `ElfZombie:{variant}: {count} parts within the 45-part budget`)
		local signature = {}
		for name in names do
			table.insert(signature, name)
		end
		table.sort(signature)
		local key = model:FindFirstChild("Torso").Color:ToHex() .. table.concat(signature, ",")
		check(not looks[key], `ElfZombie:{variant}: looks different from the other variants`)
		looks[key] = true
	end
	check(EnemyModels.Variants("Krampus") == nil, "bosses have no outfit variants")
end

-- The Frost Wolf runs on all fours with its own clips (bite, flinch and a sideways death).
do
	local set = NpcAnimSets.All.FrostWolf
	for _, key in { "Idle", "Move", "Attack", "Death", "Flinch" } do
		check(set[key] and NpcClips[set[key]] ~= nil, `FrostWolf: {key} clip {set[key]} exists`)
	end
	local def = ExpressConfig.Enemies.FrostWolf
	check(def.Leaps == true and not def.IsBoss, "FrostWolf: a leaping pack enemy, not a boss")
	local RouteConfig = Engine.require(SSS.Gameplay.RouteConfig)
	local packs = 0
	local seen = {}
	local function scan(value, depth)
		if type(value) ~= "table" or seen[value] or depth > 8 then
			return
		end
		seen[value] = true
		for key, inner in value do
			if key == "FrostWolf" and type(inner) == "number" and inner > 0 then
				packs += 1
			end
			scan(inner, depth + 1)
		end
	end
	scan(RouteConfig, 0)
	check(packs > 0, `FrostWolf: appears on route rosters ({packs})`)
end

-- Ray vs oriented box (slab test in the box's space).
local function rayHitsBox(origin, direction, cf, size)
	local o = cf:PointToObjectSpace(origin)
	local d = cf:VectorToObjectSpace(direction)
	local tmin, tmax = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local half = size[axis] / 2
		if math.abs(d[axis]) < 1e-9 then
			if math.abs(o[axis]) > half then
				return false
			end
		else
			local t1 = (-half - o[axis]) / d[axis]
			local t2 = (half - o[axis]) / d[axis]
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tmin, tmax = math.max(tmin, t1), math.min(tmax, t2)
			if tmin > tmax then
				return false
			end
		end
	end
	return true
end

-- Krampus' phase-2 weak point (BossMechanics) must be shootable from behind: nothing queryable in the way.
do
	local krampus = models.Krampus
	local torso = krampus:FindFirstChild("Torso")
	local offset = EnemyModels.KrampusWeakPoint(torso, krampus:GetAttribute("RigScale"))
	local weak = torso.CFrame * offset
	local blockers = {}
	for _, angle in { 0, 25, -25 } do
		local from = (weak * CFrame.Angles(0, math.rad(angle), 0) * CFrame.new(0, 0, 10)).Position
		local direction = weak.Position - from
		for _, d in krampus:GetDescendants() do
			if
				d:IsA("BasePart")
				and not BODY[d.Name]
				and d.CanQuery
				and rayHitsBox(from, direction, d.CFrame, d.Size)
			then
				blockers[d.Name] = true
			end
		end
	end
	local names = {}
	for name in blockers do
		table.insert(names, name)
	end
	check(
		#names == 0,
		"Krampus: the weak point on his back is clear from behind (" .. table.concat(names, ", ") .. ")"
	)
end

do
	local key = models.NutcrackerKing:FindFirstChild("WindUpKey")
	check(
		key ~= nil and key.CanQuery ~= false,
		"Nutcracker King: carries a shootable WindUpKey (CombatService)"
	)
end

---------------------------------------------------------------- clip data
for setName, set in NpcAnimSets.All do
	for role, clipName in set do
		check(NpcClips[clipName] ~= nil, `set {setName}.{role} -> clip {clipName} exists`)
	end
end
for _, name in { "Flinch", "Death", "Stunned" } do
	check(NpcClips[name] ~= nil, "shared clip " .. name .. " exists")
end

local clipCount = 0
for name, clip in NpcClips do
	clipCount += 1
	local frames = nil
	local ok, unit, closed = true, true, true
	for _, track in clip.Joints do
		if #track.F % track.S ~= 0 or (track.S ~= 4 and track.S ~= 7) then
			ok = false
		end
		local n = #track.F // track.S
		if n > 1 then
			frames = frames or n
			ok = ok and n == frames
		end
		for i = 0, n - 1 do
			local b = i * track.S + (track.S - 4)
			local q = track.F
			local len = math.sqrt(q[b + 1] ^ 2 + q[b + 2] ^ 2 + q[b + 3] ^ 2 + q[b + 4] ^ 2)
			unit = unit and near(len, 1, 0.01)
		end
		if clip.Loop and n > 1 then
			for k = 1, track.S do
				closed = closed and near(track.F[k], track.F[(n - 1) * track.S + k], 2e-3)
			end
		end
	end
	check(ok, name .. ": every joint track has whole frames of one length")
	check(unit, name .. ": rotations are unit quaternions")
	check(closed, name .. ": loops end where they start")
	if frames then
		check(near(clip.Length, (frames - 1) / clip.Fps, 0.02), name .. ": Length matches the frame count")
	end
	local hit = clip.Markers.hit
	check(hit == nil or (hit >= 0 and hit <= clip.Length), name .. ": hit marker inside the clip")
	if clip.Loop and clip.Priority == 1 then
		check(type(clip.Stride) == "number" and clip.Stride > 0, name .. ": locomotion loop has a stride")
	end
end
check(clipCount >= 30, `{clipCount} clips generated`)

---------------------------------------------------------------- the client animator
local folder = Engine.Mock.new("Folder", "Enemies")
folder.Parent = workspace
local krampus = EnemyModels.Build("Krampus", CFrame.new(0, 0, 0))
krampus.Parent = folder
local root = krampus.PrimaryPart
local motors = {}
for _, d in krampus:GetDescendants() do
	if d.ClassName == "Motor6D" then
		motors[d.Name] = d
	end
end

local camera = Vector3.new(0, 10, -30)
local dt = 1 / 60
local function run(seconds)
	local allFinite = true
	for _ = 1, math.floor(seconds / dt) do
		Engine.clock += dt
		NpcAnimator.Step(folder, dt, camera, Engine.clock)
		for _, m in motors do
			allFinite = allFinite and finite(m.Transform)
		end
	end
	return allFinite
end
local function angle(cf)
	local _, a = cf:ToAxisAngle()
	return math.deg(math.abs(a))
end

check(run(1), "idle: every Transform stays finite")
check(angle(motors.RootJoint.Transform) > 10, "idle: Krampus hunches (RootJoint leans)")

root.AssemblyLinearVelocity = Vector3.new(0, 0, -16)
local hipSwing = {}
for _ = 1, 40 do
	run(dt * 3)
	table.insert(hipSwing, angle(motors["Right Hip"].Transform))
end
local lo, hi = math.huge, -math.huge
for _, a in hipSwing do
	lo, hi = math.min(lo, a), math.max(hi, a)
end
check(hi - lo > 20, string.format("moving: the legs stride (right hip swings %.0f deg)", hi - lo))

-- A Krampus chain sweep, telegraphed for 1.2 s: the spin's hit lands at the server's time.
root.AssemblyLinearVelocity = Vector3.zero
run(0.5)
AnimSignal.Play(krampus, "Sweep", 1.2)
local peakTwistAt, peakTwist = nil, 0
local start = Engine.clock
for _ = 1, 120 do
	run(dt)
	local a = angle(motors.RootJoint.Transform)
	if a > peakTwist then
		peakTwist, peakTwistAt = a, Engine.clock - start
	end
end
check(peakTwist > 90, string.format("sweep: Krampus spins (%.0f deg)", peakTwist))
check(
	peakTwistAt and peakTwistAt > 0.6 and peakTwistAt < 1.9,
	string.format("sweep: the spin peaks around the telegraph (%.2f s)", peakTwistAt or -1)
)

-- Damage feedback: a flash is attached, then removed.
run(1.5)
AnimSignal.Hit(krampus)
run(dt * 2)
check(krampus:FindFirstChildOfClass("Highlight") ~= nil, "hit: a flash highlights the model")

-- Death drops the body to its knees and holds.
krampus:SetAttribute("Dead", true)
run(2)
local rootJoint = motors.RootJoint.Transform
check(finite(rootJoint), "death: Transform finite")
check(
	motors.RootJoint.Transform.Position.Magnitude > 1.5 * 2.4 * 0.5,
	"death: the body drops toward the floor"
)

-- Passengers: no AnimSet override means the passenger set (Wave and Cheer).
local Palette = Engine.require(SSS.Gameplay.BuildUtil).Palette
local passenger = NpcBuilder.Build({
	name = "Passenger",
	scale = 1,
	skin = Palette.Skin,
	shirt = Palette.Green,
	pants = Palette.DarkWood,
	humanoid = false,
}, CFrame.new(20, 0, 0))
local pfolder = Engine.Mock.new("Folder", "Passengers")
pfolder.Parent = workspace
passenger.Parent = pfolder
passenger:SetAttribute("Waving", true)
local shoulder = passenger:FindFirstChild("Torso"):FindFirstChild("Right Shoulder")
for _ = 1, 30 do
	Engine.clock += dt
	NpcAnimator.Step(pfolder, dt, camera, Engine.clock)
end
check(passenger:GetAttribute("AnimSet") == "Passenger", "passenger: plain rigs use the Passenger set")
check(angle(shoulder.Transform) > 100, "passenger: Waving raises the right arm")

---------------------------------------------------------------- the lobby
do
	-- The lobby's own loops (train arrivals, seasonal effects) never run here: give its modules an inert `task`.
	local inertTask = {
		spawn = function() end,
		defer = function() end,
		delay = function() end,
		wait = function()
			return 0
		end,
	}
	local originalEnv = Engine.makeEnv
	function Engine.makeEnv(scriptInstance)
		local environment = originalEnv(scriptInstance)
		if scriptInstance == SSS.Core.LobbyBuilder or scriptInstance == SSS.Core.SeasonalLobby then
			environment.task = inertTask
		end
		return environment
	end
	local LobbyBuilder = Engine.require(SSS.Core.LobbyBuilder)
	local ok, err = pcall(LobbyBuilder.Build)
	check(ok, "lobby: LobbyBuilder.Build runs (" .. tostring(err) .. ")")
	local town = workspace:FindFirstChild("Midnight Dream Town")
	local elf = town and town:FindFirstChild("Classes Elf")
	local conductor = town and town:FindFirstChild("Train Shop Conductor")
	check(
		elf and elf:GetAttribute("LobbyNpc") and elf:GetAttribute("AnimSet") == "LobbyElf",
		"lobby: the Elf is an animated rig"
	)
	check(
		conductor and conductor:GetAttribute("AnimSet") == "LobbyConductor",
		"lobby: the Conductor is an animated rig"
	)
	local function hasPrompt(model, name)
		for _, d in model:GetDescendants() do
			if d.Name == name and d.ClassName == "ProximityPrompt" then
				return true
			end
		end
		return false
	end
	local function standsOn(npc, matName)
		local mat = npc and npc:FindFirstChild(matName, true)
		if not mat then
			return false
		end
		local feet = npc:GetPivot().Position
		local flat = Vector3.new(feet.X - mat.Position.X, 0, feet.Z - mat.Position.Z)
		return flat.Magnitude < 1.5
	end
	check(standsOn(elf, "Elf Mat"), "lobby: the Elf stands on its mat")
	check(standsOn(conductor, "Conductor Mat"), "lobby: the Conductor stands on its mat")
	-- The arrival vehicle follows ExpressConfig.Vehicle.Kind: Santa's sleigh (default) or the midnight train.
	local sleighMode = Engine.require(game:GetService("ServerScriptService").Gameplay.ExpressConfig).Vehicle.Kind
		== "Sleigh"
	local train = town
		and town:FindFirstChild(
			if sleighMode then "Midnight Arrival Sleigh" else "Midnight Arrival Train",
			true
		)
	check(train ~= nil and train.PrimaryPart ~= nil, "lobby: the arrival vehicle is built with a pivot")
	if train then
		local trainParts, queryable, beam = 0, 0, nil
		for _, d in train:GetDescendants() do
			if d:IsA("BasePart") then
				trainParts += 1
				if d.CanQuery or d.CanCollide or d.CanTouch then
					queryable += 1
				end
			elseif d.ClassName == "SpotLight" then
				beam = d
			end
		end
		check(trainParts >= 120 and trainParts <= 320, `lobby: arrival train is modeled ({trainParts} parts)`)
		check(queryable == 0, "lobby: arrival train parts never collide, touch or block rays")
		check(
			beam ~= nil and string.find(tostring(beam.Face), "Right") ~= nil,
			"lobby: the headlight beam points down the line"
		)
		if sleighMode then
			local reindeer, rudolph = 0, false
			for _, d in train:GetChildren() do
				if d.Name == "Reindeer Body" then
					reindeer += 1
				elseif d.Name == "Nose" and d:FindFirstChildOfClass("PointLight") then
					rudolph = true
				end
			end
			check(
				train.PrimaryPart.Name == "Sleigh" and train:FindFirstChild("Santa's Sack") ~= nil,
				"lobby: Santa's sleigh with his sack"
			)
			check(reindeer == 5 and rudolph, "lobby: four reindeer and Rudolph's glowing nose")
		else
			check(
				train:FindFirstChild("Locomotive")
					and train:FindFirstChild("Tender")
					and train:FindFirstChild("Coach"),
				"lobby: locomotive, tender and coach"
			)
		end
	end
	check(elf and hasPrompt(elf, "ExpressClasses"), "lobby: the Elf keeps its Crew Classes prompt")
	check(
		conductor and hasPrompt(conductor, "ExpressTrainShop"),
		"lobby: the Conductor keeps its Train Shop prompt"
	)

	-- A local player walks up to the Elf: it waves (right arm up); the lawn snowman rocks.
	local Players = game:GetService("Players")
	local player = Engine.Mock.new("Player", "Kid")
	local character = Engine.Mock.new("Model", "Kid")
	local kidRoot = Engine.Mock.new("Part", "HumanoidRootPart")
	kidRoot.CFrame = elf:GetPivot() * CFrame.new(0, 0, -6)
	kidRoot.Parent = character
	character.Parent = workspace
	player.__props.Character = character
	Players.LocalPlayer = player
	workspace.CurrentCamera.CFrame = CFrame.new(elf:GetPivot().Position + Vector3.new(0, 6, 20))
	local LobbyAnim = Engine.require(clientRoot.Gameplay.LobbyAnimClient)
	local snowman = town:FindFirstChild("Lobby Snowman", true)
	local before = snowman and snowman:GetPivot()
	for _ = 1, 45 do
		Engine.clock += dt
		LobbyAnim._Step(dt)
	end
	check(elf:GetAttribute("Waving") == true, "lobby: the Elf notices a player walking up")
	local elfShoulder = elf:FindFirstChild("Torso"):FindFirstChild("Right Shoulder")
	check(angle(elfShoulder.Transform) > 100, "lobby: the Elf waves")
	local watchArm = conductor:FindFirstChild("Torso"):FindFirstChild("Neck")
	check(finite(watchArm.Transform), "lobby: the Conductor animates (finite)")
	check(
		snowman ~= nil and not sameCFrame(snowman:GetPivot(), before, 1e-3),
		"lobby: the lawn snowman rocks"
	)
end

for _, w in Engine.warnings do
	print("WARN  " .. w)
end
check(#Engine.warnings == 0, "no engine warnings")
print(`NPC animation: {passed} passed, {failed} failed`)
if failed > 0 then
	error("NpcAnimation failed")
end
