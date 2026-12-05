--!strict
-- Snowball turrets: deployable by players (Snowball Turret tool) and mounted on Armored Turret Flatbeds.
-- Each turret auto-targets the nearest enemy in range with line of sight, deals damage and slows the target.
-- The Safe Stops' Station Guards (World/SafeZoneService) aim and fire through the same Acquire and Fire.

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

type Fields = {
	run: RunUtil.Run,
	turrets: { Turret },
	folder: Folder,
}

export type TurretService = typeof(setmetatable({} :: Fields, TurretService))

function TurretService.new(run: RunUtil.Run): TurretService
	local folder = Instance.new("Folder")
	folder.Name = "Turrets"
	folder.Parent = run.folder
	return setmetatable({ run = run, turrets = {}, folder = folder } :: Fields, TurretService)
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

-- The nearest enemy within `range` of `origin` that can be seen from it (`ignore`: the shooter's own model or
-- building, which the line-of-sight ray passes through). Only enemies are candidates, never players.
function TurretService.Acquire(
	run: RunUtil.Run,
	origin: Vector3,
	range: number,
	ignore: Instance?
): (Model?, BasePart?)
	if not run.enemies then
		return nil, nil
	end
	return run.enemies:FindNearest(origin, range, true, ignore)
end

-- One shot from `origin` at an acquired enemy: damage and a tracer.
function TurretService.Fire(
	run: RunUtil.Run,
	origin: Vector3,
	target: Model,
	targetPart: BasePart,
	damage: number,
	owner: Player?,
	weaponId: string
)
	if not run.enemies then
		return
	end
	run.enemies:Damage(target, damage, owner, weaponId)
	RunUtil.Fx(run, { kind = "Tracer", from = origin, to = targetPart.Position, weaponId = weaponId })
end

function TurretService.Step(self: TurretService, dt: number)
	local run = self.run
	if run.ended or not run.enemies then
		return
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
		local target, targetPart = TurretService.Acquire(run, origin, TurretConfig.Range)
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
			TurretService.Fire(run, origin, target, targetPart, damage, turret.owner, "SnowballTurret")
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
	table.clear(self.turrets)
	self.folder:Destroy()
end

return TurretService
