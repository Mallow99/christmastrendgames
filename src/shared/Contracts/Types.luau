--!strict

export type TrainControl = { action: "Throttle" | "Horn" | "BuyExtraCar", value: any }
export type DragAction = { action: "Grab" | "Drop" | "Weld" | "Fuel", target: Instance? }
export type WeaponFire = { origin: Vector3, direction: Vector3, weaponId: string }
export type RescueAction = { action: "BoardPassenger" | "KickPassenger", npc: Model }
export type RunHudUpdate = {
	routeDistanceKm: number?,
	presentsDelivered: number?,
	mimicsExposed: number?,
	vaultsOpened: number?,
	distanceKm: number,
	fuelPct: number,
	speed: number,
	isNight: boolean,
	timeRemaining: number,
	passengersOnboard: number,
	maxSeats: number,
	jingleBucks: number,
	safeZoneNearby: boolean,
}
export type PlayerDowned = { reviveWindowSec: number, canRevive: boolean }
export type RouteVisit = { name: string, variant: string? }
export type RunEnded = {
	durationSec: number?,
	routeSeed: number?,
	routeVisited: { RouteVisit }?,
	bossesDefeated: { string }?,
	presentsDelivered: number?,
	classId: string?,
	difficulty: string?,
	mimicsExposed: number?,
	vaultsOpened: number?,
	nutcrackerDefeated: boolean?,
	enemiesKilled: number?,
	candyBonds: number?,
	bountiesCollected: number?,
	revives: number?,
	-- The run card's Haul section (Dec 3): derailment wrecks pried open, Snow Towns reached, Jingle Bucks taken in
	-- over the whole run (before spending), and whether the crew caught the Aurora Reindeer.
	wrecksSalvaged: number?,
	townsVisited: number?,
	bucksEarned: number?,
	auroraCaught: boolean?,
	victory: boolean,
	distanceKm: number,
	kidsRescued: number,
	ornamentsEarned: number,
}
export type Difficulty = "Easy" | "Normal" | "Hard" | "Nightmare"
export type RunOptions = {
	difficulty: Difficulty,
	classes: { [number]: string },
	startingPassengerCars: number,
	armoredCaboose: boolean,
}
export type DepartureBlocker = "Seats" | "Profile" | "Platform"
export type PartyView = {
	id: number,
	leaderId: number,
	leaderName: string,
	memberNames: { string },
	size: number,
	friendsOnly: boolean,
	difficulty: Difficulty,
	phase: "Lobby" | "Arrival",
	departureBlocker: DepartureBlocker?,
	padId: number?,
}
export type QuestProgress = { value: number, claimed: boolean }
export type LifetimeStats = {
	kidsRescued: number,
	farthestKm: number,
	sanctuaryWins: number,
	nightsSurvived: number,
	mimicsExposed: number,
	vaultsOpened: number,
	nutcrackerWins: number,
	nightmare60Wins: number,
	notesFound: number,
}
export type Credit = "ReviveTokens" | "ExtraCarCredits"
export type PlayerSetting = "MusicEnabled" | "SfxEnabled" | "AmbienceEnabled" | "ScreenShakeEnabled"
export type Profile = {
	Version: number,
	Ornaments: number,
	DonatedRobux: number,
	ReviveTokens: number,
	ExtraCarCredits: number,
	PendingCreditUses: { [string]: Credit },
	SelectedClass: string,
	OwnedClasses: { [string]: boolean },
	Entitlements: { [string]: boolean },
	ProcessedReceipts: { [string]: boolean },
	CalendarStartAt: number,
	CalendarClaims: { [string]: boolean },
	CalendarTickets: number,
	OwnedTrainLiveries: { [string]: boolean },
	SelectedTrainLivery: string,
	StarterPackBought: boolean,
	RunsCompleted: number,
	Stats: LifetimeStats,
	ProcessedRuns: { [string]: boolean },
	OnboardingSeen: boolean,
	OnboardingStepsObserved: number,
	OnboardingStepLogged: number,
	HasPromptedFavorite: boolean,
	MusicEnabled: boolean,
	SfxEnabled: boolean,
	AmbienceEnabled: boolean,
	ScreenShakeEnabled: boolean,
	QuestDay: number,
	Quests: { [string]: QuestProgress },
	DiscoveredNotes: { [string]: boolean },
	Milestones: { [string]: boolean },
	Title: string,
	RedeemedCodes: { [string]: boolean },
	GiftCredits: { [string]: number },
	GiftOutbox: { [string]: { userId: number, pass: string, lastSentAt: number? } },
	ReceivedGifts: { [string]: boolean },
}

return table.freeze({})
