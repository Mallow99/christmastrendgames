--!strict

local Types = require("./Types")

local difficultyInfo = table.freeze({
	Easy = table.freeze({
		Label = "Easy",
		RewardMultiplier = 0.9,
		Summary = "0.9x Ornaments · Chill ride",
	}),
	Normal = table.freeze({
		Label = "Normal",
		RewardMultiplier = 1.0,
		Summary = "1.0x Ornaments · Standard run",
	}),
	Hard = table.freeze({
		Label = "Hard",
		RewardMultiplier = 1.5,
		Summary = "1.5x Ornaments · Fierce enemies",
	}),
	Nightmare = table.freeze({
		Label = "Nightmare",
		RewardMultiplier = 2.2,
		Summary = "2.2x Ornaments · Brutal storm",
	}),
})

local donationGoals = table.freeze({
	table.freeze({ Target = 100, Title = "Warm Hearth" }),
	table.freeze({ Target = 500, Title = "Golden Lanterns" }),
	table.freeze({ Target = 2500, Title = "Starlight Express" }),
	table.freeze({ Target = 10000, Title = "Aurora Festival" }),
	table.freeze({ Target = 25000, Title = "North Pole Legend" }),
})

local difficulties: { Types.Difficulty } =
	table.freeze({ "Easy", "Normal", "Hard", "Nightmare" } :: { Types.Difficulty })

return table.freeze({
	Title = "[🎄] North Pole Express",
	RouteDistanceKm = 20,
	ArrivalSeconds = 5,
	PadAutoDepartSeconds = 8, -- countdown once every seat on a pad is taken
	PadOpenSeatSeconds = 15, -- countdown while a pad still has open seats (solo kids, friends on the way)
	ReviveWindowSec = 15,
	RunEndSettleSeconds = 3, -- the crew stays on the train this long after a win or loss before the lodge
	BasePassengerSeats = 2,
	PartySizes = table.freeze({ 1, 2, 3, 4 }),
	Difficulties = difficulties,
	DifficultyInfo = difficultyInfo,
	DonationGoals = donationGoals,
	LobbyX = -240,
	LobbyZ = -180,
	ProfileStoreName = "NorthPoleExpress_Player_v1",
	ProfileLoadTimeoutSec = 20,
	ReceiptSaveTimeoutSec = 8,
	PurchasePromptTimeoutSec = 120,
	PassLookupRetrySec = 5,
})
