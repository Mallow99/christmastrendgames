--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cars = require(ReplicatedStorage.Contracts.CarUpgradeConfig)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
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
						true
					)
				end
			end
			Ui.Button(
				body,
				string.format("Instant car credit · %d Robux", Config.DevProducts.ExtraCarInstant.Robux),
				function()
					send("BuyProduct", "ExtraCarInstant")
				end
			)
			Ui.Button(
				body,
				if data.entitlements.StartingPassengerCar
					then "Starting Passenger Car owned"
					else string.format("Start with a Passenger Car · %d Robux", passenger.Robux),
				function()
					if not data.entitlements.StartingPassengerCar then
						send("BuyPass", "StartingPassengerCar")
					end
				end
			)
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
			Ui.Button(
				body,
				if data.entitlements.ArmoredCaboose
					then "Armored Caboose owned"
					else string.format("Armored Caboose · %d Robux", Cars.ArmoredCaboose.Robux),
				function()
					if not data.entitlements.ArmoredCaboose then
						send("BuyPass", "ArmoredCaboose")
					end
				end
			)
			Ui.Label(body, "Ornaments & supplies", 32, 18)
			local pack = Config.DevProducts.StarterPack
			Ui.Label(
				body,
				string.format(
					"%d Ornaments, %d revive token and %d car credit.",
					pack.Ornaments or 0,
					pack.Revives or 0,
					pack.Cars or 0
				),
				38,
				14,
				Ui.Color.Muted
			)
			Ui.Button(body, string.format("Starter Pack · %d Robux", pack.Robux), function()
				send("BuyProduct", "StarterPack")
			end)
			for _, key in { "OrnamentsSmall", "OrnamentsMed", "OrnamentsLarge" } do
				local product = Config.DevProducts[key]
				Ui.Button(
					body,
					string.format("%d Ornaments · %d Robux", product.Ornaments or 0, product.Robux),
					function()
						send("BuyProduct", key)
					end
				)
			end
			Ui.Button(
				body,
				if data.entitlements.DoubleOrnaments
					then "Double Ornaments owned"
					else string.format(
						"Double run Ornaments · %d Robux",
						Config.Gamepasses.DoubleOrnaments.Robux
					),
				function()
					if not data.entitlements.DoubleOrnaments then
						send("BuyPass", "DoubleOrnaments")
					end
				end
			)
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
