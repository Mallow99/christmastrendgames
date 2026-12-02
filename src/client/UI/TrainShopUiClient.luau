--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cars = require(ReplicatedStorage.Contracts.CarUpgradeConfig)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
local ShopButton = require("./ShopButton")
local TrainShopUiClient = {}

function TrainShopUiClient.Start(screen: Ui.Screen)
	local events = Remotes.Get()
	local function send(action: string, key: string?)
		events.ShopAction:FireServer({ action = action, key = key })
	end
	local function open()
		screen.Open("TrainShop", "Train upgrades", function(body)
			local data = ClientState.Get()
			local inRun = Players.LocalPlayer:GetAttribute("ExpressRunId") ~= nil
			local passenger = Cars.PassengerCar
			Ui.Label(
				body,
				string.format("%s  ·  +%d seats", passenger.Name, passenger.AdditionalSeats),
				32,
				18
			)
			if inRun then
				Ui.Button(body, string.format("Attach for %d Jingle Bucks", passenger.JingleBucks), function()
					events.TrainControl:FireServer({ action = "BuyExtraCar", value = "PassengerCar" })
					screen.Close()
				end, true)
				if data.extraCarCredits > 0 then
					Ui.Button(
						body,
						string.format("Use car credit (%d available)", data.extraCarCredits),
						function()
							send("UseExtraCar", nil)
						end,
						true,
						data.status == "Ready"
					)
				end
			end
			for _, id in Cars.SpecialOrder do
				local car = Cars.Special[id]
				Ui.Label(body, car.DisplayName, 28, 17, Ui.Color.Ice)
				local description = Ui.Label(body, car.Description, 0, 14, Ui.Color.Muted)
				description.AutomaticSize = Enum.AutomaticSize.Y
				if inRun then
					Ui.Button(body, string.format("Attach for %d Jingle Bucks", car.Cost), function()
						events.TrainControl:FireServer({ action = "BuyExtraCar", value = id })
						screen.Close()
					end, true)
				end
			end
			ShopButton.Create(body, "BuyProduct", "ExtraCarInstant", "Instant car credit")
			if data.entitlements.StartingPassengerCar then
				Ui.Label(body, "Starting Passenger Car owned", 28, 14, Ui.Color.Ice)
			else
				ShopButton.Create(body, "BuyPass", "StartingPassengerCar", "Start with a Passenger Car")
			end
			Ui.Label(
				body,
				string.format(
					"%s  ·  +%d seats",
					Cars.ArmoredCaboose.Name,
					Cars.ArmoredCaboose.AdditionalSeats
				),
				32,
				18
			)
			Ui.Label(body, "Barricades and a turret mount.", 30, 14, Ui.Color.Muted)
			if data.entitlements.ArmoredCaboose then
				Ui.Label(body, "Armored Caboose owned", 28, 14, Ui.Color.Ice)
			else
				ShopButton.Create(body, "BuyPass", "ArmoredCaboose", "Armored Caboose")
			end
			if not inRun then
				Ui.Label(body, "Locomotive liveries", 32, 18)
				Ui.Label(
					body,
					"Your livery appears when you lead a crew. Unlock more in the holiday calendar.",
					38,
					14,
					Ui.Color.Muted
				)
				for _, id in Config.TrainLiveryOrder do
					local name = Config.TrainLiveries[id].Name
					if data.selectedTrainLivery == id then
						Ui.Label(body, name .. " equipped", 35, 15, Ui.Color.Ice)
					elseif data.ownedTrainLiveries[id] then
						Ui.Button(body, "Equip " .. name, function()
							send("EquipTrainLivery", id)
						end, false, data.status == "Ready")
					else
						Ui.Label(body, name .. " · Holiday reward", 35, 15, Ui.Color.Muted)
					end
				end
			end
			Ui.Label(body, "Ornaments & supplies", 32, 18)
			if
				not inRun
				and data.runsCompleted >= 1
				and not data.starterPackBought
				and ShopButton.IsAvailable("BuyProduct", "WelcomePack")
			then
				Ui.Label(body, Config.WelcomeDescription(), 56, 14, Ui.Color.Muted)
				ShopButton.Create(body, "BuyProduct", "WelcomePack", "North Pole Starter Pack")
			end
			for _, key in { "OrnamentsSmall", "OrnamentsMed", "OrnamentsLarge" } do
				local product = Config.DevProducts[key]
				ShopButton.Create(
					body,
					"BuyProduct",
					key,
					string.format("%d Ornaments", product.Ornaments or 0)
				)
			end
			if data.entitlements.DoubleOrnaments then
				Ui.Label(body, "Double Ornaments owned", 28, 14, Ui.Color.Ice)
			else
				ShopButton.Create(body, "BuyPass", "DoubleOrnaments", "Double run Ornaments")
			end
		end)
	end
	ClientState.Changed:Connect(function()
		if screen.Active() == "TrainShop" then
			open()
		end
	end)
	return open
end

return table.freeze(TrainShopUiClient)
