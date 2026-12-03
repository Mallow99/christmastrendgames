--!strict
-- The Aurora Reindeer (ExpressConfig.Aurora): Dead Rails' unicorn, Christmas-style. About one run in two, a
-- glowing white reindeer with neon antlers grazes somewhere off the line between MinZ and MaxZ.
--   * Graze: ambles in slow circles around where it was found.
--   * Flee: anyone Up within FleeRadius sends it bolting directly away at FleeSpeed (faster than walking,
--     slower than sprinting), steering clear of the track, rivers, ridge rock and the world's edge, and never
--     more than LeashRadius from home.
--   * Rest: after RunSeconds it stops, panting, for RestSeconds. That is the moment to catch it.
-- Hold the Catch prompt (CatchHold seconds, CatchRange studs; the hold breaks if it bolts out of range) and it
-- turns into AuroraReindeer cargo: heavy, two-handed, and worth a fortune at a station. Left behind, it fades
-- into the northern lights once the train is VanishBehind past it.
--
-- Owned by RareFindService (new / Step / Destroy). Run folder attributes: AuroraState, AuroraCaughtBy.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local CrossingBuilder = require(script.Parent.CrossingBuilder)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local ItemFactory = require(script.Parent.Parent.Gameplay.ItemFactory)
local ReindeerModel = require(script.Parent.Parent.Gameplay.ReindeerModel)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)

local Config = ExpressConfig.Aurora
local Track = ExpressConfig.Track

local HIP = 2.8 -- ReindeerModel's hip height (Root centre above the hooves)
local TRACK_CLEAR = 20 -- stays at least this far off the line

local AURORA = table.freeze({
	Coat = Color3.fromRGB(232, 244, 255),
	Belly = Color3.fromRGB(206, 226, 250),
	Antler = Color3.fromRGB(110, 255, 220),
	Mane = Color3.fromRGB(170, 120, 255),
	Hoof = Color3.fromRGB(190, 200, 220),
	Glow = Color3.fromRGB(140, 255, 230),
})

-- Harness pieces the wild reindeer doesn't wear.
local TACK = table.freeze({ SaddlePad = true, SaddleEdge = true, Collar = true, Bell = true })

local AuroraReindeer = {}
AuroraReindeer.__index = AuroraReindeer

type Fields = {
	run: RunUtil.Run,
	plannedZ: number?,
	plannedX: number?,
	model: Model?,
	root: BasePart?,
	prompt: ProximityPrompt?,
	home: Vector3,
	position: Vector3,
	heading: Vector3,
	state: string, -- "Planned" | "Graze" | "Flee" | "Rest" | "Caught" | "Gone" | "None"
	timer: number,
	clock: number,
	announced: boolean,
	caughtBy: Player?,
	connection: RBXScriptConnection?,
}

export type AuroraReindeer = typeof(setmetatable({} :: Fields, AuroraReindeer))

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-4 then f.Unit else Vector3.new(0, 0, 1)
end

-- Rolls whether this run has one, and where. Sites avoid stations and anything already planned.
function AuroraReindeer.new(run: RunUtil.Run): AuroraReindeer
	local self = setmetatable(
		{
			run = run,
			plannedZ = nil,
			plannedX = nil,
			model = nil,
			root = nil,
			prompt = nil,
			home = Vector3.zero,
			position = Vector3.zero,
			heading = Vector3.new(0, 0, 1),
			state = "None",
			timer = 0,
			clock = 0,
			announced = false,
			caughtBy = nil,
			connection = nil,
		} :: Fields,
		AuroraReindeer
	)
	local rng = Random.new(run.seed * 7 + 4242)
	if rng:NextNumber() < Config.Chance then
		for _ = 1, 12 do
			local z = rng:NextNumber(Config.MinZ, Config.MaxZ)
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			local x = side * rng:NextNumber(Config.OffsetMin, Config.OffsetMax)
			local safe = run.safeZones and run.safeZones:IsSafeZoneNearby(z, 500)
			if not safe and run.world:IsAreaFree(x - 30, x + 30, z - 60, z + 60, 10) then
				self.plannedZ, self.plannedX = z, x
				self.state = "Planned"
				break
			end
		end
	end
	run.folder:SetAttribute("AuroraState", self.state)
	return self
end

function AuroraReindeer.GetState(self: AuroraReindeer): string
	return self.state
end

function AuroraReindeer.GetModel(self: AuroraReindeer): Model?
	return self.model
end

function AuroraReindeer.GetPlannedZ(self: AuroraReindeer): number?
	return self.plannedZ
end

function AuroraReindeer._setState(self: AuroraReindeer, state: string, timer: number?)
	self.state = state
	self.timer = timer or 0
	self.run.folder:SetAttribute("AuroraState", state)
end

-- Ground height under a point: the ice where a river cuts the ground.
local function groundY(z: number): number
	for _, site in CrossingBuilder.Sites do
		local g0, g1 = CrossingBuilder.RiverGap(site)
		if g0 and g1 and z > g0 and z < g1 then
			return Track.GroundY - CrossingBuilder.RIVER_DEPTH
		end
	end
	return Track.GroundY
end

-- Spawns it at a ground position (also the /aurora dev hook and the tests' entry point).
function AuroraReindeer.SpawnAt(self: AuroraReindeer, position: Vector3): Model
	if self.model then
		self.model:Destroy()
	end
	local run = self.run
	local feet = CFrame.new(position.X, groundY(position.Z), position.Z)
	local model = ReindeerModel.Build(feet)
	model.Name = "AuroraReindeer"
	model:SetAttribute("Aurora", true)
	local root = model.PrimaryPart :: BasePart
	root.Anchored = true
	root.CanCollide = false
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			if TACK[part.Name] then
				part:Destroy()
				continue
			end
			if part ~= root then
				part.CanCollide = false
				part.CanQuery = false
			end
			if part.Name == "Body" or part.Name == "Neck" or part.Name == "Head" or part.Name == "Leg" then
				part.Color = AURORA.Coat
				part.Material = Enum.Material.SmoothPlastic
			elseif
				part.Name == "Belly"
				or part.Name == "Snout"
				or part.Name == "Tail"
				or part.Name == "Ear"
			then
				part.Color = AURORA.Belly
				part.Material = Enum.Material.SmoothPlastic
			elseif part.Name == "Antler" or part.Name == "AntlerTine" then
				part.Color = AURORA.Antler
				part.Material = Enum.Material.Neon
			elseif part.Name == "Hoof" then
				part.Color = AURORA.Hoof
				part.Material = Enum.Material.Metal
			elseif part.Name == "Nose" then
				part.Color = AURORA.Mane
				part.Material = Enum.Material.Neon
			end
		end
	end
	-- A shimmering mane down the neck and back, a glow, and drifting aurora sparkles.
	for index = 0, 3 do
		BuildUtil.Child(
			root,
			model,
			"AuroraMane",
			Vector3.new(0.3, 0.3, 1),
			CFrame.new(0, 1.25 - index * 0.12, -1.4 + index * 0.9),
			if index % 2 == 0 then AURORA.Mane else AURORA.Antler,
			Enum.Material.Neon,
			{ CanCollide = false, CanQuery = false }
		)
	end
	BuildUtil.PointLight(root, AURORA.Glow, 2.2, 28)
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "AuroraSparkles"
	sparkles.Color = ColorSequence.new(AURORA.Antler, AURORA.Mane)
	sparkles.LightEmission = 1
	sparkles.Rate = 14
	sparkles.Lifetime = NumberRange.new(0.8, 1.6)
	sparkles.Speed = NumberRange.new(0.5, 1.5)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Size = NumberSequence.new(0.25, 0)
	sparkles.Parent = root

	local prompt = BuildUtil.Prompt(
		root,
		"Catch",
		"Aurora Reindeer",
		Config.CatchHold,
		Enum.KeyCode.E,
		Config.CatchRange
	)
	prompt.Name = "CatchPrompt"
	prompt.Triggered:Connect(function(player: Player)
		self:Catch(player)
	end)
	BuildUtil.Billboard(root, "Aurora Reindeer", 4, AURORA.Antler, 160)

	model.Parent = run.world:GetFeatureFolder()
	self.model, self.root, self.prompt = model, root, prompt
	self.home = Vector3.new(position.X, 0, position.Z)
	self.position = self.home
	self.heading = Vector3.new(0, 0, 1)
	self:_setState("Graze")
	self:_disconnect()
	self.connection = RunService.Heartbeat:Connect(function(dt: number)
		self:_move(dt)
	end)
	return model
end

function AuroraReindeer.Catch(self: AuroraReindeer, player: Player): boolean
	local run = self.run
	local root = self.root
	if run.ended or not root or (self.state ~= "Graze" and self.state ~= "Flee" and self.state ~= "Rest") then
		return false
	end
	if not RunUtil.IsUp(run, player) then
		return false
	end
	local playerRoot = RunUtil.GetRoot(player)
	if playerRoot and (playerRoot.Position - root.Position).Magnitude > Config.CatchRange + 4 then
		return false -- it bolted out of reach before the hold finished
	end
	local at = root.CFrame
	self:_setState("Caught")
	self.caughtBy = player
	run.folder:SetAttribute("AuroraCaughtBy", player.UserId)
	ItemFactory.Spawn(
		run,
		"AuroraReindeer",
		CFrame.new(at.Position.X, groundY(at.Position.Z) + 1.3, at.Position.Z)
	)
	RunUtil.Fx(run, { kind = "CarCoupled", position = at.Position })
	RunUtil.Toast(
		run,
		`{player.DisplayName} caught the Aurora Reindeer! Sell it at a station for {ExpressConfig.Items.AuroraReindeer.Sell} Jingle Bucks.`,
		"Good"
	)
	self:_clearModel()
	return true
end

function AuroraReindeer._disconnect(self: AuroraReindeer)
	local connection = self.connection
	if connection then
		connection:Disconnect()
		self.connection = nil
	end
end

function AuroraReindeer._clearModel(self: AuroraReindeer)
	self:_disconnect()
	if self.model then
		self.model:Destroy()
	end
	self.model, self.root, self.prompt = nil, nil, nil
end

-- Nearest Up player within `radius`, as a flat position.
function AuroraReindeer._threat(self: AuroraReindeer, radius: number): Vector3?
	local run = self.run
	local best: Vector3? = nil
	local bestDistance = radius
	for player in run.players do
		if player.Parent == Players and RunUtil.IsUp(run, player) then
			local root = RunUtil.GetRoot(player)
			if root then
				local p = Vector3.new(root.Position.X, 0, root.Position.Z)
				local distance = (p - self.position).Magnitude
				if distance < bestDistance then
					best, bestDistance = p, distance
				end
			end
		end
	end
	return best
end

-- One move of `distance` along `direction`, nudged off the line, out of rivers and rock, inside the world and
-- inside its leash. Returns the new flat position.
function AuroraReindeer._steer(self: AuroraReindeer, direction: Vector3, distance: number): Vector3
	local run = self.run
	local laneX = run.laneX
	local dir = flat(direction)
	local side = if self.home.X - laneX >= 0 then 1 else -1
	local candidates = { dir, flat(dir + Vector3.new(side, 0, 0)), Vector3.new(side, 0, 0), flat(-dir) }
	for _, candidate in candidates do
		local nextPos = self.position + candidate * distance
		local offX = (nextPos.X - laneX) * side
		local inWorld = math.abs(nextPos.X - laneX) < Track.WorldHalfWidth - 24
		local leashed = (nextPos - self.home).Magnitude <= Config.LeashRadius
		local dry = groundY(nextPos.Z) == Track.GroundY
		local open = not run.world:IsInsideRock(Vector3.new(nextPos.X, 0, nextPos.Z))
		if offX >= TRACK_CLEAR and inWorld and leashed and dry and open then
			self.heading = candidate
			return nextPos
		end
	end
	return self.position -- boxed in: stand still this step
end

function AuroraReindeer.Step(self: AuroraReindeer, _dt: number)
	local run = self.run
	if run.ended or not run.train then
		return
	end
	local front = run.train:FrontZ()
	if self.state == "Planned" then
		local z = self.plannedZ :: number
		if front + Track.FeatureSpawnAhead >= z then
			self:SpawnAt(Vector3.new(run.laneX + (self.plannedX :: number), 0, z))
		end
		return
	end
	local root = self.root
	if not root or (self.state ~= "Graze" and self.state ~= "Flee" and self.state ~= "Rest") then
		return
	end
	if not self.announced and front + Config.AnnounceAhead >= self.position.Z then
		self.announced = true
		local side = if self.position.X >= run.laneX then "right" else "left"
		RunUtil.Toast(
			run,
			`An Aurora Reindeer glimmers off the line to the {side}! Catch it for a fortune.`,
			"Good"
		)
	end
	if run.train:RearZ() - Config.VanishBehind > self.position.Z then
		self:_setState("Gone")
		RunUtil.Toast(run, "The Aurora Reindeer vanished into the northern lights.", "Warning")
		self:_disconnect()
		local model = self.model
		self.model, self.root, self.prompt = nil, nil, nil
		if model then
			BuildUtil.FadeAndDestroy(model, 1.5)
		end
	end
end

-- Movement and behaviour, every frame while it is out (RareFindService only steps 4 times a second, which would
-- make a galloping reindeer stutter).
function AuroraReindeer._move(self: AuroraReindeer, dt: number)
	local run = self.run
	local root = self.root
	if run.ended or not root or (self.state ~= "Graze" and self.state ~= "Flee" and self.state ~= "Rest") then
		return
	end
	self.clock += dt
	self.timer -= dt
	local threat = self:_threat(Config.FleeRadius)
	local speed = 0
	if self.state == "Graze" then
		if threat then
			self:_setState("Flee", Config.RunSeconds)
		else
			-- Slow circles around home.
			local toHome = self.home - self.position
			local turn = CFrame.Angles(0, dt * 0.6, 0):VectorToWorldSpace(self.heading)
			self.heading = flat(turn + toHome * 0.01)
			speed = Config.WanderSpeed
		end
	end
	if self.state == "Flee" then
		if self.timer <= 0 then
			self:_setState("Rest", Config.RestSeconds)
		else
			local away = if threat then self.position - threat else self.heading
			self.heading = flat(away)
			speed = Config.FleeSpeed
		end
	elseif self.state == "Rest" and self.timer <= 0 then
		self:_setState(if threat then "Flee" else "Graze", if threat then Config.RunSeconds else 0)
	end
	if speed > 0 then
		self.position = self:_steer(self.heading, speed * dt)
	end
	-- Pose: gallop bob while fleeing, a slow breathing heave while resting.
	local bob = if self.state == "Flee"
		then math.abs(math.sin(self.clock * 14)) * 0.5
		elseif self.state == "Rest" then math.sin(self.clock * 6) * 0.08
		else 0
	local y = groundY(self.position.Z) + HIP + bob
	local at = Vector3.new(self.position.X, y, self.position.Z)
	local model = self.model
	if model then
		-- The model's pivot is its Root, so this moves the whole welded body (forward is -Z, as lookAt faces).
		model:PivotTo(CFrame.lookAt(at, at + self.heading))
	end
end

function AuroraReindeer.Destroy(self: AuroraReindeer)
	self:_clearModel()
end

return AuroraReindeer
