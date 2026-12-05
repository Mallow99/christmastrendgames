--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Classes = require(ReplicatedStorage.Contracts.ClassConfig)
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")
local ShopButton = require("./ShopButton")
local GiftUiClient = {}

local choices = {
	{ id = "StartingPassengerCar", name = "Starting Passenger Car" },
	{ id = "ArmoredCaboose", name = "Armored Caboose" },
	{ id = "DoubleOrnaments", name = "Double Ornaments" },
	{ id = Config.AuroraLineId, name = Config.TrainLiveries[Config.AuroraLineId].Name },
}
for _, id in Classes.Order do
	if Config.Gamepasses[id] then
		table.insert(choices, { id = id, name = Classes.ById[id].DisplayName })
	end
end

function GiftUiClient.Start(screen: Ui.Screen)
	local shop = Remotes.Get().ShopAction
	local selected = choices[1]
	local draft = ""
	local picking = false
	screen.OnClose("Gifts", function()
		selected, draft, picking = choices[1], "", false
	end)
	local function open()
		screen.Open("Gifts", "Send a train gift", function(body)
			local data = ClientState.Get()
			local credits = data.giftCredits[selected.id] or 0
			local productKey = "Gift" .. selected.id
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
			local class = Classes.ById[selected.id]
			local perk = if class then class.Description else ShopButton.PassPerk(selected.id)
			if selected.id == Config.AuroraLineId then
				perk =
					"Permanent cosmetic. Paint appears when the recipient leads. The skin applies when they carry a Warmth Lantern."
			end
			if perk then
				Ui.Label(body, perk, 0, 14, Ui.Color.Ice)
			end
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
				Ui.Button(
					body,
					if picking then "Hide players in this server" else "Choose a player in this server",
					function()
						picking = not picking
						open()
					end
				)
				if picking then
					local roster = Players:GetPlayers()
					table.sort(roster, function(a, b)
						return string.lower(a.Name) < string.lower(b.Name)
					end)
					if #roster <= 1 then
						Ui.Label(
							body,
							"You can still send a gift by Roblox username.",
							36,
							14,
							Ui.Color.Muted
						)
					end
					for _, player in roster do
						if player ~= Players.LocalPlayer then
							Ui.Button(
								body,
								string.format("%s (@%s)", player.DisplayName, player.Name),
								function()
									draft = player.Name
									picking = false
									open()
								end
							)
						end
					end
				end
				local input = Instance.new("TextBox")
				input.Name = "GiftRecipient"
				input.Size = UDim2.new(1, 0, 0, 44)
				input.Text = draft
				input.ClearTextOnFocus = false
				input.PlaceholderText = "Recipient's Roblox username"
				input.PlaceholderColor3 = Ui.Color.Muted
				input.TextColor3 = Ui.Color.Ink
				input.Font = Enum.Font.Code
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
				Ui.Split(ShopButton.Create(screen, buttons, "BuyProduct", productKey, "Buy credit"), 2)
				Ui.Split(
					Ui.Button(buttons, "Send gift", function()
						if credits > 0 then
							shop:FireServer({ action = "SendGift", key = selected.id, recipient = input.Text })
						else
							screen.Notice("Buy a matching gift credit first.")
						end
					end, credits > 0, credits > 0),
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
	screen.Track(ClientState.Changed:Connect(function()
		if screen.Active() == "Gifts" then
			open()
		end
	end))
	return open
end

return table.freeze(GiftUiClient)
