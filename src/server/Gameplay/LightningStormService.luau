--!strict
-- Blizzard lightning strikes during CracklingStorm nights (Dead Rails Lightning Rod loop).
-- Strikes only pick players out in the open (nothing overhead): a roof, a car's canopy or a station shelters you.
-- Each strike telegraphs on the ground under its target for 2 s (riding along with the car the target stands on,
-- so the warning stays under their feet on a moving train), warns the target directly, then hits everyone exposed
-- inside its radius, unless a welded or placed LightningRod within range diverts the bolt harmlessly and
-- supercharges nearby Snowball Turrets. Playtest 1: strikes "felt arbitrary" (any player, under cover or not, with
-- a 1.4 s ring at hip height left behind by the moving train).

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
	anchor: BasePart?, -- the car chassis the target stood on; the strike point rides with it
	offset: Vector3?,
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
local SHELTER_CHECK = 60 -- studs above a player searched for a roof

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
			telegraph = cfg.telegraph or 2,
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

-- True when nothing solid is above `root` (players and loose items don't count as cover).
function LightningStormService.IsExposed(self: LightningStormService, root: BasePart): boolean
	local ignore: { Instance } = {}
	for player in self.run.players do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	if self.run.itemsFolder then
		table.insert(ignore, self.run.itemsFolder)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit =
		workspace:Raycast(root.Position + Vector3.new(0, 2, 0), Vector3.new(0, SHELTER_CHECK, 0), params)
	return hit == nil or (hit.Instance :: BasePart).CanCollide == false
end

function LightningStormService._pickTarget(self: LightningStormService): (Vector3?, Player?)
	local run = self.run
	local candidates: { { position: Vector3, player: Player } } = {}
	for player in run.players do
		local root = RunUtil.GetRoot(player)
		if
			root
			and RunUtil.IsUp(run, player)
			and not (run.safeZones and run.safeZones:IsSafe(root.Position))
			and self:IsExposed(root)
		then
			-- The ring goes on the ground under them, not at hip height.
			table.insert(candidates, { position = root.Position - Vector3.new(0, 2.8, 0), player = player })
		end
	end
	if #candidates > 0 then
		local pick = candidates[run.rng:NextInteger(1, #candidates)]
		return pick.position, pick.player
	end
	if #candidates == 0 and next(run.players) ~= nil then
		return nil, nil -- everyone is under cover: the storm rumbles on without striking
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
	local target: Player? = nil
	local pos = targetPos
	if not pos then
		pos, target = self:_pickTarget()
	end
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
	-- On the train, the strike point rides with the car under it.
	local car = if run.train then run.train:GetCarAtPosition(pos, 6) else nil
	local anchor = if car then car.PrimaryPart else nil
	local offset = if anchor then anchor.CFrame:PointToObjectSpace(pos) else nil
	RunUtil.Fx(run, {
		kind = "Telegraph",
		position = pos,
		radius = STRIKE_RADIUS,
		duration = self.telegraph,
		color = "Blue",
		anchor = anchor,
		offset = offset,
	})
	if target then
		RunUtil.ToastTo(target, "⚡ Lightning is about to strike you — get under a roof!", "Danger")
	end
	table.insert(self.pending, {
		remaining = self.telegraph,
		position = pos,
		anchor = anchor,
		offset = offset,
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
			and (root.Position - impactPos).Magnitude <= STRIKE_RADIUS + 3
			and self:IsExposed(root)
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
			local anchor, offset = bolt.anchor, bolt.offset
			local where = if anchor
					and offset
					and anchor.Parent
				then anchor.CFrame:PointToWorldSpace(offset)
				else bolt.position
			self:_impact(where)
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
