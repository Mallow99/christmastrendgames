--!strict
-- Drives one run's train down a dead-straight +Z track.
--
-- Movement is pure server CFrame stepping: every Heartbeat the controller integrates speed into `z` and writes one
-- CFrame per car (each car is a single anchored chassis with welded children), so the train can never derail.
-- Each chassis also carries the train velocity in `AssemblyLinearVelocity`; Roblox treats an anchored part with a
-- velocity as a conveyor, which carries every character, NPC and loose item standing on it at train speed.

local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)
local Cleaner = require(script.Parent.Parent.Gameplay.Cleaner)
local TrainBuilder = require(script.Parent.TrainBuilder)

local TrackConfig = ExpressConfig.Track
local TrainConfig = ExpressConfig.Train
local FuelConfig = ExpressConfig.Fuel

local TrainController = {}
TrainController.__index = TrainController

type Fields = {
	run: RunUtil.Run,
	model: Model,
	cars: { Model },
	roots: { BasePart },
	z: number,
	speed: number,
	throttle: string,
	lever: number,
	brakeUntil: number,
	fuel: number,
	headlightOn: boolean,
	classFuelMultiplier: number,
	classSpeedMultiplier: number,
	blockers: { [string]: number },
	lastHorn: number,
	lastScare: number,
	lastVelocity: number,
	visualClock: number,
	attributeClock: number,
	blockedNotice: { [string]: number },
	blockedUntil: number,
	cleaner: Cleaner.Cleaner,
	OnStoke: ((Player) -> ())?,
	OnCarsChanged: (() -> ())?,
}

export type TrainController = typeof(setmetatable({} :: Fields, TrainController))

local function sign(value: number): number
	return if value > 0 then 1 elseif value < 0 then -1 else 0
end

function TrainController.new(run: RunUtil.Run, startCar: string?): TrainController
	local model = Instance.new("Model")
	model.Name = "Train"
	model:SetAttribute("Placeholder", true)
	model.Parent = run.folder

	local self = setmetatable(
		{
			run = run,
			model = model,
			cars = {},
			roots = {},
			z = TrackConfig.StartZ,
			speed = 0,
			throttle = "STOP",
			lever = 0,
			brakeUntil = 0,
			fuel = FuelConfig.Start,
			headlightOn = true,
			classFuelMultiplier = 1,
			classSpeedMultiplier = 1,
			blockers = {},
			lastHorn = -math.huge,
			lastScare = -math.huge,
			lastVelocity = 0,
			visualClock = 0,
			attributeClock = 0,
			blockedNotice = {},
			blockedUntil = 0,
			cleaner = Cleaner.new(),
			OnStoke = nil,
			OnCarsChanged = nil,
		} :: Fields,
		TrainController
	)
	self.cleaner:Add(model)

	self:AddCar("Locomotive")
	self:AddCar(if startCar and ExpressConfig.Cars[startCar] then startCar else TrainConfig.StartCar)
	self:_publish()
	return self
end

-- Tail cars always ride last (owner, playtest 1): the caboose, or the Armored Caboose and its turret.
local TAIL_CARS: { [string]: boolean } = { Caboose = true, ArmoredCaboose = true }

-- Couples a new car into the train. Works while moving: the car appears already in position. Every car goes behind
-- the sleigh and ahead of the caboose, so the caboose (and the Armored Caboose's turret) is always at the rear.
function TrainController.AddCar(self: TrainController, carType: string): Model
	local car =
		TrainBuilder.Build(carType, CFrame.new(self.run.laneX, TrainConfig.RootHeight, self:RearZ() - 30))
	car.Parent = self.model
	local root = car.PrimaryPart :: BasePart
	local position = #self.cars + 1
	local last = self.cars[#self.cars]
	if
		#self.cars > 1
		and not TAIL_CARS[carType]
		and last
		and TAIL_CARS[last:GetAttribute("CarType") :: string]
	then
		position = #self.cars
	end
	table.insert(self.cars, position, car)
	table.insert(self.roots, position, root)
	for index, each in self.cars do
		each:SetAttribute("CarIndex", index)
	end
	if carType == "Locomotive" then
		self:_bindLocomotive(car)
	end
	self:_attachHealthBar(car)
	self:_layout(true)
	local onChanged = self.OnCarsChanged
	if onChanged then
		onChanged()
	end
	return car
end

function TrainController._bindLocomotive(self: TrainController, car: Model)
	for _, descendant in car:GetDescendants() do
		if descendant:IsA("ProximityPrompt") and descendant.Name == "StokePrompt" then
			local prompt = descendant
			self.cleaner:Connect(prompt.Triggered, function(player: Player)
				if not RunUtil.IsUp(self.run, player) then
					return
				end
				local onStoke = self.OnStoke
				if onStoke then
					onStoke(player)
				end
			end)
		end
	end
	-- Playtest: a driver who knocked the throttle into reverse and stepped out sent the train backwards with nobody
	-- aboard the controls. When the driver's seat empties, a reverse throttle drops to STOP.
	local seat = car:FindFirstChild("DriverSeat", true)
	if seat and seat:IsA("Seat") then
		self.cleaner:Connect(seat:GetPropertyChangedSignal("Occupant"), function()
			if seat.Occupant == nil and self.lever < 0 then
				self:_setLever(0)
			end
		end)
	end
end

-- The lever position for a named level: FULL is 1, STOP 0, REVERSE -1, HALF its share of FULL.
local function leverFor(level: string): number
	local speed = TrainConfig.Speeds[level] or 0
	if speed >= 0 then
		return speed / TrainConfig.Speeds.FULL
	end
	return -speed / TrainConfig.Speeds.REVERSE
end

-- The named level a lever position reads as (HUD, fuel burn, dash).
local function levelFor(lever: number): string
	if lever <= -0.25 then
		return "REVERSE"
	elseif lever < 0.05 then
		return "STOP"
	elseif lever < 0.75 then
		return "HALF"
	end
	return "FULL"
end

function TrainController._setLever(self: TrainController, lever: number)
	self.lever = math.clamp(lever, -1, 1)
	local level = levelFor(self.lever)
	self.run.folder:SetAttribute("Lever", self.lever)
	if level ~= self.throttle then
		self.throttle = level
		self.run.folder:SetAttribute("Throttle", level)
	end
end

-- The seated driver's controls: a continuous lever in [-1, 1] and a held brake. Reverse only engages from a stop.
function TrainController.Drive(self: TrainController, lever: number, brake: boolean)
	if lever ~= lever then
		return
	end
	if lever < 0 and self.speed > 1 then
		lever = 0
	end
	self:_setLever(lever)
	if brake then
		self.brakeUntil = os.clock() + TrainConfig.BrakeHoldSeconds
	end
end

function TrainController.HasDriver(self: TrainController): boolean
	local loco = self.cars[1]
	local seat = loco and loco:FindFirstChild("DriverSeat", true)
	return seat ~= nil and seat:IsA("Seat") and seat.Occupant ~= nil
end

-- A floating health bar over each car. Hidden while the car is at full health so the train stays readable.
function TrainController._attachHealthBar(self: TrainController, car: Model)
	local root = car.PrimaryPart :: BasePart
	local gui = Instance.new("BillboardGui")
	gui.Name = "CarHealth"
	-- Playtest 1: the locomotive's bar filled the top of the screen up close. Smaller, and only within 80 studs.
	gui.Size = UDim2.fromScale(4.5, 0.6)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 11, 0)
	gui.MaxDistance = 80
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.Enabled = false
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 0.45)
	back.Position = UDim2.fromScale(0, 0.55)
	back.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 0.55)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	gui.Parent = root
	local carType = car:GetAttribute("CarType")
	local def = ExpressConfig.Cars[if type(carType) == "string" then carType else ""]
	local name = if def then def.DisplayName else "Car"
	local function refresh()
		local health = (car:GetAttribute("Health") :: number?) or 0
		local maxHealth = math.max(1, (car:GetAttribute("MaxHealth") :: number?) or 1)
		local fraction = math.clamp(health / maxHealth, 0, 1)
		gui.Enabled = fraction < 0.999
		fill.Size = UDim2.fromScale(fraction, 1)
		fill.BackgroundColor3 = Color3.fromRGB(220, 60, 50):Lerp(Color3.fromRGB(90, 220, 110), fraction)
		label.Text = if health <= 0
			then `{name} — BREACHED`
			else `{name} {math.ceil(health)}/{math.floor(maxHealth)}`
		label.TextColor3 = if health <= 0 then Color3.fromRGB(255, 90, 90) else Color3.new(1, 1, 1)
	end
	self.cleaner:Connect(car:GetAttributeChangedSignal("Health"), refresh)
	self.cleaner:Connect(car:GetAttributeChangedSignal("MaxHealth"), refresh)
	refresh()
end

function TrainController.GetLength(self: TrainController): number
	local length = 0
	for index, car in self.cars do
		length += (car:GetAttribute("Length") :: number) + (if index > 1 then TrainConfig.CouplingGap else 0)
	end
	return length
end

function TrainController.FrontZ(self: TrainController): number
	return self.z
end

function TrainController.RearZ(self: TrainController): number
	return self.z - self:GetLength()
end

function TrainController.GetLocomotive(self: TrainController): Model
	return self.cars[1]
end

function TrainController.GetCars(self: TrainController): { Model }
	return self.cars
end

function TrainController.GetExtraCarCount(self: TrainController): number
	return math.max(0, #self.cars - 2) -- the locomotive and the starting caboose are not extras
end

-- The rear car: the caboose (or Armored Caboose) whenever the train has one.
function TrainController.GetTail(self: TrainController): Model?
	return self.cars[#self.cars]
end

function TrainController.GetFurnaceMouth(self: TrainController): BasePart?
	local loco = self.cars[1]
	local mouth = loco and loco:FindFirstChild("FurnaceMouth")
	if mouth and mouth:IsA("BasePart") then
		return mouth
	end
	return nil
end

function TrainController.GetSpawnCFrames(self: TrainController): { CFrame }
	local list = {}
	local root = self.roots[1]
	if not root then
		return list
	end
	for index = 1, 8 do
		local attachment = root:FindFirstChild(`Spawn{index}`)
		if attachment and attachment:IsA("Attachment") then
			table.insert(list, attachment.WorldCFrame)
		end
	end
	return list
end

-- Accepts "REVERSE" | "STOP" | "HALF" | "FULL", "UP"/"DOWN" steps, or a number in [-1, 1].
function TrainController.SetThrottle(self: TrainController, value: any, player: Player?): boolean
	local order = TrainConfig.ThrottleOrder
	if type(value) == "string" then
		local upper = string.upper(value)
		if upper == "UP" or upper == "+1" or upper == "INCREASE" then
			return self:StepThrottle(1, player)
		elseif upper == "DOWN" or upper == "-1" or upper == "DECREASE" then
			return self:StepThrottle(-1, player)
		end
		if TrainConfig.Speeds[upper] == nil then
			return false
		end
		self:_applyThrottle(upper, player)
		return true
	elseif type(value) == "number" and value == value then
		local level
		if value <= -0.25 then
			level = order[1]
		elseif value < 0.25 then
			level = order[2]
		elseif value < 0.75 then
			level = order[3]
		else
			level = order[4]
		end
		self:_applyThrottle(level, player)
		return true
	end
	return false
end

function TrainController.StepThrottle(self: TrainController, delta: number, player: Player?): boolean
	local order = TrainConfig.ThrottleOrder
	local index = table.find(order, self.throttle) or 2
	local nextIndex = math.clamp(index + sign(delta), 1, #order)
	self:_applyThrottle(order[nextIndex], player)
	return true
end

function TrainController._applyThrottle(self: TrainController, level: string, player: Player?)
	-- The lever always follows a named level, even when the level reads the same (it may have been set directly).
	self.lever = leverFor(level)
	self.run.folder:SetAttribute("Lever", self.lever)
	if self.throttle == level then
		return
	end
	self.throttle = level
	self.run.folder:SetAttribute("Throttle", level)
	if level == "STOP" and math.abs(self.speed) > 18 then
		local loco = self.cars[1]
		local chassis = loco and loco.PrimaryPart
		if chassis then
			RunUtil.Fx(self.run, { kind = "Brake", position = chassis.Position })
		end
	end
	-- Only whoever moved the throttle hears about it (playtest: every change toasted the whole crew).
	if self.fuel <= 0 and level ~= "STOP" then
		if player then
			RunUtil.ToastTo(player, "The furnace is out of fuel — shovel in coal or wood!", "Warning")
		else
			RunUtil.Toast(self.run, "The furnace is out of fuel — shovel in coal or wood!", "Warning")
		end
	elseif player then
		RunUtil.ToastTo(player, `Throttle {level}`, "Info")
	end
end

function TrainController.Horn(self: TrainController, _player: Player?): boolean
	local now = os.clock()
	if now - self.lastHorn < TrainConfig.HornCooldown then
		return false
	end
	self.lastHorn = now
	local loco = self.cars[1]
	local whistle = loco and loco:FindFirstChild("Whistle")
	if whistle then
		local sound = whistle:FindFirstChild("Horn")
		if sound and sound:IsA("Sound") and sound.SoundId ~= "" then
			sound:Play()
		end
		local steam = whistle:FindFirstChild("Steam")
		if steam and steam:IsA("ParticleEmitter") then
			steam:Emit(40)
		end
	end
	local root = self.roots[1]
	RunUtil.Fx(self.run, { kind = "Horn", position = if root then root.Position else nil })
	if root and self.run.enemies and now - self.lastScare >= TrainConfig.HornScareCooldown then
		local scared =
			self.run.enemies:Scare(root.Position, TrainConfig.HornScareRadius, TrainConfig.HornScareSeconds)
		if scared > 0 then
			self.lastScare = now
		end
	end
	return true
end

function TrainController.SetHeadlight(self: TrainController, on: boolean)
	self.headlightOn = on
	local loco = self.cars[1]
	local headlight = loco and loco:FindFirstChild("Headlight")
	if headlight and headlight:IsA("BasePart") then
		local beam = headlight:FindFirstChild("Beam")
		if beam and beam:IsA("SpotLight") then
			beam.Enabled = on
		end
		headlight.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
	self.run.folder:SetAttribute("Headlight", on)
end

function TrainController.AddFuel(self: TrainController, amount: number): number
	if amount ~= amount or amount <= 0 then
		return self.fuel
	end
	local wasEmpty = self.fuel <= 0
	self.fuel = math.min(FuelConfig.Max, self.fuel + amount)
	if wasEmpty then
		RunUtil.Toast(self.run, "The furnace roars back to life!", "Good")
	end
	self.run.folder:SetAttribute("Fuel", self.fuel)
	return self.fuel
end

function TrainController.GetFuelPercent(self: TrainController): number
	return self.fuel / FuelConfig.Max * 100
end

-- Blockers are Z positions the locomotive front cannot pass (boss gates, track blockades).
function TrainController.SetBlocker(self: TrainController, id: string, z: number?)
	if z then
		self.blockers[id] = z
	else
		self.blockers[id] = nil
		self.blockedNotice[id] = nil
	end
end

function TrainController.IsStopped(self: TrainController, threshold: number?): boolean
	return math.abs(self.speed) <= (threshold or 0.5)
end

local function hullCFrame(root: BasePart): CFrame
	return root.CFrame * TrainBuilder.HullOffset
end

function TrainController.GetCarAtPosition(self: TrainController, position: Vector3, padding: number?): Model?
	local pad = padding or 0
	for index, car in self.cars do
		local root = self.roots[index]
		if RunUtil.DistanceToBox(position, hullCFrame(root), TrainBuilder.GetHullSize(car)) <= pad then
			return car
		end
	end
	return nil
end

-- The car's hull box (centre and size), the same box GetCarAtPosition and GetNearestCar measure against.
function TrainController.GetHull(self: TrainController, car: Model): (CFrame?, Vector3?)
	local index = table.find(self.cars, car)
	local root = index and self.roots[index]
	if not root then
		return nil, nil
	end
	return hullCFrame(root), TrainBuilder.GetHullSize(car)
end

function TrainController.GetNearestCar(self: TrainController, position: Vector3): (Model?, number)
	local best, bestDistance = nil, math.huge
	for index, car in self.cars do
		local distance =
			RunUtil.DistanceToBox(position, hullCFrame(self.roots[index]), TrainBuilder.GetHullSize(car))
		if distance < bestDistance then
			best, bestDistance = car, distance
		end
	end
	return best, bestDistance
end

function TrainController.DamageCar(
	self: TrainController,
	car: Model,
	amount: number,
	impact: Vector3?
): (boolean, number)
	if amount ~= amount or amount <= 0 then
		return false, 0
	end
	local barricades = (self.run :: any).barricades
	if impact and barricades then
		amount = barricades:AbsorbHit(car, impact, amount)
		if amount <= 0 then
			return false, 0
		end
	end
	local shutters = (car:GetAttribute("Shutters") :: number?) or 0
	if shutters > 0 then
		local defenses = ExpressConfig.Defenses
		amount *= 1 - math.min(defenses.MaxShutterReduction, shutters * defenses.ShutterReduction)
	end
	local health = (car:GetAttribute("Health") :: number?) or 0
	local newHealth = math.max(0, health - amount)
	car:SetAttribute("Health", newHealth)
	if health > 0 and newHealth <= 0 then
		local name = ExpressConfig.Cars[car:GetAttribute("CarType") :: string].DisplayName
		RunUtil.Toast(self.run, `The {name} has been BREACHED! Passengers inside are exposed!`, "Danger")
	end
	return newHealth <= 0, amount
end

function TrainController.HealCar(_self: TrainController, car: Model, amount: number)
	local maxHealth = (car:GetAttribute("MaxHealth") :: number?) or 0
	local health = (car:GetAttribute("Health") :: number?) or 0
	car:SetAttribute("Health", math.min(maxHealth, health + math.max(0, amount)))
end

function TrainController.RepairAll(self: TrainController, fraction: number)
	for _, car in self.cars do
		local maxHealth = (car:GetAttribute("MaxHealth") :: number?) or 0
		local health = (car:GetAttribute("Health") :: number?) or 0
		TrainController.HealCar(self, car, (maxHealth - health) * fraction)
	end
end

function TrainController.IsBreached(_self: TrainController, car: Model): boolean
	return ((car:GetAttribute("Health") :: number?) or 0) <= 0
end

function TrainController._targetSpeed(self: TrainController): number
	if self.fuel <= 0 then
		return 0
	end
	local leverSpeed = if self.lever >= 0
		then self.lever * TrainConfig.Speeds.FULL
		else -self.lever * TrainConfig.Speeds.REVERSE
	local target = leverSpeed
		* self.run.speedMultiplier
		* self.classSpeedMultiplier
		* RunUtil.Modifier(self.run, "Speed")
	-- A battered locomotive cannot reach full steam.
	local loco = self.cars[1]
	if loco then
		local health = (loco:GetAttribute("Health") :: number?) or 0
		local maxHealth = (loco:GetAttribute("MaxHealth") :: number?) or 1
		if health / maxHealth < 0.3 then
			target = math.clamp(target, TrainConfig.Speeds.REVERSE, TrainConfig.Speeds.HALF)
		end
	end
	return target
end

function TrainController.Step(self: TrainController, dt: number)
	local run = self.run
	local target = self:_targetSpeed()
	local rate
	if os.clock() < self.brakeUntil then
		target = 0
		rate = TrainConfig.FullBraking
	elseif self.fuel <= 0 then
		rate = TrainConfig.CoastDecel
	elseif
		(sign(target) ~= sign(self.speed) and self.speed ~= 0) or math.abs(target) < math.abs(self.speed)
	then
		rate = TrainConfig.Braking
	else
		rate = TrainConfig.Acceleration
	end
	local delta = target - self.speed
	self.speed += math.clamp(delta, -rate * dt, rate * dt)

	-- Fuel burn. A train pinned against a blockade idles instead of burning at full throttle.
	local isNight = run.dayNight ~= nil and run.dayNight:IsNight()
	local burnLevel = if os.clock() < self.blockedUntil then "STOP" else self.throttle
	local burn = FuelConfig.BurnPerSecond[burnLevel]
		* run.diff.FuelBurn
		* run.fuelBurnMultiplier
		* RunUtil.Modifier(run, "FuelBurn")
		* self.classFuelMultiplier
		* (if isNight then FuelConfig.NightMultiplier else 1)
	local hadFuel = self.fuel > 0
	self.fuel = math.max(0, self.fuel - burn * dt)
	if hadFuel and self.fuel <= 0 then
		RunUtil.Toast(
			run,
			"OUT OF FUEL! The train is coasting — burn coal or wood in the furnace!",
			"Danger"
		)
	end

	-- Integrate and clamp against blockers and the ends of the line.
	local newZ = self.z + self.speed * dt
	if self.speed > 0 then
		for id, blockZ in self.blockers do
			local limit = blockZ - TrainConfig.BlockerMargin
			if self.z <= limit + 0.01 and newZ > limit then
				newZ = limit
				if self.speed > TrainConfig.BlockerSlamSpeed then
					self:DamageCar(self.cars[1], TrainConfig.BlockerSlamDamage)
					RunUtil.Toast(run, "CRASH! The locomotive slammed into the blockade!", "Danger")
				end
				self.speed = 0
				local now = os.clock()
				self.blockedUntil = now + 0.5
				if now - (self.blockedNotice[id] or -math.huge) > 8 then
					self.blockedNotice[id] = now
					RunUtil.Toast(run, "The track ahead is blocked!", "Warning")
				end
			end
		end
	end
	if newZ < TrackConfig.StartZ then
		newZ = TrackConfig.StartZ
		self.speed = math.max(self.speed, 0)
	elseif newZ > TrackConfig.EndZ then
		newZ = TrackConfig.EndZ
		self.speed = math.min(self.speed, 0)
	end
	self.z = newZ
	self:_layout(false)

	self.attributeClock += dt
	if self.attributeClock >= 0.1 then
		self.attributeClock = 0
		self:_publish()
	end
	self.visualClock += dt
	if self.visualClock >= 0.25 then
		self.visualClock = 0
		self:_updateVisuals()
	end
end

function TrainController._layout(self: TrainController, force: boolean)
	local offset = 0
	local conveyor = ExpressConfig.Train.CarryMode ~= "ClientDelta"
	local velocity = Vector3.new(0, 0, if conveyor then self.speed else 0)
	local velocityChanged = force or math.abs(self.speed - self.lastVelocity) > 0.02
	for index, car in self.cars do
		local length = car:GetAttribute("Length") :: number
		local root = self.roots[index]
		if index > 1 then
			offset += TrainConfig.CouplingGap
		end
		local centreZ = self.z - offset - length / 2
		root.CFrame = CFrame.new(self.run.laneX, TrainConfig.RootHeight, centreZ)
		if velocityChanged then
			root.AssemblyLinearVelocity = velocity
		end
		offset += length
	end
	if velocityChanged then
		self.lastVelocity = self.speed
	end
end

function TrainController._publish(self: TrainController)
	local folder = self.run.folder
	folder:SetAttribute("CarryMode", ExpressConfig.Train.CarryMode)
	folder:SetAttribute("TrainZ", self.z)
	folder:SetAttribute("TrainRearZ", self:RearZ())
	folder:SetAttribute("TrainSpeed", self.speed)
	folder:SetAttribute("Fuel", self.fuel)
	folder:SetAttribute("Throttle", self.throttle)
	folder:SetAttribute("Headlight", self.headlightOn)
	folder:SetAttribute("CarCount", #self.cars)
	folder:SetAttribute("VehicleKind", ExpressConfig.Vehicle.Kind)
	folder:SetAttribute("VehicleNoun", ExpressConfig.Vehicle.Nouns.Vehicle)
	folder:SetAttribute("FuelNoun", ExpressConfig.Vehicle.Nouns.Fuel)
end

function TrainController._updateVisuals(self: TrainController)
	local loco = self.cars[1]
	if not loco then
		return
	end
	local stackTop = loco:FindFirstChild("StackTop")
	local smoke = stackTop and stackTop:FindFirstChild("Smoke")
	if smoke and smoke:IsA("ParticleEmitter") then
		smoke.Rate = if self.fuel > 0 then 3 + math.abs(self.speed) * 0.35 else 0.5
	end
	local mouth = loco:FindFirstChild("FurnaceMouth")
	if mouth and mouth:IsA("BasePart") then
		local glow = mouth:FindFirstChild("Glow")
		if glow and glow:IsA("PointLight") then
			local base = 0.4 + 2.2 * (self.fuel / FuelConfig.Max)
			glow.Brightness = if self.fuel > 0
				then math.max(0.2, base + math.sin(os.clock() * 14) * 0.25)
				else 0.2
		end
		mouth.Color = if self.fuel > 0 then Color3.fromRGB(255, 120, 40) else Color3.fromRGB(60, 30, 20)
	end
	local function setGauge(name: string, text: string)
		local gauge = loco:FindFirstChild(name)
		local signGui = gauge and gauge:FindFirstChild("Sign")
		local label = signGui and signGui:FindFirstChildOfClass("TextLabel")
		if label and label.Text ~= text then
			label.Text = text
		end
	end
	-- The speed and fuel dials are analog; clients swing their needles (TrainEffectsClient).
	local km = math.clamp(self:FrontZ(), 0, TrackConfig.FinishZ) / 1000
	setGauge("DistanceGauge", string.format("%.1f / %g KM", km, TrackConfig.FinishZ / 1000))
	if self.run.dayNight then
		local isNight = self.run.dayNight:IsNight()
		local rem = math.max(0, math.ceil(self.run.dayNight:GetTimeRemaining()))
		local eventTag = ""
		if isNight and self.run.dayNight.GetNightEvent then
			local ev = self.run.dayNight:GetNightEvent()
			if type(ev) == "string" and ev ~= "" and ev ~= "None" then
				eventTag = if ev == "CracklingStorm" then " · STORM" else " · EVENT"
			end
		end
		setGauge(
			"TimeGauge",
			string.format(
				"%s %d:%02d%s",
				if isNight then "NIGHT" else "DAY",
				math.floor(rem / 60),
				rem % 60,
				eventTag
			)
		)
	end
end

function TrainController.Destroy(self: TrainController)
	self.cleaner:Destroy()
	table.clear(self.cars)
	table.clear(self.roots)
end

return TrainController
