--!strict

local ClassConfig = require("./ClassConfig")
local CarUpgradeConfig = require("./CarUpgradeConfig")

export type Product = {
	Id: number,
	Robux: number,
	Ornaments: number?,
	Revives: number?,
	Cars: number?,
	GiftPass: string?,
	DonationRobux: number?,
	Label: string?,
}
export type Pass = { Id: number, Robux: number, ClassId: string?, LiveryId: string? }

export type AdventReward = {
	Ornaments: number?,
	Revives: number?,
	Cars: number?,
	ClassId: string?,
	Livery: string?,
}

type Livery = {
	Name: string,
	Body: string,
	Trim: string,
	Pattern: string,
	PreviewModel: string?,
	LanternModel: string?,
}

local auroraId = "AuroraLine"
local liveries: { [string]: Livery } = table.freeze({
	Classic = table.freeze({ Name = "Classic Express", Body = "", Trim = "", Pattern = "" }),
	Snowplow = table.freeze({ Name = "Snowplow Blue", Body = "3B6482", Trim = "AFDDEA", Pattern = "Frost" }),
	GoldenPolar = table.freeze({
		Name = "Golden Polar Express",
		Body = "B47D1D",
		Trim = "FFE6A0",
		Pattern = "Gilt",
	}),
	Midnight2027 = table.freeze({
		Name = "Midnight 2027",
		Body = "241B48",
		Trim = "D6C2FF",
		Pattern = "Starburst",
	}),
	[auroraId] = table.freeze({
		Name = "Aurora Line",
		Body = "17635D",
		Trim = "E3BA74",
		Pattern = "Starburst",
		PreviewModel = "AuroraLocomotive",
		LanternModel = "AuroraLantern",
	}),
})

local adventRewards: { AdventReward } = {
	{ Ornaments = 15 },
	{ Revives = 1 },
	{ Ornaments = 20 },
	{ Ornaments = 25, Cars = 1 },
	{ Revives = 1 },
	{ Livery = "Snowplow" },
	{ ClassId = "ToyPacker", Ornaments = 35 },
	{ Ornaments = 35 },
	{ Ornaments = 45, Revives = 1 },
	{ Ornaments = 55 },
	{ Ornaments = 65, Cars = 1 },
	{ Livery = "GoldenPolar" },
}
local newYearRewards: { AdventReward } = {
	{ Ornaments = 20 },
	{ Revives = 1 },
	{ Ornaments = 25 },
	{ Cars = 1 },
	{ Ornaments = 35, Revives = 1 },
	{ Ornaments = 50 },
	{ Livery = "Midnight2027" },
}

export type CalendarDay = {
	Id: string,
	Label: string,
	DayNumber: number,
	StartsAt: number,
	EndsAt: number,
	Reward: AdventReward,
	Milestone: boolean,
}

export type CalendarSchedule = {
	Christmas: { CalendarDay },
	NewYear: { CalendarDay },
	ByDate: { [string]: CalendarDay },
	ChristmasStartsAt: number,
	NewYearStartsAt: number,
	Midnight: number,
	EndsAt: number,
	CatchupSalesEnd: number,
}

-- Each window starts at local midnight in Chicago (06:00 UTC during this winter event).
local daySeconds = 86400
local centralOffset = 6 * 3600
local christmasStart = 1797228000 -- Dec 14, 2026 06:00 UTC
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local function dayStart(epoch: number): number
	return math.floor((epoch - centralOffset) / daySeconds) * daySeconds + centralOffset
end

-- Howard Hinnant's civil-from-days algorithm: converts integer Unix days (since 1970-01-01) to (year, month, day).
local function civilFromUnixDay(z: number): (number, number, number)
	local shifted = z + 719468
	local era = (if shifted >= 0 then shifted else shifted - 146096) // 146097
	local doe = shifted - era * 146097
	local yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
	local y = yoe + era * 400
	local doy = doe - (365 * yoe + yoe // 4 - yoe // 100)
	local mp = (5 * doy + 2) // 153
	local d = doy - (153 * mp + 2) // 5 + 1
	local m = mp + (if mp < 10 then 3 else -9)
	y += if m <= 2 then 1 else 0
	return y, m, d
end

local function makeDaysFromStart(
	rewards: { AdventReward },
	startAt: number,
	dayOffset: number,
	newYear: boolean,
	byDate: { [string]: CalendarDay }
): { CalendarDay }
	local days = {}
	for index, reward in rewards do
		local opens = startAt + (index - 1) * daySeconds
		local unixDay = (opens - centralOffset) // daySeconds
		local year, month, dayOfMonth = civilFromUnixDay(unixDay)
		local id = string.format("%04d-%02d-%02d", year, month, dayOfMonth)
		local day = table.freeze({
			Id = id,
			Label = MONTHS[month] .. " " .. tostring(dayOfMonth),
			DayNumber = dayOffset + index,
			StartsAt = opens,
			EndsAt = opens + daySeconds,
			Reward = table.freeze(table.clone(reward)),
			Milestone = index == #rewards or (not newYear and index == 7),
		})
		byDate[id] = day
		table.insert(days, day)
	end
	return table.freeze(days)
end

local function forStart(startAt: number?): CalendarSchedule
	local base = if startAt and startAt > 0 then dayStart(startAt) else christmasStart
	local bonusStart = base + #adventRewards * daySeconds
	local totalDays = #adventRewards + #newYearRewards
	local byDate: { [string]: CalendarDay } = {}
	local christmas = makeDaysFromStart(adventRewards, base, 0, false, byDate)
	local newYear = makeDaysFromStart(newYearRewards, bonusStart, #adventRewards, true, byDate)
	return table.freeze({
		Christmas = christmas,
		NewYear = newYear,
		ByDate = table.freeze(byDate),
		ChristmasStartsAt = base,
		NewYearStartsAt = bonusStart,
		Midnight = base + (totalDays - 1) * daySeconds,
		EndsAt = base + totalDays * daySeconds,
		CatchupSalesEnd = base + (totalDays + 7) * daySeconds,
	})
end

local defaultSchedule = forStart(christmasStart)

local function hasMissedDay(claimed: { [string]: boolean }, now: number, startAt: number?): boolean
	local schedule = forStart(startAt)
	for id, day in schedule.ByDate do
		if day.EndsAt <= now and not claimed[id] then
			return true
		end
	end
	return false
end

local products: { [string]: Product } = {
	Revive = { Id = 3741021808, Robux = 39, Revives = 1 },
	-- Keep the legacy ID routable for receipts issued before the new offer.
	StarterPack = { Id = 0, Robux = 99, Ornaments = 75, Revives = 1, Cars = 1 },
	-- Universe 10780667718 developer product IDs.
	WelcomePack = {
		Id = 3741021816,
		Robux = 99,
		Ornaments = 75,
		Revives = 2,
		Cars = 1,
		Label = "North Pole Starter Pack",
	},
	-- The old ID remains receipt-only. Catch-up tickets use the new ID.
	AdventEarly = { Id = 0, Robux = 49, Label = "Legacy Advent Credit" },
	CalendarCatchup = { Id = 3741021828, Robux = 49, Label = "Missed Day Ticket" },
	ExtraCarInstant = { Id = 3741021835, Robux = 49, Cars = 1 },
	OrnamentsSmall = { Id = 3741021838, Robux = 49, Ornaments = 30 },
	OrnamentsMed = { Id = 3741021847, Robux = 149, Ornaments = 110 },
	OrnamentsLarge = { Id = 3741021853, Robux = 399, Ornaments = 350 },
	Donate10 = { Id = 3741021868, Robux = 10, DonationRobux = 10, Label = "Hot Cocoa Tip" },
	Donate50 = { Id = 3741021878, Robux = 50, DonationRobux = 50, Label = "Warm Hearth Tip" },
	Donate250 = { Id = 3741021890, Robux = 250, DonationRobux = 250, Label = "Golden Bell Gift" },
	Donate1000 = { Id = 3741021897, Robux = 1000, DonationRobux = 1000, Label = "Express Patron" },
	Donate5000 = { Id = 3741021903, Robux = 5000, DonationRobux = 5000, Label = "Santa's Benefactor" },
}

export type CodeReward = { ornaments: number?, reviveTokens: number?, holidayOnly: boolean? }

local publicCodes: { [string]: CodeReward } = {
	NORTHPOLE = table.freeze({ ornaments = 20 }),
	RESCUE = table.freeze({ ornaments = 15 }),
	SANTA2026 = table.freeze({ reviveTokens = 1, holidayOnly = true }),
}

-- Add campaign codes here. Creator codes are redeemable but omitted from the public board and wiki.
local creatorCodes: { [string]: CodeReward } = {
	-- CREATOR1 = table.freeze({ ornaments = 20 }),
}

local donationOrder = table.freeze({
	"Donate10",
	"Donate50",
	"Donate250",
	"Donate1000",
	"Donate5000",
})

local passes: { [string]: Pass } = {
	[auroraId] = { Id = 2107503970, Robux = 249, LiveryId = auroraId },
	DoubleOrnaments = { Id = 2108955057, Robux = 149 },
	StartingPassengerCar = { Id = 2109105004, Robux = CarUpgradeConfig.PassengerCar.Robux },
	ArmoredCaboose = { Id = 2110243936, Robux = CarUpgradeConfig.ArmoredCaboose.Robux },
}

-- Class passes and their gift products use different Creator Hub IDs.
local classPassIds: { [string]: number } = {
	Conductor = 2111271905,
	ElfMedic = 2110659860,
	SantasGuard = 2107954112,
	RichKid = 2109050962,
	KrampusHunter = 2108973163,
	HeadElf = 2109620869,
	SnowQueensElf = 2111339784,
	SantasApprentice = 2110098357,
}
local giftProductIds: { [string]: number } = {
	[auroraId] = 3741021907,
	DoubleOrnaments = 3741021914,
	StartingPassengerCar = 3741021923,
	ArmoredCaboose = 3741021929,
	Conductor = 3741021932,
	ElfMedic = 3741021938,
	SantasGuard = 3741021949,
	RichKid = 3741021958,
	KrampusHunter = 3741021968,
	HeadElf = 3741021975,
	SnowQueensElf = 3741021983,
	SantasApprentice = 3741021988,
}

for classId, class in ClassConfig.ById do
	if class.Robux and class.Robux > 0 then
		passes[classId] = { Id = classPassIds[classId] or 0, Robux = class.Robux, ClassId = classId }
	end
end

for key, pass in passes do
	products["Gift" .. key] = { Id = giftProductIds[key] or 0, Robux = pass.Robux, GiftPass = key }
end

for _, product in products do
	table.freeze(product)
end
for _, pass in passes do
	table.freeze(pass)
end

local function indexIds<T>(
	offers: { [string]: T },
	getId: (T) -> number
): ({ [number]: string }, { [number]: boolean })
	local index: { [number]: string } = {}
	local duplicates: { [number]: boolean } = {}
	for key, offer in offers do
		local id = getId(offer)
		if id > 0 and id < math.huge and id % 1 == 0 then
			if index[id] or duplicates[id] then
				index[id] = nil
				duplicates[id] = true
			else
				index[id] = key
			end
		end
	end
	return index, duplicates
end

local function adventDescription(reward: AdventReward): string
	local items = {}
	if reward.Ornaments then
		table.insert(items, string.format("%d Ornaments", reward.Ornaments))
	end
	if reward.Revives then
		table.insert(
			items,
			string.format("%d revive token%s", reward.Revives, if reward.Revives == 1 then "" else "s")
		)
	end
	if reward.Cars then
		table.insert(
			items,
			string.format("%d car credit%s", reward.Cars, if reward.Cars == 1 then "" else "s")
		)
	end
	if reward.ClassId then
		table.insert(items, ClassConfig.ById[reward.ClassId].DisplayName .. " class")
	end
	if reward.Livery then
		table.insert(items, liveries[reward.Livery].Name .. " livery")
	end
	return table.concat(items, " + ")
end

local welcomeStartingFuel = 10

local function welcomeDescription(): string
	local pack = products.WelcomePack
	return string.format(
		"%d Ornaments, %d revive tokens, %d car credit, and +%d%% starting fuel when you ride.",
		pack.Ornaments or 0,
		pack.Revives or 0,
		pack.Cars or 0,
		welcomeStartingFuel
	)
end

return table.freeze({
	WelcomeDescription = welcomeDescription,
	Calendar = table.freeze({
		Christmas = defaultSchedule.Christmas,
		NewYear = defaultSchedule.NewYear,
		ByDate = defaultSchedule.ByDate,
		ChristmasStartsAt = defaultSchedule.ChristmasStartsAt,
		NewYearStartsAt = defaultSchedule.NewYearStartsAt,
		Midnight = defaultSchedule.Midnight,
		CatchupSalesEnd = defaultSchedule.CatchupSalesEnd,
		DayStart = dayStart,
		ForStart = forStart,
		HasMissedDay = hasMissedDay,
		Describe = adventDescription,
	}),
	TrainLiveries = liveries,
	AuroraLineId = auroraId,
	PublicCodes = table.freeze(publicCodes),
	PublicCodeOrder = table.freeze({ "NORTHPOLE", "RESCUE", "SANTA2026" }),
	CreatorCodes = table.freeze(creatorCodes),
	TrainLiveryOrder = table.freeze({ "Classic", "Snowplow", "GoldenPolar", "Midnight2027" }),
	WelcomeStartingFuel = welcomeStartingFuel,
	DevProducts = table.freeze(products),
	Gamepasses = table.freeze(passes),
	DonationOrder = donationOrder,
	IndexIds = indexIds,
})
