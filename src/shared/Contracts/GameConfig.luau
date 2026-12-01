--!strict

return table.freeze({
	Title = "[🎄] North Pole Express",
	RouteDistanceKm = 20,
	ArrivalSeconds = 5,
	ReviveWindowSec = 15,
	BasePassengerSeats = 2,
	PartySizes = table.freeze({ 1, 2, 4 }),
	Difficulties = table.freeze({ "Normal", "Hard" }),
	LobbyX = -240,
	LobbyZ = -180,
	ProfileStoreName = "NorthPoleExpress_Player_v1",
	ProfileLoadTimeoutSec = 20,
	ReceiptSaveTimeoutSec = 8,
	PurchasePromptTimeoutSec = 120,
	PassLookupRetrySec = 5,
})
