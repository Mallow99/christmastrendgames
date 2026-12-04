--!strict
-- Snowball turrets: deployable by players (Snowball Turret tool) and mounted on Armored Turret Flatbeds.
-- Each turret auto-targets the nearest enemy in range with line of sight, deals damage and slows the target.

local NpcBuilder = require(script.Parent.NpcBuilder)
local AssetRegistry = require(game:GetService("ReplicatedStorage").AssetRegistry)
local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local RunUtil = require(script.Parent.RunUtil)
local WeaponFactory = require(script.Parent.WeaponFactory)

local TurretConfig = ExpressConfig.Turret

local TurretService = {}
TurretService.__index = TurretService

type Turret = {
	model: Model,
	base: BasePart,
	barrel: BasePart,
	swivel: Motor6D?,
	owner: Player?,
	health: number,
	cooldown: number,
	mounted: boolean,
	superchargedUntil: number,
	chargeLight: PointLight?,
	repairPrompt: ProximityPrompt?,
}

type Watch = {
	parent: Model,
	feet: CFrame,
	kind: "Station" | "Town",
	health: number,
	cooldown: number,
	model: Model?,
	muzzle: Attachment?,
}

type Fields = {
	run: RunUtil.Run,
	turrets: { Turret },
	watches: { [string]: Watch },
	folder: Folder,
}

export type TurretService = typeof(setmetatable({} :: Fields, TurretService))

function TurretService.new(run: RunUtil.Run): TurretService
	local folder = Instance.new("Folder")
	folder.Name = "Turrets"
	folder.Parent = run.folder
	return setmetatable({ run = run, turrets = {}, watches = {}, folder = folder } :: Fields, TurretService)
end

function TurretService.Count(self: TurretService): number
	return #self.turrets
end

-- Places a turret at `cf` (its base on the surface). If `weldTo` is given (a car chassis) it rides the train.
function TurretService.Deploy(self: TurretService, cf: CFrame, weldTo: BasePart?, owner: Player?): Model?
	if #self.turrets >= TurretConfig.MaxPerRun then
		if owner then
			RunUtil.ToastTo(owner, `Turret limit reached ({TurretConfig.MaxPerRun}).`, "Warning")
		end
		return nil
	end
	local upright = CFrame.new(cf.Position) * CFrame.Angles(0, select(2, cf:ToOrientation()), 0)
	local model, base, barrel = WeaponFactory.BuildTurret(upright, weldTo == nil)
	model:SetAttribute("ExpressTurret", true)
	model:SetAttribute("Health", TurretConfig.MaxHealth)
	model.Parent = if weldTo then weldTo.Parent else self.folder
	if weldTo then
		BuildUtil.Weld(weldTo, base, "TurretMountWeld")
		base.Anchored = false
	end
	local swivel = base:FindFirstChild("Swivel")
	local chargeLight = Instance.new("PointLight")
	chargeLight.Name = "SuperchargeLight"
	chargeLight.Color = BuildUtil.Palette.Gold
	chargeLight.Brightness = 0
	chargeLight.Range = 14
	chargeLight.Enabled = false
	chargeLight.Parent = barrel
	local repairPrompt =
		BuildUtil.Prompt(base, "Repair Turret (+40 HP)", "Snowball Turret", 0.6, Enum.KeyCode.E, 10)
	repairPrompt.Name = "RepairPrompt"
	repairPrompt.Enabled = false
	local entry: Turret = {
		model = model,
		base = base,
		barrel = barrel,
		swivel = if swivel and swivel:IsA("Motor6D") then swivel else nil,
		owner = owner,
		health = TurretConfig.MaxHealth,
		cooldown = 0,
		mounted = weldTo ~= nil,
		superchargedUntil = 0,
		chargeLight = chargeLight,
		repairPrompt = repairPrompt,
	}
	repairPrompt.Triggered:Connect(function(player)
		if RunUtil.IsUp(self.run, player) then
			self:RepairTurret(model, 40)
		end
	end)
	table.insert(self.turrets, entry)
	return model
end

function TurretService.Supercharge(
	self: TurretService,
	position: Vector3,
	radius: number,
	duration: number
): number
	local untilTime = os.clock() + duration
	local count = 0
	for _, turret in self.turrets do
		if turret.model.Parent and (turret.base.Position - position).Magnitude <= radius then
			turret.superchargedUntil = math.max(turret.superchargedUntil, untilTime)
			turret.model:SetAttribute("Supercharged", true)
			if turret.chargeLight then
				turret.chargeLight.Brightness = 2.4
				turret.chargeLight.Enabled = true
			end
			RunUtil.Fx(self.run, { kind = "Weld", position = turret.barrel.Position })
			count += 1
		end
	end
	return count
end

function TurretService.RepairTurret(self: TurretService, model: Model, amount: number): boolean
	if amount <= 0 then
		return false
	end
	for _, turret in self.turrets do
		if turret.model == model then
			if turret.health >= TurretConfig.MaxHealth then
				return false
			end
			turret.health = math.min(TurretConfig.MaxHealth, turret.health + amount)
			model:SetAttribute("Health", turret.health)
			if turret.repairPrompt then
				turret.repairPrompt.Enabled = turret.health < TurretConfig.MaxHealth
			end
			RunUtil.Fx(self.run, { kind = "Heal", position = turret.base.Position })
			return true
		end
	end
	return false
end

function TurretService.DamageTurret(self: TurretService, model: Model, amount: number)
	for index, turret in self.turrets do
		if turret.model == model then
			turret.health -= amount
			model:SetAttribute("Health", math.max(0, turret.health))
			if turret.repairPrompt then
				turret.repairPrompt.Enabled = turret.health > 0 and turret.health < TurretConfig.MaxHealth
			end
			if turret.health <= 0 then
				table.remove(self.turrets, index)
				RunUtil.Fx(self.run, { kind = "Explosion", position = turret.base.Position, radius = 6 })
				model:Destroy()
			end
			return
		end
	end
end

-- Splash damage to turrets (boss slams, bombs).
function TurretService.DamageArea(self: TurretService, position: Vector3, radius: number, amount: number)
	for _, turret in table.clone(self.turrets) do
		if (turret.base.Position - position).Magnitude <= radius then
			self:DamageTurret(turret.model, amount)
		end
	end
end

local function spawnWatch(watch: Watch)
	local def = ExpressConfig.Stops.Defenders[watch.kind]
	local template =
		AssetRegistry.Find("Characters", if watch.kind == "Station" then "StationGuard" else "TownDeputy")
	local rig: Model
	if template then
		rig = template:Clone()
		rig:PivotTo(watch.feet * CFrame.new(0, NpcBuilder.PivotHeight(1), 0))
	else
		rig = NpcBuilder.Build(
			{
				name = def.Name,
				scale = 1,
				skin = BuildUtil.Palette.Skin,
				shirt = if watch.kind == "Station"
					then BuildUtil.Palette.DeepGreen
					else BuildUtil.Palette.Wood,
				pants = BuildUtil.Palette.DarkWood,
				hat = "ElfHat",
				hatColor = BuildUtil.Palette.Red,
				humanoid = false,
			},
			watch.feet
		)
	end
	rig.Name = def.Name
	local arm = rig:FindFirstChild("Right Arm") :: BasePart
	local rifle = WeaponFactory.Create("CandyCaneRifle")
	local handle = rifle:FindFirstChild("Handle") :: BasePart
	local grip = arm.CFrame * CFrame.new(0, -0.7, -0.8)
	for _, part in rifle:GetDescendants() do
		if part:IsA("BasePart") then
			part.CFrame = grip * part.CFrame
			part.CanQuery = false
		end
	end
	BuildUtil.Weld(arm, handle, "RifleGrip")
	rifle.Parent = rig
	rig:SetAttribute("Defender", watch.kind)
	rig:SetAttribute("Health", watch.health)
	rig.Parent = watch.parent
	watch.model = rig
	watch.muzzle = handle:FindFirstChild("Muzzle") :: Attachment
end

function TurretService.Watch(
	self: TurretService,
	parent: Model,
	feet: CFrame,
	kind: "Station" | "Town",
	id: string
)
	local previous = self.watches[id]
	local watch: Watch = {
		parent = parent,
		feet = feet,
		kind = kind,
		health = if previous then previous.health else ExpressConfig.Stops.Defenders[kind].HP,
		cooldown = 0,
		model = nil,
		muzzle = nil,
	}
	self.watches[id] = watch
	if watch.health > 0 then
		spawnWatch(watch)
	end
end

function TurretService.RecoverDeputies(self: TurretService)
	for _, watch in self.watches do
		if watch.kind == "Town" and watch.health <= 0 then
			watch.health = ExpressConfig.Stops.Defenders.Town.HP
			if watch.parent.Parent then
				spawnWatch(watch)
			end
		end
	end
end

-- Both deployables and stop defenders pass enemy models from FindNearest into this single hit/effect path.
local function fire(
	run: RunUtil.Run,
	target: Model,
	origin: Vector3,
	aim: Vector3,
	damage: number,
	owner: Player?,
	weapon: string
)
	run.enemies:Damage(target, damage, owner, weapon)
	RunUtil.Fx(run, { kind = "Tracer", from = origin, to = aim, weaponId = weapon })
end

local function stepWatch(run: RunUtil.Run, watch: Watch, dt: number)
	local rig, muzzle = watch.model, watch.muzzle
	if not rig or not muzzle or not rig.Parent or not rig.PrimaryPart then
		return
	end
	local def = ExpressConfig.Stops.Defenders[watch.kind]
	local root = rig.PrimaryPart
	if def.Killable then
		for _, enemy in run.enemies:GetInRadius(root.Position, ExpressConfig.Stops.DeputyThreatRange) do
			local mob = enemy.PrimaryPart
			if mob and run.enemies:_hasSight(mob.Position, root.Position, rig, true) then
				watch.health = math.max(0, watch.health - dt * ExpressConfig.Stops.DeputyDamagePerSecond)
			end
		end
		rig:SetAttribute("Health", watch.health)
		if watch.health <= 0 then
			rig:Destroy()
			watch.model = nil
			watch.muzzle = nil
			return
		end
	end
	watch.cooldown -= dt
	if watch.cooldown > 0 then
		return
	end
	watch.cooldown = ExpressConfig.Stops.DefenderRetry
	local target, part = run.enemies:FindNearest(root.Position, def.Range, true, rig)
	if not target or not part then
		return
	end
	local horizontal = Vector3.new(part.Position.X, root.Position.Y, part.Position.Z)
	if (horizontal - root.Position).Magnitude > 0.01 then
		rig:PivotTo(CFrame.lookAt(root.Position, horizontal))
	end
	local origin = muzzle.WorldPosition
	if
		not run.enemies:_hasSight(root.Position, origin, rig, true)
		or not run.enemies:_hasSight(origin, part.Position, rig, true)
	then
		return
	end
	fire(run, target, origin, part.Position, def.Damage, nil, "StopRifle")
	watch.cooldown = def.Interval
end

function TurretService.Step(self: TurretService, dt: number)
	local run = self.run
	if run.ended or not run.enemies then
		return
	end
	for _, watch in self.watches do
		stepWatch(run, watch, dt)
	end
	local now = os.clock()
	for index = #self.turrets, 1, -1 do
		local turret = self.turrets[index]
		if not turret.model.Parent then
			table.remove(self.turrets, index)
			continue
		end
		local charged = now < turret.superchargedUntil
		if not charged and turret.model:GetAttribute("Supercharged") then
			turret.model:SetAttribute("Supercharged", nil)
			if turret.chargeLight then
				turret.chargeLight.Brightness = 0
				turret.chargeLight.Enabled = false
			end
		end
		turret.cooldown -= dt
		if turret.cooldown > 0 then
			continue
		end
		local origin = turret.barrel.Position
		local target, targetPart = run.enemies:FindNearest(origin, TurretConfig.Range, true)
		if target and targetPart then
			turret.cooldown = if charged then TurretConfig.FireInterval * 0.5 else TurretConfig.FireInterval
			local aimPoint = targetPart.Position
			if turret.swivel then
				local localTarget = turret.base.CFrame:PointToObjectSpace(aimPoint)
				local yaw = math.atan2(-localTarget.X, -localTarget.Z)
				turret.swivel.C0 = CFrame.new(0, 1.8, 0) * CFrame.Angles(0, yaw, 0)
			end
			local ownerState = if turret.owner then run.players[turret.owner] else nil
			local damage = TurretConfig.Damage
				* (if ownerState then ownerState.perks.TurretDamage else 1)
				* (if charged then 1.35 else 1)
			fire(run, target, origin, aimPoint, damage, turret.owner, "SnowballTurret")
			run.enemies:Slow(target, TurretConfig.SlowFactor, TurretConfig.SlowSeconds)
		else
			turret.cooldown = 0.3
		end
	end
end

function TurretService.Destroy(self: TurretService)
	for _, turret in self.turrets do
		turret.model:Destroy()
	end
	for _, watch in self.watches do
		if watch.model then
			watch.model:Destroy()
		end
	end
	table.clear(self.watches)
	table.clear(self.turrets)
	self.folder:Destroy()
end

return TurretService
