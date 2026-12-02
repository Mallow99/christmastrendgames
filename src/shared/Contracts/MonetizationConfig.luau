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
	StartsAt: number,
	EndsAt: number,
	Reward: AdventReward,
	Milestone: boolean,
}

-- Each window starts at local midnight in Chicago (06:00 UTC during this winter event).
local daySeconds = 86400
local christmasStart = 1797228000 -- Dec 14, 2026
local newYearStart = 1798264800 -- Dec 26, 2026
local midnight = 1798783200 -- Jan 1, 2027
local catchupSalesEnd = 1799388000 -- Jan 8, 2027
local byDate: { [string]: CalendarDay } = {}

local function makeDays(
	rewards: { AdventReward },
	startAt: number,
	startDate: number,
	newYear: boolean
): { CalendarDay }
	local days = {}
	for index, reward in rewards do
		local date = startDate + index - 1
		local january = date > 31
		local dayOfMonth = if january then date - 31 else date
		local id = if january
			then string.format("2027-01-%02d", dayOfMonth)
			else string.format("2026-12-%02d", dayOfMonth)
		local opens = startAt + (index - 1) * daySeconds
		local day = table.freeze({
			Id = id,
			Label = (if january then "Jan " else "Dec ") .. dayOfMonth,
			StartsAt = opens,
			EndsAt = opens + daySeconds,
			Reward = table.freeze(reward),
			Milestone = index == #rewards or (not newYear and index == 7),
		})
		byDate[id] = day
		table.insert(days, day)
	end
	return table.freeze(days)
end

local christmasDays = makeDays(adventRewards, christmasStart, 14, false)
local newYearDays = makeDays(newYearRewards, newYearStart, 26, true)

local function hasMissedDay(claimed: { [string]: boolean }, now: number): boolean
	for id, day in byDate do
		if day.EndsAt <= now and not claimed[id] then
			return true
		end
	end
	return false
end

local products: { [string]: Product } = {
	Revive = { Id = 0, Robux = 39, Revives = 1 },
	-- Keep the legacy ID routable for receipts issued before the new offer.
	StarterPack = { Id = 0, Robux = 99, Ornaments = 75, Revives = 1, Cars = 1 },
	-- Paste a separate Creator Hub product ID for each new offer.
	WelcomePack = {
		Id = 0,
		Robux = 99,
		Ornaments = 75,
		Revives = 2,
		Cars = 1,
		Label = "North Pole Starter Pack",
	},
	-- The old ID remains receipt-only. Catch-up tickets use the new ID.
	AdventEarly = { Id = 0, Robux = 49, Label = "Legacy Advent Credit" },
	CalendarCatchup = { Id = 0, Robux = 49, Label = "Missed Day Ticket" },
	ExtraCarInstant = { Id = 0, Robux = 49, Cars = 1 },
	OrnamentsSmall = { Id = 0, Robux = 49, Ornaments = 30 },
	OrnamentsMed = { Id = 0, Robux = 149, Ornaments = 110 },
	OrnamentsLarge = { Id = 0, Robux = 399, Ornaments = 350 },
	Donate10 = { Id = 0, Robux = 10, DonationRobux = 10, Label = "Hot Cocoa Tip" },
	Donate50 = { Id = 0, Robux = 50, DonationRobux = 50, Label = "Warm Hearth Tip" },
	Donate250 = { Id = 0, Robux = 250, DonationRobux = 250, Label = "Golden Bell Gift" },
	Donate1000 = { Id = 0, Robux = 1000, DonationRobux = 1000, Label = "Express Patron" },
	Donate5000 = { Id = 0, Robux = 5000, DonationRobux = 5000, Label = "Santa's Benefactor" },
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
	-- Paste the Creator Hub pass ID here after the cosmetic set is approved.
	[auroraId] = { Id = 0, Robux = 249, LiveryId = auroraId },
	DoubleOrnaments = { Id = 0, Robux = 149 },
	StartingPassengerCar = { Id = 0, Robux = CarUpgradeConfig.PassengerCar.Robux },
	ArmoredCaboose = { Id = 0, Robux = CarUpgradeConfig.ArmoredCaboose.Robux },
}

-- Class passes and their gift products use different Creator Hub IDs.
local classPassIds: { [string]: number } = {
	Conductor = 0,
	ElfMedic = 0,
	SantasGuard = 0,
	RichKid = 0,
	KrampusHunter = 0,
	HeadElf = 0,
	SnowQueensElf = 0,
	SantasApprentice = 0,
}
local giftProductIds: { [string]: number } = {
	[auroraId] = 0,
	DoubleOrnaments = 0,
	StartingPassengerCar = 0,
	ArmoredCaboose = 0,
	Conductor = 0,
	ElfMedic = 0,
	SantasGuard = 0,
	RichKid = 0,
	KrampusHunter = 0,
	HeadElf = 0,
	SnowQueensElf = 0,
	SantasApprentice = 0,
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
		Christmas = christmasDays,
		NewYear = newYearDays,
		ByDate = table.freeze(byDate),
		ChristmasStartsAt = christmasStart,
		NewYearStartsAt = newYearStart,
		Midnight = midnight,
		CatchupSalesEnd = catchupSalesEnd,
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
