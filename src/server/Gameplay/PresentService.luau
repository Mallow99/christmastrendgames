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
local WeaponFactory = require(script.Parent.WeaponFactory)

local PresentConfig = ExpressConfig.Presents

local PresentService = {}
PresentService.__index = PresentService

type Fields = {
	run: RunUtil.Run,
}

export type PresentService = typeof(setmetatable({} :: Fields, PresentService))

-- Aisle slots down the caboose's centre line, two layers high.
local SLOT_ZS = { -6, -3.8, -1.6, 0.6, 2.8, 5 }
local DOCK_ZS = { -6.2, -3.7, -1.2, 1.3, 3.8, 6.3 }
local DOCK_XS = { -1.05, 1.05 }

function PresentService.new(run: RunUtil.Run): PresentService
	return setmetatable({ run = run } :: Fields, PresentService)
end

-- Stages starting presents un-welded on the Starting Depot loading dock so the crew loads them with physics.
function PresentService.StageDepotCargo(self: PresentService, crewSize: number, dockOrigin: Vector3): number
	local run = self.run
	local count = math.min(
		PresentConfig.MaxStart,
		PresentConfig.StartAboard + PresentConfig.PerExtraPlayer * math.max(0, crewSize - 1)
	)
	local staged = 0
	for layer = 0, 1 do
		for _, dz in DOCK_ZS do
			for _, dx in DOCK_XS do
				if staged >= count then
					return staged
				end
				local pos = dockOrigin + Vector3.new(dx, 1.05 + layer * 2.05, dz)
				local item = ItemFactory.Spawn(run, "Present", CFrame.new(pos))
				if item then
					item.Anchored = false
					item:SetAttribute("DepotCargo", true)
					staged += 1
				end
			end
		end
	end
	return staged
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
			if run.houses:Deliver(house, nil, "Cannon", player, value) then
				RunUtil.RecordOnboarding(run, player, "FirstGiftOrCoal")
			else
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

-- Unwraps a present for a random prize. The present (and its delivery money) is gone at once; clients play the
-- shake-and-pop (Fx "Unwrap") and the prize appears where the box was after Unwrap.RevealDelay. Golden
-- presents roll the better table and are likelier to hold a weapon. Returns false if the present can't be opened.
function PresentService.Unwrap(run: RunUtil.Run, player: Player, item: BasePart): boolean
	local config = PresentConfig.Unwrap
	if
		run.ended
		or RunUtil.GetRunForPlayer(player) ~= run
		or not RunUtil.IsUp(run, player)
		or item:GetAttribute("HeldBy") ~= 0
		or item:GetAttribute("Unwrapping")
		or not item.Parent
	then
		return false
	end
	local itemId = item:GetAttribute("ItemId")
	local golden = itemId == "GoldenGift"
	local lost = (item:GetAttribute("DeliverValue") :: number?) or 0
	local cf = item.CFrame
	local size = item.Size
	-- Items riding in a car are welded to it; the prize rides along the same way.
	local rideWith: BasePart? = nil
	local weld = item:FindFirstChild("ItemWeld")
	if weld and weld:IsA("WeldConstraint") and weld.Part0 and weld.Part0 ~= item then
		rideWith = weld.Part0
	end
	if not rideWith then
		for _, child in item:GetChildren() do
			if child:IsA("WeldConstraint") and child.Name == "ItemWeld" and child.Part0 then
				rideWith = child.Part0
			end
		end
	end
	item:SetAttribute("Unwrapping", true)
	item:Destroy()
	RunUtil.RecordOnboarding(run, player, "FirstGiftOrCoal")

	-- Decide the prize now (one rng stream), reveal it after the animation.
	local weaponId: string? = nil
	local chance = if golden then config.GoldenWeaponChance else config.WeaponChance
	if run.rng:NextNumber() < chance then
		local pool = {}
		for _, id in config.Weapons do
			if ExpressConfig.Weapons[id] ~= nil or WeaponFactory.Has(id) then
				table.insert(pool, id)
			end
		end
		if #pool > 0 then
			weaponId = pool[run.rng:NextInteger(1, #pool)]
		end
	end
	local prizeId = if weaponId
		then nil
		else ItemFactory.Roll(run, if golden then "GoldenUnwrap" else "PresentUnwrap", 1)[1]
	local label = if weaponId
		then (WeaponFactory.GetDefinition(weaponId) or { DisplayName = weaponId } :: any).DisplayName
		elseif prizeId then ExpressConfig.Items[prizeId].DisplayName
		else "nothing"
	RunUtil.Fx(run, {
		kind = "Unwrap",
		position = cf.Position,
		cframe = cf,
		size = size.X,
		golden = golden,
		label = label,
		lost = lost,
		duration = config.RevealDelay,
		player = player,
	})
	task.delay(config.RevealDelay, function()
		if run.ended then
			return
		end
		if weaponId then
			if CombatService.GiveTool(run, player, weaponId) then
				RunUtil.ToastTo(player, `Unwrapped a {label}! (gave up {lost} JB of delivery money)`, "Good")
			else
				RunUtil.ToastTo(player, `Unwrapped a {label}, but you couldn't carry it.`, "Info")
			end
			return
		end
		if prizeId then
			local up = if rideWith and rideWith.Parent then rideWith else nil
			local prize = ItemFactory.Spawn(run, prizeId, cf * CFrame.new(0, 0.5, 0), up)
			if prize and not up then
				prize.Anchored = false
				prize.AssemblyLinearVelocity = Vector3.new(0, 14, 0)
			elseif prize then
				prize.Anchored = false
			end
			RunUtil.ToastTo(player, `Unwrapped: {label}! (gave up {lost} JB of delivery money)`, "Good")
		end
	end)
	return true
end

CombatService.RegisterKind("Cannon", function(run, player, _tool, _def, origin, direction, _weaponId)
	if run.presents then
		run.presents:Launch(player, origin, direction)
	end
end)

return PresentService
