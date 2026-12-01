--!strict
-- The present cargo: loads the caboose at the depot, counts what is still aboard (HUD), drops Golden Presents
-- from bosses, and runs the Present Cannon (a Supply Shop upgrade that lobs cargo down the chimney you aim at).
-- Deliveries themselves are judged by HouseService.

local BuildUtil = require(script.Parent.BuildUtil)
local CombatService = require(script.Parent.CombatService)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)
local TrainBuilder = require(script.Parent.Parent.Train.TrainBuilder)

local PresentConfig = ExpressConfig.Presents

local PresentService = {}
PresentService.__index = PresentService

type Fields = {
	run: RunUtil.Run,
}

export type PresentService = typeof(setmetatable({} :: Fields, PresentService))

-- Aisle slots down the caboose's centre line, two layers high.
local SLOT_ZS = { -6, -3.8, -1.6, 0.6, 2.8, 5 }

function PresentService.new(run: RunUtil.Run): PresentService
	local self = setmetatable({ run = run } :: Fields, PresentService)
	local crew = 0
	for _ in run.players do
		crew += 1
	end
	-- Players join after the subsystems are built; StartRun calls LoadCargo once the crew is aboard.
	if crew > 0 then
		self:LoadCargo(crew)
	end
	return self
end

local function cargoCar(run: RunUtil.Run): Model?
	local cars = run.train:GetCars()
	for index = #cars, 1, -1 do
		local carType = cars[index]:GetAttribute("CarType")
		if carType == "Caboose" or carType == "ArmoredCaboose" then
			return cars[index]
		end
	end
	return cars[#cars]
end

function PresentService.LoadCargo(self: PresentService, crewSize: number): number
	local run = self.run
	local count = math.min(
		PresentConfig.MaxStart,
		PresentConfig.StartAboard + PresentConfig.PerExtraPlayer * math.max(0, crewSize - 1)
	)
	local car = cargoCar(run)
	local root = car and car.PrimaryPart
	if not root then
		return 0
	end
	local loaded = 0
	for layer = 0, 1 do
		for _, z in SLOT_ZS do
			if loaded >= count then
				return loaded
			end
			local y = TrainBuilder.FloorOffset + 1.05 + layer * 2.05
			local item = ItemFactory.Spawn(run, "Present", root.CFrame * CFrame.new(0, y, z))
			if item then
				item.Anchored = false
				BuildUtil.Weld(root, item, "ItemWeld")
				item:SetAttribute("Welded", true)
				loaded += 1
			end
		end
	end
	return loaded
end

-- Deliverable items riding in any train car.
function PresentService.GetAboard(self: PresentService): { BasePart }
	local run = self.run
	local list = {}
	if not run.train then
		return list
	end
	for _, child in run.itemsFolder:GetChildren() do
		if
			child:IsA("BasePart")
			and child:GetAttribute("DeliverValue") ~= nil
			and run.train:GetCarAtPosition(child.Position, 1) ~= nil
		then
			table.insert(list, child)
		end
	end
	return list
end

function PresentService.CountAboard(self: PresentService): number
	return #self:GetAboard()
end

-- The cheapest unheld present aboard (the cannon never spends a Golden Present while a plain one is left).
function PresentService.TakeFromCargo(self: PresentService): (string?, number?)
	local best: BasePart? = nil
	local bestValue = math.huge
	for _, item in self:GetAboard() do
		local value = item:GetAttribute("DeliverValue") :: number
		if item:GetAttribute("HeldBy") == 0 and value < bestValue then
			best = item
			bestValue = value
		end
	end
	if not best then
		return nil, nil
	end
	local itemId = best:GetAttribute("ItemId") :: string
	best:Destroy()
	return itemId, bestValue
end

function PresentService.Launch(
	self: PresentService,
	player: Player,
	origin: Vector3,
	direction: Vector3
): boolean
	local run = self.run
	local itemId, value = self:TakeFromCargo()
	if not itemId or not value then
		RunUtil.ToastTo(player, "No presents aboard to load! Restock at a station or find some.", "Warning")
		return false
	end
	local house = run.houses
		and run.houses:FindChimneyNear(
			origin,
			direction,
			ExpressConfig.Weapons.PresentCannon.Range,
			PresentConfig.CannonAimAssist
		)
	if house then
		local target = house.chimneyTop
		local flight = math.clamp((target - origin).Magnitude / PresentConfig.CannonFlightSpeed, 0.5, 2.2)
		RunUtil.Fx(
			run,
			{ kind = "PresentArc", from = origin, to = target, duration = flight, itemId = itemId }
		)
		task.delay(flight, function()
			if run.ended then
				return
			end
			if not run.houses:Deliver(house, nil, "Cannon", player, value) then
				-- Someone filled the wish list mid-flight: the present lands on the roof instead.
				local item = ItemFactory.Spawn(run, itemId, CFrame.new(target + Vector3.new(0, 2, 0)))
				if item then
					item.Anchored = false
				end
			end
		end)
		return true
	end
	-- Nothing locked on: the present sails off and lands as loot.
	local item = ItemFactory.Spawn(run, itemId, CFrame.new(origin + direction * 3))
	if item then
		item.Anchored = false
		item:SetAttribute("LastHeldBy", player.UserId)
		item.AssemblyLinearVelocity = direction * PresentConfig.CannonFlightSpeed * 0.8
			+ Vector3.new(0, PresentConfig.ThrowLift, 0)
	end
	RunUtil.ToastTo(player, "Missed — aim the cannon at a chimney.", "Info")
	return true
end

function PresentService.DropBossPresent(self: PresentService, position: Vector3)
	local item =
		ItemFactory.Spawn(self.run, PresentConfig.BossDrop, CFrame.new(position + Vector3.new(0, 2, 0)))
	if item then
		RunUtil.Toast(self.run, "The boss dropped a Golden Present! Deliver it or turn it in.", "Good")
	end
end

function PresentService.Destroy(_self: PresentService) end

CombatService.RegisterKind("Cannon", function(run, player, _tool, _def, origin, direction, _weaponId)
	if run.presents then
		run.presents:Launch(player, origin, direction)
	end
end)

return PresentService
