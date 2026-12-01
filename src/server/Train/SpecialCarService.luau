--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cars = require(ReplicatedStorage.Contracts.CarUpgradeConfig)
local Gameplay = script.Parent.Parent.Gameplay
local BuildUtil = require(Gameplay.BuildUtil)
local CombatService = require(Gameplay.CombatService)
local CrewService = require(Gameplay.CrewService)
local Config = require(Gameplay.ExpressConfig)
local ItemDragService = require(Gameplay.ItemDragService)
local ItemFactory = require(Gameplay.ItemFactory)
local QuarantineService = require(Gameplay.QuarantineService)
local RunUtil = require(Gameplay.RunUtil)

local SpecialCarService = {}

local function near(run: RunUtil.Run, player: Player, station: BasePart, range: number): boolean
	local root = RunUtil.GetRoot(player)
	return not run.ended
		and RunUtil.IsUp(run, player)
		and root ~= nil
		and station.Parent ~= nil
		and (root.Position - station.Position).Magnitude <= range
end

function SpecialCarService.Bind(run: RunUtil.Run, car: Model, id: string)
	if id == "CoalTender" then
		local hopper = car:FindFirstChild("TenderHopper") :: BasePart
		local capacity = Config.Fuel.Max * Cars.Tender.Capacity
		car:SetAttribute("ReserveFuel", 0)
		local prompt = BuildUtil.Prompt(hopper, "Load held fuel", "", 0.35, Enum.KeyCode.E, 9)
		local function refresh()
			prompt.ObjectText = string.format(
				"Tender reserve · %d / %d",
				math.floor(car:GetAttribute("ReserveFuel") :: number),
				capacity
			)
		end
		car:GetAttributeChangedSignal("ReserveFuel"):Connect(refresh)
		refresh()
		prompt.Triggered:Connect(function(player)
			if not near(run, player, hopper, prompt.MaxActivationDistance) or run.train:IsBreached(car) then
				return
			end
			local item = ItemDragService.GetHeld(player)
			local fuel = if item and item.Parent == run.itemsFolder
				then item:GetAttribute("FuelValue")
				else nil
			local stored = car:GetAttribute("ReserveFuel") :: number
			if not item or type(fuel) ~= "number" or fuel <= 0 then
				RunUtil.ToastTo(player, "Carry coal or another fuel item to the hopper.", "Warning")
			elseif stored + fuel > capacity + 1e-6 then
				RunUtil.ToastTo(player, "The tender needs more room for that fuel.", "Warning")
			else
				ItemDragService.Release(player)
				item:Destroy()
				car:SetAttribute("ReserveFuel", math.min(capacity, stored + fuel))
				RunUtil.ToastTo(player, "Fuel loaded into the tender.", "Good")
			end
		end)
	elseif id == "WorkshopCar" then
		for index, recipe in Cars.Recipes do
			local fixture = car:FindFirstChild("Recipe" .. index) :: BasePart
			local prompt = BuildUtil.Prompt(
				fixture,
				"Craft " .. recipe.Name,
				`{recipe.Cost} JB or {recipe.Salvage} value in held salvage`,
				0.55,
				Enum.KeyCode.E,
				8
			)
			prompt.Triggered:Connect(function(player)
				if
					not near(run, player, fixture, prompt.MaxActivationDistance) or run.train:IsBreached(car)
				then
					return
				end
				local item = ItemDragService.GetHeld(player)
				local salvage = if item
						and item.Parent == run.itemsFolder
						and item:GetAttribute("DeliverValue") == nil
					then item:GetAttribute("SellValue")
					else nil
				local useSalvage = item ~= nil and type(salvage) == "number" and salvage >= recipe.Salvage
				if not useSalvage and not RunUtil.SpendBucks(run, recipe.Cost) then
					RunUtil.ToastTo(player, "Bring salvage or more Jingle Bucks to craft this.", "Warning")
					return
				end
				local crafted = if recipe.Id == "PresentBomb"
					then CombatService.GiveTool(run, player, recipe.Id)
					else ItemFactory.Spawn(
						run,
						recipe.Id,
						fixture.CFrame * CFrame.new(3, 1, 0),
						car.PrimaryPart
					) ~= nil
				if crafted then
					if useSalvage and item then
						ItemDragService.Release(player)
						item:Destroy()
					end
					RunUtil.ToastTo(player, "Crafted " .. recipe.Name .. ".", "Good")
				elseif not useSalvage then
					RunUtil.AddBucks(run, recipe.Cost)
				end
			end)
		end
	end
end

function SpecialCarService.Step(run: RunUtil.Run, car: Model, id: string, dt: number)
	if id == "MimicQuarantineCar" then
		QuarantineService.Refresh(car)
	end
	if run.train:IsBreached(car) then
		return
	end
	if id == "CoalTender" then
		local stored = car:GetAttribute("ReserveFuel") :: number
		if stored > 0 and run.train:GetFuelPercent() < Cars.Tender.FeedBelow then
			local needed = Config.Fuel.Max * Cars.Tender.FeedBelow / 100 - run.train.fuel
			local feed = math.min(stored, needed, Cars.Tender.FeedPerSecond * dt)
			run.train:AddFuel(feed)
			car:SetAttribute("ReserveFuel", stored - feed)
		end
	elseif id == "MimicQuarantineCar" then
		for player in run.players do
			local root = RunUtil.GetRoot(player)
			if root and run.train:GetCarAtPosition(root.Position, 0) == car then
				CrewService.Heal(run, player, Cars.Medbay.HealPerSecond * dt)
			end
		end
	end
end

return table.freeze(SpecialCarService)
