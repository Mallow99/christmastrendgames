--!strict
-- Boss fight mechanics layered on BossService/EnemyService hooks.
--
-- Abominable Snowman (10 km):
--   * Snowball-boulder throw at a crew member 14-110 studs away: a blue ring marks the landing zone, then the
--     boulder lands and crushes anyone still in it (and dents cars / turrets in the splash).
--   * Ground slam when anyone is within 16 studs: a red ring telegraph while he winds up, then a shockwave.
--   * Enrages at 50% health: moves 25% faster and throws more often.
-- The Nutcracker King (end of the Deep Woods, 2 phases):
--   * Phase 1: marks up to three crew with red rings and fires a musket volley on each mark (move to dodge);
--     calls Nutcracker soldiers from his regiment.
--   * Phase 2 (below 50%): ammo spills loose, he speeds up and fires a wide cannon blast at the crew's centre,
--     so a crew bunched together gets punished.
-- Krampus (Sanctuary gate, 2-phase siege):
--   * Phase 1: rings his bells to summon Naughty Elves and Frostbitten Elves (ElfZombie / FrostWalker).
--   * Phase 2 (below 50%): his hide hardens (75% damage reduction) and a glowing weak point opens on his back.
--     Three weak-point hits inside 6 s stun him for 5 s, during which he takes double damage. He summons more
--     often and sweeps his chains in a telegraphed circle.
-- Timed events run off Step (os.clock), not task.delay, so they stop the moment the run ends.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimSignal = require(ReplicatedStorage.Anim.AnimSignal)
local BuildUtil = require(script.Parent.BuildUtil)
local CrewService = require(script.Parent.CrewService)
local EnemyModels = require(script.Parent.EnemyModels)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette
local SnowmanConfig = ExpressConfig.BossMechanics.Snowman
local KrampusConfig = ExpressConfig.BossMechanics.Krampus
local KingConfig = ExpressConfig.BossMechanics.NutcrackerKing

local BossMechanics = {}
BossMechanics.__index = BossMechanics

type Pending = { at: number, run: () -> () }

type BossState = {
	key: string,
	model: Model,
	nextBoulder: number,
	nextSlam: number,
	nextSummon: number,
	nextChain: number,
	enraged: boolean,
	phase: number,
	weakPoint: BasePart?,
	weakHits: { number },
	stunnedUntil: number,
}

type Fields = {
	run: RunUtil.Run,
	pending: { Pending },
	bosses: { [Model]: BossState },
}

export type BossMechanics = typeof(setmetatable({} :: Fields, BossMechanics))

function BossMechanics.new(run: RunUtil.Run): BossMechanics
	local self = setmetatable({ run = run, pending = {}, bosses = {} } :: Fields, BossMechanics)
	if run.bosses then
		run.bosses.OnBossSpawned = function(encounter, model)
			self:_onSpawned(encounter.key, model)
		end
		run.bosses.OnBossStep = function(_encounter, model, _dt)
			self:_stepBoss(model)
		end
	end
	if run.enemies then
		run.enemies.DamageFilter = function(enemy, amount, hitPart)
			return self:_filterDamage(enemy.model, amount, hitPart)
		end
	end
	return self
end

function BossMechanics._schedule(self: BossMechanics, delay: number, callback: () -> ())
	table.insert(self.pending, { at = os.clock() + delay, run = callback })
end

function BossMechanics._onSpawned(self: BossMechanics, key: string, model: Model)
	local now = os.clock()
	local state: BossState = {
		key = key,
		model = model,
		nextBoulder = now + 4,
		nextSlam = now + 2,
		nextSummon = now + 6,
		nextChain = now + 8,
		enraged = false,
		phase = 1,
		weakPoint = nil,
		weakHits = {},
		stunnedUntil = 0,
	}
	if key == "Krampus" then
		local torso = model:FindFirstChild("Torso")
		if torso and torso:IsA("BasePart") then
			local scale = model:GetAttribute("RigScale")
			local offset, size =
				EnemyModels.KrampusWeakPoint(torso, if type(scale) == "number" then scale else 2.4)
			local weakPoint = BuildUtil.Child(
				torso,
				model,
				"WeakPoint",
				Vector3.one * size,
				offset,
				Palette.Gold,
				Enum.Material.Neon,
				{ Shape = Enum.PartType.Ball, CanCollide = false, Transparency = 1, CanQuery = false }
			)
			state.weakPoint = weakPoint
		end
	end
	self.bosses[model] = state
	self.run.folder:SetAttribute("BossPhase", 1)
	AnimSignal.PlayRole(model, "Roar", 0.6)
end

local function bossRoot(model: Model): BasePart?
	return model.PrimaryPart
end

local function enemyRecord(run: RunUtil.Run, model: Model): any
	return run.enemies and run.enemies:GetEnemy(model)
end

-- Spills ammo boxes around a boss so a long fight never runs the crew dry.
function BossMechanics._dropAmmo(self: BossMechanics, origin: Vector3, count: number)
	for index = 1, count do
		local angle = index / count * math.pi * 2 + self.run.rng:NextNumber(0, 1)
		ItemFactory.Spawn(
			self.run,
			"AmmoBox",
			CFrame.new(origin.X + math.cos(angle) * 9, 1, origin.Z + math.sin(angle) * 9)
		)
	end
end

-- Damages crew, cars and turrets inside a circle on the ground.
function BossMechanics._impact(
	self: BossMechanics,
	position: Vector3,
	radius: number,
	damage: number,
	source: string
)
	local run = self.run
	local flat = Vector3.new(position.X, 0, position.Z)
	for player in run.players do
		local root = RunUtil.GetRoot(player)
		if root and (Vector3.new(root.Position.X, 0, root.Position.Z) - flat).Magnitude <= radius then
			CrewService.DamagePlayer(run, player, damage, position, source)
		end
	end
	local car, distance = run.train:GetNearestCar(position)
	if car and distance <= radius * 0.6 then
		local breached = run.train:DamageCar(car, damage)
		if breached and run.passengers then
			run.passengers:DamageCar(car, damage * ExpressConfig.Combat.BreachPassengerDamageFraction)
		end
	end
	if run.turrets then
		run.turrets:DamageArea(position, radius, damage)
	end
	if run.passengers then
		run.passengers:DamageArea(position, radius, damage)
	end
end

local function nearestPlayer(run: RunUtil.Run, origin: Vector3, minRange: number, maxRange: number): Player?
	local best, bestDistance = nil, maxRange
	for player in run.players do
		if RunUtil.IsUp(run, player) then
			local root = RunUtil.GetRoot(player)
			if root then
				local distance = (root.Position - origin).Magnitude
				if distance >= minRange and distance <= bestDistance then
					best, bestDistance = player, distance
				end
			end
		end
	end
	return best
end

function BossMechanics._stepSnowman(self: BossMechanics, state: BossState, now: number)
	local run = self.run
	local model = state.model
	local root = bossRoot(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local enemy = enemyRecord(run, model)
	if not root or not humanoid or not enemy then
		return
	end
	local difficulty = run.diff.EnemyDamage
	if not state.enraged and humanoid.Health <= humanoid.MaxHealth * SnowmanConfig.EnrageAt then
		state.enraged = true
		enemy.speedBoost = SnowmanConfig.EnrageSpeed
		RunUtil.Toast(
			run,
			"The Abominable Snowman ROARS — he's enraged! Ammo crates tumble loose!",
			"Danger"
		)
		self:_dropAmmo(root.Position, SnowmanConfig.EnrageAmmoDrops)
		RunUtil.Fx(run, { kind = "Explosion", position = root.Position, radius = 12 })
		AnimSignal.PlayRole(model, "Roar")
	end
	if now < enemy.busyUntil then
		return
	end
	-- Ground slam beats everything when someone is in his face.
	if now >= state.nextSlam and nearestPlayer(run, root.Position, 0, SnowmanConfig.SlamRadius) then
		state.nextSlam = now
			+ SnowmanConfig.SlamCooldown
				* (if state.enraged then SnowmanConfig.EnrageIntervalScale else 1)
		enemy.busyUntil = now + SnowmanConfig.SlamTelegraph + 0.3
		AnimSignal.PlayRole(model, "Special", SnowmanConfig.SlamTelegraph) -- fists land with the shockwave
		local center = Vector3.new(root.Position.X, 0, root.Position.Z)
		RunUtil.Fx(run, {
			kind = "Telegraph",
			position = center,
			radius = SnowmanConfig.SlamRadius,
			duration = SnowmanConfig.SlamTelegraph,
			color = "Red",
		})
		self:_schedule(SnowmanConfig.SlamTelegraph, function()
			if humanoid.Health > 0 and model.Parent then
				RunUtil.Fx(run, { kind = "Explosion", position = center, radius = SnowmanConfig.SlamRadius })
				self:_impact(
					center,
					SnowmanConfig.SlamRadius,
					SnowmanConfig.SlamDamage * difficulty,
					"Ground Slam"
				)
			end
		end)
		return
	end
	if now >= state.nextBoulder then
		local target =
			nearestPlayer(run, root.Position, SnowmanConfig.BoulderMinRange, SnowmanConfig.BoulderRange)
		local interval =
			run.rng:NextNumber(SnowmanConfig.BoulderInterval[1], SnowmanConfig.BoulderInterval[2])
		state.nextBoulder = now + interval * (if state.enraged then SnowmanConfig.EnrageIntervalScale else 1)
		if target then
			local targetRoot = RunUtil.GetRoot(target) :: BasePart
			local landing = Vector3.new(targetRoot.Position.X, 0, targetRoot.Position.Z)
			enemy.busyUntil = now + 0.8
			AnimSignal.PlayRole(model, "Lob")
			RunUtil.Fx(run, {
				kind = "Telegraph",
				position = landing,
				radius = SnowmanConfig.BoulderRadius,
				duration = SnowmanConfig.BoulderTelegraph,
				color = "Blue",
			})
			RunUtil.Fx(run, {
				kind = "Boulder",
				from = root.Position + Vector3.new(0, 2.5 * enemy.def.Scale, 0), -- from the giant's raised hands
				to = landing,
				duration = SnowmanConfig.BoulderTelegraph,
			})
			self:_schedule(SnowmanConfig.BoulderTelegraph, function()
				if model.Parent then
					RunUtil.Fx(
						run,
						{ kind = "Explosion", position = landing, radius = SnowmanConfig.BoulderRadius }
					)
					self:_impact(
						landing,
						SnowmanConfig.BoulderRadius,
						SnowmanConfig.BoulderDamage * difficulty,
						"Snow Boulder"
					)
				end
			end)
		end
	end
end

function BossMechanics._summon(self: BossMechanics, origin: Vector3, count: number)
	local run = self.run
	if not run.enemies then
		return
	end
	RunUtil.Fx(run, { kind = "Bell", position = origin })
	RunUtil.Toast(run, "Krampus rings his bells — his Krew answers!", "Danger")
	for index = 1, count do
		local angle = index / count * math.pi * 2
		local position = origin + Vector3.new(math.cos(angle) * 14, 0, math.sin(angle) * 14)
		local kind = if index % 3 == 0 then "FrostWalker" else "ElfZombie"
		run.enemies:Spawn(kind, CFrame.new(position.X, 0, position.Z), { forced = true })
	end
end

-- Crew who are Up within `range` of `origin`, nearest first.
local function crewInRange(run: RunUtil.Run, origin: Vector3, range: number): { Player }
	local list = {}
	for player in run.players do
		local root = RunUtil.GetRoot(player)
		if root and RunUtil.IsUp(run, player) and (root.Position - origin).Magnitude <= range then
			table.insert(list, player)
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = RunUtil.GetRoot(a) :: BasePart, RunUtil.GetRoot(b) :: BasePart
		return (ra.Position - origin).Magnitude < (rb.Position - origin).Magnitude
	end)
	return list
end

-- A telegraphed ground hit: ring now, damage after `delay` on whoever is still inside.
function BossMechanics._marked(
	self: BossMechanics,
	model: Model,
	position: Vector3,
	radius: number,
	delay: number,
	damage: number,
	source: string
)
	local center = Vector3.new(position.X, 0, position.Z)
	RunUtil.Fx(
		self.run,
		{ kind = "Telegraph", position = center, radius = radius, duration = delay, color = "Red" }
	)
	self:_schedule(delay, function()
		if model.Parent then
			RunUtil.Fx(self.run, { kind = "Explosion", position = center, radius = radius })
			self:_impact(center, radius, damage, source)
		end
	end)
end

function BossMechanics._stepNutcrackerKing(self: BossMechanics, state: BossState, now: number)
	local run = self.run
	local model = state.model
	local root = bossRoot(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local enemy = enemyRecord(run, model)
	if not root or not humanoid or not enemy then
		return
	end
	local difficulty = run.diff.EnemyDamage
	if state.phase == 1 and humanoid.Health <= humanoid.MaxHealth * KingConfig.PhaseTwoAt then
		state.phase = 2
		run.folder:SetAttribute("BossPhase", 2)
		enemy.speedBoost = KingConfig.PhaseTwoSpeed
		self:_dropAmmo(root.Position, KingConfig.AmmoDrops)
		RunUtil.Toast(run, "The Nutcracker King wheels out his CANNON! Spread out!", "Danger")
		AnimSignal.PlayRole(model, "Roar")
		RunUtil.Fx(run, { kind = "Explosion", position = root.Position, radius = 14 })
		state.nextBoulder = now + 2
	end
	if now < enemy.busyUntil then
		return
	end
	local crew = crewInRange(run, root.Position, 140)
	if #crew == 0 then
		return
	end
	if now >= state.nextSummon then
		state.nextSummon = now + KingConfig.SummonInterval
		RunUtil.Toast(run, "The King calls his regiment!", "Danger")
		local count = RunUtil.ScaleCount(run, KingConfig.SummonCount)
		for index = 1, count do
			local angle = index / count * math.pi * 2
			local position = root.Position + Vector3.new(math.cos(angle) * 16, 0, math.sin(angle) * 16)
			if run.enemies then
				run.enemies:Spawn(
					"Nutcracker",
					CFrame.new(position.X, 0, position.Z),
					{ forced = true, elite = false }
				)
			end
		end
	end
	if now < state.nextBoulder then
		return
	end
	enemy.busyUntil = now + 1
	-- The sabre comes down as the shots (phase 1) or the cannonball (phase 2) land.
	AnimSignal.PlayRole(
		model,
		"Special",
		if state.phase == 1 then KingConfig.VolleyTelegraph else KingConfig.CannonTelegraph
	)
	if state.phase == 1 then
		state.nextBoulder = now
			+ run.rng:NextNumber(KingConfig.VolleyInterval[1], KingConfig.VolleyInterval[2])
		local points = {}
		for index = 1, math.min(KingConfig.VolleyTargets, #crew) do
			local target = RunUtil.GetRoot(crew[index]) :: BasePart
			table.insert(points, Vector3.new(target.Position.X, 1, target.Position.Z))
			self:_marked(
				model,
				target.Position,
				KingConfig.VolleyRadius,
				KingConfig.VolleyTelegraph,
				KingConfig.VolleyDamage * difficulty,
				"Royal Volley"
			)
		end
		self:_schedule(KingConfig.VolleyTelegraph, function()
			if model.Parent then
				RunUtil.Fx(
					run,
					{ kind = "Shots", from = root.Position + Vector3.new(0, 8, 0), points = points }
				)
			end
		end)
	else
		state.nextBoulder = now + KingConfig.CannonInterval
		local sum = Vector3.zero
		for _, player in crew do
			sum += (RunUtil.GetRoot(player) :: BasePart).Position
		end
		local center = sum / #crew
		RunUtil.Fx(run, {
			kind = "Boulder",
			from = root.Position + Vector3.new(0, 2.5 * enemy.def.Scale, 0), -- from the giant's raised hands
			to = Vector3.new(center.X, 0, center.Z),
			duration = KingConfig.CannonTelegraph,
		})
		self:_marked(
			model,
			center,
			KingConfig.CannonRadius,
			KingConfig.CannonTelegraph,
			KingConfig.CannonDamage * difficulty,
			"Royal Cannon"
		)
	end
end

function BossMechanics._stepKrampus(self: BossMechanics, state: BossState, now: number)
	local run = self.run
	local model = state.model
	local root = bossRoot(model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local enemy = enemyRecord(run, model)
	if not root or not humanoid or not enemy then
		return
	end
	if state.phase == 1 and humanoid.Health <= humanoid.MaxHealth * KrampusConfig.PhaseTwoAt then
		state.phase = 2
		run.folder:SetAttribute("BossPhase", 2)
		enemy.speedBoost = 1.15
		local weakPoint = state.weakPoint
		if weakPoint then
			weakPoint.Transparency = 0
			weakPoint.CanQuery = true
			BuildUtil.PointLight(weakPoint, Palette.Gold, 3, 18)
		end
		AnimSignal.PlayRole(model, "Roar")
		RunUtil.Toast(
			run,
			"KRAMPUS BEGINS HIS SIEGE! His hide hardens — shoot the GLOWING WEAK POINT on his back!",
			"Danger"
		)
		RunUtil.Fx(run, { kind = "Explosion", position = root.Position, radius = 16 })
		state.nextSummon = now + 3
	end
	local stunned = now < state.stunnedUntil
	run.folder:SetAttribute("BossStunned", if stunned then true else nil)
	if model:GetAttribute("Stunned") ~= (if stunned then true else nil) then
		AnimSignal.SetStunned(model, stunned)
	end
	if stunned then
		return
	end
	-- Only ring for minions once someone is close enough to fight them.
	if now >= state.nextSummon and nearestPlayer(run, root.Position, 0, 160) then
		state.nextSummon = now + KrampusConfig.SummonInterval[state.phase]
		AnimSignal.PlayRole(model, "Summon", 0.4)
		self:_summon(root.Position, RunUtil.ScaleCount(run, KrampusConfig.SummonCount[state.phase]))
	end
	if state.phase == 2 and now >= state.nextChain and now >= enemy.busyUntil then
		if nearestPlayer(run, root.Position, 0, KrampusConfig.ChainRadius + 4) then
			state.nextChain = now + KrampusConfig.ChainCooldown
			enemy.busyUntil = now + KrampusConfig.ChainTelegraph + 0.3
			AnimSignal.PlayRole(model, "Special", KrampusConfig.ChainTelegraph) -- the spin peaks on impact
			local center = Vector3.new(root.Position.X, 0, root.Position.Z)
			RunUtil.Fx(run, {
				kind = "Telegraph",
				position = center,
				radius = KrampusConfig.ChainRadius,
				duration = KrampusConfig.ChainTelegraph,
				color = "Red",
			})
			self:_schedule(KrampusConfig.ChainTelegraph, function()
				if humanoid.Health > 0 and model.Parent then
					self:_impact(
						center,
						KrampusConfig.ChainRadius,
						KrampusConfig.ChainDamage * run.diff.EnemyDamage,
						"Chain Sweep"
					)
				end
			end)
		end
	end
end

function BossMechanics._filterDamage(
	self: BossMechanics,
	model: Model,
	amount: number,
	hitPart: Instance?
): number
	local state = self.bosses[model]
	if not state or state.key ~= "Krampus" or state.phase < 2 then
		return amount
	end
	local now = os.clock()
	if now < state.stunnedUntil then
		return amount * KrampusConfig.StunnedDamageMultiplier
	end
	if hitPart and hitPart == state.weakPoint then
		table.insert(state.weakHits, now)
		local recent = {}
		for _, at in state.weakHits do
			if now - at <= KrampusConfig.StunWindow then
				table.insert(recent, at)
			end
		end
		state.weakHits = recent
		if #recent >= KrampusConfig.StunHits then
			state.weakHits = {}
			state.stunnedUntil = now + KrampusConfig.StunSeconds
			local enemy = enemyRecord(self.run, model)
			if enemy then
				enemy.stunnedUntil = state.stunnedUntil
			end
			local root = bossRoot(model)
			RunUtil.Toast(
				self.run,
				`KRAMPUS IS STUNNED for {KrampusConfig.StunSeconds}s — his sack spills ammo!`,
				"Good"
			)
			if root then
				self:_dropAmmo(root.Position, KrampusConfig.StunAmmoDrops)
			end
			RunUtil.Fx(self.run, {
				kind = "Stun",
				position = if root then root.Position else nil,
				duration = KrampusConfig.StunSeconds,
			})
		end
		return amount * KrampusConfig.WeakPointMultiplier
	end
	return amount * KrampusConfig.PhaseTwoArmor
end

function BossMechanics._stepBoss(self: BossMechanics, model: Model)
	local state = self.bosses[model]
	if not state then
		return
	end
	local now = os.clock()
	if state.key == "Snowman" then
		self:_stepSnowman(state, now)
	elseif state.key == "NutcrackerKing" then
		self:_stepNutcrackerKing(state, now)
	elseif state.key == "Krampus" then
		self:_stepKrampus(state, now)
	end
end

function BossMechanics.Step(self: BossMechanics, _dt: number)
	if self.run.ended then
		table.clear(self.pending)
		return
	end
	local now = os.clock()
	local due = {}
	for index = #self.pending, 1, -1 do
		local item = self.pending[index]
		if now >= item.at then
			table.insert(due, item)
			table.remove(self.pending, index)
		end
	end
	for _, item in due do
		item.run()
	end
	for model in self.bosses do
		if not model.Parent then
			self.bosses[model] = nil
		end
	end
end

function BossMechanics.GetState(self: BossMechanics, model: Model): BossState?
	return self.bosses[model]
end

function BossMechanics.Destroy(self: BossMechanics)
	table.clear(self.pending)
	table.clear(self.bosses)
	if self.run.enemies then
		self.run.enemies.DamageFilter = nil
	end
end

return BossMechanics
