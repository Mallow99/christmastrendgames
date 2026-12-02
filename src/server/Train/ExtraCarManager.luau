--!strict
-- Buys and couples Extra Passenger Cars (+4 seats) and Armored Turret Flatbeds onto the back of a run's train.
-- Coupling is instant and safe while moving: TrainController lays the new car out behind the last one on the
-- same Heartbeat, so it never spawns detached from the train.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cars = require(ReplicatedStorage.Contracts.CarUpgradeConfig)
local SpecialCarService = require(script.Parent.SpecialCarService)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)

local ExtraCarManager = {}
ExtraCarManager.__index = ExtraCarManager

type Fields = {
	run: RunUtil.Run,
	special: { [string]: Model },
	purchased: { [string]: number },
	lastPurchase: { [Player]: number },
}

export type ExtraCarManager = typeof(setmetatable({} :: Fields, ExtraCarManager))

export type AttachOptions = {
	charge: boolean?, -- spend Jingle Bucks (TrainControl purchases); false for API grants
	player: Player?,
	silent: boolean?,
}

function ExtraCarManager.RegisterCars()
	local definitions = table.clone(ExpressConfig.Cars)
	for id, def in Cars.Special do
		definitions[id] = def
	end
	ExpressConfig.Cars = table.freeze(definitions)
end

function ExtraCarManager.new(run: RunUtil.Run): ExtraCarManager
	return setmetatable(
		{
			run = run,
			special = {},
			purchased = {},
			lastPurchase = {},
		} :: Fields,
		ExtraCarManager
	)
end

function ExtraCarManager.CanAttach(
	self: ExtraCarManager,
	carTypeInput: any,
	charge: boolean
): (boolean, string, string?)
	local id = carTypeInput or "PassengerCar"
	local carType = if type(id) == "string" and Cars.Special[id] then id else ExpressConfig.ResolveCarType(id)
	if not carType then
		return false, "Unknown car type.", nil
	end
	local run = self.run
	if run.ended or not run.train then
		return false, "The run is over.", carType
	end
	if run.train:GetExtraCarCount() >= ExpressConfig.Train.MaxExtraCars then
		return false, `The train is at its {ExpressConfig.Train.MaxExtraCars}-car limit.`, carType
	end
	if Cars.Special[carType] and self.special[carType] then
		return false, "The train already has this specialty car.", carType
	end
	if charge then
		local cost = ExpressConfig.Cars[carType].Cost
		if run.jingleBucks < cost then
			return false, `Not enough Jingle Bucks ({run.jingleBucks}/{cost}).`, carType
		end
	end
	return true, "", carType
end

function ExtraCarManager.Attach(self: ExtraCarManager, carTypeInput: any, options: AttachOptions?): boolean
	local opts: AttachOptions = options or {}
	local charge = opts.charge == true
	local player = opts.player
	if player then
		if not RunUtil.IsUp(self.run, player) then
			return false
		end
		local now = os.clock()
		if now - (self.lastPurchase[player] or -math.huge) < 1 then
			return false -- double-tap guard
		end
		self.lastPurchase[player] = now
	end
	local ok, reason, carType = self:CanAttach(carTypeInput, charge)
	if not ok or not carType then
		if player then
			RunUtil.ToastTo(player, reason, "Warning")
		end
		return false
	end
	local def = ExpressConfig.Cars[carType]
	if charge and not RunUtil.SpendBucks(self.run, def.Cost) then
		if player then
			RunUtil.ToastTo(player, "Not enough Jingle Bucks.", "Warning")
		end
		return false
	end
	local car = self.run.train:AddCar(carType)
	self.purchased[carType] = (self.purchased[carType] or 0) + 1
	if Cars.Special[carType] then
		self.special[carType] = car
		SpecialCarService.Bind(self.run, car, carType)
		if self.run.passengers then
			self.run.passengers:OnCarsChanged()
		end
	end
	if carType == "ArmoredFlatbed" and self.run.turrets then
		local root = car.PrimaryPart
		local mount = root and root:FindFirstChild("TurretMount")
		if root and mount and mount:IsA("Attachment") then
			self.run.turrets:Deploy(mount.WorldCFrame, root, nil)
		end
	end
	if not opts.silent then
		local who = if player then `{player.DisplayName} coupled` else "Coupled"
		RunUtil.Toast(self.run, `{who} a new {def.DisplayName} to the train!`, "Good")
		local root = car.PrimaryPart
		RunUtil.Fx(
			self.run,
			{ kind = "CarCoupled", position = if root then root.Position else nil, carType = carType }
		)
	end
	return true
end

function ExtraCarManager.Step(self: ExtraCarManager, dt: number)
	for id, car in self.special do
		SpecialCarService.Step(self.run, car, id, dt)
	end
end

function ExtraCarManager.Destroy(self: ExtraCarManager)
	table.clear(self.lastPurchase)
end

return ExtraCarManager
