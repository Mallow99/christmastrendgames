--!strict
-- Freeform train fortifications & barbed wire traps: tracks welded defensive items (BarbedWire, Plank,
-- SheetMetal, Crate) placed anywhere on a car. Barbed wire slows and damages touching enemies; structural
-- fortifications absorb enemy hits until breaking.

local RunUtil = require(script.Parent.RunUtil)

export type BarricadeDef = {
	hp: number,
	radius: number,
	slow: number?,
	slowSeconds: number?,
	tickDamage: number?,
}

export type BarricadeEntry = {
	part: BasePart,
	car: Model?,
	kind: string,
	hp: number,
	maxHp: number,
}

type Fields = {
	run: RunUtil.Run,
	entries: { BarricadeEntry },
	byPart: { [BasePart]: BarricadeEntry },
	stepClock: number,
}

local BarricadeService = {}
BarricadeService.__index = BarricadeService

BarricadeService.Defs = table.freeze({
	BarbedWire = table.freeze({
		hp = 70,
		radius = 3.8,
		slow = 0.45,
		slowSeconds = 1.2,
		tickDamage = 8,
	}),
	Plank = table.freeze({
		hp = 90,
		radius = 3.2,
	}),
	SheetMetal = table.freeze({
		hp = 180,
		radius = 3.4,
	}),
	Crate = table.freeze({
		hp = 60,
		radius = 3.0,
	}),
}) :: { [string]: BarricadeDef }

export type BarricadeService = typeof(setmetatable({} :: Fields, BarricadeService))

function BarricadeService.new(run: RunUtil.Run): BarricadeService
	return setmetatable(
		{
			run = run,
			entries = {},
			byPart = {},
			stepClock = 0,
		} :: Fields,
		BarricadeService
	)
end

function BarricadeService.Register(self: BarricadeService, part: BasePart, car: Model?, kind: string): boolean
	local def = BarricadeService.Defs[kind]
	if not def or not part.Parent then
		return false
	end
	local existing = self.byPart[part]
	if existing then
		existing.car = car
		existing.hp = def.hp
		existing.maxHp = def.hp
		part:SetAttribute("BarricadeHP", def.hp)
		part:SetAttribute("BarricadeMaxHP", def.hp)
		return true
	end
	local entry: BarricadeEntry = {
		part = part,
		car = car,
		kind = kind,
		hp = def.hp,
		maxHp = def.hp,
	}
	part:SetAttribute("BarricadeKind", kind)
	part:SetAttribute("BarricadeHP", def.hp)
	part:SetAttribute("BarricadeMaxHP", def.hp)
	table.insert(self.entries, entry)
	self.byPart[part] = entry
	return true
end

function BarricadeService.Count(self: BarricadeService): number
	local alive = 0
	for _, entry in self.entries do
		if entry.part.Parent and entry.hp > 0 then
			alive += 1
		end
	end
	return alive
end

function BarricadeService.GetCarBonusHP(self: BarricadeService, car: Model): number
	local total = 0
	for _, entry in self.entries do
		if entry.car == car and entry.part.Parent and entry.hp > 0 then
			total += entry.hp
		end
	end
	return total
end

function BarricadeService.DamageBarricade(self: BarricadeService, part: BasePart, amount: number): boolean
	local entry = self.byPart[part]
	if not entry or amount <= 0 then
		return false
	end
	entry.hp = math.max(0, entry.hp - amount)
	part:SetAttribute("BarricadeHP", entry.hp)
	if entry.hp <= 0 then
		local pos = part.Position
		self.byPart[part] = nil
		for index, item in self.entries do
			if item == entry then
				table.remove(self.entries, index)
				break
			end
		end
		if part.Parent then
			part:Destroy()
		end
		RunUtil.Fx(self.run, { kind = "Poof", position = pos })
		RunUtil.Toast(self.run, "A train barricade broke!", "Warning")
		return true
	end
	return false
end

function BarricadeService.Step(self: BarricadeService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	self.stepClock += dt
	if self.stepClock < 0.5 then
		return
	end
	self.stepClock = 0

	for index = #self.entries, 1, -1 do
		local entry = self.entries[index]
		if not entry.part.Parent or entry.hp <= 0 then
			self.byPart[entry.part] = nil
			table.remove(self.entries, index)
			continue
		end
		if not run.enemies then
			continue
		end
		local def = BarricadeService.Defs[entry.kind]
		if not def then
			continue
		end
		local nearby = run.enemies:GetInRadius(entry.part.Position, def.radius)
		if #nearby == 0 then
			continue
		end
		if entry.kind == "BarbedWire" then
			local wear = 0
			for _, enemyModel in nearby do
				if def.slow and def.slowSeconds then
					run.enemies:Slow(enemyModel, def.slow, def.slowSeconds)
				end
				if def.tickDamage and def.tickDamage > 0 then
					run.enemies:Damage(enemyModel, def.tickDamage * 0.5, nil, "BarbedWire")
				end
				wear += 3
			end
			self:DamageBarricade(entry.part, wear)
		else
			self:DamageBarricade(entry.part, 8 * #nearby)
		end
	end
end

function BarricadeService.Destroy(self: BarricadeService)
	table.clear(self.entries)
	table.clear(self.byPart)
end

return BarricadeService
