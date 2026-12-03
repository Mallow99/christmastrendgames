--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local ClientState = require("./ClientState")
local ShopButton = require("./ShopButton")
local Classes = require(ReplicatedStorage.Contracts.ClassConfig)
local Types = require(ReplicatedStorage.Contracts.Types)
local Ui = require("./Ui")

local function wide(parent: Instance, text: string, size: number, color: Color3?): TextLabel
	local label = Ui.Label(parent, text, 0, size, color)
	label.AutomaticSize = Enum.AutomaticSize.Y
	return label
end

local function render(screen: Ui.Screen, result: Types.RunEnded, recorded: boolean, starterOffer: boolean)
	local duration = result.durationSec or 0
	local class = Classes.ById[result.classId or ""]
	local places: { string } = {}
	local routeVisited: { Types.RouteVisit } = result.routeVisited or {}
	for _, visit in routeVisited do
		table.insert(
			places,
			if visit.variant and visit.variant ~= visit.name
				then visit.name .. " (" .. visit.variant .. ")"
				else visit.name
		)
	end
	local bosses = result.bossesDefeated or {}
	screen.Open("Results", "North Pole Express · Run Report", function(body)
		local card = Ui.Frame(body, "RunCard", UDim2.fromScale(1, 0))
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = Ui.Color.Night
		card.BackgroundTransparency = 0
		Ui.Trim(card, 10)
		Ui.Outline(card, if result.victory then Ui.Color.Gold else Ui.Color.Ice)
		Ui.Pad(card, 10)
		Ui.Stack(card, nil, 6)

		local title = wide(
			card,
			if result.victory then "VICTORY" else "DEFEAT",
			28,
			if result.victory then Ui.Color.Gold else Ui.Color.Ice
		)
		title.Font = Enum.Font.Arcade
		wide(
			card,
			string.format(
				"%.2f km  ·  %d:%02d:%02d  ·  %s",
				result.distanceKm,
				math.floor(duration / 3600),
				math.floor(duration / 60) % 60,
				duration % 60,
				result.difficulty or "Express"
			),
			17,
			Ui.Color.Ice
		)
		wide(
			card,
			string.format(
				"Seed %s  ·  %s",
				tostring(result.routeSeed or "—"),
				if class then class.DisplayName else result.classId or "Class unavailable"
			),
			14
		)
		wide(
			card,
			string.format(
				"%d presents delivered  ·  %d passengers rescued",
				result.presentsDelivered or 0,
				result.kidsRescued
			),
			15
		)
		wide(
			card,
			string.format(
				"%d enemies defeated  ·  %d revives  ·  %d Candy Bonds  ·  %d bounties",
				result.enemiesKilled or 0,
				result.revives or 0,
				result.candyBonds or 0,
				result.bountiesCollected or 0
			),
			14,
			Ui.Color.Paper
		)
		wide(
			card,
			if recorded
				then string.format("+%d Ornaments earned", result.ornamentsEarned)
				else "Run rewards unavailable",
			17,
			Ui.Color.Gold
		)
		wide(
			card,
			"Route  ·  " .. (if #places > 0 then table.concat(places, " → ") else "No route data"),
			14
		)
		wide(
			card,
			"Bosses  ·  " .. (if #bosses > 0 then table.concat(bosses, " · ") else "None defeated"),
			14
		)
		if
			starterOffer
			and not ClientState.Get().starterPackBought
			and ShopButton.IsAvailable("BuyProduct", "WelcomePack")
		then
			local offer = Ui.Frame(body, "StarterOffer", UDim2.fromScale(1, 0))
			offer.AutomaticSize = Enum.AutomaticSize.Y
			Ui.Stack(offer, nil, 6)
			wide(offer, Config.WelcomeDescription(), 14, Ui.Color.Ice)
			ShopButton.Create(offer, "BuyProduct", "WelcomePack", "North Pole Starter Pack")
			local changed = ClientState.Changed:Connect(function()
				if ClientState.Get().starterPackBought then
					offer:Destroy()
				end
			end)
			offer.Destroying:Once(function()
				changed:Disconnect()
			end)
		end
		Ui.Button(body, "Close report", screen.Close, true)
	end)
end

return table.freeze({ Render = render })
