--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local MonetizationConfig = require(ReplicatedStorage.Contracts.MonetizationConfig)
local ClientState = require("./ClientState")
local ShopButton = require("./ShopButton")
local Ui = require("./Ui")

local DonationUiClient = {}

function DonationUiClient.Start(screen: Ui.Screen)
	local function open()
		screen.Open("Donations", "Donation Spot", function(body)
			local state = ClientState.Get()
			Ui.Label(
				body,
				string.format("Your total donated: %d Robux", state.donatedRobux),
				34,
				17,
				Ui.Color.Gold
			)
			Ui.Label(
				body,
				"Support North Pole Express! Every donation counts toward the Top Donors leaderboard and community Donation Goals.",
				46,
				14,
				Ui.Color.Muted
			)

			Ui.Label(body, "Donate Robux", 26, 17)
			for _, key in MonetizationConfig.DonationOrder do
				local offer = MonetizationConfig.DevProducts[key]
				if offer then
					ShopButton.Create(screen, body, "BuyProduct", key, offer.Label or key, key == "Donate250")
				end
			end

			Ui.Label(body, "Donation Goals", 30, 17, Ui.Color.Ice)
			for _, goal in GameConfig.DonationGoals do
				local reached = state.donatedRobux >= goal.Target
				Ui.Label(
					body,
					string.format(
						"%s  %d R$ · %s",
						if reached then "✓" else "○",
						goal.Target,
						goal.Title
					),
					24,
					14,
					if reached then Ui.Color.Gold else Ui.Color.Muted
				)
			end
		end)
	end
	screen.Track(ClientState.Changed:Connect(function()
		if screen.Active() == "Donations" then
			open()
		end
	end))
	return open
end

return table.freeze(DonationUiClient)
