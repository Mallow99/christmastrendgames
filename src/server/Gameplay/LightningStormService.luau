--!strict
-- Blizzard lightning strikes during CracklingStorm nights (Dead Rails Lightning Rod loop).
-- Strikes telegraph on exposed ground/roofs before hitting nearby players, unless a welded or placed
-- LightningRod within range diverts the bolt harmlessly and supercharges nearby Snowball Turrets.

local CrewService = require(script.Parent.CrewService)
local RunUtil = require(script.Parent.RunUtil)

export type StormOptions = {
	interval: number?,
	telegraph: number?,
	damage: number?,
	rodRadius: number?,
	superchargeRadius: number?,
	superchargeDuration: number?,
}

type PendingBolt = {
	remaining: number,
	position: Vector3,
}

type Fields = {
	run: RunUtil.Run,
	interval: number,
	telegraph: number,
	damage: number,
	rodRadius: number,
	superchargeRadius: number,
	superchargeDuration: number,
	clock: number,
	forceActive: boolean,
	pending: { PendingBolt },
	strikesDiverted: number,
	strikesLanded: number,
}

local LightningStormService = {}
LightningStormService.__index = LightningStormService

export type LightningStormService = typeof(setmetatable({} :: Fields, LightningStormService))

local STRIKE_RADIUS = 6.5

local function spawnBoltVisual(parent: Instance, targetPos: Vector3, diverted: boolean)
	local bolt = Instance.new("Part")
	bolt.Name = "ExpressLightningBolt"
	bolt.Anchored = true
	bolt.CanCollide = false
	bolt.CanQuery = false
	bolt.CanTouch = false
	bolt.CastShadow = false
	bolt.Material = Enum.Material.Neon
	bolt.Color = if diverted then Color3.fromRGB(255, 224, 96) else Color3.fromRGB(130, 225, 255)
	local height = 80
	bolt.Size = Vector3.new(if diverted then 1.1 else 1.5, height, if diverted then 1.1 else 1.5)
	bolt.CFrame = CFrame.new(targetPos + Vector3.new(0, height * 0.5, 0))
	bolt.Parent = parent
	task.delay(0.25, function()
		if bolt.Parent then
			bolt:Destroy()
		end
	end)
end

function LightningStormService.new(run: RunUtil.Run, opts: StormOptions?): LightningStormService
	local cfg: StormOptions = opts or {}
	return setmetatable(
		{
			run = run,
			interval = cfg.interval or 11,
			telegraph = cfg.telegraph or 1.4,
			damage = cfg.damage or 28,
			rodRadius = cfg.rodRadius or 55,
			superchargeRadius = cfg.superchargeRadius or 35,
			superchargeDuration = cfg.superchargeDuration or 18,
			clock = 0,
			forceActive = false,
			pending = {},
			strikesDiverted = 0,
			strikesLanded = 0,
		} :: Fields,
		LightningStormService
	)
end

function LightningStormService.SetForceActive(self: LightningStormService, active: boolean)
	self.forceActive = active
end

function LightningStormService.IsActive(self: LightningStormService): boolean
	if self.forceActive then
		return true
	end
	local run = self.run
	if not run.dayNight or not run.dayNight:IsNight() then
		return false
	end
	return run.dayNight:GetNightEvent() == "CracklingStorm"
end

function LightningStormService.FindRodNear(self: LightningStormService, position: Vector3): BasePart?
	local run = self.run
	local best: BasePart? = nil
	local bestDist = self.rodRadius
	local containers: { Instance? } = {
		if run.train then run.train.model else nil,
		run.itemsFolder,
	}
	for _, container in containers do
		if container then
			for _, desc in container:GetDescendants() do
				if
					desc:IsA("BasePart")
					and (desc:GetAttribute("LightningRod") == true or desc.Name == "LightningRod")
				then
					local dist = (desc.Position - position).Magnitude
					if dist <= bestDist then
						bestDist = dist
						best = desc
					end
				end
			end
		end
	end
	return best
end

function LightningStormService._divertToRod(self: LightningStormService, rod: BasePart)
	local run = self.run
	self.strikesDiverted += 1
	spawnBoltVisual(run.folder, rod.Position, true)
	RunUtil.Fx(run, { kind = "Explosion", position = rod.Position, radius = 8 })
	RunUtil.Fx(run, { kind = "Lightning", position = rod.Position, diverted = true })
	local charged = 0
	if run.turrets then
		charged = (run.turrets :: any):Supercharge(
			rod.Position,
			self.superchargeRadius,
			self.superchargeDuration
		)
	end
	if charged > 0 then
		RunUtil.Toast(run, `Lightning Rod absorbed the strike — {charged} turret(s) SUPERCHARGED!`, "Good")
	else
		RunUtil.Toast(run, "Lightning Rod safely grounded a storm strike!", "Good")
	end
end

function LightningStormService._pickTarget(self: LightningStormService): Vector3?
	local run = self.run
	local candidates: { Vector3 } = {}
	for player in run.players do
		local root = RunUtil.GetRoot(player)
		if
			root
			and RunUtil.IsUp(run, player)
			and not (run.safeZones and run.safeZones:IsSafe(root.Position))
		then
			table.insert(candidates, root.Position)
		end
	end
	if #candidates > 0 then
		return candidates[run.rng:NextInteger(1, #candidates)]
	end
	if run.train then
		local loco = run.train:GetLocomotive()
		if loco and loco.PrimaryPart then
			return loco.PrimaryPart.Position + Vector3.new(0, 6, 0)
		end
	end
	return nil
end

function LightningStormService.TriggerStrike(self: LightningStormService, targetPos: Vector3?): string
	local run = self.run
	if run.ended then
		return "Skipped"
	end
	local pos = targetPos or self:_pickTarget()
	if not pos then
		return "Skipped"
	end
	if run.safeZones and run.safeZones:IsSafe(pos) then
		return "Skipped"
	end
	local rod = self:FindRodNear(pos)
	if rod then
		self:_divertToRod(rod)
		return "Diverted"
	end
	RunUtil.Fx(run, {
		kind = "Telegraph",
		position = pos,
		radius = STRIKE_RADIUS,
		duration = self.telegraph,
		color = "Blue",
	})
	table.insert(self.pending, {
		remaining = self.telegraph,
		position = pos,
	})
	return "Telegraphed"
end

function LightningStormService._impact(self: LightningStormService, impactPos: Vector3)
	local run = self.run
	if run.ended then
		return
	end
	local rod = self:FindRodNear(impactPos)
	if rod then
		self:_divertToRod(rod)
		return
	end
	self.strikesLanded += 1
	spawnBoltVisual(run.folder, impactPos, false)
	RunUtil.Fx(run, { kind = "Explosion", position = impactPos, radius = STRIKE_RADIUS })
	RunUtil.Fx(run, { kind = "Lightning", position = impactPos, diverted = false })
	for player in run.players do
		local root = RunUtil.GetRoot(player)
		if
			root
			and RunUtil.IsUp(run, player)
			and not (run.safeZones and run.safeZones:IsSafe(root.Position))
			and (root.Position - impactPos).Magnitude <= STRIKE_RADIUS
		then
			CrewService.DamagePlayer(run, player, self.damage, impactPos, "Lightning")
		end
	end
end

function LightningStormService.Step(self: LightningStormService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	for index = #self.pending, 1, -1 do
		local bolt = self.pending[index]
		bolt.remaining -= dt
		if bolt.remaining <= 0 then
			table.remove(self.pending, index)
			self:_impact(bolt.position)
		end
	end
	if not self:IsActive() then
		self.clock = 0
		return
	end
	self.clock += dt
	if self.clock >= self.interval then
		self.clock = 0
		self:TriggerStrike(nil)
	end
end

function LightningStormService.Destroy(self: LightningStormService)
	table.clear(self.pending)
end

return LightningStormService
