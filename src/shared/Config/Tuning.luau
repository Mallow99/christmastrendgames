--!strict

return table.freeze({
	EVENT_START = 1797660000,
	EVENT_END = 1799042340,
	HolidayPreviewSeconds = 600,

	RecipeValues = table.freeze({
		BoxedToy = 20,
		CookieTin = 20,
		OversizedTeddy = 25,
		SledKit = 25,
		ScarfBox = 25,
		RibbonTower = 30,
		SleighParcel = 30,
	}),
	FixtureCosts = table.freeze({
		StockRack = 40,
		WrappingBench = 120,
		ExpressCounter = 250,
		Apprentice = 600,
	}),
	Counter = table.freeze({
		SwatchesPerRow = 3,
		MinTouchPixels = 44,
		WrapSeconds = 0.9,
		BenchWrapSeconds = 0.7,
		TutorialTickets = 2,
	}),
	Automation = table.freeze({
		AutoWrapSeconds = 3,
		ApprenticeSeconds = 12,
		IdleSeconds = 12,
	}),
	Showcase = table.freeze({
		MasteryDeliveries = 3,
		MintHandleDeliveries = 5,
		CreamApronMasteries = 5,
	}),
	Rush = table.freeze({
		SetId = "GiftShop01",
		Tickets = table.freeze({
			"BoxedToy",
			"SledKit",
			"CookieTin",
			"RibbonTower",
			"OversizedTeddy",
			"BoxedToy",
		}),
		DurationSeconds = 60,
		FirstClearCorrect = 4,
		FirstClearCoins = 30,
	}),
	NewSeason = table.freeze({
		BaseCoinsRequired = 2000,
		ManualBonus = 0.10,
	}),
	Commerce = table.freeze({
		DoubleCashBonus = 1,
		MasterBonus = 0.25,
		TipCharges = 20,
		TipBonus = 15,
	}),
	World = table.freeze({
		-- Distance between neighbouring shop plots along Z (each plot is 14 studs deep).
		PlotSpacing = 24,
		-- Seconds before a fallen or reset character is placed back at the counter.
		RespawnSeconds = 2,
	}),
	Data = table.freeze({
		LoadTimeoutSeconds = 60,
		ReceiptTimeoutSeconds = 12,
		SavePollSeconds = 0.25,
	}),
	Targets = table.freeze({
		FirstPayoutSeconds = 20,
		RackSeconds = 60,
		TeddySeconds = 90,
		NewSeasonMinutes = 15,
		PhoneTestPayoutSeconds = 60,
		PhoneTestRackSeconds = 90,
	}),
})
