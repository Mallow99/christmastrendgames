--!strict
-- Boss encounters. Each boss guards a gate the train cannot pass until it falls:
--   * Abominable Snowman (mini-boss) behind a snow-drift blockade at 17.7 km, end of the Lowlands.
--   * The Nutcracker King behind a toy-soldier barricade at the end of the Deep Woods (39.7 km).
--   * Krampus at the North Pole Sanctuary gate (59.7 km); the Sanctuary only accepts the train once he is down.
-- The boss bar is published on the run folder (BossName, BossHealth, BossMaxHealth) for any HUD to read.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette

local BossService = {}
BossService.__index = BossService

export type Encounter = {
	key: string, -- "Snowman" | "NutcrackerKing" | "Krampus"
	enemyKind: string,
	spawnAtTrainZ: number,
	gateZ: number,
	spawned: boolean,
	defeated: boolean,
	model: Model?,
	gate: Model?,
}

type Fields = {
	run: RunUtil.Run,
	encounters: { Encounter },
	active: Encounter?,
	OnBossSpawned: ((Encounter, Model) -> ())?, -- hooks for the boss-fight mechanics module
	OnBossStep: ((Encounter, Model, number) -> ())?,
}

export type BossService = typeof(setmetatable({} :: Fields, BossService))

function BossService.new(run: RunUtil.Run): BossService
	local encounters: { Encounter } = {}
	for key, config in ExpressConfig.Bosses do
		table.insert(encounters, {
			key = key,
			enemyKind = config.Enemy,
			spawnAtTrainZ = config.SpawnAtTrainZ,
			gateZ = config.GateZ,
			spawned = false,
			defeated = false,
			model = nil,
			gate = nil,
		})
	end
	table.sort(encounters, function(a, b)
		return a.gateZ < b.gateZ
	end)
	local self = setmetatable(
		{
			run = run,
			encounters = encounters,
			active = nil,
			OnBossSpawned = nil,
			OnBossStep = nil,
		} :: Fields,
		BossService
	)
	for _, encounter in encounters do
		run.train:SetBlocker(`Boss_{encounter.key}`, encounter.gateZ)
		-- Reserve the arena so scenery stays clear.
		run.world:AddFeature(`BossArena`, encounter.gateZ, 0, { key = encounter.key }, {
			xMin = -60,
			xMax = 60,
			zMin = encounter.gateZ - 120,
			zMax = encounter.gateZ + 30,
		})
	end
	run.world:RegisterHandler("BossArena", {
		Spawn = function(feature): Instance?
			for _, encounter in self.encounters do
				if encounter.key == feature.data.key then
					return self:_buildGate(encounter)
				end
			end
			return nil
		end,
	})
	if run.enemies then
		local previous = run.enemies.OnEnemyKilled
		run.enemies.OnEnemyKilled = function(enemy, killer)
			if previous then
				previous(enemy, killer)
			end
			self:_onKilled(enemy.model, killer)
		end
	end
	return self
end

function BossService._buildGate(self: BossService, encounter: Encounter): Model
	local run = self.run
	local model = BuildUtil.Model(`{encounter.key}Gate`, run.world:GetFeatureFolder())
	local laneX = run.laneX
	local z = encounter.gateZ
	if encounter.key == "Snowman" then
		for index = -3, 3 do
			local size = 10 - math.abs(index)
			BuildUtil.Static(
				model,
				"SnowDrift",
				Vector3.new(size, size * 0.8, 8),
				CFrame.new(laneX + index * 5, size * 0.3, z + 2),
				Palette.Snow,
				Enum.Material.Snow,
				{
					Shape = Enum.PartType.Ball,
				}
			)
		end
		BuildUtil.Static(
			model,
			"IceWall",
			Vector3.new(30, 7, 3),
			CFrame.new(laneX, 3.5, z),
			Palette.Ice,
			Enum.Material.Ice
		)
		local sign = BuildUtil.Static(
			model,
			"Warning",
			Vector3.new(8, 3, 0.4),
			CFrame.new(laneX - 14, 5, z - 6),
			Palette.DeepRed,
			Enum.Material.Wood
		)
		BuildUtil.Sign(sign, "BEWARE THE YETI", Enum.NormalId.Front, Palette.White)
	elseif encounter.key == "NutcrackerKing" then
		-- A toy-soldier barricade: striped drums, a wooden wall and two banner poles.
		BuildUtil.Static(
			model,
			"ToyWall",
			Vector3.new(30, 8, 2),
			CFrame.new(laneX, 4, z),
			Palette.Red,
			Enum.Material.WoodPlanks
		)
		for index = -2, 2 do
			BuildUtil.Static(
				model,
				"Drum",
				Vector3.new(5, 5, 5),
				CFrame.new(laneX + index * 6, 2.5, z - 3),
				if index % 2 == 0 then Palette.Gold else Palette.White,
				Enum.Material.SmoothPlastic,
				{ Shape = Enum.PartType.Cylinder }
			)
		end
		for _, side in { -1, 1 } do
			BuildUtil.Static(
				model,
				"BannerPole",
				Vector3.new(0.6, 16, 0.6),
				CFrame.new(laneX + side * 16, 8, z),
				Palette.Gold,
				Enum.Material.Metal
			)
			BuildUtil.Static(
				model,
				"Banner",
				Vector3.new(0.2, 5, 4),
				CFrame.new(laneX + side * 16, 13, z - 2.2),
				Palette.Red,
				Enum.Material.Fabric,
				{ CanCollide = false }
			)
		end
		local sign = BuildUtil.Static(
			model,
			"Warning",
			Vector3.new(10, 3, 0.4),
			CFrame.new(laneX - 14, 5, z - 6),
			Palette.Black,
			Enum.Material.Wood
		)
		BuildUtil.Sign(sign, "BY ORDER OF THE KING", Enum.NormalId.Front, Palette.Gold)
	else
		local barrier = BuildUtil.Static(
			model,
			"SealBarrier",
			Vector3.new(14, 26, 1),
			CFrame.new(laneX, 13, z - 1),
			Palette.Flare,
			Enum.Material.ForceField,
			{
				CanQuery = false,
			}
		)
		barrier.Transparency = 0.2
		BuildUtil.PointLight(barrier, Palette.Flare, 3, 40)
	end
	encounter.gate = model
	return model
end

function BossService.GetActive(self: BossService): Encounter?
	return self.active
end

function BossService._spawn(self: BossService, encounter: Encounter)
	local run = self.run
	if not run.enemies then
		return
	end
	encounter.spawned = true
	local spawnZ = encounter.gateZ - 45
	local cf = CFrame.new(run.laneX + 10, ExpressConfig.Track.GroundY, spawnZ)
	local model = run.enemies:Spawn(encounter.enemyKind, cf, { boss = true, leash = cf.Position })
	if not model then
		encounter.spawned = false
		return
	end
	encounter.model = model
	self.active = encounter
	local def = ExpressConfig.Enemies[encounter.enemyKind]
	RunUtil.Toast(
		run,
		`⚠ {string.upper(def.DisplayName)} blocks the line ahead! Defeat it to clear the track!`,
		"Danger"
	)
	RunUtil.Fx(run, { kind = "BossIntro", name = def.DisplayName, position = cf.Position })
	local onSpawned = self.OnBossSpawned
	if onSpawned then
		onSpawned(encounter, model)
	end
end

function BossService._onKilled(self: BossService, model: Model, killer: Player?)
	local run = self.run
	for _, encounter in self.encounters do
		if encounter.model == model and not encounter.defeated then
			encounter.defeated = true
			run.bossesDefeated[encounter.key] = true
			run.train:SetBlocker(`Boss_{encounter.key}`, nil)
			if self.active == encounter then
				self.active = nil
			end
			if encounter.gate then
				RunUtil.Fx(
					run,
					{ kind = "Explosion", position = Vector3.new(run.laneX, 4, encounter.gateZ), radius = 18 }
				)
				for _, part in encounter.gate:GetDescendants() do
					if part:IsA("BasePart") then
						part.CanCollide = false
					end
				end
				BuildUtil.FadeAndDestroy(encounter.gate, 1.5)
				encounter.gate = nil
			end
			RunUtil.AddOrnaments(run, RunUtil.Payout(run, 25))
			local hoard = { "CandyBond", "OutlawBadge" }
			if encounter.key == "NutcrackerKing" then
				table.insert(hoard, "FrostChestplate")
			end
			local dropOrigin = if model.PrimaryPart
				then model.PrimaryPart.Position + Vector3.new(0, 2, 0)
				else Vector3.new(run.laneX, ExpressConfig.Track.GroundY + 2, encounter.gateZ - 8)
			for idx, itemId in hoard do
				local spreadX = (idx - (#hoard + 1) * 0.5) * 2.5
				local drop =
					ItemFactory.Spawn(run, itemId, CFrame.new(dropOrigin + Vector3.new(spreadX, 0, 0)))
				if drop then
					drop.Anchored = false
					drop.AssemblyLinearVelocity = Vector3.new(spreadX * 2, 10, 0)
				end
			end
			local def = ExpressConfig.Enemies[encounter.enemyKind]
			local by = if killer then ` {killer.DisplayName} landed the final blow!` else ""
			RunUtil.Toast(run, `{def.DisplayName} DEFEATED! The track is clear.{by}`, "Good")
			run.folder:SetAttribute("BossName", nil)
			run.folder:SetAttribute("BossHealth", nil)
			run.folder:SetAttribute("BossMaxHealth", nil)
			run.folder:SetAttribute("BossPhase", nil)
		end
	end
end

function BossService.Step(self: BossService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	local front = run.train:FrontZ()
	for _, encounter in self.encounters do
		if not encounter.spawned and not encounter.defeated and front >= encounter.spawnAtTrainZ then
			self:_spawn(encounter)
		end
	end
	-- The boss bar follows the first undefeated boss down the line (only one can be reached at a time).
	self.active = nil
	for _, encounter in self.encounters do
		if encounter.spawned and not encounter.defeated and encounter.model then
			self.active = encounter
			break
		end
	end
	local active = self.active
	if active and active.model then
		local model = active.model :: Model
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if not model.Parent or not humanoid then
			-- The boss vanished without dying (should not happen): respawn it so the gate can still open.
			if not active.defeated then
				active.spawned = false
				active.model = nil
				self.active = nil
			end
			return
		end
		local def = ExpressConfig.Enemies[active.enemyKind]
		run.folder:SetAttribute("BossName", def.DisplayName)
		run.folder:SetAttribute("BossHealth", math.max(0, math.floor(humanoid.Health)))
		run.folder:SetAttribute("BossMaxHealth", math.floor(humanoid.MaxHealth))
		local onStep = self.OnBossStep
		if onStep and humanoid.Health > 0 then
			onStep(active, model, dt)
		end
	end
end

function BossService.Destroy(self: BossService)
	self.OnBossSpawned = nil
	self.OnBossStep = nil
	self.active = nil
end

return BossService
