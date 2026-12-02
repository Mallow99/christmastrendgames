--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cars = require(ReplicatedStorage.Contracts.CarUpgradeConfig)
local BuildUtil = require(script.Parent.BuildUtil)
local RunUtil = require(script.Parent.RunUtil)

local contained = setmetatable({} :: { [Model]: Model }, { __mode = "k" })
local QuarantineService = {}

function QuarantineService.Lock(car: Model, locked: boolean)
	car:SetAttribute("QuarantineLocked", locked)
	local panel = car:FindFirstChild("QuarantinePanel")
	if panel and panel:IsA("BasePart") then
		panel.Color = if locked then BuildUtil.Palette.Red else BuildUtil.Palette.Green
	end
end

function QuarantineService.Refresh(car: Model)
	local prisoner = contained[car]
	if prisoner and not prisoner.Parent then
		contained[car] = nil
		QuarantineService.Lock(car, false)
	end
end

function QuarantineService.FindCage(run: RunUtil.Run): (Model?, Attachment?)
	for _, car in run.train:GetCars() do
		if car:GetAttribute("CarType") == "MimicQuarantineCar" then
			QuarantineService.Refresh(car)
			local root = car.PrimaryPart
			local seat = root and root:FindFirstChild("QuarantineSeat")
			if
				seat
				and seat:IsA("Attachment")
				and not car:GetAttribute("QuarantineLocked")
				and not run.train:IsBreached(car)
			then
				return car, seat
			end
		end
	end
	return nil, nil
end

function QuarantineService.ContainMimic(run: RunUtil.Run, car: Model, position: Vector3)
	local model = run.enemies
		and run.enemies:Spawn("MimicHorror", CFrame.new(position - Vector3.new(0, 2, 0)), { forced = true })
	local root = car.PrimaryPart
	local enemy = model and run.enemies:GetEnemy(model)
	if model and enemy and root then
		enemy.stunnedUntil = math.huge
		enemy.humanoid.Health *= Cars.Medbay.ContainedHealth
		BuildUtil.Weld(root, enemy.root, "ContainmentWeld")
		contained[car] = model
		QuarantineService.Lock(car, true)
	end
	run.mimicsExposed += 1
	run.folder:SetAttribute("MimicsExposed", run.mimicsExposed)
	RunUtil.Toast(run, "Quarantine test positive. The Mimic is contained!", "Good")
end

return table.freeze(QuarantineService)
