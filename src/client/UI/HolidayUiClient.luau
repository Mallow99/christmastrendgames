--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HolidayConfig = require(ReplicatedStorage.Contracts.HolidayConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")

local HolidayUiClient = {}

function HolidayUiClient.Start(screen: Ui.Screen, dock: Frame)
	local shop = Remotes.Get().ShopAction
	local draft = ""
	local countdown = Ui.Label(dock, "", 23, 13, Ui.Color.Gold)
	countdown.LayoutOrder = 3
	countdown.TextXAlignment = Enum.TextXAlignment.Center
	local detailCountdown: TextLabel? = nil
	local function open()
		screen.Open("Holiday", HolidayConfig.Title, function(body)
			local data = ClientState.Get()
			local now = workspace:GetServerTimeNow()
			detailCountdown = Ui.Label(body, HolidayConfig.Countdown(now), 34, 16, Ui.Color.Gold)
			Ui.Label(body, string.format("%d Ornaments available", data.ornaments), 30, 15)
			if HolidayConfig.IsOpen(now) then
				for _, key in HolidayConfig.OfferOrder do
					local offer = HolidayConfig.Offers[key]
					Ui.Label(body, offer.name, 38, 15)
					if data.status == "Ready" then
						Ui.Button(body, string.format("Buy for %d Ornaments", offer.price), function()
							shop:FireServer({ action = "BuyHolidayOffer", key = key })
						end, true)
					end
				end
			end
			Ui.Label(body, "Redeem a promo code", 31, 17, Ui.Color.Gold)
			local row = Ui.Row(body, "CodeRedemption", 44)
			local input = Instance.new("TextBox")
			input.Name = "PromoCode"
			input.Size = UDim2.new(0.62, -4, 1, 0)
			input.PlaceholderText = "Enter code"
			input.PlaceholderColor3 = Ui.Color.Muted
			input.Text = draft
			input.ClearTextOnFocus = false
			input.TextColor3 = Ui.Color.Ink
			input.Font = Enum.Font.GothamMedium
			input.TextSize = 16
			input.TextXAlignment = Enum.TextXAlignment.Left
			input.BackgroundColor3 = Ui.Color.Panel
			input.BorderSizePixel = 0
			input.Parent = row
			Ui.Pad(input, 8)
			Ui.Trim(input, 8)
			Ui.Outline(input, Ui.Color.Edge)
			local function redeem()
				if data.status == "Ready" and #input.Text >= 1 and #input.Text <= 32 then
					shop:FireServer({ action = "RedeemCode", key = input.Text })
				elseif data.status ~= "Ready" then
					screen.Notice("Promo codes require a writable save.")
				else
					screen.Notice("Enter a code of up to 32 characters.")
				end
			end
			input:GetPropertyChangedSignal("Text"):Connect(function()
				draft = string.sub(input.Text, 1, 32)
			end)
			input.FocusLost:Connect(function(enterPressed)
				if enterPressed then
					redeem()
				end
			end)
			Ui.Button(row, "Apply code", redeem).Size = UDim2.new(0.38, -4, 1, 0)
		end)
	end
	local wasOpen: boolean? = nil
	task.spawn(function()
		while dock.Parent do
			local now = workspace:GetServerTimeNow()
			local openNow = HolidayConfig.IsOpen(now)
			countdown.Text = HolidayConfig.Countdown(now)
			if screen.Active() == "Holiday" then
				if openNow ~= wasOpen then
					open()
				elseif detailCountdown then
					detailCountdown.Text = countdown.Text
				end
			end
			wasOpen = openNow
			task.wait(1)
		end
	end)
	ClientState.Changed:Connect(function()
		if screen.Active() == "Holiday" then
			open()
		end
	end)
	return open
end

return table.freeze(HolidayUiClient)
