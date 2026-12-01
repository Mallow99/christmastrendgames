--!strict
-- Stranded roadside passengers waving red flares every ~1-1.5 km. Stop the train, board them with the
-- ProximityPrompt (or RescueAction), and deliver them alive to the next Safe Zone for Jingle Bucks + Ornaments.
--
-- 1 in 5 (difficulty-scaled) is a disguised Mimic. Tells are visual only and never replicated as data:
-- a red eye blink every few seconds and a wrong shadow (no cast shadow; a blob shadow that falls the wrong way).
-- At nightfall every Mimic aboard mutates into a Mimic Horror inside its car unless the crew kicked it off first.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local NpcBuilder = require(script.Parent.NpcBuilder)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette
local RescueConfig = ExpressConfig.Rescue

local PassengerRescueService = {}
PassengerRescueService.__index = PassengerRescueService

export type Archetype = {
	id: string,
	displayName: string,
	weight: number,
	scale: number,
	payout: number, -- Jingle Bucks multiplier
	ornaments: number, -- Ornament multiplier
	hat: string,
	palette: { Color3 },
}

-- Archetype table. Abilities are applied by id in `_applyAboardEffects`.
PassengerRescueService.Archetypes = {
	{
		id = "LostKid",
		displayName = "Lost Kid",
		weight = 6,
		scale = 0.7,
		payout = 1,
		ornaments = 1,
		hat = "Beanie",
		palette = { Palette.Red, Palette.Green, Color3.fromRGB(60, 110, 200), Color3.fromRGB(230, 150, 40) },
	},
	{
		id = "HolidayTraveler",
		displayName = "Holiday Traveler",
		weight = 3,
		scale = 1,
		payout = 1,
		ornaments = 1,
		hat = "Earmuffs",
		palette = { Color3.fromRGB(110, 70, 140), Palette.DeepGreen, Palette.DeepRed },
	},
} :: { Archetype }

type Passenger = {
	id: number,
	npc: Model,
	root: BasePart,
	archetype: Archetype,
	isMimic: boolean,
	health: number,
	state: string, -- "Stranded" | "Aboard" | "Delivered" | "Dead" | "Mutated" | "Gone"
	featureId: string?,
	car: Model?,
	seatIndex: number?,
	prompt: ProximityPrompt?,
	nextBlink: number,
	homeCFrame: CFrame,
}

type Fields = {
	run: RunUtil.Run,
	passengers: { Passenger },
	byModel: { [Model]: Passenger },
	counter: number,
	fullNoticeAt: { [Player]: number },
	unsubscribeNight: (() -> ())?,
}

export type PassengerRescueService = typeof(setmetatable({} :: Fields, PassengerRescueService))

function PassengerRescueService.new(run: RunUtil.Run): PassengerRescueService
	local self = setmetatable(
		{
			run = run,
			passengers = {},
			byModel = {},
			counter = 0,
			fullNoticeAt = {},
			unsubscribeNight = nil,
		} :: Fields,
		PassengerRescueService
	)
	self:_planStops()
	run.world:RegisterHandler("PassengerStop", {
		Spawn = function(feature)
			return self:_spawnStop(feature)
		end,
		Despawn = function(feature)
			self:_despawnStop(feature.id)
		end,
	})
	if run.dayNight then
		self.unsubscribeNight = run.dayNight:OnPhaseChanged(function(isNight: boolean)
			if isNight then
				self:_onNightfall()
			end
		end)
	end
	return self
end

function PassengerRescueService._planStops(self: PassengerRescueService)
	local run = self.run
	local world = run.world
	local rng = Random.new(run.seed + 101)
	local z = RescueConfig.FirstStopZ
	while z < ExpressConfig.Track.FinishZ - 400 do
		local placed = false
		for attempt = 0, 5 do
			local stopZ = z + attempt * 60
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			local x = side * rng:NextNumber(14, 20)
			local fp = {
				xMin = math.min(x, x + side * 12) - 6,
				xMax = math.max(x, x + side * 12) + 6,
				zMin = stopZ - 14,
				zMax = stopZ + 14,
			}
			local nearStation = false
			for _, station in ExpressConfig.SafeZones.Stations do
				if math.abs(station.Z - stopZ) < ExpressConfig.SafeZones.SafeRadius + 60 then
					nearStation = true
				end
			end
			if not nearStation and world:IsAreaFree(fp.xMin, fp.xMax, fp.zMin, fp.zMax, 8) then
				world:AddFeature("PassengerStop", stopZ, side, {
					x = x,
					count = rng:NextInteger(RescueConfig.PerStopMin, RescueConfig.PerStopMax),
					seed = rng:NextInteger(1, 2 ^ 30),
				}, fp)
				placed = true
				break
			end
		end
		z += rng:NextNumber(RescueConfig.StopSpacingMin, RescueConfig.StopSpacingMax)
		if not placed then
			z -= 200 -- try again a little further on rather than skipping a whole gap
		end
	end
end

local function pickArchetype(rng: Random): Archetype
	local total = 0
	for _, archetype in PassengerRescueService.Archetypes do
		total += archetype.weight
	end
	local roll = rng:NextNumber() * total
	for _, archetype in PassengerRescueService.Archetypes do
		roll -= archetype.weight
		if roll <= 0 then
			return archetype
		end
	end
	return PassengerRescueService.Archetypes[1]
end

function PassengerRescueService._spawnStop(self: PassengerRescueService, feature: any): Instance?
	local run = self.run
	local rng = Random.new(feature.data.seed)
	local side = feature.side
	local baseX = run.laneX + feature.data.x
	local z = feature.z
	local model = BuildUtil.Model("PassengerStop", run.world:GetFeatureFolder())

	-- Sign post, lantern and a red flare stuck in the snow.
	local post = BuildUtil.Static(
		model,
		"SignPost",
		Vector3.new(0.5, 7, 0.5),
		CFrame.new(baseX + side * 6, 3.5, z - 4),
		Palette.DarkWood,
		Enum.Material.Wood
	)
	post:SetAttribute("Placeholder", true)
	local board = BuildUtil.Static(
		model,
		"HelpSign",
		Vector3.new(0.3, 2, 4.5),
		CFrame.new(baseX + side * 6, 6.2, z - 4),
		Palette.White,
		Enum.Material.WoodPlanks
	)
	BuildUtil.Sign(
		board,
		"HELP! STOP!",
		if side < 0 then Enum.NormalId.Right else Enum.NormalId.Left,
		Palette.DeepRed
	)
	local flare = BuildUtil.Static(
		model,
		"Flare",
		Vector3.new(0.35, 1.6, 0.35),
		CFrame.new(baseX - side * 2, 0.8, z + 3),
		Palette.Flare,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	local flareLight = BuildUtil.PointLight(flare, Palette.Flare, 4, 40)
	flareLight.Name = "FlareLight"
	flare:SetAttribute("Flicker", true)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "FlareSmoke"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Palette.Flare, Color3.fromRGB(255, 200, 120))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.6, 0)
	sparks.Lifetime = NumberRange.new(0.4, 0.9)
	sparks.Speed = NumberRange.new(4, 8)
	sparks.SpreadAngle = Vector2.new(25, 25)
	sparks.Rate = 30
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Parent = flare
	local glow = BuildUtil.Static(
		model,
		"FlareBeacon",
		Vector3.new(1, 1, 1),
		CFrame.new(baseX - side * 2, 18, z + 3),
		Palette.Flare,
		Enum.Material.Neon,
		{
			CanCollide = false,
			Transparency = 1,
		}
	)
	BuildUtil.Billboard(glow, "🔥 STRANDED PASSENGERS", 0, Palette.Flare, 700)

	for index = 1, feature.data.count do
		local archetype = pickArchetype(rng)
		local isMimic = rng:NextNumber() < run.diff.MimicRate
		local feet = CFrame.lookAt(
			Vector3.new(
				baseX + side * rng:NextNumber(0, 3),
				0,
				z + (index - (feature.data.count + 1) / 2) * 3.2
			),
			Vector3.new(run.laneX, 0, z)
		)
		self:_spawnPassenger(archetype, isMimic, feet, feature.id, rng)
	end
	return model
end

function PassengerRescueService._spawnPassenger(
	self: PassengerRescueService,
	archetype: Archetype,
	isMimic: boolean,
	feet: CFrame,
	featureId: string?,
	rng: Random
): Passenger
	local run = self.run
	local palette = archetype.palette
	local npc = NpcBuilder.Build({
		name = archetype.displayName,
		scale = archetype.scale,
		skin = Palette.Skin:Lerp(Color3.fromRGB(120, 80, 60), rng:NextNumber(0, 0.8)),
		shirt = palette[rng:NextInteger(1, #palette)],
		pants = Color3.fromRGB(50, 50, 70),
		hat = archetype.hat,
		hatColor = palette[rng:NextInteger(1, #palette)],
		scarf = palette[rng:NextInteger(1, #palette)],
		humanoid = false,
		castShadow = not isMimic, -- tell: a mimic casts no real shadow
	}, feet)
	npc:SetAttribute("ExpressPassenger", true)
	npc:SetAttribute("Waving", true)
	npc:SetAttribute("Archetype", archetype.id)
	local root = npc.PrimaryPart :: BasePart

	-- Blob shadow: falls toward -X for everyone; a mimic's falls the wrong way.
	local shadowSide = if isMimic then 1 else -1
	local shadow = BuildUtil.Part({
		Name = "BlobShadow",
		Size = Vector3.new(0.1, 3.2 * archetype.scale, 1.8 * archetype.scale),
		CFrame = CFrame.new(feet.Position + Vector3.new(shadowSide * 1.2 * archetype.scale, 0.08, 0))
			* CFrame.Angles(0, 0, math.pi / 2),
		Color = Palette.Black,
		Transparency = 0.55,
		Anchored = false,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Massless = true,
		Shape = Enum.PartType.Cylinder,
		Parent = npc,
	})
	BuildUtil.Weld(root, shadow, "ShadowWeld")
	BuildUtil.Billboard(root, archetype.displayName, 3.2 * archetype.scale + 0.6, Palette.White, 60)

	npc.Parent = run.npcFolder
	self.counter += 1
	local passenger: Passenger = {
		id = self.counter,
		npc = npc,
		root = root,
		archetype = archetype,
		isMimic = isMimic,
		health = RescueConfig.PassengerMaxHealth,
		state = "Stranded",
		featureId = featureId,
		car = nil,
		seatIndex = nil,
		prompt = nil,
		nextBlink = os.clock() + rng:NextNumber(2, 6),
		homeCFrame = feet,
	}
	table.insert(self.passengers, passenger)
	self.byModel[npc] = passenger
	self:_setPrompt(passenger)
	return passenger
end

function PassengerRescueService._setPrompt(self: PassengerRescueService, passenger: Passenger)
	local prompt = passenger.prompt
	if not prompt or not prompt.Parent then
		local created = Instance.new("ProximityPrompt")
		created.Name = "RescuePrompt"
		created.RequiresLineOfSight = false
		created.MaxActivationDistance = RescueConfig.PromptDistance
		created.Parent = passenger.root
		created.Triggered:Connect(function(player: Player)
			if passenger.state == "Stranded" then
				self:Board(player, passenger.npc)
			elseif passenger.state == "Aboard" then
				self:Kick(player, passenger.npc)
			end
		end)
		passenger.prompt = created
		prompt = created
	end
	local active = prompt :: ProximityPrompt
	active.ObjectText = passenger.archetype.displayName
	if passenger.state == "Stranded" then
		local seats, onboard = self:GetCapacity()
		active.ActionText = if onboard >= seats then RescueConfig.FullText else "Board Train"
		active.HoldDuration = 0.4
		active.KeyboardKeyCode = Enum.KeyCode.E
		active.Enabled = true
	elseif passenger.state == "Aboard" then
		active.ActionText = "Kick Off Train"
		active.HoldDuration = 1
		active.KeyboardKeyCode = Enum.KeyCode.X
		active.GamepadKeyCode = Enum.KeyCode.ButtonY
		active.Enabled = true
	else
		active.Enabled = false
	end
end

function PassengerRescueService._refreshPrompts(self: PassengerRescueService)
	for _, passenger in self.passengers do
		if passenger.state == "Stranded" then
			self:_setPrompt(passenger)
		end
	end
end

-- Total seats and occupied seats across the train (locomotive has none).
function PassengerRescueService.GetCapacity(self: PassengerRescueService): (number, number)
	local seats = 0
	for _, car in self.run.train:GetCars() do
		seats += (car:GetAttribute("Seats") :: number?) or 0
	end
	local onboard = 0
	for _, passenger in self.passengers do
		if passenger.state == "Aboard" then
			onboard += 1
		end
	end
	return seats, onboard
end

function PassengerRescueService.OnCarsChanged(self: PassengerRescueService)
	self:_refreshPrompts()
end

function PassengerRescueService._findSeat(self: PassengerRescueService): (Model?, number?, Attachment?)
	local taken: { [Model]: { [number]: boolean } } = {}
	for _, passenger in self.passengers do
		if passenger.state == "Aboard" and passenger.car and passenger.seatIndex then
			local car = passenger.car :: Model
			taken[car] = taken[car] or {}
			taken[car][passenger.seatIndex :: number] = true
		end
	end
	for _, car in self.run.train:GetCars() do
		local root = car.PrimaryPart
		if root then
			for index = 1, (car:GetAttribute("Seats") :: number?) or 0 do
				local attachment = root:FindFirstChild(`PassengerSeat{index}`)
				if attachment and attachment:IsA("Attachment") and not (taken[car] and taken[car][index]) then
					return car, index, attachment
				end
			end
		end
	end
	return nil, nil, nil
end

local function playerNear(player: Player, position: Vector3, range: number): boolean
	local root = RunUtil.GetRoot(player)
	return root ~= nil and (root.Position - position).Magnitude <= range
end

function PassengerRescueService.Board(self: PassengerRescueService, player: Player, npc: Model): boolean
	local run = self.run
	local passenger = self.byModel[npc]
	if not passenger or passenger.state ~= "Stranded" or not RunUtil.IsUp(run, player) then
		return false
	end
	if not playerNear(player, passenger.root.Position, RescueConfig.PromptDistance + 6) then
		return false
	end
	-- At night a stranded mimic drops the act the moment someone reaches for it.
	if passenger.isMimic and run.dayNight and run.dayNight:IsNight() then
		self:_mutate(passenger, "It was a MIMIC! It lunges out of the dark!")
		return false
	end
	local train = run.train
	local _, distance = train:GetNearestCar(passenger.root.Position)
	if
		not train:IsStopped(RescueConfig.BoardMaxTrainSpeed)
		or distance > RescueConfig.BoardMaxTrainDistance
	then
		RunUtil.ToastTo(player, "Stop the train next to them before boarding!", "Warning")
		return false
	end
	local car, seatIndex, attachment = self:_findSeat()
	if not car or not seatIndex or not attachment then
		local now = os.clock()
		if now - (self.fullNoticeAt[player] or -math.huge) > 2 then
			self.fullNoticeAt[player] = now
			RunUtil.ToastTo(player, RescueConfig.FullText, "Warning")
		end
		self:_refreshPrompts()
		return false
	end
	self:_seat(passenger, car, seatIndex, attachment)
	local seats, onboard = self:GetCapacity()
	RunUtil.Toast(
		run,
		`{player.DisplayName} rescued a {passenger.archetype.displayName}! ({onboard}/{seats} seats)`,
		"Good"
	)
	self:_refreshPrompts()
	return true
end

function PassengerRescueService._seat(
	self: PassengerRescueService,
	passenger: Passenger,
	car: Model,
	seatIndex: number,
	attachment: Attachment
)
	local chassis = car.PrimaryPart :: BasePart
	local npc = passenger.npc
	passenger.root.Anchored = true
	npc:PivotTo(attachment.WorldCFrame * CFrame.new(0, NpcBuilder.PivotHeight(passenger.archetype.scale), 0))
	local existing = passenger.root:FindFirstChild("SeatWeld")
	if existing then
		existing:Destroy()
	end
	BuildUtil.Weld(chassis, passenger.root, "SeatWeld")
	passenger.root.Anchored = false
	passenger.state = "Aboard"
	passenger.car = car
	passenger.seatIndex = seatIndex
	passenger.featureId = nil -- no longer belongs to the roadside stop
	npc:SetAttribute("Waving", false)
	npc:SetAttribute("Aboard", true)
	self:_setPrompt(passenger)
	self:_applyAboardEffects()
end

function PassengerRescueService._unseat(self: PassengerRescueService, passenger: Passenger)
	local weld = passenger.root:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	passenger.root.Anchored = true
	passenger.car = nil
	passenger.seatIndex = nil
	passenger.npc:SetAttribute("Aboard", nil)
	self:_applyAboardEffects()
end

function PassengerRescueService.Kick(self: PassengerRescueService, player: Player, npc: Model): boolean
	local run = self.run
	local passenger = self.byModel[npc]
	if not passenger or passenger.state ~= "Aboard" or not RunUtil.IsUp(run, player) then
		return false
	end
	if not playerNear(player, passenger.root.Position, RescueConfig.PromptDistance + 6) then
		return false
	end
	local car = passenger.car
	local side = if passenger.root.Position.X < run.laneX then -1 else 1
	self:_unseat(passenger)
	local drop = Vector3.new(run.laneX + side * 9, 0, passenger.root.Position.Z)
	passenger.npc:PivotTo(
		CFrame.lookAt(drop, Vector3.new(run.laneX, 0, drop.Z))
			* CFrame.new(0, NpcBuilder.PivotHeight(passenger.archetype.scale), 0)
	)
	passenger.homeCFrame = CFrame.new(drop)
	if passenger.isMimic then
		run.mimicsExposed += 1
		RunUtil.AddBucks(run, RunUtil.Payout(run, RescueConfig.MimicKickBonus))
		self:_mutate(
			passenger,
			`{player.DisplayName} exposed a MIMIC! (+{RescueConfig.MimicKickBonus} JB) Finish it off!`
		)
	else
		passenger.state = "Stranded"
		passenger.npc:SetAttribute("Waving", true)
		self:_setPrompt(passenger)
		RunUtil.Toast(
			run,
			`{player.DisplayName} kicked a real {passenger.archetype.displayName} off the train...`,
			"Warning"
		)
	end
	if car then
		self:_refreshPrompts()
	end
	return true
end

function PassengerRescueService._mutate(self: PassengerRescueService, passenger: Passenger, message: string)
	local run = self.run
	if passenger.state == "Mutated" or passenger.state == "Gone" then
		return
	end
	local car = passenger.car
	local position = passenger.root.Position
	if passenger.state == "Aboard" then
		self:_unseat(passenger)
	end
	passenger.state = "Mutated"
	self.byModel[passenger.npc] = nil
	-- Mutation burst: everyone else in the same car gets hurt.
	if car then
		for _, other in self.passengers do
			if other ~= passenger and other.state == "Aboard" and other.car == car then
				self:_damagePassenger(other, RescueConfig.MimicMutateDamage)
			end
		end
	end
	RunUtil.Fx(run, { kind = "Mutate", position = position })
	passenger.npc:Destroy()
	RunUtil.Toast(run, message, "Danger")
	if run.enemies then
		run.enemies:Spawn("MimicHorror", CFrame.new(position), { forced = true })
	end
end

function PassengerRescueService._damagePassenger(
	self: PassengerRescueService,
	passenger: Passenger,
	amount: number
)
	if passenger.state ~= "Aboard" and passenger.state ~= "Stranded" then
		return
	end
	passenger.health -= amount
	if passenger.health > 0 then
		local label = passenger.root:FindFirstChild("Label")
		local text = label and label:FindFirstChild("Text")
		if text and text:IsA("TextLabel") then
			text.Text = `{passenger.archetype.displayName} ({math.ceil(passenger.health)}%)`
			text.TextColor3 = Color3.fromRGB(255, 120, 120)
		end
		return
	end
	local run = self.run
	if passenger.state == "Aboard" then
		self:_unseat(passenger)
	end
	passenger.state = "Dead"
	self.byModel[passenger.npc] = nil
	if not passenger.isMimic then
		run.kidsLost += 1
	end
	RunUtil.Toast(run, `A {passenger.archetype.displayName} was lost to the cold...`, "Danger")
	BuildUtil.FadeAndDestroy(passenger.npc, 1.2)
	self:_refreshPrompts()
end

-- Enemies hitting a breached car hurt the passengers inside it.
function PassengerRescueService.DamageCar(self: PassengerRescueService, car: Model, amount: number)
	for _, passenger in self.passengers do
		if passenger.state == "Aboard" and passenger.car == car then
			self:_damagePassenger(passenger, amount)
			return -- one passenger per hit, so breaches are deadly but not instant wipes
		end
	end
end

-- Damages stranded passengers caught in an area (enemy splash at a stop).
function PassengerRescueService.DamageArea(
	self: PassengerRescueService,
	position: Vector3,
	radius: number,
	amount: number
)
	for _, passenger in self.passengers do
		if passenger.state == "Stranded" and (passenger.root.Position - position).Magnitude <= radius then
			self:_damagePassenger(passenger, amount)
		end
	end
end

function PassengerRescueService.GetAboard(self: PassengerRescueService): { Model }
	local list = {}
	for _, passenger in self.passengers do
		if passenger.state == "Aboard" then
			table.insert(list, passenger.npc)
		end
	end
	return list
end

-- Called every Safe Zone step while the train is docked.
function PassengerRescueService.DeliverAll(
	self: PassengerRescueService,
	deliveryCFrame: CFrame,
	stationName: string
)
	local run = self.run
	local delivered, bucks, ornaments, caught = 0, 0, 0, 0
	for _, passenger in self.passengers do
		if passenger.state == "Aboard" then
			if passenger.isMimic then
				caught += 1
				self:_unseat(passenger)
				passenger.state = "Gone"
				self.byModel[passenger.npc] = nil
				RunUtil.Fx(run, { kind = "Mutate", position = passenger.root.Position })
				passenger.npc:Destroy()
			else
				delivered += 1
				local archetype = passenger.archetype
				bucks += RunUtil.Payout(run, RescueConfig.KidPayoutBucks * archetype.payout)
				ornaments += RunUtil.Payout(run, RescueConfig.KidPayoutOrnaments * archetype.ornaments)
				self:_unseat(passenger)
				passenger.state = "Delivered"
				self.byModel[passenger.npc] = nil
				if passenger.prompt then
					passenger.prompt:Destroy()
					passenger.prompt = nil
				end
				local offset = Vector3.new((delivered % 4 - 1.5) * 3, 0, math.floor(delivered / 4) * 3)
				passenger.npc:PivotTo(
					deliveryCFrame
						* CFrame.new(offset)
						* CFrame.new(0, NpcBuilder.PivotHeight(archetype.scale), 0)
				)
				passenger.npc:SetAttribute("Waving", true)
				passenger.npc:SetAttribute("Celebrating", true)
				BuildUtil.FadeAndDestroy(passenger.npc, 4)
			end
		end
	end
	if delivered > 0 then
		run.kidsRescued += delivered
		RunUtil.AddBucks(run, bucks)
		RunUtil.AddOrnaments(run, ornaments)
		run.folder:SetAttribute("KidsRescued", run.kidsRescued)
		RunUtil.Toast(
			run,
			`Delivered {delivered} passenger(s) to {stationName}! +{bucks} Jingle Bucks, +{ornaments} Ornaments`,
			"Good"
		)
		RunUtil.Fx(run, { kind = "Delivered", position = deliveryCFrame.Position, amount = delivered })
	end
	if caught > 0 then
		run.mimicsExposed += caught
		RunUtil.Toast(
			run,
			`Station guards dragged {caught} MIMIC(s) out of your cars! No reward for those.`,
			"Warning"
		)
	end
	if delivered > 0 or caught > 0 then
		self:_applyAboardEffects()
		self:_refreshPrompts()
	end
end

function PassengerRescueService._onNightfall(self: PassengerRescueService)
	local mutated = 0
	for _, passenger in table.clone(self.passengers) do
		if passenger.state == "Aboard" and passenger.isMimic then
			mutated += 1
			self:_mutate(passenger, "Something aboard is MUTATING! A Mimic was hiding among the passengers!")
		end
	end
	if mutated > 0 then
		self:_refreshPrompts()
	end
end

-- Hook for archetype abilities (passengers that boost the train or the crew while aboard).
function PassengerRescueService._applyAboardEffects(_self: PassengerRescueService) end

function PassengerRescueService._despawnStop(self: PassengerRescueService, featureId: string)
	for _, passenger in self.passengers do
		if passenger.featureId == featureId and passenger.state == "Stranded" then
			passenger.state = "Gone"
			self.byModel[passenger.npc] = nil
			passenger.npc:Destroy()
		end
	end
end

function PassengerRescueService.Step(self: PassengerRescueService, _dt: number)
	local run = self.run
	if run.ended then
		return
	end
	local now = os.clock()
	local isNight = run.dayNight ~= nil and run.dayNight:IsNight()
	local alive = {}
	for _, passenger in self.passengers do
		local state = passenger.state
		if state == "Stranded" or state == "Aboard" then
			table.insert(alive, passenger)
			if passenger.isMimic and now >= passenger.nextBlink then
				passenger.nextBlink = now + run.rng:NextNumber(3.5, 7.5)
				local npc = passenger.npc
				NpcBuilder.SetEyes(npc, Palette.Flare, true)
				task.delay(0.22, function()
					if npc.Parent then
						NpcBuilder.SetEyes(npc, Palette.Black, false)
					end
				end)
			end
			if state == "Stranded" and passenger.isMimic and isNight then
				for player in run.players do
					if
						RunUtil.IsUp(run, player)
						and playerNear(player, passenger.root.Position, RescueConfig.NightMimicAmbushRadius)
					then
						self:_mutate(passenger, "A stranded passenger twists into a MIMIC HORROR!")
						break
					end
				end
			end
		end
	end
	-- Drop finished records so the list stays small over a 20 km run.
	if #alive < #self.passengers then
		self.passengers = alive
	end
end

function PassengerRescueService.Destroy(self: PassengerRescueService)
	if self.unsubscribeNight then
		self.unsubscribeNight()
		self.unsubscribeNight = nil
	end
	for _, passenger in self.passengers do
		if passenger.npc.Parent then
			passenger.npc:Destroy()
		end
	end
	table.clear(self.passengers)
	table.clear(self.byModel)
end

return PassengerRescueService
