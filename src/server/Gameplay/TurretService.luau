--!strict
-- Snowball turrets: deployable by players (Snowball Turret tool) and mounted on Armored Turret Flatbeds.
-- Each turret auto-targets the nearest enemy in range with line of sight, deals damage and slows the target.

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
	table.insert(self.turrets, {
		model = model,
		base = base,
		barrel = barrel,
		swivel = if swivel and swivel:IsA("Motor6D") then swivel else nil,
		owner = owner,
		health = TurretConfig.MaxHealth,
		cooldown = 0,
		mounted = weldTo ~= nil,
	})
	return model
end

function TurretService.DamageTurret(self: TurretService, model: Model, amount: number)
	for index, turret in self.turrets do
		if turret.model == model then
			turret.health -= amount
			model:SetAttribute("Health", math.max(0, turret.health))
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

function TurretService.Step(self: TurretService, dt: number)
	local run = self.run
	if run.ended or not run.enemies then
		return
	end
	for index = #self.turrets, 1, -1 do
		local turret = self.turrets[index]
		if not turret.model.Parent then
			table.remove(self.turrets, index)
			continue
		end
		turret.cooldown -= dt
		if turret.cooldown > 0 then
			continue
		end
		local origin = turret.barrel.Position
		local target, targetPart = run.enemies:FindNearest(origin, TurretConfig.Range, true)
		if target and targetPart then
			turret.cooldown = TurretConfig.FireInterval
			local aimPoint = targetPart.Position
			if turret.swivel then
				local localTarget = turret.base.CFrame:PointToObjectSpace(aimPoint)
				local yaw = math.atan2(-localTarget.X, -localTarget.Z)
				turret.swivel.C0 = CFrame.new(0, 1.8, 0) * CFrame.Angles(0, yaw, 0)
			end
			local ownerState = if turret.owner then run.players[turret.owner] else nil
			local damage = TurretConfig.Damage * (if ownerState then ownerState.perks.TurretDamage else 1)
			run.enemies:Damage(target, damage, turret.owner, "SnowballTurret")
			run.enemies:Slow(target, TurretConfig.SlowFactor, TurretConfig.SlowSeconds)
			RunUtil.Fx(run, { kind = "Tracer", from = origin, to = aimPoint, weaponId = "SnowballTurret" })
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
