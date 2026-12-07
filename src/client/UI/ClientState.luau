--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)

export type Snapshot = {
	status: "Loading" | "Ready" | "ReadOnly",
	ornaments: number,
	donatedRobux: number,
	reviveTokens: number,
	extraCarCredits: number,
	ownedClasses: { [string]: boolean },
	selectedClass: string,
	entitlements: { [string]: boolean },
	calendarStartAt: number,
	calendarClaims: { [string]: boolean },
	calendarTickets: number,
	ownedTrainLiveries: { [string]: boolean },
	selectedTrainLivery: string,
	starterPackBought: boolean,
	runsCompleted: number,
	onboardingSeen: boolean,
	questDay: number,
	quests: { [string]: Types.QuestProgress },
	discoveredNotes: { [string]: boolean },
	milestones: { [string]: boolean },
	stats: Types.LifetimeStats?,
	title: string,
	giftCredits: { [string]: number },
	pendingGifts: number,
}

local ClientState = {}
local changed = Instance.new("BindableEvent")
ClientState.Changed = changed.Event
local current: Snapshot = {
	status = "Loading",
	ornaments = 0,
	donatedRobux = 0,
	reviveTokens = 0,
	extraCarCredits = 0,
	ownedClasses = { Traveler = true },
	selectedClass = "Traveler",
	entitlements = {},
	calendarStartAt = 0,
	calendarClaims = {},
	calendarTickets = 0,
	ownedTrainLiveries = { Classic = true },
	selectedTrainLivery = "Classic",
	starterPackBought = false,
	runsCompleted = 0,
	onboardingSeen = false,
	questDay = -1,
	quests = {},
	discoveredNotes = {},
	milestones = {},
	title = "",
	giftCredits = {},
	pendingGifts = 0,
}

function ClientState.Get(): Snapshot
	return current
end

function ClientState.Start()
	local events = Remotes.Get()
	events.PlayerDataSync.OnClientEvent:Connect(function(data: Snapshot)
		current = data
		changed:Fire()
	end)
	events.ShopAction:FireServer({ action = "Sync" })
end

return table.freeze(ClientState)
