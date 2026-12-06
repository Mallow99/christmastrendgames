--!strict
-- Dead Rails finale holdout at the North Pole / Frozen Drawbridge:
-- Players crank the bridge lever to start a timed multi-wave siege while the Frozen Drawbridge slowly
-- lowers onto the tracks. Leaving the gate area pauses lowering; surviving drops mid-siege supplies and
-- lowers the bridge flat for the final dash across.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)

export type SiegeOptions = {
	duration: number?,
	waveInterval: number?,
	holdRadius: number?,
	onOpened: (() -> ())?,
}

type Fields = {
	run: RunUtil.Run,
	gateZ: number,
	gatePos: Vector3,
	duration: number,
	waveInterval: number,
	holdRadius: number,
	onOpened: (() -> ())?,
	model: Model,
	deck: BasePart,
	beacons: { BasePart },
	crankPrompt: ProximityPrompt,
	active: boolean,
	opened: boolean,
	paused: boolean,
	elapsed: number,
	waveClock: number,
	wave: number,
	supplyDropped: boolean,
}

local FinalSiegeService = {}
FinalSiegeService.__index = FinalSiegeService

export type FinalSiegeService = typeof(setmetatable({} :: Fields, FinalSiegeService))

local BRIDGE_LEN = 36
local CLOSED_PITCH_DEG = 82
local DRAWBRIDGE_BLOCKER = "FrozenDrawbridge"
local HOLD_SECONDS = 4 * 60

local function deckCFrame(laneX: number, gateZ: number, groundY: number, progress: number): CFrame
	local angle = math.rad(CLOSED_PITCH_DEG * (1 - math.clamp(progress, 0, 1)))
	local pivot = CFrame.new(laneX, groundY + 0.25, gateZ - BRIDGE_LEN * 0.5) * CFrame.Angles(angle, 0, 0)
	return pivot * CFrame.new(0, 0, BRIDGE_LEN * 0.5)
end

function FinalSiegeService.new(run: RunUtil.Run, gateZ: number, opts: SiegeOptions?): FinalSiegeService
	local cfg: SiegeOptions = opts or {}
	local laneX = run.laneX
	local groundY = ExpressConfig.Track.GroundY
	local duration = cfg.duration or HOLD_SECONDS

	local model = Instance.new("Model")
	model.Name = "FrozenDrawbridge"
	model:SetAttribute("Placeholder", true)

	local deck = BuildUtil.Part({
		Name = "BridgeDeck",
		Size = Vector3.new(18, 1.5, BRIDGE_LEN),
		CFrame = deckCFrame(laneX, gateZ, groundY, 0),
		Color = BuildUtil.Palette.Timber,
		Material = Enum.Material.WoodPlanks,
		Anchored = true,
		CanCollide = true,
		Parent = model,
	})

	local beacons: { BasePart } = {}
	for _, side in { -1, 1 } do
		BuildUtil.Part({
			Name = "BridgePylon",
			Size = Vector3.new(3.2, 22, 3.2),
			CFrame = CFrame.new(laneX + side * 11, groundY + 11, gateZ),
			Color = BuildUtil.Palette.Slate,
			Material = Enum.Material.Cobblestone,
			Anchored = true,
			CanCollide = true,
			Parent = model,
		})
		local beacon = BuildUtil.Part({
			Name = if side < 0 then "LeftBeacon" else "RightBeacon",
			Size = Vector3.new(2, 2, 2),
			CFrame = CFrame.new(laneX + side * 11, groundY + 23, gateZ),
			Color = BuildUtil.Palette.Red,
			Material = Enum.Material.Neon,
			Anchored = true,
			CanCollide = false,
			Parent = model,
		})
		table.insert(beacons, beacon)
	end

	local crankPos = Vector3.new(laneX + 13, groundY + 2.5, gateZ - 14)
	local crank = BuildUtil.Part({
		Name = "GateCrank",
		Size = Vector3.new(2.4, 5, 2.4),
		CFrame = CFrame.new(crankPos),
		Color = BuildUtil.Palette.Gold,
		Material = Enum.Material.Metal,
		Anchored = true,
		CanCollide = true,
		Parent = model,
	})
	BuildUtil.Billboard(crank, "FROZEN DRAWBRIDGE\nLower Gate", 4, BuildUtil.Palette.Gold, 120)
	local crankPrompt =
		BuildUtil.Prompt(crank, "Lower Frozen Drawbridge", "Drawbridge Crank", 1.2, Enum.KeyCode.E, 14)
	crankPrompt.Name = "CrankPrompt"

	model.Parent = run.folder

	local self = setmetatable(
		{
			run = run,
			gateZ = gateZ,
			gatePos = Vector3.new(laneX, groundY, gateZ),
			duration = duration,
			waveInterval = cfg.waveInterval or 22,
			holdRadius = cfg.holdRadius or 90,
			onOpened = cfg.onOpened,
			model = model,
			deck = deck,
			beacons = beacons,
			crankPrompt = crankPrompt,
			active = false,
			opened = false,
			paused = false,
			elapsed = 0,
			waveClock = 0,
			wave = 0,
			supplyDropped = false,
		} :: Fields,
		FinalSiegeService
	)

	crankPrompt.Triggered:Connect(function(player)
		if RunUtil.IsUp(self.run, player) then
			self:StartSiege(player)
		end
	end)

	run.train:SetBlocker(DRAWBRIDGE_BLOCKER, gateZ - BRIDGE_LEN * 0.5)
	self:_publish()
	return self
end

function FinalSiegeService._publish(self: FinalSiegeService)
	local folder = self.run.folder
	folder:SetAttribute("SiegeActive", self.active)
	folder:SetAttribute("SiegeOpened", self.opened)
	folder:SetAttribute("SiegePaused", self.paused)
	folder:SetAttribute("SiegeProgress", self:GetProgress())
	folder:SetAttribute("SiegeRemaining", math.max(0, math.ceil(self.duration - self.elapsed)))
	folder:SetAttribute("SiegeWave", self.wave)
end

function FinalSiegeService.IsOpened(self: FinalSiegeService): boolean
	return self.opened
end

function FinalSiegeService.GetProgress(self: FinalSiegeService): number
	if self.opened then
		return 1
	end
	if self.duration <= 0 then
		return 1
	end
	return math.clamp(self.elapsed / self.duration, 0, 1)
end

function FinalSiegeService._spawnWave(self: FinalSiegeService)
	local run = self.run
	self.wave += 1
	if not run.enemies then
		return
	end
	local roster = { "ElfZombie", "FrostWalker", "Nutcracker" }
	local count = math.min(6, 2 + self.wave)
	for index = 1, count do
		local side = if index % 2 == 0 then 1 else -1
		local zOff = -28 + index * 10
		local xPos = run.laneX + side * (28 + (index % 3) * 8)
		local kind = roster[(index - 1) % #roster + 1]
		run.enemies:Spawn(
			kind,
			CFrame.new(xPos, ExpressConfig.Track.GroundY, self.gateZ + zOff),
			{ forced = true }
		)
	end
	RunUtil.Fx(run, { kind = "Horn", position = self.gatePos })
	RunUtil.Fx(run, { kind = "SiegeAlarm", position = self.gatePos })
end

function FinalSiegeService._crewHolding(self: FinalSiegeService): boolean
	local run = self.run
	if next(run.players) == nil then
		return false
	end
	for player in run.players do
		local root = RunUtil.GetRoot(player)
		if
			root
			and RunUtil.IsUp(run, player)
			and (root.Position - self.gatePos).Magnitude <= self.holdRadius
		then
			return true
		end
	end
	return false
end

function FinalSiegeService.StartSiege(self: FinalSiegeService, _player: Player?): boolean
	if self.active or self.opened or self.run.ended then
		return false
	end
	self.active = true
	self.paused = false
	self.crankPrompt.Enabled = false
	self:_spawnWave()
	self:_publish()
	RunUtil.Toast(self.run, "DRAWBRIDGE CRANKED! Hold the gate while the Frozen Drawbridge lowers!", "Danger")
	return true
end

function FinalSiegeService._complete(self: FinalSiegeService)
	if self.opened then
		return
	end
	self.active = false
	self.paused = false
	self.opened = true
	self.elapsed = self.duration
	self.run.train:SetBlocker(DRAWBRIDGE_BLOCKER, nil)
	self.deck.CFrame = deckCFrame(self.run.laneX, self.gateZ, ExpressConfig.Track.GroundY, 1)
	for _, beacon in self.beacons do
		beacon.Color = BuildUtil.Palette.Green
	end
	self:_publish()
	RunUtil.Fx(self.run, { kind = "CarCoupled", position = self.gatePos })
	RunUtil.Toast(self.run, "THE FROZEN DRAWBRIDGE IS DOWN! Full steam across to victory!", "Good")
	if self.onOpened then
		self.onOpened()
	end
end

function FinalSiegeService.Step(self: FinalSiegeService, dt: number)
	local run = self.run
	if run.ended or not self.active or self.opened then
		return
	end
	if not self:_crewHolding() then
		if not self.paused then
			self.paused = true
			self:_publish()
			RunUtil.Toast(run, "Drawbridge lowering paused — hold near the gate!", "Warning")
		end
		return
	end
	self.paused = false
	self.elapsed = math.min(self.duration, self.elapsed + dt)
	local progress = self:GetProgress()
	self.deck.CFrame = deckCFrame(run.laneX, self.gateZ, ExpressConfig.Track.GroundY, progress)

	if not self.supplyDropped and progress >= 0.5 then
		self.supplyDropped = true
		local dropBase = Vector3.new(run.laneX + 10, ExpressConfig.Track.GroundY + 1.5, self.gateZ - 14)
		for index, itemId in { "Coal", "AmmoBox", "Medkit" } do
			ItemFactory.Spawn(run, itemId, CFrame.new(dropBase + Vector3.new(0, 0, (index - 2) * 3)))
		end
		RunUtil.Toast(run, "Supply sled dropped Coal, Ammo & Medkit by the crank!", "Good")
	end

	self.waveClock += dt
	if self.waveClock >= self.waveInterval and progress < 1 then
		self.waveClock = 0
		self:_spawnWave()
	end

	if progress >= 1 then
		self:_complete()
	else
		self:_publish()
	end
end

function FinalSiegeService.Destroy(self: FinalSiegeService)
	if self.model.Parent then
		self.run.train:SetBlocker(DRAWBRIDGE_BLOCKER, nil)
		self.model:Destroy()
	end
	table.clear(self.beacons)
end

return FinalSiegeService
