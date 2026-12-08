--!strict
-- Snowball turrets: deployable by players (Snowball Turret tool) and mounted on the Armored Caboose (always the last
-- car) and Armored Turret Flatbeds. With Turret.Manned (playtest 1), a turret fires only when a player sits in its
-- gunner's seat and aims (ManualFire): shots leave the barrel and need line of sight. Unmanned, it is idle.
-- Without Manned, each turret auto-targets the nearest enemy in range with line of sight.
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
	seat: Seat?,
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
	local seat: Seat? = nil
	if TurretConfig.Manned then
		-- The gunner sits behind the gun (the barrel points along -Z).
		local gunnerSeat = Instance.new("Seat")
		gunnerSeat.Name = "TurretSeat"
		gunnerSeat.Size = Vector3.new(2, 0.5, 1.8)
		gunnerSeat.CFrame = upright * CFrame.new(0, 0.6, 2.6)
		gunnerSeat.Color = BuildUtil.Palette.DeepRed
		gunnerSeat.Material = Enum.Material.Fabric
		gunnerSeat.Anchored = false
		gunnerSeat.Massless = true
		gunnerSeat.Parent = model
		BuildUtil.Weld(base, gunnerSeat, "TurretSeatWeld")
		seat = gunnerSeat
	end
	local repairPrompt =
		BuildUtil.Prompt(base, "Repair Turret (+40 HP)", "Snowball Turret", 0.6, Enum.KeyCode.E, 10)
	repairPrompt.Name = "RepairPrompt"
	repairPrompt.Enabled = false
	local entry: Turret = {
		model = model,
		base = base,
		barrel = barrel,
		seat = seat,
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

local function aimSwivel(turret: Turret, aimPoint: Vector3)
	if turret.swivel then
		local localTarget = turret.base.CFrame:PointToObjectSpace(aimPoint)
		local yaw = math.atan2(-localTarget.X, -localTarget.Z)
		turret.swivel.C0 = CFrame.new(0, 1.8, 0) * CFrame.Angles(0, yaw, 0)
	end
end

local function damageFor(run: RunUtil.Run, turret: Turret, owner: Player?): number
	local ownerState = if owner then run.players[owner] else nil
	local charged = os.clock() < turret.superchargedUntil
	return TurretConfig.Damage
		* (if ownerState then ownerState.perks.TurretDamage else 1)
		* (if charged then 1.35 else 1)
end

function TurretService.GunnerOf(_self: TurretService, turret: Model): Player?
	local seat = turret:FindFirstChild("TurretSeat")
	local occupant = if seat and seat:IsA("Seat") then seat.Occupant else nil
	local character = occupant and occupant.Parent
	return if character then game:GetService("Players"):GetPlayerFromCharacter(character) else nil
end

-- A shot from the turret `player` is manning, along `direction`. The shot starts at the barrel and stops at the
-- first solid thing in the way (playtest: beams went through the cab and the crew). Returns whether it fired.
function TurretService.ManualFire(self: TurretService, player: Player, direction: Vector3): boolean
	local run = self.run
	if run.ended or not run.enemies or direction.Magnitude < 0.5 or direction ~= direction then
		return false
	end
	local humanoid = RunUtil.GetHumanoid(player)
	local turret: Turret? = nil
	for _, each in self.turrets do
		if each.seat and humanoid and each.seat.Occupant == humanoid and each.model.Parent then
			turret = each
			break
		end
	end
	if not turret or turret.cooldown > 0 then
		return false
	end
	local aim = direction.Unit
	local origin = turret.barrel.Position
	local charged = os.clock() < turret.superchargedUntil
	turret.cooldown = if charged then TurretConfig.FireInterval * 0.5 else TurretConfig.FireInterval
	local ignore: { Instance } = { turret.model }
	for other in run.players do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(origin, aim * TurretConfig.Range, params)
	local target = if hit then run.enemies:FromPart(hit.Instance) else nil
	local targetPart = if target and hit then hit.Instance :: BasePart else nil
	if not target then
		-- Aim assist: the enemy closest to the aim line within a small cone, if nothing blocks the way to it.
		local best, bestAngle = nil, math.rad(TurretConfig.AimAssistDegrees)
		for _, candidate in run.enemies:GetInRadius(origin, TurretConfig.Range) do
			local part = candidate.PrimaryPart
			if part then
				local toward = part.Position - origin
				local angle = math.acos(math.clamp(toward.Unit:Dot(aim), -1, 1))
				if angle < bestAngle then
					local blocked = workspace:Raycast(origin, toward, params)
					if not blocked or run.enemies:FromPart(blocked.Instance) == candidate then
						best, bestAngle = candidate, angle
					end
				end
			end
		end
		target = best
		targetPart = if best then best.PrimaryPart else nil
	end
	if target and targetPart then
		aimSwivel(turret, targetPart.Position)
		TurretService.Fire(
			run,
			origin,
			target,
			targetPart,
			damageFor(run, turret, player),
			player,
			"SnowballTurret"
		)
		run.enemies:Slow(target, TurretConfig.SlowFactor, TurretConfig.SlowSeconds)
	else
		local stop = if hit then hit.Position else origin + aim * TurretConfig.Range
		aimSwivel(turret, stop)
		RunUtil.Fx(run, { kind = "Tracer", from = origin, to = stop, weaponId = "SnowballTurret" })
	end
	return true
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
		if turret.cooldown > 0 or TurretConfig.Manned then
			continue -- a manned turret fires only through ManualFire
		end
		local origin = turret.barrel.Position
		local target, targetPart = TurretService.Acquire(run, origin, TurretConfig.Range)
		if target and targetPart then
			turret.cooldown = if charged then TurretConfig.FireInterval * 0.5 else TurretConfig.FireInterval
			aimSwivel(turret, targetPart.Position)
			TurretService.Fire(
				run,
				origin,
				target,
				targetPart,
				damageFor(run, turret, turret.owner),
				turret.owner,
				"SnowballTurret"
			)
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
