--!strict

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local function load(path: string, environment: { [string]: any }): any
	return luau.load(fs.readFile(path), { environment = environment, injectGlobals = true })()
end

local modules: { [string]: any } = {
	ClassConfig = require("../src/shared/Contracts/ClassConfig"),
	MonetizationConfig = require("../src/shared/Contracts/MonetizationConfig"),
	Types = {},
}
local contracts = {}
for name in modules do
	contracts[name] = name
end
local schema = load("src/server/Core/ProfileSchema.luau", {
	game = {
		GetService = function(_: any, name: string)
			assert(name == "ReplicatedStorage", "schema should require only replicated contracts")
			return { Contracts = contracts }
		end,
	},
	require = function(key: string)
		return assert(modules[key], key)
	end,
})

local checks = 0
local failures: { string } = {}
local function check(name: string, callback: () -> ())
	local ok, detail = pcall(callback)
	checks += 1
	if not ok then
		table.insert(failures, name .. ": " .. tostring(detail))
	end
end

check("new profiles default music and comfort settings on", function()
	local profile = schema.New()
	assert(
		profile.MusicEnabled and profile.SfxEnabled and profile.AmbienceEnabled and profile.ScreenShakeEnabled,
		"new profiles should enable all four player settings"
	)
	assert(
		profile.HasPromptedFavorite == false,
		"new profiles must be eligible for their first favorite prompt"
	)
	assert(
		profile.OnboardingStepsObserved == 0 and profile.OnboardingStepLogged == 0,
		"new profiles should have an empty funnel"
	)
	assert(schema.Validate(profile))
end)

check("version 4 migrates defaults while preserving valid explicit false preferences", function()
	local legacy = schema.New()
	legacy.Version = 4
	legacy.Ornaments = 73
	legacy.MusicEnabled = false
	legacy.SfxEnabled = nil
	legacy.AmbienceEnabled = nil
	legacy.ScreenShakeEnabled = nil
	legacy.HasPromptedFavorite = nil
	legacy.OnboardingStepsObserved = nil
	legacy.OnboardingStepLogged = nil
	schema.Migrate(legacy)
	assert(
		schema.Version == 6 and schema.Validate(legacy),
		"migration should produce a valid version 6 profile"
	)
	assert(
		legacy.Ornaments == 73 and legacy.MusicEnabled == false,
		"migration should preserve existing ornaments and explicit preferences"
	)
	assert(
		legacy.SfxEnabled == true and legacy.ScreenShakeEnabled == true and legacy.AmbienceEnabled == true,
		"migration should fill missing preferences"
	)
	assert(legacy.HasPromptedFavorite == false, "migration should initialize the missing favorite flag")
	assert(legacy.CalendarStartAt == 0, "migration should initialize missing CalendarStartAt")
end)

check("version 5 migrates cleanly to version 6 with CalendarStartAt initialized", function()
	local v5 = schema.New()
	v5.Version = 5
	v5.CalendarStartAt = nil
	schema.Migrate(v5)
	assert(
		schema.Version == 6 and schema.Validate(v5) and v5.CalendarStartAt == 0,
		"v5 migration should initialize CalendarStartAt to 0"
	)
end)

check("invalid settings values and fictitious funnel progress are rejected", function()
	local profile = schema.New()
	profile.ScreenShakeEnabled = "off"
	assert(not schema.Validate(profile), "validation should reject nonboolean settings")
	profile.ScreenShakeEnabled = true
	profile.OnboardingStepsObserved = 32
	profile.OnboardingStepLogged = 6
	assert(not schema.Validate(profile), "validation should reject logged steps without the observed prefix")
end)

check("roled audio has four buses and respects explicit asset names before generic parents", function()
	local sounds = require("../src/shared/Config/Sounds")
	assert(
		table.concat(sounds.Groups, ",") == "Music,SFX,UI,Ambience",
		"audio buses should have distinct roles"
	)
	assert(
		sounds.GetExpressGroup("ExpressLobbyMusic", "SoundService") == "Music",
		"lobby music should route to Music"
	)
	assert(sounds.GetExpressGroup("ExpressUiCue", "SoundService") == "UI", "click cues should route to UI")
	assert(
		sounds.GetExpressGroup("ExpressTravelLoop", "Camera") == "Ambience",
		"the travel loop should route to Ambience"
	)
	assert(
		sounds.GetExpressGroup("Sleigh Bells", "Part") == "Ambience",
		"the arrival bells should route to Ambience"
	)
	assert(sounds.GetExpressGroup("Horn", "Part") == "SFX", "the train horn should route to SFX")
	assert(sounds.GetExpressGroup("Sound", "Camera") == "SFX", "camera one-shots should route to SFX")
	assert(
		sounds.GetExpressGroup("Sound", "HumanoidRootPart") == nil,
		"unrelated character sounds should keep their original routing"
	)
end)

check("particle budgets increase from low through high quality and read preference each emit", function()
	local budget = load("src/shared/Utils/ParticleBudget.luau", {
		UserSettings = function()
			error("headless client")
		end,
	})
	local expected = { 7, 9, 11, 13, 15, 17, 20, 22, 24, 26 }
	for quality, count in expected do
		assert(budget.ScaleCount(26, quality) == count, "unexpected quality " .. quality)
	end
	assert(budget.ScaleCount(26, 0) == 15, "automatic uses medium quality")
	assert(budget.GetQuality() == 5, "headless defaults to medium quality")
	assert(budget.ScaleCount(26, 99) == 26, "out-of-range manual quality should clamp to level ten")
	assert(
		budget.ScaleCount(0, 10) == 0 and budget.ScaleCount(-4, 10) == 0,
		"nonpositive requests should emit no particles"
	)
	assert(
		budget.ScaleCount(0 / 0, 10) == 0 and budget.ScaleCount(math.huge, 10) == 0,
		"nonfinite requests must emit no particles"
	)
	local savedQuality = { Value = 1 }
	local dynamic = load("src/shared/Utils/ParticleBudget.luau", {
		UserSettings = function()
			return {
				GetService = function(_: any, name: string)
					assert(name == "UserGameSettings", "quality comes from UserGameSettings")
					return { SavedQualityLevel = savedQuality }
				end,
			}
		end,
	})
	local bursts: { number } = {}
	local emitter = {
		Emit = function(_: any, count: number)
			table.insert(bursts, count)
		end,
	}
	dynamic.Emit(emitter, 26)
	savedQuality.Value = 10
	dynamic.Emit(emitter, 26)
	dynamic.Emit(emitter, 0)
	assert(
		bursts[1] == 7 and bursts[2] == 26 and #bursts == 2,
		"emission should read quality for each burst and skip zero counts"
	)
end)

check("onboarding waits for genuine earlier milestones and retries a failed transport", function()
	local logger = require("../src/server/Services/AnalyticsService/Logger")
	local steps: { string } = {}
	local fail = true
	local analytics = logger.New({
		LogOnboardingFunnelStepEvent = function(_player, index, name)
			if fail and index == 2 then
				error("transport temporarily unavailable")
			end
			table.insert(steps, name)
		end,
		LogCustomEvent = function() end,
	}, "build", "test")
	local player = {}
	local observed, logged = 0, 0
	local function record(step: string)
		observed = logger.MarkExpressStep(observed, step)
		logged = analytics:FlushExpress(player, observed, logged)
	end
	record("JoinedLobby")
	record("FirstRunSettled")
	record("FirstSafeStop")
	record("BoardedCrew")
	record("DepartedDepot")
	assert(logged == 1 and #steps == 1, "failed transport and gaps should stall the funnel")
	fail = false
	record("FirstGiftOrCoal")
	record("FirstSafeStop")
	assert(
		logged == 6 and observed == 63 and #steps == 6,
		"real milestones should complete all six steps exactly once"
	)
	assert(
		table.concat(steps, ",")
			== "Joined Lobby,Boarded Crew,Departed Depot,First Gift/Coal Action,First Safe Stop Reached,First Run Settled",
		"ordered steps should use recognizable Roblox Analytics labels"
	)
end)

check("the live services preserve settings and gate the favorite dialog on a durable reward", function()
	local Engine: any = require("./support/ExpressEngine")
	local process = require("@lune/process")
	local game = Engine.newGame()
	Engine.game = game
	game.PlaceId = 1234
	local shared = game:GetService("ReplicatedStorage")
	local serverService = game:GetService("ServerScriptService")
	local server = Engine.Mock.new("Folder", "Server")
	server.Parent = serverService
	Engine.mount(process.cwd .. "/src/server", server)
	Engine.mount(process.cwd .. "/src/shared", shared)
	local client = Engine.Mock.new("Folder", "Client")
	Engine.mount(process.cwd .. "/src/client", client)
	local playerService = game:GetService("Players")
	local world = game:GetService("Workspace")
	local soundService = Engine.Mock.new("SoundService", "SoundService")
	game.__services.SoundService = soundService
	local avatar = Engine.Mock.new("AvatarEditorService", "AvatarEditorService")
	game.__services.AvatarEditorService = avatar
	local avatars = 0
	Engine.method("PromptSetFavorite", function(_: any, placeId: number, _: any, favorite: boolean)
		assert(placeId == game.PlaceId and favorite, "native dialog should favorite the current place")
		avatars += 1
		error("simulate a Roblox prompt failure")
	end, "AvatarEditorService")

	type Job = { thread: thread, due: number, args: { [number]: any, n: number } }
	local queue: { Job } = {}
	local taskMock = {
		spawn = function(callback: (...any) -> (), ...: any)
			table.insert(
				queue,
				{ thread = coroutine.create(callback), due = Engine.clock, args = table.pack(...) }
			)
		end,
		delay = function(seconds: number, callback: () -> ()): thread
			local thread = coroutine.create(callback)
			table.insert(queue, { thread = thread, due = Engine.clock + seconds, args = { n = 0 } })
			return thread
		end,
		wait = coroutine.yield,
		cancel = coroutine.close,
	}
	local function advance(seconds: number)
		local untilTime = Engine.clock + seconds
		while true do
			local nextJob: number? = nil
			for i, job in queue do
				if job.due <= untilTime and (not nextJob or job.due < queue[nextJob].due) then
					nextJob = i
				end
			end
			if not nextJob then
				break
			end
			local job = table.remove(queue, nextJob)
			Engine.clock = job.due
			if coroutine.status(job.thread) ~= "dead" then
				local ok, waitTime = coroutine.resume(job.thread, table.unpack(job.args, 1, job.args.n))
				assert(ok, tostring(waitTime))
				if coroutine.status(job.thread) ~= "dead" then
					assert(
						type(waitTime) == "number" and waitTime > 0,
						"scheduled work should either finish or wait a positive duration"
					)
					table.insert(queue, { thread = job.thread, due = job.due + waitTime, args = { n = 0 } })
				end
			end
		end
		Engine.clock = untilTime
	end

	local packages = Engine.Mock.new("Folder", "ServerPackages")
	packages.Parent = serverService
	local package = Engine.Mock.new("ModuleScript", "ProfileStore")
	package.Parent = packages
	local fakeStore: any = {}
	local snapshots: { [string]: any } = {}
	local savesAvailable = true
	local latestProfile: any = nil
	function fakeStore.StartSessionAsync(store: any, key: string)
		local profile = {
			Data = schema.Copy(snapshots[key] or store.template),
			LastSavedData = schema.Copy(snapshots[key] or store.template),
			OnAfterSave = Engine.Signal.new("OnAfterSave"),
			OnSessionEnd = Engine.Signal.new("OnSessionEnd"),
			active = true,
		}
		function profile:IsActive()
			return self.active
		end
		function profile:Reconcile() end
		function profile:AddUserId() end
		function profile:Save()
			if savesAvailable then
				snapshots[key] = schema.Copy(self.Data)
				self.LastSavedData = snapshots[key]
				self.OnAfterSave:Fire(self.LastSavedData)
			end
		end
		function profile:EndSession()
			self.active = false
			self:Save()
			self.OnSessionEnd:Fire()
		end
		latestProfile = profile
		return profile
	end
	local fakeProfileStore: any = {
		DataStoreState = "Access",
		IsCriticalState = false,
		OnCriticalToggle = Engine.Signal.new("OnCriticalToggle"),
		OnOverwrite = Engine.Signal.new("OnOverwrite"),
		New = function(_: string, template: any)
			fakeStore.template = template
			return fakeStore
		end,
	}
	local logger = require("../src/server/Services/AnalyticsService/Logger")
	local logs: { number } = {}
	local analytics = logger.New({
		LogOnboardingFunnelStepEvent = function(_player: any, index: number)
			table.insert(logs, index)
		end,
		LogCustomEvent = function() end,
	}, "build", "test")
	local originalEnv = Engine.makeEnv
	Engine.method("Fire", function(self: any, ...: any)
		self.Event:Fire(...)
	end, "BindableEvent")
	Engine.method("FireServer", function(self: any, ...: any)
		self.OnServerEvent:Fire(playerService.LocalPlayer, ...)
	end, "RemoteEvent")
	local settingsReply: { any } = {}
	Engine.method("FireClient", function(self: any, player: any, ...: any)
		if self.Name == "SettingsAction" then
			settingsReply = { ... }
			if player == playerService.LocalPlayer then
				self.OnClientEvent:Fire(...)
			end
		end
	end, "RemoteEvent")
	function Engine.makeEnv(scriptInstance: any)
		local environment = originalEnv(scriptInstance)
		environment.task = taskMock
		local create = environment.Instance.new
		environment.Instance.new = function(class: string)
			local object = create(class)
			if class == "BindableEvent" then
				object.Event = Engine.Signal.new("BindableEvent")
			elseif class == "SoundGroup" then
				object.Volume = 1
			end
			return object
		end
		local requireModule = environment.require
		environment.require = function(module: any)
			if module == package then
				return fakeProfileStore
			elseif module == server.Services.AnalyticsService.RobloxAdapter then
				return analytics
			elseif module == "./GroupBonusService" then
				return {
					Multiplier = function()
						return 1
					end,
				}
			elseif module == "./Ui" and scriptInstance == client.UI.SettingsUiClient then
				return {
					Button = function(body: any, text: string, callback: () -> ())
						local button = create("TextButton")
						button.Text = text
						button.Parent = body
						button.Activated:Connect(callback)
						return button
					end,
				}
			end
			return requireModule(module)
		end
		return environment
	end

	local data = Engine.require(server.Core.DataService)
	local settlement = Engine.require(server.Core.RunSettlement)
	local remotes = Engine.require(shared.Contracts.Remotes).Get()
	data.Start()
	local player = Engine.newPlayer(game, 42, "PreferenceTester")
	playerService.LocalPlayer = player
	playerService.PlayerAdded:Fire(player)
	assert(
		player:GetAttribute("MusicEnabled") == true and logs[1] == 1,
		"profile load should publish defaults and log the join"
	)
	local panel = Engine.Mock.new("Frame", "SettingsTest")
	local modal: string? = nil
	local changed = Engine.Signal.new("ModalChanged")
	local ui = {
		Changed = changed,
		Active = function()
			return modal
		end,
		Open = function(id: string, _: string, build: (any) -> ())
			modal = id
			build(panel)
			changed:Fire()
		end,
		Close = function()
			modal = nil
			changed:Fire()
		end,
		Notice = function() end,
	}

	local sounds = Engine.require(client.Controllers.SoundController)
	local settings = Engine.require(client.UI.SettingsUiClient)
	settings.Start(ui)
	sounds.Start()
	sounds.Start()
	assert(#soundService:GetChildren() == 4, "controller start should create a single set of four buses")
	local music = Engine.Mock.new("Sound", "ExpressLobbyMusic")
	local uiCue = Engine.Mock.new("Sound", "ExpressUiCue")
	local cameraCue = Engine.Mock.new("Sound", "Sound")
	local travel = Engine.Mock.new("Sound", "ExpressTravelLoop")
	music.Parent, uiCue.Parent = soundService, soundService
	cameraCue.Parent, travel.Parent = world.CurrentCamera, world.CurrentCamera
	for _, sound in { music, uiCue } do
		soundService.DescendantAdded:Fire(sound)
	end
	for _, sound in { cameraCue, travel } do
		world.DescendantAdded:Fire(sound)
	end
	assert(
		music.SoundGroup == soundService.Music and uiCue.SoundGroup == soundService.UI,
		"music and UI audio should use their named buses"
	)
	assert(
		cameraCue.SoundGroup == soundService.SFX and travel.SoundGroup == soundService.Ambience,
		"camera audio should use SFX or Ambience according to its role"
	)

	settings.Open()
	local musicButton = panel:FindFirstChild("MusicEnabled")
	assert(
		musicButton and musicButton:FindFirstChildOfClass("UISizeConstraint").MinSize.Y >= 48,
		"settings buttons should provide at least 48 pixels of touch height"
	)
	musicButton.Activated:Fire()
	assert(
		data.Get(player).MusicEnabled == false and player:GetAttribute("MusicEnabled") == false,
		"a settings change should update the profile and player attribute"
	)
	assert(
		soundService.Music.Volume == 0 and soundService.SFX.Volume == 1,
		"muting music should leave effects audible"
	)
	panel:FindFirstChild("SfxEnabled").Activated:Fire()
	assert(
		soundService.SFX.Volume == 0 and soundService.UI.Volume == 0 and soundService.Ambience.Volume == 1,
		"muting sound effects should also mute UI while preserving ambience"
	)
	panel:FindFirstChild("AmbienceEnabled").Activated:Fire()
	panel:FindFirstChild("ScreenShakeEnabled").Activated:Fire()
	assert(
		soundService.Ambience.Volume == 0 and player:GetAttribute("ScreenShakeEnabled") == false,
		"ambience and screen-shake preferences should take effect independently"
	)
	settings.Toggle()
	assert(
		modal == nil and #panel:GetChildren() == 0,
		"closing the panel should destroy all settings controls"
	)
	remotes.SettingsAction.OnServerEvent:Fire(player, "Ornaments", false, 8)
	assert(
		settingsReply[2] == false and data.Get(player).Ornaments == 0,
		"the settings remote cannot modify currency"
	)
	remotes.SettingsAction.OnServerEvent:Fire(player, "MusicEnabled", "true", 9)
	assert(
		settingsReply[2] == false and data.Get(player).MusicEnabled == false,
		"the settings remote must reject nonboolean values"
	)
	for id = 10, 12 do
		remotes.SettingsAction.OnServerEvent:Fire(player, "MusicEnabled", false, id)
	end
	assert(
		settingsReply[2] == false and string.find(settingsReply[3], "Wait a moment", 1, true),
		"flooding should receive a rate-limit response"
	)
	settings.Open()
	player:SetAttribute("ExpressRunId", "ride")
	assert(modal == nil and #panel:GetChildren() == 0, "boarding a run should close and reset settings")
	local result = { victory = false, distanceKm = 1, kidsRescued = 0, ornamentsEarned = 0 }
	assert(
		not settlement.Finish(player, "stale", "stale", result),
		"settlement should reject records from another run"
	)
	assert(settlement.Finish(player, "ride", "no-reward", result))
	advance(4)
	assert(
		avatars == 0
			and not data.Get(player).HasPromptedFavorite
			and not player:GetAttribute("ExpressPromptFavorite"),
		"a zero-reward run must not consume or show the favorite prompt"
	)

	savesAvailable = false
	result.ornamentsEarned = 5
	assert(settlement.Finish(player, "ride", "reward", result))
	assert(settlement.Finish(player, "ride", "reward", result))
	advance(2)
	assert(
		data.Get(player).HasPromptedFavorite and data.Get(player).Ornaments == 5,
		"a replay must neither pay nor grant eligibility twice"
	)
	assert(
		avatars == 0
			and not snapshots.User_42.HasPromptedFavorite
			and not player:GetAttribute("ExpressPromptFavorite"),
		"a failed checkpoint must never open the native dialog"
	)
	assert(settlement.Finish(player, "ride", "another", result))
	fakeProfileStore.IsCriticalState = true
	fakeProfileStore.OnCriticalToggle:Fire()
	advance(2)
	savesAvailable = true
	fakeProfileStore.IsCriticalState = false
	fakeProfileStore.OnCriticalToggle:Fire()
	advance(5)
	assert(
		snapshots.User_42.HasPromptedFavorite and snapshots.User_42.ProcessedRuns.reward,
		"the next writable checkpoint should persist the reward and prompt flag"
	)
	assert(
		player:GetAttribute("ExpressPromptFavorite") == true and avatars == 0,
		"the favorite signal may arrive during the run but waits for the lodge"
	)
	player:SetAttribute("ExpressRunId", nil)
	advance(2)
	assert(avatars == 1, "the native dialog should be attempted only after returning to the lobby")

	-- Missing milestones can be recorded on a later ride, but Roblox receives them once and in order.
	for _, step in { "BoardedCrew", "DepartedDepot", "FirstSafeStop", "FirstGiftOrCoal", "FirstSafeStop" } do
		data.RecordOnboarding(player, step)
	end
	assert(
		table.concat(logs, ",") == "1,2,3,4,5,6",
		"the profile should flush skipped steps in true order once observed"
	)
	settings.Destroy()
	sounds.Destroy()
	assert(
		soundService.Music == nil and soundService.Ambience == nil,
		"controller destruction should release its SoundGroups"
	)
	player.Parent = nil
	playerService.PlayerRemoving:Fire(player)
	local rejoined = Engine.newPlayer(game, 42, "PreferenceTester")
	playerService.LocalPlayer = rejoined
	playerService.PlayerAdded:Fire(rejoined)
	settings.Start(ui)
	advance(2)
	assert(
		data.Get(rejoined).HasPromptedFavorite and #logs == 6,
		"the profile should remember funnel and favorite progress on rejoin"
	)
	for _, field in { "MusicEnabled", "SfxEnabled", "AmbienceEnabled", "ScreenShakeEnabled" } do
		assert(rejoined:GetAttribute(field) == false, field .. " was lost on rejoin")
	end
	rejoined:SetAttribute("ExpressRunId", "second")
	assert(settlement.Finish(rejoined, "second", "new-reward", result))
	rejoined:SetAttribute("ExpressRunId", nil)
	advance(5)
	assert(
		avatars == 1 and rejoined:GetAttribute("ExpressPromptFavorite") == nil,
		"a subsequent rewarded settlement must not reissue the favorite prompt"
	)
	settings.Destroy()

	local late = Engine.newPlayer(game, 43, "LateAutosave")
	playerService.PlayerAdded:Fire(late)
	late:SetAttribute("ExpressRunId", "late")
	savesAvailable = false
	assert(
		settlement.Finish(late, "late", "late-reward", result),
		"the profile should retain a reward during a slow save"
	)
	advance(10)
	assert(
		late:GetAttribute("ExpressPromptFavorite") == nil,
		"a timed-out checkpoint cannot trigger the prompt"
	)
	savesAvailable = true
	latestProfile:Save()
	assert(
		late:GetAttribute("ExpressPromptFavorite") == true,
		"a late autosave should still trigger the prompt"
	)
	assert(#Engine.warnings == 0, table.concat(Engine.warnings, "\n"))
end)

for _, failure in failures do
	print(failure)
end
assert(#failures == 0, table.concat(failures, "\n"))
print("Express ship bar passed " .. checks .. " checks")
