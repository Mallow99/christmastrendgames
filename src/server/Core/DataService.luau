--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local MonetizationConfig = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local DevClock = require(ReplicatedStorage.Utils.DevClock)
local ProfileSchema = require("./ProfileSchema")
local RateLimiter = require("./RateLimiter")
local Analytics = require(script.Parent.Parent.Services.AnalyticsService.RobloxAdapter)

local settings: { Types.PlayerSetting } = {
	"MusicEnabled",
	"SfxEnabled",
	"AmbienceEnabled",
	"ScreenShakeEnabled",
}

type Connection = { Disconnect: (self: any) -> () }
type Profile = {
	Data: Types.Profile,
	LastSavedData: Types.Profile,
	IsActive: (self: Profile) -> boolean,
	Reconcile: (self: Profile) -> (),
	AddUserId: (self: Profile, userId: number) -> (),
	EndSession: (self: Profile) -> (),
	Save: (self: Profile) -> (),
	OnSessionEnd: { Connect: (self: any, listener: () -> ()) -> Connection },
	OnAfterSave: { Connect: (self: any, listener: (Types.Profile) -> ()) -> Connection },
	MessageHandler: (self: Profile, listener: (message: any, processed: () -> ()) -> ()) -> (),
}

type Store = {
	StartSessionAsync: (self: Store, key: string, params: { Cancel: () -> boolean }) -> Profile?,
	MessageAsync: (self: Store, key: string, message: { [string]: any }) -> boolean,
}
type State = {
	profile: Profile?,
	status: "Loading" | "Ready" | "ReadOnly",
	loading: boolean,
	retryable: boolean,
	nextSave: number,
	writable: boolean,
}

local DataService = {}
local states: { [Player]: State } = {}
local loaded = Instance.new("BindableEvent")
DataService.Loaded = loaded.Event
local saved = Instance.new("BindableEvent")
DataService.Saved = saved.Event
local writableChanged = Instance.new("BindableEvent")
DataService.BecameWritable = writableChanged.Event
local store: Store? = nil
local profileStore: any = nil
local closing = false

local function profileKey(userId: number): string
	return "User_" .. tostring(userId)
end

local function getProfile(player: Player): Profile?
	local state = states[player]
	local profile = state and state.profile
	if profile and profile:IsActive() and player.Parent == Players and not closing then
		return profile
	end
	return nil
end

function DataService.IsWritable(player: Player): boolean
	return getProfile(player) ~= nil
		and (
			RunService:IsStudio()
			or (profileStore.DataStoreState == "Access" and not profileStore.IsCriticalState)
		)
end

function DataService.Get(player: Player): Types.Profile?
	local profile = getProfile(player)
	return if profile then profile.Data else nil
end

function DataService.Publish(player: Player)
	local state = states[player]
	if not state or player.Parent ~= Players then
		return
	end
	local data = DataService.Get(player)
	local writable = DataService.IsWritable(player)
	local becameWritable = writable and not state.writable
	state.writable = writable
	player:SetAttribute("ExpressDataReady", writable)
	if data then
		player:SetAttribute("ExpressSelectedClass", data.SelectedClass)
		player:SetAttribute("ExpressTitle", data.Title)
		for _, key in settings do
			player:SetAttribute(key, data[key])
		end
	end
	local pendingGifts = 0
	if data then
		for _ in data.GiftOutbox do
			pendingGifts += 1
		end
	end
	Remotes.Get().PlayerDataSync:FireClient(player, {
		status = if writable then "Ready" elseif state.status == "Loading" then "Loading" else "ReadOnly",
		ornaments = if data then data.Ornaments else 0,
		donatedRobux = if data then data.DonatedRobux else 0,
		reviveTokens = if data then data.ReviveTokens else 0,
		extraCarCredits = if data then data.ExtraCarCredits else 0,
		ownedClasses = if data then data.OwnedClasses else { Traveler = true },
		selectedClass = if data then data.SelectedClass else "Traveler",
		entitlements = if data then data.Entitlements else {},
		calendarStartAt = if data then data.CalendarStartAt else 0,
		calendarClaims = if data then data.CalendarClaims else {},
		calendarTickets = if data then data.CalendarTickets else 0,
		ownedTrainLiveries = if data then data.OwnedTrainLiveries else { Classic = true },
		selectedTrainLivery = if data then data.SelectedTrainLivery else "Classic",
		starterPackBought = if data then data.StarterPackBought else false,
		runsCompleted = if data then data.RunsCompleted else 0,
		onboardingSeen = if data then data.OnboardingSeen else false,
		questDay = if data then data.QuestDay else -1,
		quests = if data then data.Quests else {},
		discoveredNotes = if data then data.DiscoveredNotes else {},
		milestones = if data then data.Milestones else {},
		stats = if data then data.Stats else nil,
		title = if data then data.Title else "",
		giftCredits = if data then data.GiftCredits else {},
		pendingGifts = pendingGifts,
	})
	if becameWritable then
		writableChanged:Fire(player)
	end
end

local function edit(
	player: Player,
	update: (Types.Profile) -> (boolean, string?),
	duringOutage: boolean
): (boolean, string?)
	local profile = getProfile(player)
	if not profile or (not duringOutage and not DataService.IsWritable(player)) then
		return false, "Your save is read-only right now."
	end
	local draft = ProfileSchema.Copy(profile.Data)
	local thread = coroutine.create(update)
	local ok, accepted, reason = coroutine.resume(thread, draft)
	if coroutine.status(thread) ~= "dead" then
		coroutine.close(thread)
		warn("[North Pole Express] Profile edit attempted to yield.")
		return false, "Save change failed."
	end
	if not ok then
		warn("[North Pole Express] Profile edit failed: " .. tostring(accepted))
		return false, "Save change failed."
	end
	if accepted ~= true then
		return false, reason
	end
	if not ProfileSchema.Validate(draft) then
		warn("[North Pole Express] Rejected invalid profile update.")
		return false, "Save change failed."
	end
	profile.Data = draft
	DataService.Publish(player)
	return true, reason
end

function DataService.Edit(player: Player, update: (Types.Profile) -> (boolean, string?)): (boolean, string?)
	return edit(player, update, false)
end

-- An active profile can retain already-earned run progress while commercial writes are paused.
function DataService.EditEarned(
	player: Player,
	update: (Types.Profile) -> (boolean, string?)
): (boolean, string?)
	return edit(player, update, true)
end

function DataService.RecordOnboarding(player: Player, step: Analytics.ExpressStep)
	local data = DataService.Get(player)
	if not data or data.OnboardingStepLogged == 6 then
		return
	end
	DataService.EditEarned(player, function(draft)
		local observed = Analytics.MarkExpressStep(draft.OnboardingStepsObserved, step)
		local previous = draft.OnboardingStepLogged
		local logged = Analytics:FlushExpress(player, observed, previous)
		if observed == draft.OnboardingStepsObserved and logged == previous then
			return false
		end
		draft.OnboardingStepsObserved = observed
		draft.OnboardingStepLogged = logged
		return true
	end)
end

function DataService.ResolveCredit(player: Player, id: string, accepted: boolean)
	edit(player, function(data)
		local field = data.PendingCreditUses[id]
		if not field then
			return false
		end
		data.PendingCreditUses[id] = nil
		if not accepted then
			data[field] += 1
		end
		return true
	end, true)
end

function DataService.HasSaved(player: Player, predicate: (Types.Profile) -> boolean): boolean
	local profile = getProfile(player)
	return profile ~= nil and predicate(profile.LastSavedData)
end

function DataService.SaveUntil(player: Player, predicate: (Types.Profile) -> boolean): boolean
	local state = states[player]
	local profile = getProfile(player)
	if not state or not profile then
		return false
	end
	local deadline = os.clock() + GameConfig.ReceiptSaveTimeoutSec
	while getProfile(player) == profile do
		if predicate(profile.LastSavedData) then
			return true
		end
		local now = os.clock()
		if now >= deadline or not DataService.IsWritable(player) then
			break
		end
		if now >= state.nextSave then
			state.nextSave = now + 3
			local ok, err = pcall(function()
				profile:Save()
				return nil
			end)
			if not ok then
				warn("[North Pole Express] Profile save request failed: " .. tostring(err))
			end
		end
		task.wait(0.2)
	end
	return predicate(profile.LastSavedData)
end

function DataService.Message(userId: number, payload: { [string]: any }): boolean
	local backend = store
	if
		not backend
		or closing
		or (
			not RunService:IsStudio()
			and (profileStore.DataStoreState ~= "Access" or profileStore.IsCriticalState)
		)
	then
		return false
	end
	local ok, sent = pcall(backend.MessageAsync, backend, profileKey(userId), payload)
	return ok and sent == true
end

function DataService.HandleMessages(player: Player, listener: (any, () -> ()) -> ())
	local profile = getProfile(player)
	if profile then
		profile:MessageHandler(listener)
	end
end

function DataService.Start()
	local settingsRemote = Remotes.Get().SettingsAction
	local allowSettings = RateLimiter.New(8, 4)
	settingsRemote.OnServerEvent:Connect(
		function(player: Player, key: unknown, enabled: unknown, requestId: unknown)
			if
				player.Parent ~= Players
				or type(requestId) ~= "number"
				or requestId < 1
				or requestId > 2 ^ 31 - 1
				or requestId % 1 ~= 0
			then
				return
			end
			local setting = if type(key) == "string"
				then table.find(settings, key :: Types.PlayerSetting)
				else nil
			local accepted: boolean
			local reason: string?
			if not allowSettings(player) then
				accepted, reason = false, "Wait a moment before changing another setting."
			elseif not setting or type(enabled) ~= "boolean" then
				accepted, reason = false, "This setting couldn’t be changed."
			else
				local field = settings[setting]
				accepted, reason = DataService.Edit(player, function(data)
					data[field] = enabled
					return true
				end)
			end
			settingsRemote:FireClient(player, requestId, accepted, reason)
		end
	)

	local packages = ServerScriptService:FindFirstChild("ServerPackages")
	local module = packages and packages:FindFirstChild("ProfileStore")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			profileStore = result
		else
			warn("[North Pole Express] ProfileStore could not load: " .. tostring(result))
		end
	end

	local isStudio = RunService:IsStudio()
	local name = GameConfig.ProfileStoreName
	local overwritten: { [string]: boolean } = {}
	if profileStore then
		local liveStore = profileStore.New(name, ProfileSchema.New())
		store = if isStudio then liveStore.Mock else liveStore
		profileStore.OnOverwrite:Connect(function(storeName: string, key: string)
			if storeName == name then
				overwritten[key] = true
			end
		end)
		profileStore.OnCriticalToggle:Connect(function()
			for player in states do
				DataService.Publish(player)
			end
		end)
	else
		warn("[North Pole Express] ProfileStore is missing. Run wally install and rebuild to enable saves.")
	end

	local function unload(player: Player)
		local state = states[player]
		states[player] = nil
		local profile = state and state.profile
		if profile then
			profile:EndSession()
		end
	end

	local function load(player: Player)
		local previous = states[player]
		if
			closing
			or player.Parent ~= Players
			or (previous and (previous.loading or not previous.retryable or previous.profile))
		then
			return
		end
		local state: State = {
			status = if previous then "ReadOnly" else "Loading",
			loading = true,
			retryable = true,
			nextSave = 0,
			writable = false,
		}
		states[player] = state
		DataService.Publish(player)
		local deadline = os.clock() + GameConfig.ProfileLoadTimeoutSec
		local function canceled(): boolean
			return closing or states[player] ~= state or player.Parent ~= Players or os.clock() >= deadline
		end
		while
			not isStudio
			and profileStore
			and profileStore.DataStoreState == "NotReady"
			and not canceled()
		do
			task.wait(0.25)
		end
		local key = profileKey(player.UserId)
		local backend = store
		local profile: Profile? = nil
		if backend and (isStudio or profileStore.DataStoreState == "Access") and not canceled() then
			local ok, result = pcall(backend.StartSessionAsync, backend, key, { Cancel = canceled })
			if ok then
				profile = result
			else
				warn("[North Pole Express] Profile load failed: " .. tostring(result))
			end
		end
		if states[player] ~= state or player.Parent ~= Players or closing then
			if profile then
				profile:EndSession()
			end
			return
		end

		state.loading = false
		if profile and profile:IsActive() then
			if overwritten[key] then
				overwritten[key] = nil
				profile.Data.Version = -1 -- Preserve the recovery marker across future joins.
			end
			if
				profile.Data.Version == ProfileSchema.Version
				or profile.Data.Version == 1
				or profile.Data.Version == 2
				or profile.Data.Version == 3
				or profile.Data.Version == 4
				or profile.Data.Version == 5
				or (profile.Data.Version == nil and next(profile.Data) == nil)
			then
				profile:Reconcile()
				ProfileSchema.Migrate(profile.Data)
			end
			if ProfileSchema.Validate(profile.Data) then
				if profile.Data.CalendarStartAt == 0 then
					profile.Data.CalendarStartAt = MonetizationConfig.Calendar.DayStart(DevClock.Epoch())
				end
				ProfileSchema.RecoverCredits(profile.Data)
				profile:AddUserId(player.UserId)
				state.profile = profile
				state.status = "Ready"
				profile.OnAfterSave:Connect(function(snapshot)
					saved:Fire(player.UserId, snapshot.Stats, player, snapshot.DonatedRobux)
				end)
				profile.OnSessionEnd:Connect(function()
					if states[player] == state then
						state.profile = nil
						state.retryable = false
						state.status = "ReadOnly"
						DataService.Publish(player)
					end
				end)
				DataService.RecordOnboarding(player, "JoinedLobby")
				DataService.Publish(player)
				loaded:Fire(player)
				return
			end
			state.retryable = false
			profile:EndSession()
			warn("[North Pole Express] Save schema needs recovery for " .. key)
		end
		state.status = "ReadOnly"
		DataService.Publish(player)
	end

	Players.PlayerAdded:Connect(load)
	Players.PlayerRemoving:Connect(unload)
	task.spawn(function()
		while not closing do
			task.wait(30)
			if
				store
				and (
					isStudio or (profileStore.DataStoreState == "Access" and not profileStore.IsCriticalState)
				)
			then
				for player, state in states do
					if state.status == "ReadOnly" and state.retryable and not state.loading then
						task.spawn(load, player)
					end
				end
			end
		end
	end)
	game:BindToClose(function()
		closing = true
		-- ProfileStore releases and flushes active sessions in its own close callback.
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
end

return table.freeze(DataService)
