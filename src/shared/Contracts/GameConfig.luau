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
	-- Reserved run servers (published game only; Studio keeps every crew in one server on its own lane).
	-- Set false to ship the shared-server lane flow instead (then set a small max players per server in Creator Hub).
	ReservedRunServers = true,
	RunManifestStore = "RunManifests", -- MemoryStore hash map: reserved server id -> crew manifest
	RunManifestTtlSec = 900, -- a crew that never arrives leaves no manifest behind
	RunServerWaitSec = 20, -- the run server waits this long for the whole crew (starts sooner when all are in)
	BoardingTeleportTimeoutSec = 30, -- a boarder still in the lodge after this is released back to the pads
	TeleportRetryDelaySec = 2,
	PurchasePromptTimeoutSec = 120,
	PassLookupRetrySec = 5,
	-- On live servers, remove passes from the experience owner's save that Roblox says they don't own (test grants).
	DropOwnerTestPasses = true,
})
