--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DevClock = require(ReplicatedStorage.Utils.DevClock)
local HolidayConfig = require(ReplicatedStorage.Contracts.HolidayConfig)
local PromoCodes = require(ReplicatedStorage.Contracts.PromoCodesConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClientState = require("./ClientState")
local Ui = require("./Ui")

local HolidayUiClient = {}

function HolidayUiClient.Start(screen: Ui.Screen)
	local shop = Remotes.Get().ShopAction
	local draft = ""
	local detailCountdown: TextLabel? = nil
	local showCodes = false
	screen.OnClose("Holiday", function()
		draft = ""
		detailCountdown = nil
	end)
	local function open()
		screen.Open("Holiday", if showCodes then "Codes & Updates" else HolidayConfig.Title, function(body)
			local data = ClientState.Get()
			local now = DevClock.ServerNow()
			detailCountdown = nil
			Ui.Label(body, string.format("%d Ornaments available", data.ornaments), 30, 15)
			if showCodes then
				local active: { string } = {}
				for _, code in PromoCodes.Order do
					if PromoCodes.IsActive(code, now) then
						table.insert(active, code)
					end
				end
				local updates = Ui.Label(
					body,
					PromoCodes.Update .. "\nActive codes · " .. table.concat(active, " · "),
					0,
					15,
					Ui.Color.Ice
				)
				updates.AutomaticSize = Enum.AutomaticSize.Y
			else
				detailCountdown = Ui.Label(body, HolidayConfig.Countdown(now), 34, 16, Ui.Color.Gold)
			end
			if not showCodes and HolidayConfig.IsOpen(now) then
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
			input.Font = Enum.Font.Code
			input.TextSize = 16
			input.TextXAlignment = Enum.TextXAlignment.Left
			input.BackgroundColor3 = Ui.Color.Panel
			input.BorderSizePixel = 0
			input.Parent = row
			Ui.Pad(input, 8)
			Ui.Trim(input, 8)
			Ui.Outline(input, Ui.Color.Edge)
			local function redeem()
				if screen.Active() ~= "Holiday" or row.Parent ~= body then
					return
				end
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
		while screen.Gui.Parent do
			local now = DevClock.ServerNow()
			local openNow = HolidayConfig.IsOpen(now)
			if screen.Active() == "Holiday" then
				if openNow ~= wasOpen then
					open()
				elseif detailCountdown then
					detailCountdown.Text = HolidayConfig.Countdown(now)
				end
			end
			wasOpen = openNow
			task.wait(1)
		end
	end)
	screen.Track(ClientState.Changed:Connect(function()
		if screen.Active() == "Holiday" then
			open()
		end
	end))
	return function()
		draft = ""
		showCodes = false
		open()
	end, function()
		draft = ""
		showCodes = true
		open()
	end
end

return table.freeze(HolidayUiClient)
