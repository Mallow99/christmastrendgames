--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClassConfig = require(ReplicatedStorage.Contracts.ClassConfig)
local MonetizationConfig = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Types = require(ReplicatedStorage.Contracts.Types)
local ProfileSchema = { Version = 6 }

function ProfileSchema.New(): Types.Profile
	return {
		Version = ProfileSchema.Version,
		Ornaments = 0,
		DonatedRobux = 0,
		ReviveTokens = 0,
		ExtraCarCredits = 0,
		PendingCreditUses = {},
		SelectedClass = ClassConfig.Default,
		OwnedClasses = { Traveler = true },
		Entitlements = {},
		ProcessedReceipts = {},
		CalendarStartAt = 0,
		CalendarClaims = {},
		CalendarTickets = 0,
		OwnedTrainLiveries = { Classic = true },
		SelectedTrainLivery = "Classic",
		StarterPackBought = false,
		RunsCompleted = 0,
		Stats = {
			kidsRescued = 0,
			farthestKm = 0,
			sanctuaryWins = 0,
			nightsSurvived = 0,
			mimicsExposed = 0,
			vaultsOpened = 0,
			nutcrackerWins = 0,
			nightmare60Wins = 0,
			notesFound = 0,
		},
		ProcessedRuns = {},
		OnboardingSeen = false,
		OnboardingStepsObserved = 0,
		OnboardingStepLogged = 0,
		HasPromptedFavorite = false,
		MusicEnabled = true,
		SfxEnabled = true,
		AmbienceEnabled = true,
		ScreenShakeEnabled = true,
		QuestDay = -1,
		Quests = {},
		DiscoveredNotes = {},
		Milestones = {},
		Title = "",
		RedeemedCodes = {},
		GiftCredits = {},
		GiftOutbox = {},
		ReceivedGifts = {},
	}
end

local function count(value: any, minimum: number?): boolean
	return type(value) == "number" and value >= (minimum or 0) and value <= 2 ^ 53 - 1 and value % 1 == 0
end

local function map(value: any, validate: (any) -> boolean): boolean
	if type(value) ~= "table" then
		return false
	end
	for key, entry in value do
		if type(key) ~= "string" or not validate(entry) then
			return false
		end
	end
	return true
end

local function boolean(value: any): boolean
	return type(value) == "boolean"
end

function ProfileSchema.Validate(data: Types.Profile): boolean
	if
		data.Version ~= ProfileSchema.Version
		or not count(data.Ornaments)
		or not count(data.DonatedRobux)
		or not count(data.ReviveTokens)
		or not count(data.ExtraCarCredits)
	then
		return false
	end
	if
		type(data.SelectedClass) ~= "string"
		or not ClassConfig.ById[data.SelectedClass]
		or not map(data.OwnedClasses, boolean)
		or data.OwnedClasses.Traveler ~= true
		or data.OwnedClasses[data.SelectedClass] ~= true
	then
		return false
	end
	local stats = data.Stats
	if
		not count(data.CalendarStartAt)
		or not map(data.CalendarClaims, boolean)
		or not count(data.CalendarTickets)
		or not count(data.RunsCompleted)
		or not boolean(data.StarterPackBought)
		or not map(data.OwnedTrainLiveries, boolean)
		or data.OwnedTrainLiveries.Classic ~= true
		or type(data.SelectedTrainLivery) ~= "string"
		or not MonetizationConfig.TrainLiveries[data.SelectedTrainLivery]
		or data.OwnedTrainLiveries[data.SelectedTrainLivery] ~= true
		or type(stats) ~= "table"
		or not count(stats.kidsRescued)
		or not count(stats.sanctuaryWins)
		or not count(stats.nightsSurvived)
		or not count(stats.mimicsExposed)
		or not count(stats.vaultsOpened)
		or not count(stats.nutcrackerWins)
		or not count(stats.nightmare60Wins)
		or not count(stats.notesFound)
		or type(stats.farthestKm) ~= "number"
		or not (stats.farthestKm >= 0 and stats.farthestKm < math.huge)
	then
		return false
	end
	local logged = data.OnboardingStepLogged
	local observed = data.OnboardingStepsObserved
	if not count(logged) or logged > 6 or not count(observed) or observed > 63 then
		return false
	end
	local requiredBits = 2 ^ logged - 1
	return bit32.band(observed, requiredBits) == requiredBits
		and boolean(data.OnboardingSeen)
		and boolean(data.HasPromptedFavorite)
		and boolean(data.MusicEnabled)
		and boolean(data.SfxEnabled)
		and boolean(data.AmbienceEnabled)
		and boolean(data.ScreenShakeEnabled)
		and type(data.Title) == "string"
		and count(data.QuestDay, -1)
		and map(data.Quests, function(entry)
			return type(entry) == "table"
				and type(entry.value) == "number"
				and entry.value >= 0
				and entry.value < math.huge
				and boolean(entry.claimed)
		end)
		and map(data.PendingCreditUses, function(value)
			return value == "ReviveTokens" or value == "ExtraCarCredits"
		end)
		and map(data.GiftCredits, count)
		and map(data.GiftOutbox, function(entry)
			return type(entry) == "table"
				and count(math.abs(if type(entry.userId) == "number" then entry.userId else 0), 1)
				and (entry.lastSentAt == nil or count(entry.lastSentAt))
				and type(entry.pass) == "string"
				and MonetizationConfig.Gamepasses[entry.pass] ~= nil
		end)
		and map(data.Entitlements, boolean)
		and map(data.ProcessedReceipts, boolean)
		and map(data.ProcessedRuns, boolean)
		and map(data.Milestones, boolean)
		and map(data.DiscoveredNotes, boolean)
		and map(data.RedeemedCodes, boolean)
		and map(data.ReceivedGifts, boolean)
end

function ProfileSchema.Migrate(data: Types.Profile)
	if data.Version == 1 then
		if data.DiscoveredNotes == nil then
			data.DiscoveredNotes = {}
		end
		local stats = data.Stats
		if type(stats) == "table" then
			stats.mimicsExposed = stats.mimicsExposed or 0
			stats.vaultsOpened = stats.vaultsOpened or 0
			stats.nutcrackerWins = stats.nutcrackerWins or 0
			stats.nightmare60Wins = stats.nightmare60Wins or 0
			stats.notesFound = stats.notesFound or 0
		end
		data.Version = 2
	end
	if data.Version == 2 then
		-- Existing streak rewards stay earned.
		local completed = 0
		if type(data.ProcessedRuns) == "table" then
			for _, finished in data.ProcessedRuns do
				if finished == true then
					completed += 1
				end
			end
		end
		data.RunsCompleted = completed
		local legacy = data :: any
		legacy.Daily = nil
		data.Version = 3
	end
	if data.Version == 3 then
		local legacy = data :: any
		if type(legacy.Advent) == "table" and count(legacy.Advent.earlyUnlocks) then
			data.CalendarTickets += legacy.Advent.earlyUnlocks
		end
		legacy.Advent = nil
		data.Version = 4
	end
	if data.Version == 4 then
		data.MusicEnabled = data.MusicEnabled ~= false
		data.SfxEnabled = data.SfxEnabled ~= false
		data.AmbienceEnabled = data.AmbienceEnabled ~= false
		data.ScreenShakeEnabled = data.ScreenShakeEnabled ~= false
		data.HasPromptedFavorite = data.HasPromptedFavorite == true
		data.OnboardingStepsObserved = 0
		data.OnboardingStepLogged = 0
		data.Version = 5
	end
	if data.Version == 5 then
		data.CalendarStartAt = if count(data.CalendarStartAt) then data.CalendarStartAt else 0
		data.Version = ProfileSchema.Version
	end
end

function ProfileSchema.RecoverCredits(data: Types.Profile)
	for id, field in data.PendingCreditUses do
		data[field] += 1
		data.PendingCreditUses[id] = nil
	end
end

function ProfileSchema.Copy(data: Types.Profile): Types.Profile
	local copy = table.clone(data)
	copy.PendingCreditUses = table.clone(data.PendingCreditUses)
	copy.OwnedClasses = table.clone(data.OwnedClasses)
	copy.Entitlements = table.clone(data.Entitlements)
	copy.ProcessedReceipts = table.clone(data.ProcessedReceipts)
	copy.CalendarClaims = table.clone(data.CalendarClaims)
	copy.OwnedTrainLiveries = table.clone(data.OwnedTrainLiveries)
	copy.Stats = table.clone(data.Stats)
	copy.ProcessedRuns = table.clone(data.ProcessedRuns)
	copy.Quests = {}
	for id, progress in data.Quests do
		copy.Quests[id] = table.clone(progress)
	end
	copy.DiscoveredNotes = table.clone(data.DiscoveredNotes)
	copy.Milestones = table.clone(data.Milestones)
	copy.RedeemedCodes = table.clone(data.RedeemedCodes)
	copy.GiftCredits = table.clone(data.GiftCredits)
	copy.GiftOutbox = {}
	for id, gift in data.GiftOutbox do
		copy.GiftOutbox[id] = table.clone(gift)
	end
	copy.ReceivedGifts = table.clone(data.ReceivedGifts)
	return copy
end

return table.freeze(ProfileSchema)
