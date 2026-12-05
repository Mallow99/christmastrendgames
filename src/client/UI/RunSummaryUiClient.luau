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

local function statRow(
	parent: Instance,
	stats: { { name: string, value: string, color: Color3? } },
	rowName: string?
)
	local row = Ui.Frame(parent, rowName or "StatRow", UDim2.new(1, 0, 0, 60))
	for index, stat in stats do
		local tile = Ui.Frame(row, stat.name, UDim2.new(0.5, -3, 1, 0))
		tile.Position = UDim2.new((index - 1) * 0.5, if index == 1 then 0 else 3, 0, 0)
		tile.BackgroundColor3 = Ui.Color.Panel
		tile.BackgroundTransparency = 0
		Ui.Pad(tile, 5)
		local value = Ui.Label(tile, stat.value, 26, 22, stat.color)
		value.TextXAlignment = Enum.TextXAlignment.Center
		local label = Ui.Label(tile, stat.name, 24, 12, Ui.Color.Muted)
		label.Position = UDim2.fromOffset(0, 25)
		label.TextXAlignment = Enum.TextXAlignment.Center
	end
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
				"%d:%02d:%02d  ·  %s",
				math.floor(duration / 3600),
				math.floor(duration / 60) % 60,
				duration % 60,
				result.difficulty or "Express"
			),
			17,
			Ui.Color.Ice
		)
		statRow(card, {
			{ name = "Distance", value = string.format("%.2f km", result.distanceKm), color = Ui.Color.Ice },
			{ name = "Enemies defeated", value = tostring(result.enemiesKilled or 0) },
		})
		statRow(card, {
			{ name = "Candy Bonds", value = tostring(result.candyBonds or 0) },
			{
				name = "Ornaments earned",
				value = if recorded then string.format("+%d", result.ornamentsEarned) else "—",
				color = Ui.Color.Gold,
			},
		})
		statRow(card, {
			{ name = "Presents delivered", value = tostring(result.presentsDelivered or 0) },
			{ name = "Passengers rescued", value = tostring(result.kidsRescued) },
		})
		-- Haul: what the crew took off the land (Dead Rails' end screen counts its bank jobs and loot runs too).
		local haul = wide(card, "HAUL", 18, Ui.Color.Gold)
		haul.Name = "HaulTitle"
		haul.Font = Enum.Font.Arcade
		statRow(card, {
			{ name = "Vaults cracked", value = tostring(result.vaultsOpened or 0) },
			{ name = "Wrecks salvaged", value = tostring(result.wrecksSalvaged or 0) },
		}, "HaulRow")
		statRow(card, {
			{
				name = "Jingle Bucks earned",
				value = tostring(result.bucksEarned or 0),
				color = Ui.Color.Gold,
			},
			{ name = "Snow Towns reached", value = tostring(result.townsVisited or 0) },
		}, "HaulRow")
		if result.auroraCaught then
			local aurora = wide(card, "* CAUGHT THE AURORA REINDEER *", 18, Ui.Color.Ice)
			aurora.Name = "AuroraBanner"
			aurora.Font = Enum.Font.Arcade
			aurora.TextXAlignment = Enum.TextXAlignment.Center
		end
		if not recorded then
			wide(card, "Run rewards unavailable", 15, Ui.Color.Gold)
		end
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
			string.format("%d revives  ·  %d bounties", result.revives or 0, result.bountiesCollected or 0),
			14,
			Ui.Color.Paper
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
			ShopButton.Create(screen, offer, "BuyProduct", "WelcomePack", "North Pole Starter Pack")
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
