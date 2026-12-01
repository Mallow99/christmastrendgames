--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Classes = require(ReplicatedStorage.Contracts.ClassConfig)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
local GiftUiClient = {}

local choices = {
	{ id = "StartingPassengerCar", name = "Starting Passenger Car" },
	{ id = "ArmoredCaboose", name = "Armored Caboose" },
	{ id = "DoubleOrnaments", name = "Double Ornaments" },
}
for _, id in Classes.Order do
	if Config.Gamepasses[id] then
		table.insert(choices, { id = id, name = Classes.ById[id].Name })
	end
end

function GiftUiClient.Start(screen: Ui.Screen)
	local shop = Remotes.Get().ShopAction
	local selected = choices[1]
	local draft = ""
	local function open()
		screen.Open("Gifts", "Send a train gift", function(body)
			local data = ClientState.Get()
			local credits = data.giftCredits[selected.id] or 0
			local productKey = "Gift" .. selected.id
			local product = Config.DevProducts[productKey]
			Ui.Label(
				body,
				string.format("%s  ·  %d gift credits", selected.name, credits),
				32,
				18,
				Ui.Color.Gold
			)
			Ui.Label(
				body,
				"Buy a gift credit, then send it to a Roblox username. Players who already own the item receive a gift credit to pass on.",
				66,
				14,
				Ui.Color.Muted
			)
			if data.pendingGifts > 0 then
				Ui.Label(
					body,
					string.format("%d awaiting delivery confirmation", data.pendingGifts),
					28,
					14,
					Ui.Color.Ice
				)
			end
			if data.status == "Ready" then
				local input = Instance.new("TextBox")
				input.Name = "GiftRecipient"
				input.Size = UDim2.new(1, 0, 0, 44)
				input.Text = draft
				input.ClearTextOnFocus = false
				input.PlaceholderText = "Recipient's Roblox username"
				input.PlaceholderColor3 = Ui.Color.Muted
				input.TextColor3 = Ui.Color.Ink
				input.Font = Enum.Font.GothamMedium
				input.TextSize = 15
				input.TextXAlignment = Enum.TextXAlignment.Left
				input.BackgroundColor3 = Ui.Color.Panel
				input.BorderSizePixel = 0
				input.Parent = body
				Ui.Pad(input, 8)
				Ui.Trim(input, 8)
				Ui.Outline(input, Ui.Color.Edge)
				input:GetPropertyChangedSignal("Text"):Connect(function()
					draft = string.sub(input.Text, 1, 24)
				end)
				local buttons = Ui.Row(body, "GiftActions", 44)
				Ui.Split(
					Ui.Button(buttons, string.format("Buy credit · %d Robux", product.Robux), function()
						shop:FireServer({ action = "BuyProduct", key = productKey })
					end),
					2
				)
				Ui.Split(
					Ui.Button(buttons, "Send gift", function()
						if credits > 0 then
							shop:FireServer({ action = "SendGift", key = selected.id, recipient = input.Text })
						else
							screen.Notice("Buy a matching gift credit first.")
						end
					end, credits > 0),
					2
				)
			end
			Ui.Label(body, "Choose a gift", 30, 17, Ui.Color.Gold)
			for _, gift in choices do
				local value = data.giftCredits[gift.id] or 0
				Ui.Button(
					body,
					gift.name .. (if value > 0 then string.format(" · %d ready", value) else ""),
					function()
						selected = gift
						open()
					end,
					selected == gift
				)
			end
		end)
	end
	ClientState.Changed:Connect(function()
		if screen.Active() == "Gifts" then
			open()
		end
	end)
	return open
end

return table.freeze(GiftUiClient)
