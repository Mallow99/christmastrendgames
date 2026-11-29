--!strict
-- Onboarding funnel steps from docs/DESIGN.md, in order. The index is what AnalyticsService logs.

return table.freeze({
	SpawnReady = 1,
	FirstTicket = 2,
	FirstSelection = 3,
	FirstWrap = 4,
	FirstPayout = 5,
	SecondPayout = 6,
	StockRack = 7,
	Teddy = 8,
	AfterTeddy = 9,
	StoreOpened = 10,
	Rejoined = 11,

	Names = table.freeze({
		"Spawn ready",
		"First ticket shown",
		"First selection made",
		"First successful wrap",
		"First payout",
		"Second payout",
		"Stock Rack bought",
		"Teddy completed",
		"Started another order or a Rush",
		"Store opened",
		"Rejoined",
	}),
})
