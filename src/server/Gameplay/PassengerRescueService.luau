--!strict
-- Ride requests at the stops the route plan rolled (World/RouteGenerator): someone by the tracks asks for a ride
-- to a named station. The crew decides: stop and let them on with the ProximityPrompt (or RescueAction), or roll
-- past. Riders are dropped off alive at THEIR station for Jingle Bucks + Ornaments; a farther destination pays more.
--
-- Five archetypes, some with abilities while aboard:
--   Lost Kid · Injured Elf Engineer (+10% train speed each) · Rich Caroler (2x Jingle Bucks) ·
--   Hot Cocoa Vendor (heals nearby crew) · Lantern Grandma (Mimics in her car can't keep the act up).
--
-- About 1 in 10 (difficulty-scaled) is a disguised Mimic with two visual tells drawn from five. Tells are never
-- replicated as data — only as things a sharp-eyed player can see:
--   RedEyes          eyes flash red every few seconds
--   BackwardsGlance  the head snaps all the way around for a moment
--   FrostBreath      breath fogs indoors (inside a warm car) but not out in the cold — the reverse of a human
--   NoFootprints     no trail of footprints leading to where it stands
--   WrongShadow      casts no real shadow; its blob shadow falls the wrong way
-- At nightfall every Mimic aboard mutates into a Mimic Horror inside its car unless the crew kicked it off first.

local BuildUtil = require(script.Parent.BuildUtil)
local NpcDialogue = require(game:GetService("ReplicatedStorage").Contracts.NpcDialogue)
local NpcSpeech = require(script.Parent.NpcSpeech)
local CrewService = require(script.Parent.CrewService)
local ExpressConfig = require(script.Parent.ExpressConfig)
local QuarantineService = require(script.Parent.QuarantineService)
local NpcBuilder = require(script.Parent.NpcBuilder)
local RunUtil = require(script.Parent.RunUtil)
local RouteGenerator = require(script.Parent.Parent.World.RouteGenerator)

local Palette = BuildUtil.Palette
local RescueConfig = ExpressConfig.Rescue
local Abilities = ExpressConfig.PassengerAbilities

local PassengerRescueService = {}
PassengerRescueService.__index = PassengerRescueService

export type Archetype = {
	id: string,
	displayName: string,
	blurb: string?, -- shown on the prompt so the crew knows what they're getting
	weight: number,
	scale: number,
	payout: number, -- Jingle Bucks multiplier
	ornaments: number, -- Ornament multiplier
	hat: string,
	palette: { Color3 },
	ability: string?, -- "SpeedBoost" | "Heal" | "Reveal"
}

PassengerRescueService.Archetypes = {
	{
		id = "LostKid",
		displayName = "Lost Kid",
		weight = 5,
		scale = 0.7,
		payout = 1,
		ornaments = 1,
		hat = "Beanie",
		palette = { Palette.Red, Palette.Green, Color3.fromRGB(60, 110, 200), Color3.fromRGB(230, 150, 40) },
	},
	{
		id = "InjuredElfEngineer",
		displayName = "Injured Elf Engineer",
		blurb = "+10% train speed",
		weight = 2,
		scale = 0.75,
		payout = 1.2,
		ornaments = 1,
		hat = "ElfHat",
		palette = { Palette.Green, Palette.DeepGreen },
		ability = "SpeedBoost",
	},
	{
		id = "RichCaroler",
		displayName = "Rich Caroler",
		blurb = "pays 2x Jingle Bucks",
		weight = 2,
		scale = 1,
		payout = 2,
		ornaments = 1,
		hat = "TopHat",
		palette = { Palette.DeepRed, Color3.fromRGB(80, 40, 110), Palette.Gold },
	},
	{
		id = "HotCocoaVendor",
		displayName = "Hot Cocoa Vendor",
		blurb = "heals nearby crew",
		weight = 2,
		scale = 1,
		payout = 1,
		ornaments = 1,
		hat = "Earmuffs",
		palette = { Color3.fromRGB(120, 72, 40), Palette.White },
		ability = "Heal",
	},
	{
		id = "LanternGrandma",
		displayName = "Lantern Grandma",
		blurb = "Mimics near her slip up",
		weight = 1,
		scale = 0.9,
		payout = 1,
		ornaments = 1.5,
		hat = "Beanie",
		palette = { Color3.fromRGB(150, 110, 170), Color3.fromRGB(90, 120, 160) },
		ability = "Reveal",
	},
} :: { Archetype }

local TELLS = { "RedEyes", "BackwardsGlance", "FrostBreath", "NoFootprints", "WrongShadow" }
PassengerRescueService.Tells = TELLS

type Passenger = {
	id: number,
	npc: Model,
	root: BasePart,
	archetype: Archetype,
	isMimic: boolean,
	tells: { [string]: boolean },
	health: number,
	state: string, -- "Stranded" | "Aboard" | "Delivered" | "Dead" | "Mutated" | "Gone"
	featureId: string?,
	car: Model?,
	seatIndex: number?,
	prompt: ProximityPrompt?,
	quarantinePrompt: ProximityPrompt?,
	returnCar: Model?,
	returnSeat: number?,
	nextBlink: number,
	nextGlance: number,
	homeCFrame: CFrame,
	destination: number, -- station index this rider wants (0 = any station)
	bonus: number, -- payout multiplier for a far destination
}

type Request = {
	z: number,
	destination: number,
	destinationName: string,
	bonus: number,
	asked: boolean,
	passed: boolean,
}

type Fields = {
	run: RunUtil.Run,
	passengers: { Passenger },
	byModel: { [Model]: Passenger },
	counter: number,
	fullNoticeAt: { [Player]: number },
	unsubscribeNight: (() -> ())?,
	healAccumulator: number,
	requests: { [string]: Request },
	waitNotices: { [number]: boolean },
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
			healAccumulator = 0,
			requests = {},
			waitNotices = {},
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

-- The station `skip` stops past the first one ahead of `z` (the Sanctuary is the last stop).
local function destinationAfter(z: number, skip: number): (number, string)
	local stations = ExpressConfig.SafeZones.Stations
	local ahead = {}
	for index, station in stations do
		if station.Z > z then
			table.insert(ahead, { index = index, name = station.Name })
		end
	end
	table.insert(ahead, { index = #stations + 1, name = ExpressConfig.SafeZones.SanctuaryName })
	local pick = ahead[math.min(1 + skip, #ahead)]
	return pick.index, pick.name
end

function PassengerRescueService._planStops(self: PassengerRescueService)
	local run = self.run
	local world = run.world
	local rng = Random.new(run.seed + 101)
	for _, placement in RouteGenerator.Filter(run.route, "Stop") do
		local side = placement.side
		local x = side * rng:NextNumber(14, 20)
		for attempt = 0, 5 do
			local stopZ = placement.z + attempt * ExpressConfig.Route.SlotShift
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
				local destination, name = destinationAfter(stopZ, 0)
				local bonus = 1
				if rng:NextNumber() < RescueConfig.FarDestinationChance then
					local farther, farName = destinationAfter(stopZ, 1)
					if farther ~= destination then
						destination, name, bonus = farther, farName, RescueConfig.FarDestinationBonus
					end
				end
				local feature = world:AddFeature("PassengerStop", stopZ, side, {
					x = x,
					count = rng:NextInteger(RescueConfig.PerStopMin, RescueConfig.PerStopMax),
					seed = rng:NextInteger(1, 2 ^ 30),
					leg = placement.leg,
				}, fp)
				self.requests[feature.id] = {
					z = stopZ,
					destination = destination,
					destinationName = name,
					bonus = bonus,
					asked = false,
					passed = false,
				}
				break
			end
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

local function pickTells(rng: Random): { [string]: boolean }
	local pool = table.clone(TELLS)
	local tells = {}
	for _ = 1, math.min(Abilities.MimicTellCount, #pool) do
		local index = rng:NextInteger(1, #pool)
		tells[pool[index]] = true
		table.remove(pool, index)
	end
	return tells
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
		"NEED A RIDE?",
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
		{ CanCollide = false }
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
		{ CanCollide = false, Transparency = 1 }
	)
	local request = self.requests[feature.id]
	BuildUtil.Billboard(
		glow,
		if request then `RIDE REQUEST → {request.destinationName}` else "RIDE REQUEST",
		0,
		Palette.Flare,
		700
	)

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
		local passenger = self:_spawnPassenger(archetype, isMimic, feet, feature.id, rng)
		if request then
			passenger.destination = request.destination
			passenger.bonus = request.bonus
			self:_setPrompt(passenger)
		end
		-- Real people trudged here through the snow; a Mimic with the NoFootprints tell simply appeared.
		if not passenger.tells.NoFootprints then
			self:_footprints(model, feet, side, rng)
		end
	end
	return model
end

function PassengerRescueService._footprints(
	_self: PassengerRescueService,
	model: Model,
	feet: CFrame,
	side: number,
	rng: Random
)
	local start = feet.Position
	for step = 1, 6 do
		local offset = Vector3.new(
			side * step * 2.4,
			0,
			(if step % 2 == 0 then 0.5 else -0.5) + rng:NextNumber(-0.2, 0.2)
		)
		local footprint = BuildUtil.Static(
			model,
			"Footprint",
			Vector3.new(0.9, 0.08, 0.45),
			CFrame.new(start + offset + Vector3.new(0, 0.05, 0))
				* CFrame.Angles(0, math.rad(90 + rng:NextNumber(-12, 12)), 0),
			Color3.fromRGB(170, 180, 200),
			Enum.Material.SmoothPlastic,
			{ CanCollide = false, CanQuery = false, CastShadow = false }
		)
		footprint.Transparency = 0.35
	end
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
	local tells: { [string]: boolean } = if isMimic then pickTells(rng) else {}
	local wrongShadow = tells.WrongShadow == true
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
		castShadow = not wrongShadow,
	}, feet)
	npc:SetAttribute("ExpressPassenger", true)
	npc:SetAttribute("Waving", true)
	npc:SetAttribute("Archetype", archetype.id)
	local root = npc.PrimaryPart :: BasePart

	-- Blob shadow: falls toward -X for everyone; with the WrongShadow tell it falls the other way.
	local shadowSide = if wrongShadow then 1 else -1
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

	-- Breath fog lives on the head; `_updateBreath` decides when it shows.
	local head = npc:FindFirstChild("Head")
	if head then
		local breath = Instance.new("ParticleEmitter")
		breath.Name = "Breath"
		breath.Texture = "rbxasset://textures/particles/smoke_main.dds"
		breath.Color = ColorSequence.new(Color3.new(1, 1, 1))
		breath.Transparency = NumberSequence.new(0.55, 1)
		breath.Size = NumberSequence.new(0.25 * archetype.scale, 0.9 * archetype.scale)
		breath.Lifetime = NumberRange.new(0.6, 1)
		breath.Speed = NumberRange.new(1.5, 2.5)
		breath.Rate = 2.5
		breath.EmissionDirection = Enum.NormalId.Front
		breath.Parent = head
	end
	if archetype.ability == "Reveal" then
		local arm = npc:FindFirstChild("Left Arm")
		if arm and arm:IsA("BasePart") then
			local lantern = BuildUtil.Child(
				arm,
				npc,
				"Lantern",
				Vector3.new(0.6, 0.8, 0.6) * archetype.scale,
				CFrame.new(0, -1.3 * archetype.scale, 0),
				Palette.Warm,
				Enum.Material.Neon,
				{ CanCollide = false, CastShadow = false }
			)
			BuildUtil.PointLight(lantern, Palette.Warm, 1.5, 16)
		end
	end
	local title = if archetype.blurb
		then `{archetype.displayName} ({archetype.blurb})`
		else archetype.displayName
	BuildUtil.Billboard(root, title, 3.2 * archetype.scale + 0.6, Palette.White, 60)

	npc.Parent = run.npcFolder
	self.counter += 1
	local passenger: Passenger = {
		id = self.counter,
		npc = npc,
		root = root,
		archetype = archetype,
		isMimic = isMimic,
		tells = tells,
		health = RescueConfig.PassengerMaxHealth,
		state = "Stranded",
		featureId = featureId,
		car = nil,
		seatIndex = nil,
		prompt = nil,
		nextBlink = os.clock() + rng:NextNumber(2, 6),
		nextGlance = os.clock() + rng:NextNumber(3, 8),
		homeCFrame = feet,
		destination = 0,
		bonus = 1,
	}
	table.insert(self.passengers, passenger)
	self.byModel[npc] = passenger
	self:_updateBreath(passenger)
	self:_setPrompt(passenger)
	return passenger
end

-- Humans breathe fog out in the cold and not inside a heated car. A Mimic with FrostBreath gets it backwards.
function PassengerRescueService._updateBreath(_self: PassengerRescueService, passenger: Passenger)
	local head = passenger.npc:FindFirstChild("Head")
	local breath = head and head:FindFirstChild("Breath")
	if breath and breath:IsA("ParticleEmitter") then
		local indoors = passenger.state == "Aboard"
		local fog = not indoors
		if passenger.tells.FrostBreath then
			fog = indoors
		end
		breath.Enabled = fog
	end
end

function PassengerRescueService._refreshQuarantinePrompt(self: PassengerRescueService, passenger: Passenger)
	local cage = QuarantineService.FindCage(self.run)
	local permitted = passenger.state == "Aboard" and passenger.returnCar == nil and cage ~= nil
	local prompt = passenger.quarantinePrompt
	if permitted and not prompt then
		local created = BuildUtil.Prompt(
			passenger.root,
			"Isolate in quarantine",
			passenger.archetype.displayName,
			0.65,
			Enum.KeyCode.Q,
			RescueConfig.PromptDistance
		)
		created.Name = "QuarantinePrompt"
		created.GamepadKeyCode = Enum.KeyCode.ButtonX
		created.UIOffset = Vector2.new(0, -80)
		passenger.quarantinePrompt = created
		prompt = created
		created.Triggered:Connect(function(player)
			self:Quarantine(player, passenger.npc)
		end)
	end
	if prompt then
		prompt.Enabled = permitted
	end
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
	local archetype = passenger.archetype
	local destination = ""
	if passenger.destination > 0 then
		local station = ExpressConfig.SafeZones.Stations[passenger.destination]
		local name = if station then station.Name else ExpressConfig.SafeZones.SanctuaryName
		local reward =
			RunUtil.Payout(self.run, RescueConfig.KidPayoutBucks * archetype.payout * passenger.bonus)
		destination = ` · to {name} (+{reward} JB)`
	end
	active.ObjectText = if archetype.blurb
		then `{archetype.displayName} · {archetype.blurb}{destination}`
		else `{archetype.displayName}{destination}`
	if passenger.state == "Stranded" then
		local seats, onboard = self:GetCapacity()
		active.ActionText = if onboard >= seats
			then RescueConfig.FullText
			else `Give a Ride (fare {self:FareFor(passenger)} Ornaments)`
		active.HoldDuration = 0.4
		active.KeyboardKeyCode = Enum.KeyCode.E
		active.Enabled = true
	elseif passenger.state == "Aboard" and not passenger.returnCar then
		active.ActionText = "Kick Off Train"
		active.HoldDuration = 1
		active.KeyboardKeyCode = Enum.KeyCode.X
		active.GamepadKeyCode = Enum.KeyCode.ButtonY
		active.Enabled = true
	else
		active.Enabled = false
	end
	self:_refreshQuarantinePrompt(passenger)
end

-- Ornaments a rider costs to take aboard (RescueConfig.FareOrnaments x the archetype's Ornament multiplier).
function PassengerRescueService.FareFor(_self: PassengerRescueService, passenger: Passenger): number
	return math.max(1, math.floor(RescueConfig.FareOrnaments * (passenger.archetype.ornaments or 1) + 0.5))
end

function PassengerRescueService._refreshPrompts(self: PassengerRescueService)
	for _, passenger in self.passengers do
		if passenger.state == "Stranded" or passenger.state == "Aboard" then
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
		local occupiedCar = passenger.returnCar or passenger.car
		local occupiedSeat = passenger.returnSeat or passenger.seatIndex
		if passenger.state == "Aboard" and occupiedCar and occupiedSeat then
			local car = occupiedCar
			taken[car] = taken[car] or {}
			taken[car][occupiedSeat] = true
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
	local rescuerState = run.players[player]
	if rescuerState then
		rescuerState.rescues += 1
	end
	-- The fare: Ornaments first, any shortfall in Jingle Bucks.
	local fare = self:FareFor(passenger)
	local fromOrnaments = math.min(fare, run.ornaments)
	if fromOrnaments > 0 then
		RunUtil.AddOrnaments(run, -fromOrnaments)
	end
	local shortfall = fare - fromOrnaments
	local fromBucks = math.min(run.jingleBucks, shortfall * RescueConfig.FareBucksPerOrnament)
	if fromBucks > 0 then
		RunUtil.SpendBucks(run, fromBucks)
	end
	local paid = if fromBucks > 0
		then `fare {fromOrnaments} Ornaments + {fromBucks} JB`
		else `fare {fromOrnaments} Ornaments`
	local seats, onboard = self:GetCapacity()
	RunUtil.Toast(
		run,
		`{player.DisplayName} gave a {passenger.archetype.displayName} a ride ({paid}; {onboard}/{seats} seats)`,
		"Good"
	)
	local lines = NpcDialogue.Passengers[passenger.archetype.id]
	local line = NpcSpeech.Pick(if lines then lines.Board else nil, run.rng)
	if line and not passenger.isMimic then
		NpcSpeech.Say(passenger.npc, line)
	end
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
	self:_updateBreath(passenger)
	self:_setPrompt(passenger)
	self:_applyAboardEffects()
end

function PassengerRescueService._unseat(self: PassengerRescueService, passenger: Passenger)
	if passenger.returnCar and passenger.car then
		QuarantineService.Lock(passenger.car, false)
	end
	passenger.returnCar = nil
	passenger.returnSeat = nil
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

function PassengerRescueService.Quarantine(self: PassengerRescueService, player: Player, npc: Model): boolean
	local run = self.run
	local passenger = self.byModel[npc]
	if
		run.ended
		or not passenger
		or passenger.state ~= "Aboard"
		or passenger.returnCar
		or not passenger.car
		or not passenger.seatIndex
		or not RunUtil.IsUp(run, player)
		or not playerNear(player, passenger.root.Position, RescueConfig.PromptDistance)
	then
		return false
	end
	if run.dayNight and run.dayNight:IsNight() then
		RunUtil.ToastTo(player, "Run the quarantine test before nightfall.", "Warning")
		return false
	end
	local cage, seat = QuarantineService.FindCage(run)
	if not cage or not seat then
		RunUtil.ToastTo(player, "An intact, empty quarantine cage is required.", "Warning")
		return false
	end
	passenger.returnCar = passenger.car
	passenger.returnSeat = passenger.seatIndex
	QuarantineService.Lock(cage, true)
	self:_seat(passenger, cage, 0, seat)
	self:_refreshPrompts()
	RunUtil.Toast(run, "Passenger isolated. The cage stays locked until nightfall.", "Warning")
	return true
end

function PassengerRescueService._clearQuarantine(self: PassengerRescueService, passenger: Passenger)
	local cage, returnCar, returnSeat = passenger.car, passenger.returnCar, passenger.returnSeat
	if not cage or not returnCar or returnSeat == nil then
		return
	end
	if passenger.isMimic then
		local position = passenger.root.Position
		self:_unseat(passenger)
		passenger.state = "Mutated"
		self.byModel[passenger.npc] = nil
		passenger.npc:Destroy()
		RunUtil.Fx(self.run, { kind = "Mutate", position = position })
		QuarantineService.ContainMimic(self.run, cage, position)
		return
	end
	local root = returnCar.PrimaryPart
	local seat = root and root:FindFirstChild(`PassengerSeat{returnSeat}`)
	self:_unseat(passenger)
	if seat and seat:IsA("Attachment") then
		self:_seat(passenger, returnCar, returnSeat, seat)
	end
	RunUtil.Toast(self.run, "Quarantine test clear. The passenger has been released.", "Good")
end

function PassengerRescueService.Kick(self: PassengerRescueService, player: Player, npc: Model): boolean
	local run = self.run
	local passenger = self.byModel[npc]
	if
		not passenger
		or passenger.state ~= "Aboard"
		or passenger.returnCar
		or not RunUtil.IsUp(run, player)
	then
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
		self:_updateBreath(passenger)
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
	run.folder:SetAttribute("MimicWarning", true)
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
				self:_damagePassenger(other, RescueConfig.MimicMutateDamage * run.diff.EnemyDamage)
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
		if passenger.state == "Aboard" and passenger.car == car and not passenger.returnCar then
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
	stationName: string,
	stationIndex: number?
)
	local run = self.run
	local delivered, bucks, ornaments, caught, staying = 0, 0, 0, 0, 0
	for _, passenger in self.passengers do
		if passenger.returnCar and stationIndex == #ExpressConfig.SafeZones.Stations + 1 then
			self:_clearQuarantine(passenger)
		end
		if passenger.state == "Aboard" and not passenger.returnCar then
			if
				not passenger.isMimic
				and stationIndex
				and passenger.destination > 0
				and passenger.destination > stationIndex
			then
				staying += 1
			elseif passenger.isMimic then
				caught += 1
				self:_unseat(passenger)
				passenger.state = "Gone"
				self.byModel[passenger.npc] = nil
				RunUtil.Fx(run, { kind = "Mutate", position = passenger.root.Position })
				passenger.npc:Destroy()
			else
				delivered += 1
				local archetype = passenger.archetype
				bucks += RunUtil.Payout(run, RescueConfig.KidPayoutBucks * archetype.payout * passenger.bonus)
				ornaments += RunUtil.Payout(run, RescueConfig.KidPayoutOrnaments * archetype.ornaments)
				self:_unseat(passenger)
				passenger.state = "Delivered"
				self.byModel[passenger.npc] = nil
				local farewell = NpcDialogue.Passengers[archetype.id]
				local goodbye = NpcSpeech.Pick(if farewell then farewell.Deliver else nil, run.rng)
				if goodbye then
					NpcSpeech.Say(passenger.npc, goodbye, 5)
				end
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
	if staying > 0 and stationIndex and not self.waitNotices[stationIndex] then
		self.waitNotices[stationIndex] = true
		RunUtil.Toast(
			run,
			`{staying} rider(s) are staying aboard for a station further down the line.`,
			"Info"
		)
	end
	if delivered > 0 or caught > 0 then
		self:_applyAboardEffects()
		self:_refreshPrompts()
	end
end

-- Announces ride requests as the train approaches, and notes the ones the crew rolled past.
function PassengerRescueService._stepRequests(self: PassengerRescueService)
	local run = self.run
	local front = run.train:FrontZ()
	local rear = run.train:RearZ()
	for featureId, request in self.requests do
		if request.passed then
			continue
		end
		local waiting: Passenger? = nil
		local count = 0
		for _, passenger in self.passengers do
			if passenger.featureId == featureId and passenger.state == "Stranded" then
				waiting = waiting or passenger
				count += 1
			end
		end
		if not request.asked and front >= request.z - RescueConfig.RequestDistance and front < request.z then
			request.asked = true
			if waiting then
				local who = if count > 1 then `{count} travelers` else `A {waiting.archetype.displayName}`
				RunUtil.Toast(
					run,
					`{who} by the tracks asked for a ride to {request.destinationName}. Stop to let them on, or roll past.`,
					"Tip"
				)
				RunUtil.Fx(run, { kind = "RideRequest", position = waiting.root.Position })
			end
		elseif rear > request.z + 60 then
			request.passed = true
			if request.asked and waiting then
				RunUtil.Toast(
					run,
					"You rolled past the ride request. They wave you off into the snow.",
					"Info"
				)
			end
		end
	end
end

function PassengerRescueService._onNightfall(self: PassengerRescueService)
	local mutated = 0
	for _, passenger in table.clone(self.passengers) do
		if passenger.returnCar then
			self:_clearQuarantine(passenger)
			mutated += 1
		elseif passenger.state == "Aboard" and passenger.isMimic then
			mutated += 1
			self:_mutate(passenger, "Something aboard is MUTATING! A Mimic was hiding among the passengers!")
		end
	end
	if mutated > 0 then
		self:_refreshPrompts()
	end
end

-- Recomputes aboard abilities. Engineers stack a speed bonus; Mimics posing as engineers grant nothing.
function PassengerRescueService._applyAboardEffects(self: PassengerRescueService)
	local engineers = 0
	for _, passenger in self.passengers do
		if
			passenger.state == "Aboard"
			and not passenger.isMimic
			and passenger.archetype.ability == "SpeedBoost"
		then
			engineers += 1
		end
	end
	local bonus = math.min(Abilities.MaxSpeedBonus, engineers * Abilities.EngineerSpeedBonus)
	self.run.speedMultiplier = 1 + bonus
	self.run.folder:SetAttribute("PassengerSpeedBonus", if bonus > 0 then bonus else nil)
end

-- Lantern Keepers (class perk) make any Mimic near them slip up, aboard or by the tracks.
function PassengerRescueService._lanternNear(self: PassengerRescueService, position: Vector3): boolean
	for player, state in self.run.players do
		local sense = state.perks.MimicSense
		if sense > 0 and RunUtil.IsUp(self.run, player) and playerNear(player, position, sense) then
			return true
		end
	end
	return false
end

function PassengerRescueService._hasGrandmaInCar(self: PassengerRescueService, car: Model?): boolean
	if not car then
		return false
	end
	for _, passenger in self.passengers do
		if
			passenger.state == "Aboard"
			and passenger.car == car
			and passenger.archetype.ability == "Reveal"
			and not passenger.isMimic
		then
			return true
		end
	end
	return false
end

function PassengerRescueService._showTells(self: PassengerRescueService, passenger: Passenger, now: number)
	local run = self.run
	local npc = passenger.npc
	local revealed = (passenger.state == "Aboard" and self:_hasGrandmaInCar(passenger.car))
		or self:_lanternNear(passenger.root.Position)
	-- Under Lantern Grandma's watch every tell fires — even ones this Mimic would normally hide.
	if (passenger.tells.RedEyes or revealed) and now >= passenger.nextBlink then
		passenger.nextBlink = now
			+ (
				if revealed
					then run.rng:NextNumber(
						Abilities.GrandmaBlinkInterval[1],
						Abilities.GrandmaBlinkInterval[2]
					)
					else run.rng:NextNumber(3.5, 7.5)
			)
		NpcBuilder.SetEyes(npc, Palette.Flare, true)
		task.delay(0.22, function()
			if npc.Parent then
				NpcBuilder.SetEyes(npc, Palette.Black, false)
			end
		end)
	end
	if (passenger.tells.BackwardsGlance or revealed) and now >= passenger.nextGlance then
		passenger.nextGlance = now
			+ (if revealed then run.rng:NextNumber(2, 4) else run.rng:NextNumber(5, 10))
		local torso = npc:FindFirstChild("Torso")
		local neck = torso and torso:FindFirstChild("Neck")
		if neck and neck:IsA("Motor6D") then
			local original = neck.C0
			neck.C0 = original * NpcBuilder.HeadYaw(math.pi)
			task.delay(0.6, function()
				if neck.Parent then
					neck.C0 = original
				end
			end)
		end
	end
end

function PassengerRescueService.RevealMimics(self: PassengerRescueService, position: Vector3, radius: number)
	for _, passenger in self.passengers do
		if
			passenger.isMimic
			and (passenger.state == "Aboard" or passenger.state == "Stranded")
			and (passenger.root.Position - position).Magnitude <= radius
		then
			local npc = passenger.npc
			NpcBuilder.SetEyes(npc, Palette.Flare, true)
			task.delay(1.3, function()
				if npc.Parent then
					NpcBuilder.SetEyes(npc, Palette.Black, false)
				end
			end)
		end
	end
end

function PassengerRescueService._despawnStop(self: PassengerRescueService, featureId: string)
	for _, passenger in self.passengers do
		if passenger.featureId == featureId and passenger.state == "Stranded" then
			passenger.state = "Gone"
			self.byModel[passenger.npc] = nil
			passenger.npc:Destroy()
		end
	end
end

function PassengerRescueService.Step(self: PassengerRescueService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	local now = os.clock()
	local isNight = run.dayNight ~= nil and run.dayNight:IsNight()
	self:_stepRequests()
	local alive = {}
	self.healAccumulator += dt
	local healTick = self.healAccumulator >= 1
	if healTick then
		self.healAccumulator = 0
	end
	for _, passenger in self.passengers do
		local state = passenger.state
		if state == "Stranded" or state == "Aboard" then
			table.insert(alive, passenger)
			if passenger.isMimic then
				self:_showTells(passenger, now)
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
			-- Hot Cocoa Vendor: a warm cup for anyone close by while she rides the train.
			if
				healTick
				and state == "Aboard"
				and not passenger.isMimic
				and passenger.archetype.ability == "Heal"
			then
				for player in run.players do
					if playerNear(player, passenger.root.Position, Abilities.CocoaRadius) then
						CrewService.Heal(run, player, Abilities.CocoaHealPerSecond)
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
	self.run.speedMultiplier = 1
end

return PassengerRescueService
