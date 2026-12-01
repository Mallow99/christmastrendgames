--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.ClassConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
local ShopButton = require("./ShopButton")
local ClassShopUiClient = {}

function ClassShopUiClient.Start(screen: Ui.Screen)
	local remote = Remotes.Get().ShopAction
	local function open()
		screen.Open("Classes", "Crew classes", function(body)
			local data = ClientState.Get()
			Ui.Label(
				body,
				string.format(
					"%d Ornaments  ·  %s equipped",
					data.ornaments,
					Config.ById[data.selectedClass].Name
				),
				35,
				15,
				Ui.Color.Gold
			)
			for _, key in Config.Order do
				local class = Config.ById[key]
				Ui.Label(body, class.Name, 27, 17)
				local description = Ui.Label(body, class.Description, 0, 14, Ui.Color.Muted)
				description.AutomaticSize = Enum.AutomaticSize.Y
				if data.selectedClass == key then
					Ui.Label(body, "Equipped", 25, 14, Ui.Color.Ice)
				elseif data.ownedClasses[key] then
					Ui.Button(body, "Equip " .. class.Name, function()
						remote:FireServer({ action = "EquipClass", key = key })
					end, true, data.status == "Ready")
				else
					local row = Ui.Row(body, key, 44)
					Ui.Split(
						Ui.Button(row, string.format("%d Ornaments", class.Ornaments), function()
							remote:FireServer({ action = "UnlockClass", key = key })
						end, true, data.status == "Ready" and data.ornaments >= class.Ornaments),
						2
					)
					Ui.Split(ShopButton.Create(row, "BuyPass", key), 2)
				end
			end
		end)
	end
	ClientState.Changed:Connect(function()
		if screen.Active() == "Classes" then
			open()
		end
	end)
	return open
end

return table.freeze(ClassShopUiClient)
