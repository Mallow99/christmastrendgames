--!strict
-- Enemies for one run: Christmas Elf Zombies, Frost Walkers, Nutcrackers, Mimic Horrors, the route's biome
-- enemies (Gingerbread Brutes, Icicle Imps, Yetis, Toy Soldier Drummers, Ice Witches, Shadow Elves) and the
-- bosses (Abominable Snowman, Nutcracker King, Krampus; their gates and specials live in BossService).
--
-- Which enemies appear, how strong they are and how often they come is set by the leg the run is in: each leg
-- variant has a day and a night roster, and each spine leg a Danger profile (health, damage, spawn rate, Elite
-- chance) that climbs towards Krampus. Abilities: Lob (a telegraphed ring you can step out of), Aura (buffs
-- nearby enemies), Stealth (nearly invisible until close), Swarm (arrives in a pack), CarDamage (wrecks cars).
--
-- Enemies hunt players AND the train: they claw at cars (breached cars expose the passengers inside), climb
-- aboard a slow train, Frost Walkers leap onto a moving one, and Nutcrackers fire muskets from range.
-- All AI runs on the server at 5 Hz; enemy root parts are server-owned so clients cannot fling them.

local BuildUtil = require(script.Parent.BuildUtil)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimSignal = require(ReplicatedStorage.Anim.AnimSignal)
local CrewService = require(script.Parent.CrewService)
local EnemyModels = require(script.Parent.EnemyModels)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local NpcBuilder = require(script.Parent.NpcBuilder)
local RagdollRemains = require(script.Parent.RagdollRemains)
local RunUtil = require(script.Parent.RunUtil)
local RouteGenerator = require(script.Parent.Parent.World.RouteGenerator)

local Palette = BuildUtil.Palette
local Spawning = ExpressConfig.Spawning
local CombatConfig = ExpressConfig.Combat

local EnemyService = {}
EnemyService.__index = EnemyService

export type Enemy = {
	kind: string,
	def: ExpressConfig.EnemyDef,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	damage: number,
	baseSpeed: number,
	lastAttack: number,
	lastLeap: number,
	slowUntil: number,
	slowFactor: number,
	lastAttacker: Player?,
	isBoss: boolean,
	dead: boolean,
	spawnedAt: number,
	aimingUntil: number,
	stunnedUntil: number, -- no moving or attacking (boss stun windows)
	frozenUntil: number, -- Snow Globe: frozen solid, takes `frozenMultiplier` damage
	frozenMultiplier: number,
	busyUntil: number, -- winding up a special attack: holds still, keeps its armour
	speedBoost: number, -- enrage multiplier
	progressAt: number, -- last time it got meaningfully closer to anything
	progressPosition: Vector3,
	detourUntil: number,
	detourTarget: Vector3?,
	leash: Vector3?,
	bounty: number,
	elite: boolean,
	lastLob: number,
	auraSpeed: number, -- from a nearby Drummer this step
	auraDamage: number,
	hidden: boolean, -- Stealth enemies stay faded until a crew member comes close
	hpBar: BillboardGui?,
	hpFill: Frame?,
}

local NIGHT_BOUNTY_BONUS: { [string]: number } = {
	BlueFrostMoon = 1.1,
	CrimsonAurora = 1.2,
	CracklingStorm = 1.25,
}

local function attachHealthBar(model: Model, scale: number): (BillboardGui?, Frame?)
	local anchor = model:FindFirstChild("Head") or model.PrimaryPart
	if not anchor or not anchor:IsA("BasePart") then
		return nil, nil
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyHpBar"
	gui.Size = UDim2.fromOffset(48, 7)
	gui.StudsOffset = Vector3.new(0, 2.2 * scale, 0)
	gui.MaxDistance = 70
	gui.AlwaysOnTop = false
	gui.Enabled = false
	gui.Adornee = anchor

	local bg = Instance.new("Frame")
	bg.Name = "Track"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
	bg.BorderSizePixel = 1
	bg.BorderColor3 = Color3.fromRGB(8, 10, 14)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = Color3.fromRGB(72, 210, 96)
	fill.Parent = bg
	bg.Parent = gui
	gui.Parent = anchor
	return gui, fill
end

type Ambush = {
	position: Vector3,
	points: { CFrame },
	kinds: { string },
	radius: number,
	triggered: boolean,
	elites: number, -- the first this many spawns are Elites
}

export type SpawnOptions = {
	forced: boolean?, -- ignore the alive cap and safe-zone check
	boss: boolean?,
	leash: Vector3?, -- bosses stay near this point
	elite: boolean?, -- force (true) or forbid (false) an Elite; nil rolls the leg's Elite chance
}

type Fields = {
	run: RunUtil.Run,
	enemies: { [Model]: Enemy },
	count: number,
	ambushes: { [string]: Ambush },
	spawnClock: number,
	lastBounty: number,
	firstEncounterDone: boolean,
	pending: { { at: number, run: () -> () } }, -- timed lob impacts (stop when the run ends)
	OnEnemyKilled: ((Enemy, Player?) -> ())?,
	DamageFilter: ((Enemy, number, Instance?) -> number)?, -- boss armour / weak points
}

export type EnemyService = typeof(setmetatable({} :: Fields, EnemyService))

function EnemyService.new(run: RunUtil.Run): EnemyService
	return setmetatable(
		{
			run = run,
			enemies = {},
			count = 0,
			ambushes = {},
			spawnClock = 0,
			lastBounty = 0,
			firstEncounterDone = false,
			pending = {},
			OnEnemyKilled = nil,
			DamageFilter = nil,
		} :: Fields,
		EnemyService
	)
end

function EnemyService.GetCount(self: EnemyService, includeBosses: boolean?): number
	if includeBosses then
		return self.count
	end
	local count = 0
	for _, enemy in self.enemies do
		if not enemy.isBoss and not enemy.dead then
			count += 1
		end
	end
	return count
end

function EnemyService._cap(self: EnemyService): number
	if (self.run :: any).debugPeace then
		return 0 -- /peace (DebugCommands): no natural spawns; forced spawns still work
	end
	local players = 0
	for _ in self.run.players do
		players += 1
	end
	return math.floor(
		(Spawning.MaxAliveBase + Spawning.MaxAlivePerPlayer * math.max(0, players - 1))
			* math.min(1.5, self.run.diff.SpawnRate)
	)
end

local function playerCount(run: RunUtil.Run): number
	local count = 0
	for _ in run.players do
		count += 1
	end
	return count
end

function EnemyService.Spawn(self: EnemyService, kind: string, cf: CFrame, options: SpawnOptions?): Model?
	local run = self.run
	local opts: SpawnOptions = options or {}
	local def = ExpressConfig.Enemies[kind]
	if run.ended or not def then
		return nil
	end
	local forced = opts.forced == true or opts.boss == true
	if not opts.boss and not def.IsBoss and self.count >= Spawning.HardCap then
		return nil -- performance ceiling: even forced spawns stop here
	end
	if not forced then
		if self:GetCount(false) >= self:_cap() then
			return nil
		end
		if run.safeZones and run.safeZones:IsSafe(cf.Position) then
			return nil
		end
	end
	local danger = RouteGenerator.LegAt(run.route, cf.Position.Z).Danger
	local health = def.Health * run.diff.EnemyHealth * danger.Health
	local damage = def.Damage * run.diff.EnemyDamage * danger.Damage
	local bounty = def.Bounty
	local elite = false
	if def.IsBoss then
		health = def.Health
			* run.diff.EnemyHealth
			* (1 + Spawning.BossHealthPerExtraPlayer * math.max(0, playerCount(run) - 1))
		damage = def.Damage * run.diff.EnemyDamage
	elseif opts.elite ~= false and (opts.elite == true or run.rng:NextNumber() < danger.Elite) then
		elite = true
		health *= Spawning.EliteHealth
		damage *= Spawning.EliteDamage
		bounty *= Spawning.EliteBounty
	end
	local feet = CFrame.new(cf.Position.X, ExpressConfig.Track.GroundY, cf.Position.Z)
	if cf.Position.Y > ExpressConfig.Track.GroundY + 1 then
		feet = CFrame.new(cf.Position) -- spawning on a platform or car floor
	end
	local variants = EnemyModels.Variants(kind)
	local model = EnemyModels.Build(kind, feet, {
		variant = if variants then variants[run.rng:NextInteger(1, #variants)] else nil,
		health = math.floor(health),
		walkSpeed = def.WalkSpeed * run.diff.EnemySpeed,
		displayName = if elite then `Elite {def.DisplayName}` else def.DisplayName,
	})
	model:SetAttribute("ExpressEnemy", kind)
	model:SetAttribute("IsBoss", def.IsBoss)
	if elite then
		model:SetAttribute("Elite", true)
		local torso = model:FindFirstChild("Torso")
		if torso then
			BuildUtil.PointLight(torso, Palette.Gold, 1.6, 14)
		end
	end
	if def.Stealth then
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Transparency < 1 then
				part:SetAttribute("StealthTransparency", part.Transparency)
				part.Transparency = 0.88
			end
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model.PrimaryPart :: BasePart
	local hpBar: BillboardGui? = nil
	local hpFill: Frame? = nil
	if not def.IsBoss then
		hpBar, hpFill = attachHealthBar(model, def.Scale)
	end
	model.Parent = run.enemiesFolder
	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	local enemy: Enemy = {
		kind = kind,
		def = def,
		model = model,
		humanoid = humanoid,
		root = root,
		damage = damage,
		baseSpeed = def.WalkSpeed * run.diff.EnemySpeed,
		lastAttack = 0,
		lastLeap = os.clock(),
		slowUntil = 0,
		slowFactor = 1,
		lastAttacker = nil,
		isBoss = def.IsBoss,
		dead = false,
		spawnedAt = os.clock(),
		aimingUntil = 0,
		progressAt = os.clock(),
		progressPosition = root.Position,
		detourUntil = 0,
		detourTarget = nil,
		stunnedUntil = 0,
		frozenUntil = 0,
		frozenMultiplier = 1,
		busyUntil = 0,
		speedBoost = 1,
		leash = opts.leash,
		bounty = bounty,
		elite = elite,
		lastLob = os.clock(),
		auraSpeed = 1,
		auraDamage = 1,
		hidden = def.Stealth ~= nil,
		hpBar = hpBar,
		hpFill = hpFill,
	}
	self.enemies[model] = enemy
	self.count += 1
	humanoid.Died:Connect(function()
		self:_onDeath(enemy)
	end)
	return model
end

function EnemyService.GetEnemy(self: EnemyService, model: Model): Enemy?
	return self.enemies[model]
end

-- Resolves a hit part to its living enemy model.
function EnemyService.FromPart(self: EnemyService, part: Instance?): Model?
	local current = part
	while current and current ~= self.run.enemiesFolder and current ~= workspace do
		if current:IsA("Model") and self.enemies[current] then
			local enemy = self.enemies[current]
			return if enemy.dead then nil else current
		end
		current = current.Parent
	end
	return nil
end

local HEAVY_KNOCKBACK_WEAPONS: { [string]: boolean } = {
	IcicleShotgun = true,
	SnowShovel = true,
	CandyCaneAxe = true,
	CandyCaneBlade = true,
}

function EnemyService.Damage(
	self: EnemyService,
	model: Model,
	amount: number,
	attacker: Player?,
	weaponId: string?,
	hitPart: Instance?
): (boolean, number)
	local enemy = self.enemies[model]
	if not enemy or enemy.dead or amount ~= amount or amount <= 0 then
		return false, 0
	end
	if attacker then
		enemy.lastAttacker = attacker
	end
	local filter = self.DamageFilter
	if filter then
		amount = filter(enemy, amount, hitPart)
		if amount <= 0 then
			return false, 0
		end
	end
	if os.clock() < enemy.frozenUntil then
		amount *= enemy.frozenMultiplier -- frozen solid: brittle
	end
	local before = enemy.humanoid.Health
	enemy.humanoid:TakeDamage(amount)
	local dealt = math.max(0, before - enemy.humanoid.Health)
	local killed = enemy.humanoid.Health <= 0
	if enemy.hpBar and enemy.hpFill then
		local ratio = math.clamp(enemy.humanoid.Health / math.max(1, enemy.humanoid.MaxHealth), 0, 1)
		enemy.hpBar.Enabled = (not killed) and ratio < 0.999
		enemy.hpFill.Size = UDim2.fromScale(ratio, 1)
		enemy.hpFill.BackgroundColor3 = if ratio > 0.55
			then Color3.fromRGB(72, 210, 96)
			elseif ratio > 0.25 then Color3.fromRGB(238, 178, 56)
			else Color3.fromRGB(224, 62, 68)
	end
	if not killed and dealt > 0 then
		AnimSignal.Hit(model) -- clients flash, hitstop and flinch
		if not enemy.isBoss then
			self:Slow(model, 0.35, ExpressConfig.HitFeel.StaggerSeconds)
			local attackerRoot = if attacker then RunUtil.GetRoot(attacker) else nil
			if attackerRoot then
				local offset = enemy.root.Position - attackerRoot.Position
				local flat = Vector3.new(offset.X, 0, offset.Z)
				if flat.Magnitude >= 0.01 then
					local dir = flat.Unit
					local impulse = if weaponId and HEAVY_KNOCKBACK_WEAPONS[weaponId]
						then ExpressConfig.HitFeel.HeavyKnockbackImpulse
						else ExpressConfig.HitFeel.KnockbackImpulse
					pcall(function()
						local mass = enemy.root.AssemblyMass
						local effectiveMass = if type(mass) == "number" and mass > 0 then mass else 4
						enemy.root:ApplyImpulse((dir + Vector3.new(0, 0.18, 0)) * impulse * effectiveMass)
					end)
				end
			end
		end
	end
	return killed, dealt
end

-- Snow Globe: ordinary enemies freeze solid (no moving or attacking) for `seconds` and take `multiplier` damage;
-- bosses are slowed instead. Clients show the ice through the model's `Frozen` attribute.
function EnemyService.Freeze(self: EnemyService, model: Model, seconds: number, multiplier: number)
	local enemy = self.enemies[model]
	if not enemy or enemy.dead then
		return
	end
	if enemy.isBoss then
		self:Slow(model, 0.6, seconds)
		return
	end
	local untilTime = os.clock() + seconds
	enemy.frozenUntil = untilTime
	enemy.frozenMultiplier = multiplier
	enemy.stunnedUntil = math.max(enemy.stunnedUntil, untilTime)
	model:SetAttribute("Frozen", true)
	task.delay(seconds, function()
		if enemy.frozenUntil == untilTime and model.Parent then
			model:SetAttribute("Frozen", nil)
		end
	end)
end

function EnemyService.Slow(self: EnemyService, model: Model, factor: number, seconds: number)
	local enemy = self.enemies[model]
	if enemy and not enemy.dead then
		enemy.slowFactor = math.min(enemy.slowFactor, factor)
		if enemy.isBoss then
			enemy.slowFactor = math.max(enemy.slowFactor, 0.85) -- bosses shrug most of it off
		end
		enemy.slowUntil = os.clock() + seconds
	end
end

-- Nearest living enemy to `position` within `range`; optionally requires line of sight.
function EnemyService.FindNearest(
	self: EnemyService,
	position: Vector3,
	range: number,
	needSight: boolean?,
	ignore: Instance? -- the shooter's own model or building, for the line-of-sight ray
): (Model?, BasePart?)
	local best: Enemy? = nil
	local bestDistance = range
	for _, enemy in self.enemies do
		if not enemy.dead then
			local distance = (enemy.root.Position - position).Magnitude
			if distance < bestDistance then
				if not needSight or self:_hasSight(position, enemy.root.Position, enemy.model, ignore) then
					best, bestDistance = enemy, distance
				end
			end
		end
	end
	if best then
		local torso = best.model:FindFirstChild("Torso")
		return best.model, if torso and torso:IsA("BasePart") then torso else best.root
	end
	return nil, nil
end

function EnemyService.GetInRadius(self: EnemyService, position: Vector3, radius: number): { Model }
	local list = {}
	for model, enemy in self.enemies do
		if not enemy.dead and (enemy.root.Position - position).Magnitude <= radius then
			table.insert(list, model)
		end
	end
	return list
end

function EnemyService._hasSight(
	self: EnemyService,
	from: Vector3,
	to: Vector3,
	ignore: Instance?,
	alsoIgnore: Instance?
): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { self.run.enemiesFolder, self.run.npcFolder, self.run.itemsFolder }
	if self.run.train then
		table.insert(exclude, self.run.train.model)
	end
	if ignore then
		table.insert(exclude, ignore)
	end
	if alsoIgnore then
		table.insert(exclude, alsoIgnore)
	end
	for player in self.run.players do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local result = workspace:Raycast(from, to - from, params)
	return result == nil
end

function EnemyService.RegisterAmbush(
	self: EnemyService,
	id: string,
	position: Vector3,
	points: { CFrame },
	kinds: { string },
	radius: number,
	elites: number?
)
	self.ambushes[id] = {
		position = position,
		points = points,
		kinds = kinds,
		radius = radius,
		triggered = false,
		elites = elites or 0,
	}
end

function EnemyService._onDeath(self: EnemyService, enemy: Enemy)
	if enemy.dead then
		return
	end
	enemy.dead = true
	self.count -= 1
	if enemy.hpBar then
		enemy.hpBar.Enabled = false
	end
	local run = self.run
	local keepBody = false
	if not run.ended then
		run.enemiesKilled += 1
		local killer = enemy.lastAttacker
		local killerState = if killer then run.players[killer] else nil
		local nightEvent = if run.dayNight then run.dayNight:GetNightEvent() else "None"
		local eventMult = NIGHT_BOUNTY_BONUS[nightEvent] or 1
		local bounty = enemy.bounty * eventMult * (if killerState then killerState.perks.BountyBonus else 1)
		RunUtil.AddBucks(run, RunUtil.Payout(run, bounty))
		if killerState then
			killerState.kills += 1
		end
		if enemy.isBoss and run.presents then
			run.presents:DropBossPresent(enemy.root.Position)
		end
		local function dropLoot(id: string)
			local drop = ItemFactory.Spawn(run, id, CFrame.new(enemy.root.Position + Vector3.yAxis))
			if drop then
				drop.Anchored = false
				drop.AssemblyLinearVelocity =
					Vector3.new(run.rng:NextNumber(-4, 4), 8, run.rng:NextNumber(-4, 4))
			end
		end
		if enemy.kind == "BountyOutlaw" then
			local anyRun: any = run
			anyRun.bountiesCollected = (anyRun.bountiesCollected or 0) + 1
			dropLoot("CandyBond")
			dropLoot("BanditRifle")
			dropLoot("OutlawBadge")
			RunUtil.Toast(run, `Bounty claimed · {enemy.humanoid.DisplayName}`, "Good")
		elseif
			enemy.def.Ranged
			and not enemy.isBoss
			and run.rng:NextNumber() < ExpressConfig.Trail.RifleDropChance
		then
			dropLoot("BanditRifle")
		end
		if not enemy.isBoss and run.rng:NextNumber() < (if enemy.elite then 0.6 else 0.22) then
			local drop = RunUtil.WeightedPick(run.rng, ExpressConfig.LootTables.EnemyDrop)
			if drop then
				dropLoot(drop)
			end
		end
		if
			not enemy.isBoss
			and (
				(enemy.elite and nightEvent == "CracklingStorm")
				or (
					run.train:GetFuelPercent() < 60
					and (enemy.elite or enemy.kind == "FrostWalker" or enemy.kind == "Nutcracker" or enemy.kind == "Yeti")
					and run.rng:NextNumber() < 0.45
				)
			)
		then
			dropLoot("Coal")
		end
		local leavesRemains = not enemy.isBoss
			and (
				run.train:GetFuelPercent() < 55
				or run.rng:NextNumber() < ExpressConfig.HitFeel.CorpseDropChance
			)
		local onKilled = self.OnEnemyKilled
		if onKilled then
			onKilled(enemy, killer)
		end
		-- Remains: the body itself stays as an icy ragdoll (the torso is the item); the block is the fallback.
		if leavesRemains then
			enemy.model:SetAttribute("Dead", true)
			if RagdollRemains.Convert(run, enemy.model) then
				keepBody = true
			else
				dropLoot("FrozenRemains")
			end
		end
	end
	enemy.model:SetAttribute("Dead", true)
	if not keepBody then
		BuildUtil.FadeAndDestroy(enemy.model, 2)
	end
	task.delay(2.2, function()
		if self.enemies[enemy.model] == enemy then
			self.enemies[enemy.model] = nil
		end
	end)
end

function EnemyService._despawn(self: EnemyService, enemy: Enemy)
	if enemy.dead then
		return
	end
	enemy.dead = true
	self.count -= 1
	self.enemies[enemy.model] = nil
	enemy.model:Destroy()
end

-- Picks a spawn point ahead of (or, when stopped, around) the train, off the track and outside safe zones.
function EnemyService._spawnPoint(self: EnemyService): CFrame?
	local run = self.run
	local rng = run.rng
	local train = run.train
	local z
	if train:IsStopped(3) and rng:NextNumber() < 0.5 then
		z = rng:NextNumber(train:RearZ() - 80, train:FrontZ() + 80)
	else
		z = train:FrontZ() + rng:NextNumber(Spawning.SpawnAheadMin, Spawning.SpawnAheadMax)
	end
	local side = if rng:NextNumber() < 0.5 then -1 else 1
	local x = run.laneX + side * rng:NextNumber(Spawning.SpawnSideMin, Spawning.SpawnSideMax)
	local position = Vector3.new(x, ExpressConfig.Track.GroundY, z)
	if z > ExpressConfig.Track.EndZ or (run.safeZones and run.safeZones:IsSafe(position)) then
		return nil
	end
	-- Not inside a tunnel ridge's rock (World/CrossingBuilder).
	if run.world and run.world:IsInsideRock(position) then
		return nil
	end
	return CFrame.new(position)
end

function EnemyService._ambientSpawns(self: EnemyService, dt: number)
	local run = self.run
	local front = run.train:FrontZ()
	if not run.departedDepot or front <= ExpressConfig.Track.StartZ + 80 then
		return
	end
	-- The first encounter: a small pack of the leg's weakest enemy running at the train from just ahead, in view.
	if not self.firstEncounterDone and front >= ExpressConfig.Track.StartZ + Spawning.FirstEncounterAt then
		self.firstEncounterDone = true
		local ahead = front + Spawning.SpawnAheadMin
		for index = 1, Spawning.FirstEncounterGroup do
			local side = if index % 2 == 0 then -1 else 1
			local position = Vector3.new(
				run.laneX + side * (10 + index * 3),
				ExpressConfig.Track.GroundY,
				ahead + index * 6
			)
			if not (run.safeZones and run.safeZones:IsSafe(position)) then
				self:Spawn("ElfZombie", CFrame.new(position), { forced = true })
			end
		end
		RunUtil.Toast(run, "Krampus's Krew ahead! Grab a weapon and defend the sleigh!", "Warning")
	end
	local isNight = run.dayNight ~= nil and run.dayNight:IsNight()
	local danger = RouteGenerator.LegAt(run.route, front).Danger
	-- Every night after the first comes on a little harder.
	local nightRamp = 1
	if isNight and run.dayNight then
		nightRamp += Spawning.NightDangerStep * math.max(0, (run.dayNight.cycle or 1) - 1)
	end
	local interval = (if isNight then Spawning.NightInterval else Spawning.DayInterval)
		/ (run.diff.SpawnRate * danger.Spawn * nightRamp)
	self.spawnClock += dt
	if self.spawnClock < interval then
		return
	end
	self.spawnClock = 0
	local rng = run.rng
	local variant = RouteGenerator.VariantAt(run.route, front)
	local roster = if isNight then variant.Enemies.Night else variant.Enemies.Day
	local nightEvent = if isNight and run.dayNight then run.dayNight:GetNightEvent() else "None"
	local group = if isNight
		then rng:NextInteger(Spawning.NightGroup[1], Spawning.NightGroup[2])
		else rng:NextInteger(Spawning.DayGroup[1], Spawning.DayGroup[2])
	for _ = 1, group do
		local cf = self:_spawnPoint()
		if cf then
			local kind = RunUtil.WeightedPick(rng, roster) or "ElfZombie"
			if nightEvent == "BlueFrostMoon" and rng:NextNumber() < 0.45 then
				kind = "FrostWalker"
			elseif nightEvent == "CrimsonAurora" and rng:NextNumber() < 0.35 then
				kind = "ShadowElf"
			end
			local trail = ExpressConfig.Trail
			local contract = math.floor((front - trail.BountyStart) / trail.BountySpacing) + 1
			if contract > self.lastBounty then
				local outlaw = self:Spawn("BountyOutlaw", cf, { elite = true })
				if outlaw then
					self.lastBounty = contract
					local name = trail.BountyNames[(contract - 1) % #trail.BountyNames + 1]
					local actor = self.enemies[outlaw]
					actor.humanoid.DisplayName = name
					RunUtil.Fx(run, {
						kind = "FieldNote",
						title = `WANTED · {name}`,
						text = `Spotted ahead of the train. Reward: {actor.bounty} JB and a Candy Bond.`,
					})
				end
				continue
			elseif isNight and rng:NextNumber() < trail.BanditChance then
				kind = "NightBandit"
			end
			local def = ExpressConfig.Enemies[kind]
			local swarm = if def and def.Swarm then rng:NextInteger(def.Swarm[1], def.Swarm[2]) else 1
			for index = 1, swarm do
				local offset = if index == 1
					then CFrame.new()
					else CFrame.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-6, 6))
				self:Spawn(kind, cf * offset)
			end
		end
	end
end

function EnemyService._checkAmbushes(self: EnemyService)
	local run = self.run
	for id, ambush in self.ambushes do
		if not ambush.triggered then
			for player in run.players do
				local root = RunUtil.GetRoot(player)
				if
					root
					and RunUtil.IsUp(run, player)
					and (root.Position - ambush.position).Magnitude <= ambush.radius
				then
					ambush.triggered = true
					local total = RunUtil.ScaleCount(run, #ambush.points)
						+ (if run.dayNight and run.dayNight:IsNight() then 1 else 0)
					for index = 1, total do
						local point = ambush.points[(index - 1) % #ambush.points + 1]
						local kind = ambush.kinds[(index - 1) % #ambush.kinds + 1]
						local jitter = if index > #ambush.points
							then CFrame.new(run.rng:NextNumber(-4, 4), 0, run.rng:NextNumber(-4, 4))
							else CFrame.new()
						self:Spawn(
							kind,
							point * jitter,
							{ forced = true, elite = if index <= ambush.elites then true else nil }
						)
					end
					RunUtil.Toast(run, "Ambush! Something was waiting in there...", "Danger")
					break
				end
			end
		end
		if ambush.triggered then
			self.ambushes[id] = nil
		end
	end
end

type Target = {
	kind: string, -- "Player" | "Car"
	player: Player?,
	car: Model?,
	position: Vector3,
	distance: number,
}

function EnemyService._chooseTarget(self: EnemyService, enemy: Enemy): Target?
	local run = self.run
	local origin = enemy.root.Position
	local aggro = enemy.def.Aggro
	local best: Target? = nil
	for player in run.players do
		if RunUtil.IsUp(run, player) then
			local root = RunUtil.GetRoot(player)
			if root then
				local distance = (root.Position - origin).Magnitude
				if distance <= aggro and (best == nil or distance < (best :: Target).distance) then
					best = {
						kind = "Player",
						player = player,
						car = nil,
						position = root.Position,
						distance = distance,
					}
				end
			end
		end
	end
	local car, carDistance = run.train:GetNearestCar(origin)
	if car and carDistance <= aggro then
		local carTarget = car :: Model
		if
			enemy.kind == "NightBandit"
			or enemy.kind == "BountyOutlaw"
			or best == nil
			or carDistance + 10 < (best :: Target).distance
		then
			local chassis = carTarget.PrimaryPart :: BasePart
			local localPoint = chassis.CFrame:PointToObjectSpace(origin)
			local half = (carTarget:GetAttribute("Length") :: number) / 2
			local edge = chassis.CFrame
				* Vector3.new(math.clamp(localPoint.X, -5.5, 5.5), 0, math.clamp(localPoint.Z, -half, half))
			best = { kind = "Car", player = nil, car = carTarget, position = edge, distance = carDistance }
		end
	end
	return best
end

function EnemyService._fireMusket(self: EnemyService, enemy: Enemy, targetInfo: Target)
	local run = self.run
	local player, car = targetInfo.player, targetInfo.car
	if not player and not car then
		return
	end
	local muzzlePoint = enemy.root.Position + Vector3.new(0, 1.5 * enemy.def.Scale, 0)
	if enemy.kind == "NightBandit" or enemy.kind == "BountyOutlaw" then
		RunUtil.Fx(
			run,
			{ kind = "Tracer", from = muzzlePoint, to = targetInfo.position, weaponId = "Musket" }
		)
	end
	RunUtil.Fx(
		run,
		{ kind = "Telegraph", position = muzzlePoint, radius = 1.5, duration = 0.5, color = "Red" }
	)
	enemy.aimingUntil = os.clock() + 0.6
	AnimSignal.PlayRole(enemy.model, "Shoot", 0.55)
	task.delay(0.55, function()
		if
			enemy.dead
			or run.ended
			or (player and not RunUtil.IsUp(run, player))
			or (car and not car.Parent)
		then
			return
		end
		local target = if player then RunUtil.GetRoot(player) elseif car then car.PrimaryPart else nil
		if not target or (run.safeZones and run.safeZones:IsSafe(target.Position)) then
			return
		end
		local from = enemy.root.Position + Vector3.new(0, 1.5 * enemy.def.Scale, 0)
		local spread = Vector3.new(
			run.rng:NextNumber(-1, 1),
			run.rng:NextNumber(-0.5, 0.5),
			run.rng:NextNumber(-1, 1)
		) * 1.2
		local to = target.Position + spread
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { run.enemiesFolder, run.npcFolder, run.itemsFolder }
		local result = workspace:Raycast(from, (to - from).Unit * (enemy.def.RangedRange or 75) * 1.2, params)
		local hitPoint = if result then result.Position else to
		RunUtil.Fx(run, { kind = "Tracer", from = from, to = hitPoint, weaponId = "Musket" })
		local character = player and player.Character
		if result and player and character and result.Instance:IsDescendantOf(character) then
			CrewService.DamagePlayer(run, player, enemy.damage, from, enemy.def.DisplayName)
		elseif result and car and result.Instance:IsDescendantOf(car) then
			local hit = enemy.damage * enemy.auraDamage
			local breached, through = run.train:DamageCar(car, hit, hitPoint)
			RunUtil.Fx(run, { kind = "CarHit", position = hitPoint })
			if breached and run.passengers then
				run.passengers:DamageCar(car, through * CombatConfig.BreachPassengerDamageFraction)
			end
		end
	end)
end

function EnemyService._slowPlayer(self: EnemyService, player: Player, factor: number)
	local run = self.run
	local humanoid = RunUtil.GetHumanoid(player)
	if not humanoid or not RunUtil.IsUp(run, player) then
		return
	end
	local state = run.players[player]
	if state and state.perks.FrostImmune then
		return
	end
	humanoid.WalkSpeed = RunUtil.WalkSpeedFor(run, player) * factor
	local token = (player:GetAttribute("FrostToken") :: number? or 0) + 1
	player:SetAttribute("FrostToken", token)
	player:SetAttribute("Frosted", true)
	task.delay(2, function()
		if player:GetAttribute("FrostToken") == token then
			player:SetAttribute("Frosted", nil)
			local current = RunUtil.GetHumanoid(player)
			if current and RunUtil.IsUp(run, player) then
				current.WalkSpeed = RunUtil.WalkSpeedFor(run, player)
			end
		end
	end)
end

function EnemyService._attack(self: EnemyService, enemy: Enemy, target: Target, now: number)
	local run = self.run
	if now - enemy.lastAttack < enemy.def.AttackCooldown then
		return
	end
	local reach = enemy.def.Reach
	local lob = enemy.def.Lob
	if
		lob
		and target.kind == "Player"
		and target.player
		and target.distance >= lob.MinRange
		and target.distance <= lob.Range
		and now - enemy.lastLob >= lob.Cooldown
	then
		enemy.lastLob = now
		enemy.lastAttack = now
		self:_lob(enemy, target.position, lob)
		return
	end
	if target.kind == "Player" and target.player then
		local player = target.player :: Player
		if enemy.def.Ranged and target.distance > reach then
			if
				target.distance <= (enemy.def.RangedRange or 0)
				and self:_hasSight(enemy.root.Position, target.position, enemy.model)
			then
				enemy.lastAttack = now
				self:_fireMusket(enemy, target)
			end
			return
		end
		local offset = target.position - enemy.root.Position
		local flatDist = Vector3.new(offset.X, 0, offset.Z).Magnitude
		if flatDist <= reach + 1.5 and math.abs(offset.Y) <= 6.5 then
			enemy.lastAttack = now
			RunUtil.Fx(run, { kind = "Swipe", position = enemy.root.Position, enemy = enemy.kind })
			AnimSignal.PlayRole(enemy.model, "Attack")
			CrewService.DamagePlayer(
				run,
				player,
				enemy.damage * enemy.auraDamage,
				enemy.root.Position,
				enemy.def.DisplayName
			)
			if enemy.def.SlowOnHit then
				self:_slowPlayer(player, enemy.def.SlowOnHit :: number)
			end
		end
	elseif target.kind == "Car" and target.car then
		if
			(enemy.kind == "NightBandit" or enemy.kind == "BountyOutlaw")
			and target.distance <= (enemy.def.RangedRange or 0)
		then
			enemy.lastAttack = now
			self:_fireMusket(enemy, target)
			return
		end
		local offset = target.position - enemy.root.Position
		local flatDist = Vector3.new(offset.X, 0, offset.Z).Magnitude
		if flatDist <= reach + 1.5 and math.abs(offset.Y) <= 6.5 then
			enemy.lastAttack = now
			local car = target.car :: Model
			local hit = enemy.damage * enemy.auraDamage * (enemy.def.CarDamage or 1)
			local breached, through = run.train:DamageCar(car, hit, target.position)
			RunUtil.Fx(run, { kind = "CarHit", position = target.position })
			AnimSignal.PlayRole(enemy.model, "Attack")
			if breached and run.passengers then
				run.passengers:DamageCar(car, through * CombatConfig.BreachPassengerDamageFraction)
			end
		end
	end
end

function EnemyService._board(self: EnemyService, enemy: Enemy, car: Model, leap: boolean)
	local chassis = car.PrimaryPart
	local boardPoint = chassis and chassis:FindFirstChild("BoardPoint")
	if not boardPoint or not boardPoint:IsA("Attachment") then
		return
	end
	local side = if enemy.root.Position.X < self.run.laneX then -1 else 1
	local landing = boardPoint.WorldCFrame
		* CFrame.new(
			side * 2.5,
			NpcBuilder.PivotHeight(enemy.def.Scale) + 0.5,
			self.run.rng:NextNumber(-3, 3)
		)
	enemy.model:PivotTo(landing)
	enemy.root.AssemblyLinearVelocity = Vector3.new(0, 0, self.run.train.speed)
	enemy.lastLeap = os.clock()
	if leap then
		RunUtil.Fx(self.run, { kind = "Leap", position = landing.Position })
		AnimSignal.PlayRole(enemy.model, "Land")
	end
end

-- A lobbed attack (Yeti snowball, Ice Witch frost ring): a ring marks the landing spot, then it lands on
-- whoever is still inside. Moving out of the ring in time dodges it completely.
function EnemyService._lob(self: EnemyService, enemy: Enemy, targetPosition: Vector3, lob: any)
	local run = self.run
	local landing = Vector3.new(targetPosition.X, ExpressConfig.Track.GroundY, targetPosition.Z)
	enemy.busyUntil = os.clock() + 0.8
	AnimSignal.PlayRole(enemy.model, "Lob")
	RunUtil.Fx(run, {
		kind = "Telegraph",
		position = landing,
		radius = lob.Radius,
		duration = lob.Telegraph,
		color = if lob.Slow then "Blue" else "Red",
	})
	RunUtil.Fx(run, {
		kind = "Boulder",
		from = enemy.root.Position + Vector3.new(0, 3 * enemy.def.Scale, 0),
		to = landing,
		duration = lob.Telegraph,
	})
	local damage = lob.Damage * (enemy.damage / math.max(enemy.def.Damage, 1)) * enemy.auraDamage
	table.insert(self.pending, {
		at = os.clock() + lob.Telegraph,
		run = function()
			RunUtil.Fx(run, { kind = "Explosion", position = landing, radius = lob.Radius })
			for player in run.players do
				local root = RunUtil.GetRoot(player)
				if
					root
					and RunUtil.IsUp(run, player)
					and (Vector3.new(root.Position.X, landing.Y, root.Position.Z) - landing).Magnitude
						<= lob.Radius
				then
					CrewService.DamagePlayer(run, player, damage, landing, enemy.def.DisplayName)
					if lob.Slow then
						self:_slowPlayer(player, lob.Slow)
					end
				end
			end
		end,
	})
end

-- Drummer auras, Stealth reveals and due lob impacts, once per AI step.
function EnemyService._stepSpecials(self: EnemyService)
	local run = self.run
	local now = os.clock()
	for index = #self.pending, 1, -1 do
		local item = self.pending[index]
		if now >= item.at then
			table.remove(self.pending, index)
			item.run()
		end
	end
	local drummers = {}
	for _, enemy in self.enemies do
		enemy.auraSpeed = 1
		enemy.auraDamage = 1
		if not enemy.dead and enemy.def.Aura then
			table.insert(drummers, enemy)
		end
	end
	for _, drummer in drummers do
		local aura = drummer.def.Aura :: any
		for _, enemy in self.enemies do
			if
				enemy ~= drummer
				and not enemy.dead
				and not enemy.isBoss
				and (enemy.root.Position - drummer.root.Position).Magnitude <= aura.Radius
			then
				enemy.auraSpeed = math.max(enemy.auraSpeed, aura.Speed)
				enemy.auraDamage = math.max(enemy.auraDamage, aura.Damage)
			end
		end
	end
	for _, enemy in self.enemies do
		if enemy.hidden and not enemy.dead then
			local reveal = enemy.def.Stealth or 0
			for player in run.players do
				local root = RunUtil.GetRoot(player)
				if root and (root.Position - enemy.root.Position).Magnitude <= reveal then
					enemy.hidden = false
					break
				end
			end
			if not enemy.hidden then
				for _, part in enemy.model:GetDescendants() do
					if part:IsA("BasePart") then
						local original = part:GetAttribute("StealthTransparency")
						if type(original) == "number" then
							part.Transparency = original
						end
					end
				end
				RunUtil.Fx(run, { kind = "Poof", position = enemy.root.Position })
			end
		end
	end
end

function EnemyService.Step(self: EnemyService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	self:_ambientSpawns(dt)
	self:_checkAmbushes()
	self:_stepSpecials()

	local now = os.clock()
	local train = run.train
	local trainSpeed = math.abs(train.speed)
	for _, enemy in self.enemies do
		if enemy.dead then
			continue
		end
		local humanoid = enemy.humanoid
		if humanoid.Health <= 0 then
			continue
		end
		local position = enemy.root.Position
		-- Fell out of the world or wandered off: clean up quietly.
		if position.Y < -60 then
			self:_despawn(enemy)
			continue
		end
		if not enemy.isBoss then
			local nearestPlayer = math.huge
			for player in run.players do
				local root = RunUtil.GetRoot(player)
				if root then
					nearestPlayer = math.min(nearestPlayer, (root.Position - position).Magnitude)
				end
			end
			local trainDistance =
				math.min(math.abs(position.Z - train:FrontZ()), math.abs(position.Z - train:RearZ()))
			if position.Z <= train:FrontZ() and position.Z >= train:RearZ() then
				trainDistance = math.abs(position.X - run.laneX)
			end
			if math.min(nearestPlayer, trainDistance) > Spawning.DespawnDistance then
				self:_despawn(enemy)
				continue
			end
			-- Safe Stops no longer make enemies vanish: they may walk up, and the Station Guards shoot them at the
			-- wall (SafeZoneService._stepGuards). Nothing spawns inside SafeRadius, though.
		end

		local isNight = run.dayNight ~= nil and run.dayNight:IsNight()
		local slow = if now < enemy.slowUntil then enemy.slowFactor else 1
		if now >= enemy.slowUntil then
			enemy.slowFactor = 1
		end
		humanoid.WalkSpeed = enemy.baseSpeed
			* slow
			* enemy.speedBoost
			* enemy.auraSpeed
			* (if isNight then 1.15 else 1)
		if now < enemy.stunnedUntil or now < enemy.busyUntil then
			humanoid.WalkSpeed = 0
			humanoid:MoveTo(position)
			enemy.progressAt = now -- holding still on purpose is not being stuck
			continue
		end

		local target = self:_chooseTarget(enemy)
		if enemy.leash and (position - (enemy.leash :: Vector3)).Magnitude > 160 then
			humanoid:MoveTo(enemy.leash :: Vector3)
			continue
		end
		if not target then
			humanoid:MoveTo(position) -- idle
			enemy.progressAt = now
			continue
		end
		local chosen = target :: Target

		-- Board the train only when slow: leapers jump onto a slow train; everyone climbs on a near-stopped train.
		if chosen.kind == "Car" and chosen.car and not enemy.isBoss then
			local onTrain = train:GetCarAtPosition(position, 0.5) ~= nil
			if not onTrain then
				if
					enemy.def.Leaps
					and trainSpeed <= 14
					and chosen.distance <= Spawning.LeapRange
					and now - enemy.lastLeap > Spawning.LeapCooldown
				then
					self:_board(enemy, chosen.car :: Model, true)
					continue
				elseif trainSpeed <= 10 and chosen.distance <= 3 and now - enemy.lastLeap > 3 then
					self:_board(enemy, chosen.car :: Model, false)
					continue
				end
			end
		end

		local holdingFire = enemy.def.Ranged
			and (chosen.kind == "Player" or enemy.kind == "NightBandit" or enemy.kind == "BountyOutlaw")
			and chosen.distance < 30
		if holdingFire or now < enemy.aimingUntil then
			humanoid:MoveTo(position) -- hold position while aiming / shooting
			enemy.progressAt = now
		elseif now < enemy.detourUntil and enemy.detourTarget then
			humanoid:MoveTo(enemy.detourTarget :: Vector3)
		elseif self:_unstick(enemy, chosen, position, now) then
			continue
		else
			humanoid:MoveTo(chosen.position)
		end
		self:_attack(enemy, chosen, now)
	end
end

-- Stuck detection: MoveTo walks straight at its target, so a pine trunk or cabin wall can pin an enemy in place.
-- Returns true when it took over this step (detour, hop, or despawn).
function EnemyService._unstick(
	self: EnemyService,
	enemy: Enemy,
	target: Target,
	position: Vector3,
	now: number
): boolean
	local recovery = ExpressConfig.Recovery
	if (position - enemy.progressPosition).Magnitude >= recovery.StuckProgress then
		enemy.progressPosition = position
		enemy.progressAt = now
		return false
	end
	if target.distance <= enemy.def.Reach + 2 then
		enemy.progressAt = now -- in reach: standing still is attacking, not being stuck
		return false
	end
	local stuckFor = now - enemy.progressAt
	if enemy.isBoss then
		if stuckFor >= recovery.BossUnstickSeconds then
			local toward = Vector3.new(target.position.X - position.X, 0, target.position.Z - position.Z)
			if toward.Magnitude > 0.1 then
				enemy.model:PivotTo(enemy.model:GetPivot() + toward.Unit * 8 + Vector3.new(0, 2, 0))
			end
			enemy.progressAt = now
			enemy.progressPosition = position
			return true
		end
		return false
	end
	if stuckFor >= recovery.StuckDespawnSeconds then
		local crewNear = false
		for player in self.run.players do
			local root = RunUtil.GetRoot(player)
			if root and (root.Position - position).Magnitude < recovery.StuckDespawnCrewDistance then
				crewNear = true
				break
			end
		end
		if not crewNear then
			self:_despawn(enemy)
			return true
		end
	end
	if stuckFor >= recovery.StuckSeconds then
		local toward = Vector3.new(target.position.X - position.X, 0, target.position.Z - position.Z)
		local forward = if toward.Magnitude > 0.1 then toward.Unit else Vector3.new(0, 0, 1)
		local sideways = Vector3.new(-forward.Z, 0, forward.X)
			* (if self.run.rng:NextNumber() < 0.5 then -1 else 1)
		enemy.detourTarget = position + (sideways + forward * 0.4) * recovery.DetourDistance
		enemy.detourUntil = now + recovery.DetourSeconds
		enemy.humanoid.Jump = true
		enemy.humanoid:MoveTo(enemy.detourTarget :: Vector3)
		-- Give the detour a fair chance before calling it stuck again (but keep the despawn clock running).
		enemy.progressPosition = position
		return true
	end
	return false
end

-- The cowcatcher: ordinary enemies the locomotive front swept through this frame take speed-scaled damage and
-- are thrown clear of the rails (moving an anchored train by CFrame would otherwise clip or fling them).
function EnemyService.Plow(self: EnemyService, fromZ: number, toZ: number, speed: number): number
	local train = ExpressConfig.Train
	if math.abs(speed) < train.PlowMinSpeed then
		return 0
	end
	local laneX = self.run.laneX
	local low, high = math.min(fromZ, toZ) - 1, math.max(fromZ, toZ) + 2
	local damage = train.PlowDamage * math.clamp(math.abs(speed) / train.Speeds.FULL, 0.3, 1.2)
	local count = 0
	for model, enemy in self.enemies do
		if not enemy.dead and not enemy.isBoss then
			local position = enemy.root.Position
			if
				math.abs(position.X - laneX) <= train.PlowHalfWidth
				and position.Z >= low
				and position.Z <= high
				and position.Y < train.RootHeight + 6
			then
				count += 1
				local side = if position.X >= laneX then 1 else -1
				enemy.model:PivotTo(
					CFrame.new(
						laneX + side * (train.PlowHalfWidth + 6),
						position.Y + 1,
						position.Z + math.sign(speed) * 4
					)
				)
				RunUtil.Fx(self.run, { kind = "CarHit", position = position })
				self:Damage(model, damage, nil, "Cowcatcher")
			end
		end
	end
	return count
end

-- The locomotive horn: ordinary enemies in range bolt away from `origin` for a moment. Returns how many fled.
function EnemyService.Scare(self: EnemyService, origin: Vector3, radius: number, seconds: number): number
	local now = os.clock()
	local count = 0
	for _, enemy in self.enemies do
		if not enemy.dead and not enemy.isBoss then
			local offset = enemy.root.Position - origin
			local flat = Vector3.new(offset.X, 0, offset.Z)
			if flat.Magnitude <= radius then
				local away = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(1, 0, 0)
				enemy.detourTarget = enemy.root.Position + away * 30
				enemy.detourUntil = now + seconds
				enemy.humanoid:MoveTo(enemy.detourTarget :: Vector3)
				count += 1
			end
		end
	end
	return count
end

-- ClientDelta carry mode: enemies standing on a car move with the train (there is no conveyor velocity).
function EnemyService.CarryRiders(self: EnemyService, deltaZ: number)
	local train = self.run.train
	for _, enemy in self.enemies do
		if not enemy.dead then
			local position = enemy.root.Position
			if position.Y > ExpressConfig.Train.RootHeight and train:GetCarAtPosition(position, 0.5) then
				enemy.model:PivotTo(enemy.model:GetPivot() + Vector3.new(0, 0, deltaZ))
			end
		end
	end
end

function EnemyService.ClearNonBosses(self: EnemyService)
	for _, enemy in self.enemies do
		if not enemy.isBoss then
			self:_despawn(enemy)
		end
	end
end

function EnemyService.Destroy(self: EnemyService)
	for _, enemy in self.enemies do
		enemy.dead = true
		enemy.model:Destroy()
	end
	table.clear(self.enemies)
	table.clear(self.ambushes)
	table.clear(self.pending)
	self.count = 0
end

return EnemyService
