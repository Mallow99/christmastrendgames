--!strict
-- Random mid-run events for one run:
--   * Blizzard Whiteout: visibility collapses (clients read `Visibility`) and the furnace burns 50% faster.
--   * Frozen Track Blockade: ice blocks and fallen logs across the rails stop the train until the crew climbs out
--     and shovels them clear (Present Bombs work too) while Naughty Elves (ElfZombie) ambush them.
--   * Sleigh Crash Site: a rare high-risk POI with guaranteed Golden Gifts and a heavy guard.
-- Blockades and crash sites stand where the route plan rolled them; the whiteout roll scales with the biome.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)
local PoiFactory = require(script.Parent.PoiFactory)
local RouteGenerator = require(script.Parent.RouteGenerator)

local Palette = BuildUtil.Palette
local HazardConfig = ExpressConfig.Hazards

local TrackHazardService = {}
TrackHazardService.__index = TrackHazardService

type Blockade = {
	id: string,
	z: number,
	pieces: { BasePart },
	triggered: boolean,
	cleared: boolean,
}

type Fields = {
	run: RunUtil.Run,
	rng: Random,
	checkClock: number,
	whiteoutUntil: number,
	whiteoutCooldownUntil: number,
	blockades: { [string]: Blockade },
}

export type TrackHazardService = typeof(setmetatable({} :: Fields, TrackHazardService))

local function buildSleighCrash(origin: CFrame, rng: Random): PoiFactory.PoiLayout
	local model = BuildUtil.Model("SleighCrashSite")
	local function piece(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		options: { [string]: any }?
	)
		return BuildUtil.Static(model, name, size, origin * offset, color, material, options)
	end
	-- The wrecked sleigh, nose-down in a crater of churned snow.
	local tilt = CFrame.Angles(math.rad(-18), math.rad(25), math.rad(12))
	piece(
		"SleighBody",
		Vector3.new(8, 4, 14),
		CFrame.new(0, 2.2, 0) * tilt,
		Palette.Red,
		Enum.Material.SmoothPlastic
	)
	piece(
		"SleighSeat",
		Vector3.new(7, 2.5, 4),
		CFrame.new(0, 4.6, 3) * tilt,
		Palette.DeepRed,
		Enum.Material.Fabric
	)
	for _, side in { -1, 1 } do
		piece(
			"Runner",
			Vector3.new(0.6, 0.6, 18),
			CFrame.new(side * 4, 0.4, 0) * tilt,
			Palette.Gold,
			Enum.Material.Metal
		)
	end
	piece(
		"GiftSack",
		Vector3.new(5, 5, 5),
		CFrame.new(-5, 2.2, -6),
		Color3.fromRGB(120, 80, 50),
		Enum.Material.Fabric,
		{
			Shape = Enum.PartType.Ball,
		}
	)
	for _ = 1, 6 do
		piece(
			"Debris",
			Vector3.new(rng:NextNumber(1, 3), 0.4, rng:NextNumber(2, 5)),
			CFrame.new(rng:NextNumber(-14, 14), 0.3, rng:NextNumber(-14, 14))
				* CFrame.Angles(0, rng:NextNumber(0, 6), 0),
			Palette.DarkWood,
			Enum.Material.WoodPlanks,
			{ CanCollide = false }
		)
	end
	local flare = piece(
		"DistressFlare",
		Vector3.new(0.5, 2, 0.5),
		CFrame.new(6, 1, -8),
		Palette.Gold,
		Enum.Material.Neon,
		{
			CanCollide = false,
		}
	)
	BuildUtil.PointLight(flare, Palette.Gold, 4, 40)
	local sparkles = Instance.new("Sparkles")
	sparkles.SparkleColor = Palette.Gold
	sparkles.Parent = flare
	return {
		model = model,
		lootPoints = {
			origin * CFrame.new(-3, 1.5, -10),
			origin * CFrame.new(4, 1.5, 9),
			origin * CFrame.new(-8, 1.5, 4),
			origin * CFrame.new(9, 1.5, -2),
		},
		guardPoints = {
			origin * CFrame.new(-16, 3, 0),
			origin * CFrame.new(16, 3, 0),
			origin * CFrame.new(0, 3, 16),
			origin * CFrame.new(0, 3, -16),
			origin * CFrame.new(12, 3, 12),
			origin * CFrame.new(-12, 3, -12),
		},
		guards = { "Nutcracker", "FrostWalker", "Nutcracker", "FrostWalker", "ElfZombie", "ElfZombie" },
	}
end

PoiFactory.RegisterBuilder("SleighCrashSite", buildSleighCrash)

local function nearStationOrGate(z: number): boolean
	for _, station in ExpressConfig.SafeZones.Stations do
		if math.abs(station.Z - z) < HazardConfig.KeepClearOfStations then
			return true
		end
	end
	for _, boss in ExpressConfig.Bosses do
		if math.abs(boss.GateZ - z) < HazardConfig.KeepClearOfStations then
			return true
		end
	end
	return z > ExpressConfig.Track.FinishZ - 900
end

function TrackHazardService.new(run: RunUtil.Run): TrackHazardService
	local self = setmetatable(
		{
			run = run,
			rng = Random.new(run.seed + 911),
			checkClock = 0,
			whiteoutUntil = 0,
			whiteoutCooldownUntil = 0,
			blockades = {},
		} :: Fields,
		TrackHazardService
	)
	self:_planBlockades()
	self:_planSleighCrashes()
	run.world:RegisterHandler("Blockade", {
		Spawn = function(feature): Instance?
			return self:_spawnBlockade(feature)
		end,
	})
	return self
end

function TrackHazardService._planBlockades(self: TrackHazardService)
	local world = self.run.world
	for _, placement in RouteGenerator.Filter(self.run.route, "Blockade") do
		for attempt = 0, 5 do
			local z = placement.z + attempt * ExpressConfig.Route.SlotShift
			if not nearStationOrGate(z) and world:IsAreaFree(-12, 12, z - 20, z + 20, 30) then
				world:AddFeature(
					"Blockade",
					z,
					0,
					{ leg = placement.leg },
					{ xMin = -12, xMax = 12, zMin = z - 20, zMax = z + 20 }
				)
				break
			end
		end
	end
end

function TrackHazardService._planSleighCrashes(self: TrackHazardService)
	local world = self.run.world
	local size = PoiFactory.Footprints.SleighCrashSite
	for _, placement in RouteGenerator.Filter(self.run.route, "Crash") do
		local side = placement.side
		local x = side * self.rng:NextNumber(70, 120)
		local gifts = {}
		for _ = 1, self.rng:NextInteger(HazardConfig.SleighGoldenGifts[1], HazardConfig.SleighGoldenGifts[2]) do
			table.insert(gifts, "GoldenGift")
		end
		for attempt = 0, 5 do
			local z = placement.z + attempt * ExpressConfig.Route.SlotShift
			local fp =
				{ xMin = x - size.X / 2, xMax = x + size.X / 2, zMin = z - size.Y / 2, zMax = z + size.Y / 2 }
			if not nearStationOrGate(z) and world:IsAreaFree(fp.xMin, fp.xMax, fp.zMin, fp.zMax, 40) then
				world:AddFeature(
					"Poi",
					z,
					side,
					{ kind = "SleighCrashSite", offsetX = x, guaranteed = gifts, leg = placement.leg },
					fp
				)
				break
			end
		end
	end
end

function TrackHazardService._spawnBlockade(self: TrackHazardService, feature: any): Instance
	local run = self.run
	local z = feature.z
	local model = BuildUtil.Model("FrozenTrackBlockade", run.world:GetFeatureFolder())
	local pieces = {}
	local laneX = run.laneX
	for index, x in { -3.5, 0, 3.5 } do
		local block = BuildUtil.Static(
			model,
			"IceBlock",
			Vector3.new(3.4, 3.6 + (index % 2), 3),
			CFrame.new(laneX + x, 1.8, z + 1.5) * CFrame.Angles(0, math.rad(index * 7), 0),
			Palette.Ice,
			Enum.Material.Ice
		)
		table.insert(pieces, block)
	end
	for index = 1, 2 do
		local log = BuildUtil.Static(
			model,
			"FallenLog",
			Vector3.new(12, 1.6, 1.6),
			CFrame.new(laneX, 0.8 + index * 1.2, z + 3.5 + index * 1.4)
				* CFrame.Angles(0, math.rad(index * 9 - 6), 0),
			Palette.DarkWood,
			Enum.Material.Wood,
			{ Shape = Enum.PartType.Cylinder }
		)
		table.insert(pieces, log)
	end
	for _, piece in pieces do
		piece:SetAttribute("BlockadeHealth", HazardConfig.BlockadePieceHealth)
	end
	local sign = BuildUtil.Static(
		model,
		"Warning",
		Vector3.new(0.3, 2.5, 6),
		CFrame.new(laneX - 9, 4.2, z - 4),
		Palette.Gold,
		Enum.Material.Wood
	)
	for _, dz in { -2.4, 2.4 } do
		BuildUtil.Static(
			model,
			"WarningPost",
			Vector3.new(0.35, 4.2, 0.35),
			CFrame.new(laneX - 9, 2.1, z - 4 + dz),
			Palette.DarkWood,
			Enum.Material.Wood
		)
	end
	BuildUtil.Sign(sign, "TRACK BLOCKED — SHOVEL IT CLEAR", Enum.NormalId.Left, Palette.Black)
	local blockade: Blockade = { id = feature.id, z = z, pieces = pieces, triggered = false, cleared = false }
	self.blockades[feature.id] = blockade
	run.train:SetBlocker(`Blockade_{feature.id}`, z)
	return model
end

-- Called by the Snow Shovel (CombatService melee, nearest piece only) and by explosions (every piece in range).
function TrackHazardService.DamageBlockades(
	self: TrackHazardService,
	position: Vector3,
	reach: number,
	amount: number,
	player: Player?,
	nearestOnly: boolean?
): boolean
	local targets: { { blockade: Blockade, piece: BasePart, distance: number } } = {}
	for _, blockade in self.blockades do
		if not blockade.cleared then
			for _, piece in blockade.pieces do
				local distance = (piece.Position - position).Magnitude - piece.Size.Magnitude / 2
				if piece.Parent and distance <= reach then
					table.insert(targets, { blockade = blockade, piece = piece, distance = distance })
				end
			end
		end
	end
	if #targets == 0 then
		return false
	end
	if nearestOnly then
		table.sort(targets, function(a, b)
			return a.distance < b.distance
		end)
		targets = { targets[1] }
	end
	for _, target in targets do
		local piece = target.piece
		local blockade = target.blockade
		local health = ((piece:GetAttribute("BlockadeHealth") :: number?) or 0) - amount
		piece:SetAttribute("BlockadeHealth", health)
		if health <= 0 then
			RunUtil.Fx(self.run, { kind = "Poof", position = piece.Position })
			piece:Destroy()
			local index = table.find(blockade.pieces, piece)
			if index then
				table.remove(blockade.pieces, index)
			end
		else
			piece.Transparency = math.min(0.6, 0.6 * (1 - health / HazardConfig.BlockadePieceHealth))
		end
		if #blockade.pieces == 0 and not blockade.cleared then
			blockade.cleared = true
			self.run.train:SetBlocker(`Blockade_{blockade.id}`, nil)
			local by = if player then ` {player.DisplayName} cleared the last of it.` else ""
			RunUtil.Toast(self.run, `The track is clear! All aboard!{by}`, "Good")
		end
	end
	return true
end

function TrackHazardService.OnShovel(self: TrackHazardService, player: Player, position: Vector3)
	local state = self.run.players[player]
	local damage = ExpressConfig.Weapons.SnowShovel.Damage * (if state then state.perks.MeleeDamage else 1)
	self:DamageBlockades(position, HazardConfig.ShovelReach, damage, player, true)
end

function TrackHazardService.OnExplosion(self: TrackHazardService, position: Vector3, radius: number)
	self:DamageBlockades(position, radius, HazardConfig.BlockadePieceHealth * 2, nil, false)
end

function TrackHazardService.IsWhiteout(self: TrackHazardService): boolean
	return os.clock() < self.whiteoutUntil
end

function TrackHazardService.StartWhiteout(self: TrackHazardService, duration: number?)
	local run = self.run
	local seconds = duration
		or self.rng:NextNumber(HazardConfig.WhiteoutDuration[1], HazardConfig.WhiteoutDuration[2])
	self.whiteoutUntil = os.clock() + seconds
	self.whiteoutCooldownUntil = self.whiteoutUntil + HazardConfig.WhiteoutCooldown
	run.fuelBurnMultiplier = HazardConfig.WhiteoutFuelMultiplier
	run.visibility = HazardConfig.WhiteoutVisibility
	run.folder:SetAttribute("Visibility", run.visibility)
	run.folder:SetAttribute("Weather", "Whiteout")
	RunUtil.Toast(
		run,
		"BLIZZARD WHITEOUT! You can barely see — and the furnace is burning fuel fast!",
		"Danger"
	)
end

function TrackHazardService._endWhiteout(self: TrackHazardService)
	local run = self.run
	self.whiteoutUntil = 0
	run.fuelBurnMultiplier = 1
	run.visibility = 1
	run.folder:SetAttribute("Visibility", 1)
	run.folder:SetAttribute("Weather", nil)
	RunUtil.Toast(run, "The whiteout passes. Visibility is returning.", "Good")
end

function TrackHazardService.Step(self: TrackHazardService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	local now = os.clock()
	if self.whiteoutUntil > 0 and now >= self.whiteoutUntil then
		self:_endWhiteout()
	end
	self.checkClock += dt
	if self.checkClock >= HazardConfig.CheckInterval then
		self.checkClock = 0
		local docked = run.safeZones and run.safeZones:GetDockedStation()
		if not self:IsWhiteout() and now >= self.whiteoutCooldownUntil and not docked then
			local isNight = run.dayNight ~= nil and run.dayNight:IsNight()
			local chance = (
				if isNight then HazardConfig.WhiteoutChanceNight else HazardConfig.WhiteoutChanceDay
			) * RouteGenerator.BiomeAt(run.route, run.train:FrontZ()).WhiteoutMultiplier
			if self.rng:NextNumber() < chance then
				self:StartWhiteout(nil)
			end
		end
	end
	-- Blockade ambush: as the train closes in, Naughty Elves (ElfZombie) pour out of the treeline.
	local front = run.train:FrontZ()
	for _, blockade in self.blockades do
		if
			not blockade.triggered
			and not blockade.cleared
			and blockade.z - front <= HazardConfig.BlockadeTriggerDistance
			and blockade.z > front - 20
		then
			blockade.triggered = true
			RunUtil.Toast(
				run,
				"FROZEN TRACK BLOCKADE ahead! Get out and shovel the ice and logs clear!",
				"Warning"
			)
			if run.enemies then
				local count = RunUtil.ScaleCount(
					run,
					self.rng:NextInteger(HazardConfig.BlockadeAmbush[1], HazardConfig.BlockadeAmbush[2])
				)
				for index = 1, count do
					local side = if index % 2 == 0 then -1 else 1
					local position = Vector3.new(
						run.laneX + side * self.rng:NextNumber(25, 45),
						0,
						blockade.z + self.rng:NextNumber(-30, 30)
					)
					run.enemies:Spawn("ElfZombie", CFrame.new(position), { forced = true })
				end
			end
		end
	end
end

function TrackHazardService.Destroy(self: TrackHazardService)
	table.clear(self.blockades)
end

return TrackHazardService
