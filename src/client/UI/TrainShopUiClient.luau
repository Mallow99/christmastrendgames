--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cars = require(ReplicatedStorage.Contracts.CarUpgradeConfig)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local CosmeticPreview = require("./CosmeticPreview")
local Ui = require("./Ui")
local ShopButton = require("./ShopButton")
local TrainShopUiClient = {}

function TrainShopUiClient.Start(screen: Ui.Screen)
	local events = Remotes.Get()
	local showCosmetics = false
	screen.OnClose("TrainShop", function()
		showCosmetics = false
	end)
	local function send(action: string, key: string?)
		events.ShopAction:FireServer({ action = action, key = key })
	end
	local function open()
		local inRun = Players.LocalPlayer:GetAttribute("ExpressRunId") ~= nil
		local cosmeticsOpen = showCosmetics and not inRun
		local title = if cosmeticsOpen then "Train cosmetics" else "Train upgrades"
		screen.Open("TrainShop", title, function(body)
			local data = ClientState.Get()
			if not inRun then
				local tabs = Ui.Row(body, "TrainShopTabs", 44)
				for _, tab in { "Upgrades", "Paint & Gear" } do
					local isCosmetics = tab == "Paint & Gear"
					Ui.Split(
						Ui.Button(tabs, tab, function()
							if showCosmetics ~= isCosmetics then
								showCosmetics = isCosmetics
								body.CanvasPosition = Vector2.zero
								open()
							end
						end, cosmeticsOpen == isCosmetics),
						2
					)
				end
			end
			if cosmeticsOpen then
				local id = Config.AuroraLineId
				local aurora = Config.TrainLiveries[id]
				Ui.Label(body, aurora.Name, 30, 22, Ui.Color.Gold)
				Ui.Label(
					body,
					"Teal enamel, brass trim and a matching Warmth Lantern.",
					42,
					14,
					Ui.Color.Muted
				)
				local previews = Ui.Row(body, "AuroraPreviews", 158)
				if aurora.PreviewModel then
					CosmeticPreview.Create(
						previews,
						aurora.PreviewModel,
						"Locomotive",
						Vector3.new(1.2, 0.58, 0.9)
					)
				end
				if aurora.LanternModel then
					CosmeticPreview.Create(
						previews,
						aurora.LanternModel,
						"Warmth Lantern",
						Vector3.new(1, 0.48, -0.92)
					)
				end
				Ui.Label(
					body,
					"Permanent cosmetic. Paint appears when you lead. The skin applies when you carry a Warmth Lantern.",
					42,
					14,
					Ui.Color.Muted
				)
				if data.selectedTrainLivery == id then
					Ui.Label(body, aurora.Name .. " equipped", 44, 15, Ui.Color.Ice)
				elseif data.ownedTrainLiveries[id] then
					Ui.Label(body, "Owned", 25, 14, Ui.Color.Ice)
					Ui.Button(body, "Equip " .. aurora.Name, function()
						send("EquipTrainLivery", id)
					end, true, data.status == "Ready")
				else
					ShopButton.Create(screen, body, "BuyPass", id, "Unlock " .. aurora.Name, true)
				end
				Ui.Label(body, "Locomotive liveries", 32, 18)
				for _, liveryId in Config.TrainLiveryOrder do
					local name = Config.TrainLiveries[liveryId].Name
					if data.selectedTrainLivery == liveryId then
						Ui.Label(body, name .. " equipped", 35, 15, Ui.Color.Ice)
					elseif data.ownedTrainLiveries[liveryId] then
						Ui.Button(body, name .. " owned · Equip", function()
							send("EquipTrainLivery", liveryId)
						end, false, data.status == "Ready")
					else
						Ui.Label(body, name .. " · Unavailable (calendar reward)", 35, 15, Ui.Color.Muted)
					end
				end
				return
			end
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
			Ui.Label(body, "One car credit attaches one Passenger Car during a run.", 28, 14, Ui.Color.Muted)
			ShopButton.Create(screen, body, "BuyProduct", "ExtraCarInstant", "Buy 1 car credit")
			for _, key in { "StartingPassengerCar", "ArmoredCaboose" } do
				local name = if key == "StartingPassengerCar"
					then "Starting Passenger Car"
					else Cars.ArmoredCaboose.Name
				Ui.Label(body, name, 32, 18)
				Ui.Label(body, ShopButton.PassPerk(key) or "", 0, 14, Ui.Color.Muted)
				ShopButton.Create(screen, body, "BuyPass", key, name)
			end
			Ui.Label(body, "Ornaments & supplies", 32, 18)
			if not inRun and data.runsCompleted >= 1 and not data.starterPackBought then
				Ui.Label(
					body,
					Config.WelcomeDescription()
						.. " A one-time purchase. The fuel bonus applies once per crew at each departure.",
					56,
					14,
					Ui.Color.Muted
				)
				ShopButton.Create(screen, body, "BuyProduct", "WelcomePack", "North Pole Starter Pack")
			end
			for _, key in { "OrnamentsSmall", "OrnamentsMed", "OrnamentsLarge" } do
				local product = Config.DevProducts[key]
				ShopButton.Create(
					screen,
					body,
					"BuyProduct",
					key,
					string.format("%d Ornaments", product.Ornaments or 0)
				)
			end
			Ui.Label(body, "Double Ornaments", 28, 17, Ui.Color.Gold)
			Ui.Label(body, ShopButton.PassPerk("DoubleOrnaments") or "", 0, 14, Ui.Color.Muted)
			ShopButton.Create(screen, body, "BuyPass", "DoubleOrnaments", "Double Ornaments")
		end)
	end
	screen.Track(ClientState.Changed:Connect(function()
		if screen.Active() == "TrainShop" then
			open()
		end
	end))
	return open
end

return table.freeze(TrainShopUiClient)
