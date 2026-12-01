--!strict

export type Offer = { name: string, price: number, reviveTokens: number?, carCredits: number? }

local offers: { [string]: Offer } = {
	MidnightKit = { name = "Midnight Rescue Kit · 1 revive token", price = 20, reviveTokens = 1 },
	FrostlightCar = { name = "Frostlight Car Voucher · 1 car credit", price = 35, carCredits = 1 },
}
for _, offer in offers do
	table.freeze(offer)
end

local HolidayConfig = {
	Title = "Sanctuary Holiday Shop",
	StartsAt = 1796083200, -- Dec 1, 2026, 00:00 UTC.
	EndsAt = 1798243200, -- Dec 26, 2026, 00:00 UTC.
	OfferOrder = table.freeze({ "MidnightKit", "FrostlightCar" }),
	Offers = table.freeze(offers),
}

function HolidayConfig.IsOpen(now: number): boolean
	return now >= HolidayConfig.StartsAt and now < HolidayConfig.EndsAt
end

function HolidayConfig.Countdown(now: number): string
	if now >= HolidayConfig.EndsAt then
		return "Holiday shop closed"
	end
	local before = now < HolidayConfig.StartsAt
	local boundary = if before then HolidayConfig.StartsAt else HolidayConfig.EndsAt
	local minutes = math.ceil((boundary - now) / 60)
	local time = if minutes >= 1440
		then string.format("%dd %dh", math.floor(minutes / 1440), math.floor(minutes / 60) % 24)
		elseif minutes >= 60 then string.format("%dh %02dm", math.floor(minutes / 60), minutes % 60)
		else string.format("%dm", minutes)
	return (if before then "Holiday shop opens in " else "Holiday shop closes in ") .. time
end

return table.freeze(HolidayConfig)
