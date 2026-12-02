--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.ClassConfig)
local Quests = require(ReplicatedStorage.Contracts.QuestConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
local ShopButton = require("./ShopButton")
local ClassShopUiClient = {}

local rarityColors = {
	Common = Color3.fromRGB(206, 222, 235),
	Uncommon = Color3.fromRGB(132, 226, 168),
	Rare = Color3.fromRGB(119, 192, 255),
	Epic = Color3.fromRGB(217, 165, 255),
	Legendary = Color3.fromRGB(255, 211, 119),
	Mythic = Color3.fromRGB(255, 153, 178),
} :: { [string]: Color3 }

function ClassShopUiClient.Start(screen: Ui.Screen)
	local rarity = "Common"
	local remote = Remotes.Get().ShopAction
	local function open()
		screen.Open("Classes", "Crew classes", function(body)
			local data = ClientState.Get()
			Ui.Label(
				body,
				string.format(
					"%d Ornaments  ·  %s equipped",
					data.ornaments,
					Config.ById[data.selectedClass].DisplayName
				),
				35,
				15,
				Ui.Color.Gold
			)
			for first = 1, #Config.Rarities, 3 do
				local filters = Ui.Row(body, "Rarities" .. first, 44)
				for index = first, first + 2 do
					local name = Config.Rarities[index]
					local button = Ui.Button(filters, name, function()
						rarity = name
						body.CanvasPosition = Vector2.zero
						open()
					end, rarity == name)
					button.TextColor3 = rarityColors[name]
					Ui.Split(button, 3)
				end
			end
			for _, key in Config.Order do
				local class = Config.ById[key]
				if class.Rarity ~= rarity then
					continue
				end
				Ui.Label(body, class.DisplayName, 27, 17)
				local description = Ui.Label(body, class.Description, 0, 14, Ui.Color.Muted)
				description.AutomaticSize = Enum.AutomaticSize.Y
				if data.selectedClass == key then
					Ui.Label(body, "Equipped", 25, 14, Ui.Color.Ice)
				elseif data.ownedClasses[key] then
					Ui.Button(body, "Equip " .. class.DisplayName, function()
						remote:FireServer({ action = "EquipClass", key = key })
					end, true, data.status == "Ready")
				elseif class.Ornaments then
					local price = class.Ornaments
					local row = Ui.Row(body, key, 44)
					local buy = Ui.Button(row, string.format("%d Ornaments", price), function()
						remote:FireServer({ action = "UnlockClass", key = key })
					end, true, data.status == "Ready" and data.ornaments >= price)
					if class.Robux then
						Ui.Split(buy, 2)
						Ui.Split(ShopButton.Create(row, "BuyPass", key), 2)
					end
				else
					for _, milestone in Quests.Milestones do
						if milestone.id == class.Milestone then
							local detail =
								Ui.Label(body, "Unlock · " .. milestone.text, 0, 14, Ui.Color.Gold)
							detail.AutomaticSize = Enum.AutomaticSize.Y
							break
						end
					end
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
