--!strict
-- Run from the repository root with Lune. The Rojo project excludes these headless checks.

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, item in value do
		result[key] = copy(item)
	end
	return result
end

type Job = { thread: thread, due: number, args: { [number]: any, n: number } }
local now = 0
local jobs: { Job } = {}
local fakeTask = {}

function fakeTask.spawn(callback: (...any) -> (), ...: any)
	table.insert(jobs, { thread = coroutine.create(callback), due = now, args = table.pack(...) })
end

function fakeTask.delay(seconds: number, callback: (...any) -> (), ...: any)
	table.insert(jobs, { thread = coroutine.create(callback), due = now + seconds, args = table.pack(...) })
end

function fakeTask.wait(seconds: number)
	coroutine.yield(seconds)
end

local function advance(seconds: number)
	local finish = now + seconds
	while true do
		local first = nil
		for index, job in jobs do
			if job.due <= finish and (not first or job.due < jobs[first].due) then
				first = index
			end
		end
		if not first then
			break
		end
		local job = table.remove(jobs, first)
		now = job.due
		local ok, result = coroutine.resume(job.thread, table.unpack(job.args, 1, job.args.n))
		assert(ok, result)
		if coroutine.status(job.thread) ~= "dead" then
			assert(type(result) == "number" and result > 0, "mock tasks must yield waiting time")
			table.insert(jobs, { thread = job.thread, due = now + result, args = { n = 0 } })
		end
	end
	now = finish
end

local function signal()
	local listeners: { (...any) -> () } = {}
	return {
		Connect = function(_: any, callback: (...any) -> ())
			table.insert(listeners, callback)
		end,
		Fire = function(_: any, ...: any)
			for _, callback in listeners do
				fakeTask.spawn(callback, ...)
			end
		end,
	}
end

local players: any = { PlayerAdded = signal(), PlayerRemoving = signal(), active = {}, names = {} }
function players:GetPlayers()
	local result = {}
	for _, player in self.active do
		table.insert(result, player)
	end
	return result
end
function players:GetPlayerByUserId(id: number)
	return self.active[id]
end
function players:FindFirstChild(name: string)
	return self.active[self.names[name]]
end
function players:GetUserIdFromNameAsync(name: string)
	return assert(self.names[name], "Unknown test user")
end

local function enter(id: number, name: string): any
	local player = {
		UserId = id,
		Name = name,
		Parent = players,
		attributes = {},
		IsA = function(_: any, class: string)
			return class == "Player"
		end,
		GetAttribute = function(self: any, key: string)
			return self.attributes[key]
		end,
		SetAttribute = function(self: any, key: string, value: any)
			self.attributes[key] = value
		end,
	}
	players.active[id] = player
	players.names[name] = id
	players.PlayerAdded:Fire(player)
	return player
end

local function leave(player: any)
	players.active[player.UserId] = nil
	player.Parent = nil
	players.PlayerRemoving:Fire(player)
	advance(0)
end

local saved: { [string]: any } = {}
local sessions: { [string]: any } = {}
local mail: { [string]: { any } } = {}
local mailLog: { any } = {}
local savesAvailable = true
local store: any = {}
function store.StartSessionAsync(_store: any, key: string, options: any)
	if options.Cancel() then
		return nil
	end
	assert(not sessions[key], "previous test session must be released")
	local profile: any = {
		Data = copy(saved[key] or store.template),
		LastSavedData = copy(saved[key] or store.template),
		OnSessionEnd = signal(),
		OnAfterSave = signal(),
		active = true,
	}
	function profile:IsActive()
		return self.active
	end
	function profile:AddUserId() end
	function profile:Reconcile()
		for field, value in store.template do
			if self.Data[field] == nil then
				self.Data[field] = copy(value)
			end
		end
	end
	function profile:Save()
		if savesAvailable then
			saved[key] = copy(self.Data)
			self.LastSavedData = copy(self.Data)
			self.OnAfterSave:Fire(self.LastSavedData)
		end
	end
	function profile:EndSession()
		self.active = false
		sessions[key] = nil
		self.OnSessionEnd:Fire()
		self:Save()
	end
	function profile:MessageHandler(handler: any)
		self.handler = handler
		for _, envelope in mail[key] or {} do
			if not envelope.acknowledged then
				fakeTask.spawn(handler, copy(envelope.message), function()
					envelope.acknowledged = true
				end)
			end
		end
	end
	sessions[key] = profile
	return profile
end
function store:MessageAsync(key: string, message: any)
	if self.blockedAckKey == key and message.kind == "GiftAck" then
		fakeTask.wait(40)
	end
	local envelope = { message = copy(message), acknowledged = false }
	local inbox = mail[key] or {}
	mail[key] = inbox
	table.insert(inbox, envelope)
	table.insert(mailLog, envelope.message)
	local target = sessions[key]
	if target and target.handler then
		fakeTask.spawn(target.handler, copy(message), function()
			envelope.acknowledged = true
		end)
	end
	return true
end

local profileStore = {
	DataStoreState = "Access",
	IsCriticalState = false,
	OnCriticalToggle = signal(),
	OnOverwrite = signal(),
	New = function(_: string, template: any)
		store.template = template
		return store
	end,
}
local function readOnly(active: boolean)
	profileStore.IsCriticalState = active
	profileStore.OnCriticalToggle:Fire(active)
	advance(0)
end

local decisions = { PurchaseGranted = "granted", NotProcessedYet = "pending" }
local runReports: { any } = {}
local purchaseNotices: { { player: any, payload: any } } = {}
local prompts: { { player: any, id: number } } = {}
local queriedPasses: { [number]: number } = {}
local marketplace: any = {
	PromptGamePassPurchaseFinished = signal(),
	PromptProductPurchaseFinished = signal(),
	PromptProductPurchase = function(_: any, player: any, id: number)
		table.insert(prompts, { player = player, id = id })
	end,
	PromptGamePassPurchase = function(_: any, player: any, id: number)
		table.insert(prompts, { player = player, id = id })
	end,
	UserOwnsGamePassAsync = function(_: any, _: number, id: number)
		queriedPasses[id] = (queriedPasses[id] or 0) + 1
		if id == 502 and queriedPasses[id] == 1 then
			error("Simulated failure checking ownership")
		end
		return id == 502
	end,
}
local remotes = {
	DailyRewardAction = {
		OnServerEvent = signal(),
		FireClient = function() end,
	},
	PlayerDataSync = {
		FireClient = function(_: any, player: any, payload: any)
			player.snapshot = copy(payload)
		end,
	},
	ShopAction = {
		OnServerEvent = signal(),
		FireClient = function(_: any, player: any, payload: any)
			if payload.kind == "ProductGranted" then
				table.insert(purchaseNotices, { player = player, payload = payload })
			elseif payload.kind == "RunResult" then
				table.insert(runReports, copy(payload))
			end
		end,
	},
}

local modules: { [string]: any } = {
	ClassConfig = require("../../../shared/Contracts/ClassConfig"),
	GameConfig = require("../../../shared/Contracts/GameConfig"),
	DailyRewardConfig = require("../../../shared/Contracts/DailyRewardConfig"),
	HolidayConfig = require("../../../shared/Contracts/HolidayConfig"),
	QuestConfig = require("../../../shared/Contracts/QuestConfig"),
	LoreConfig = require("../../../shared/Contracts/LoreConfig"),
	MonetizationConfig = copy(require("../../../shared/Contracts/MonetizationConfig")),
	Remotes = {
		Get = function()
			return remotes
		end,
	},
	Types = {},
	ProfileStore = profileStore,
}
modules.MonetizationConfig.CreatorCodes.TEST_CREATOR = { ornaments = 20 }
modules.PromoCodesConfig = luau.load(fs.readFile("src/shared/Contracts/PromoCodesConfig.luau"), {
	injectGlobals = true,
	environment = {
		require = function(path: string)
			return modules[string.sub(path, 3)]
		end,
	},
})()
modules.MonetizationConfig.DevProducts.Revive.Id = 101
modules.MonetizationConfig.DevProducts.OrnamentsSmall.Id = 102
modules.MonetizationConfig.DevProducts.GiftConductor.Id = 103
modules.MonetizationConfig.DevProducts.AdventEarly.Id = 104
modules.MonetizationConfig.DevProducts.WelcomePack.Id = 105
modules.MonetizationConfig.Gamepasses.Conductor.Id = 501
modules.MonetizationConfig.Gamepasses.ArmoredCaboose.Id = 502

local contracts: { [string]: string } = {}
for name in modules do
	contracts[name] = name
end
local guid = 0
local services: { [string]: any } = {
	Players = players,
	ReplicatedStorage = { Contracts = contracts },
	ServerScriptService = {
		FindFirstChild = function()
			return {
				FindFirstChild = function()
					return {
						IsA = function(_: any, class: string)
							return class == "ModuleScript"
						end,
					}
				end,
			}
		end,
	},
	MarketplaceService = marketplace,
	PolicyService = {
		GetPolicyInfoForPlayerAsync = function()
			return { IsPaidItemTradingAllowed = true }
		end,
	},
	HttpService = {
		GenerateGUID = function()
			guid += 1
			return string.format("00000000-0000-0000-0000-%012d", guid)
		end,
	},
	RunService = {
		IsStudio = function()
			return false
		end,
	},
}
local function loadModule(name: string): any
	local filename = "src/server/Core/" .. name .. ".luau"
	local env = {
		game = {
			GetService = function(_: any, service: string)
				return assert(services[service], service)
			end,
			BindToClose = function() end,
		},
		task = fakeTask,
		os = {
			clock = function()
				return now
			end,
			time = function()
				return 1796083200 + math.floor(now)
			end,
		},
		Instance = {
			new = function(kind: string)
				assert(kind == "BindableEvent", "unexpected engine instance: " .. kind)
				local localSignal = signal()
				return {
					Event = localSignal,
					Fire = function(_: any, ...: any)
						localSignal:Fire(...)
					end,
				}
			end,
		},
		Enum = { ProductPurchaseDecision = decisions },
		require = function(key: any)
			return assert(modules[if type(key) == "table" then "ProfileStore" else key], tostring(key))
		end,
	}
	local module = luau.load(fs.readFile(filename), { environment = env, injectGlobals = true })()
	modules["./" .. name] = module
	return module
end

loadModule("ProfileSchema")
local data = loadModule("DataService")
loadModule("PassEntitlement")
loadModule("RateLimiter")
local advent = loadModule("AdventProgress")
local calendar = loadModule("DailyRewardService")
loadModule("CodeService")
loadModule("QuestService")
local journal = loadModule("LoreJournal")
local gifts = loadModule("GiftService")
modules["./GroupBonusService"] = {
	Refresh = function()
		return false
	end,
	Multiplier = function()
		return 1
	end,
}
modules["./RunBridge"] = {}
local settlement = loadModule("RunSettlement")
local shop = loadModule("MonetizationService")
shop.Start()
calendar.Start()
gifts.Start()
data.Start()
local buyer = enter(7, "Buyer")
players.names.Recipient = 8
advance(0)
assert(buyer.snapshot.status == "Ready", "buyer profile should be ready")

local function request(action: string, key: string)
	remotes.ShopAction.OnServerEvent:Fire(buyer, { action = action, key = key })
	advance(0)
end
request("BuyProduct", "Revive")
advance(3)
request("BuyPass", "Conductor")
assert(#prompts == 1, "a live product prompt blocks a second prompt")
marketplace.PromptProductPurchaseFinished:Fire(7, 101, true)
advance(3)
request("BuyPass", "Conductor")
assert(#prompts == 2 and prompts[2].id == 501, "closing the product prompt should allow a pass prompt")
assert(data.Get(buyer).ReviveTokens == 0, "the prompt-close event cannot grant a product")
assert(data.Get(buyer).Entitlements.ArmoredCaboose, "a transient ownership check is retried")
readOnly(true)
marketplace.PromptGamePassPurchaseFinished:Fire(buyer, 501, true)
advance(0)
assert(
	not data.Get(buyer).Entitlements.Conductor and buyer.snapshot.status == "ReadOnly",
	"pass grants must wait while read-only"
)
readOnly(false)
assert(
	data.Get(buyer).Entitlements.Conductor and buyer.snapshot.status == "Ready",
	"a confirmed pass must grant after recovery without a rejoin"
)

local function receipt(productId: number, purchaseId: string): any
	return { PlayerId = 7, ProductId = productId, PurchaseId = purchaseId }
end
local function attempt(payload: any, result: string)
	fakeTask.spawn(function()
		assert(marketplace.ProcessReceipt(payload) == result, payload.PurchaseId)
	end)
end
local count = 55
savesAvailable = false
for index = 1, count do
	local payload = receipt(102, "pack-" .. tostring(index))
	for _ = 1, 4 do
		attempt(payload, decisions.NotProcessedYet)
	end
end
advance(9)
assert(
	data.Get(buyer).Ornaments == count * 30 and #purchaseNotices == 0,
	"each unsaved receipt is applied once and stays pending"
)
assert(not data.HasSaved(buyer, function(snapshot: any)
	return snapshot.ProcessedReceipts["pack-1"] == true
end), "simulated outage must leave the receipt unsaved")
savesAvailable = true
sessions.User_7:Save()
advance(0)
assert(#purchaseNotices == count, "one notification per durable receipt")
for index = 1, count do
	attempt(receipt(102, "pack-" .. tostring(index)), decisions.PurchaseGranted)
end
attempt(receipt(0, "unmapped"), decisions.NotProcessedYet)
advance(1)
assert(
	data.Get(buyer).Ornaments == count * 30 and #purchaseNotices == count,
	"committed receipt replays should be silent"
)

attempt(receipt(103, "gift-order"), decisions.PurchaseGranted)
advance(4)
assert(data.Get(buyer).GiftCredits.Conductor == 1, "one purchased gift credit must be granted")
assert(gifts.Send(buyer, "Conductor", "Recipient"))
advance(4)
assert(
	next(saved.User_7.GiftOutbox) and #mailLog == 1,
	"send must persist the outbox before delivering offline"
)
leave(buyer)
enter(8, "Recipient")
advance(8)
assert(
	saved.User_8.OwnedClasses.Conductor and #mailLog == 2,
	"recipient must save the gift before sending acknowledgment"
)
store:MessageAsync("User_8", mailLog[1])
advance(8)
assert(not saved.User_8.GiftCredits.Conductor, "a duplicate gift cannot grant a second entitlement")
buyer = enter(7, "Buyer")
advance(8)
assert(
	next(saved.User_7.GiftOutbox) == nil,
	"offline gift acknowledgment clears the sender's outbox on rejoin"
)
assert(
	data.Get(buyer).Ornaments == count * 30 and #purchaseNotices == count + 1,
	"rejoin must preserve purchases without repeating confirmations"
)
buyer:SetAttribute("ExpressRunId", "test-ride")
local result = { victory = false, distanceKm = 4, kidsRescued = 2, ornamentsEarned = 17 }
assert(settlement.Finish(buyer, "test-ride", "finished-run", result), "run settlement should report success")
advance(4)
local balance = saved.User_7.Ornaments
assert(
	saved.User_7.ProcessedRuns["finished-run"] and balance == count * 30 + 17,
	"a finished run requests a durable checkpoint"
)
assert(
	settlement.Finish(buyer, "test-ride", "finished-run", result),
	"replaying a settlement should succeed quietly"
)
advance(4)
assert(saved.User_7.Ornaments == balance, "a replay must not apply the payout twice")
readOnly(true)
buyer:SetAttribute("ExpressRunId", "outage-ride")
assert(
	settlement.Finish(buyer, "outage-ride", "outage-run", result),
	"an active profile can record a finished run while read-only"
)
advance(4)
assert(not saved.User_7.ProcessedRuns["outage-run"], "the outage should defer direct checkpoints")
readOnly(false)
advance(4)
assert(
	saved.User_7.ProcessedRuns["outage-run"] and saved.User_7.Ornaments == balance + 17,
	"checkpoint should resume when the profile becomes writable"
)
store.blockedAckKey = "User_7"
players.names.NewRecipient = 9
attempt(receipt(103, "second-gift-order"), decisions.PurchaseGranted)
advance(4)
assert(gifts.Send(buyer, "Conductor", "Recipient"))
advance(8)
local recipient = players:GetPlayerByUserId(8)
assert(
	data.Get(recipient).GiftCredits.Conductor == 1,
	"an already owned durable gift becomes a transferable credit"
)
assert(gifts.Send(recipient, "Conductor", "NewRecipient"))
advance(12)
assert(mail.User_9 and #mail.User_9 == 1, "a stalled incoming acknowledgment must not block outgoing gifts")
advance(30)
assert(next(saved.User_7.GiftOutbox) == nil, "the delayed acknowledgment must still settle")
local legacy = copy(store.template)
legacy.Version = 1
legacy.DiscoveredNotes = nil
legacy.Stats = { kidsRescued = 2, farthestKm = 4, sanctuaryWins = 0, nightsSurvived = 1 }
saved.User_10 = legacy
local reader = enter(10, "Reader")
advance(4)
assert(
	data.Get(reader).Version == 3 and data.Get(reader).Stats.kidsRescued == 2,
	"v1 profiles migrate with progress intact"
)
reader:SetAttribute("ExpressRunId", "lore-run")
assert(
	not journal.Discover(reader, "wrong-run", "LastDispatch"),
	"note discovery should reject a stale run id"
)
assert(
	not journal.Discover(reader, "lore-run", "UnknownNote"),
	"note discovery should reject unregistered notes"
)
for _, note in modules.LoreConfig.Notes do
	assert(journal.Discover(reader, "lore-run", note.Id), "valid note should be discovered")
end
assert(
	journal.Discover(reader, "lore-run", "LastDispatch"),
	"duplicate discovery should succeed idempotently"
)
assert(
	reader.snapshot.discoveredNotes.LastDispatch and reader.snapshot.milestones.LoreCollector,
	"codex and Lore Collector should sync to the client"
)
advance(6)
assert(
	saved.User_10.DiscoveredNotes.LastDispatch and saved.User_10.Stats.notesFound == 12,
	"note collection is durable and idempotent"
)
assert(settlement.Finish(reader, "lore-run", "nightmare-finish", {
	victory = true,
	distanceKm = 60,
	kidsRescued = 11,
	presentsDelivered = 14,
	ornamentsEarned = 200,
	durationSec = 7123,
	routeSeed = 698,
	routeVisited = { { name = "Icefang Ridge", variant = "Frosted Caverns" } },
	bossesDefeated = { "Nutcracker King", "Krampus" },
	classId = "KrampusHunter",
	difficulty = "Nightmare",
	mimicsExposed = 5,
	vaultsOpened = 1,
	nutcrackerDefeated = true,
}))
advance(6)
local report = runReports[#runReports].result
assert(
	report.distanceKm == 60 and report.durationSec == 7123 and report.routeSeed == 698,
	"settlement should retain report timing, seed, and full route distance"
)
assert(
	report.routeVisited[1].variant == "Frosted Caverns" and #report.bossesDefeated == 2,
	"settlement should retain route variants and bosses"
)
assert(
	report.classId == "KrampusHunter" and report.presentsDelivered == 14 and report.ornamentsEarned == 200,
	"settlement should retain the class, counters, and payout"
)
assert(
	saved.User_10.Milestones.MimicDetective
		and saved.User_10.Milestones.VaultBreaker
		and saved.User_10.Milestones.NutcrackerSlayer
		and saved.User_10.OwnedClasses.RudolphsNavigator,
	"verified run milestones and their Mythic class should unlock"
)

local migrated = copy(store.template)
migrated.Version = 2
migrated.Ornaments = 40
migrated.ProcessedRuns = { oldRun = true }
migrated.Advent = nil
migrated.RunsCompleted = nil
migrated.Daily = { lastDay = 1, streak = 7 }
saved.User_11 = migrated
local scout = enter(11, "Scout")
advance(1)
assert(
	scout.snapshot.runsCompleted == 1 and scout.snapshot.adventClaimed == 0 and scout.snapshot.ornaments == 40,
	"v2 saves retain run history and prior rewards while receiving a fresh Advent track"
)

local rookie = enter(12, "Rookie")
advance(1)
local function shopAction(key: string, action: string?)
	remotes.ShopAction.OnServerEvent:Fire(rookie, { action = action or "BuyProduct", key = key })
	advance(3)
end
local function claim(day: number, early: boolean?)
	remotes.DailyRewardAction.OnServerEvent:Fire(
		rookie,
		{ action = if early then "UseEarlyUnlock" else "Claim", day = day }
	)
	advance(1)
end
local codeBalance = rookie.snapshot.ornaments
shopAction(" test_creator ", "RedeemCode")
shopAction("TEST_CREATOR", "RedeemCode")
assert(
	rookie.snapshot.ornaments == codeBalance + 20 and rookie.snapshot.adventClaimed == 0,
	"creator codes use the shared one-redemption path and leave Advent progress intact"
)
assert(
	modules.PromoCodesConfig.ById.TEST_CREATOR == nil
		and not table.find(modules.PromoCodesConfig.Order, "TEST_CREATOR"),
	"creator codes should be omitted from the public codes list"
)
local promptCount = #prompts
shopAction("WelcomePack")
shopAction("AdventEarly")
assert(#prompts == promptCount, "starter offer needs a completed run and early unlock needs a cooldown")
claim(1)
claim(1)
claim(2)
assert(
	rookie.snapshot.adventClaimed == 1 and rookie.snapshot.ornaments == codeBalance + 20 + 15,
	"only Day 1 can be claimed"
)
assert(saved.User_12.Advent.claimed == 1, "the free claim requests a durable checkpoint")
shopAction("AdventEarly")
assert(
	#prompts == promptCount + 1 and prompts[#prompts].id == 104,
	"the locked reward can offer an Early Unlock"
)
marketplace.PromptProductPurchaseFinished:Fire(12, 104, true)
shopAction("AdventEarly")
assert(#prompts == promptCount + 1, "the paid prompt remains gated until its receipt is processed")
local earlyReceipt = { PlayerId = 12, ProductId = 104, PurchaseId = "paid-advent" }
savesAvailable = false
attempt(earlyReceipt, decisions.NotProcessedYet)
advance(9)
assert(
	data.Get(rookie).Advent.earlyUnlocks == 1 and saved.User_12.Advent.earlyUnlocks == 0,
	"an unsaved purchase grants one in-session credit and defers receipt acknowledgment"
)
savesAvailable = true
attempt(earlyReceipt, decisions.PurchaseGranted)
advance(4)
attempt(earlyReceipt, decisions.PurchaseGranted)
advance(1)
claim(2, true)
claim(2, true)
assert(
	rookie.snapshot.adventClaimed == 2
		and rookie.snapshot.adventEarlyUnlocks == 0
		and rookie.snapshot.reviveTokens == 1,
	"early purchase grants one skip and repeated claims are harmless"
)

for day = 3, #modules.MonetizationConfig.Advent.Rewards do
	local when = data.Get(rookie).Advent.availableAt
	assert(not data.Edit(rookie, function(profile: any)
		return advent.Claim(profile, when - 1, day, false)
	end), "free claim must be rejected before 20 hours have elapsed")
	assert(
		data.Edit(rookie, function(profile: any)
			return advent.Claim(profile, when, day, false)
		end),
		"free claim opens exactly after 20 hours"
	)
end
assert(
	rookie.snapshot.ownedClasses.ToyPacker
		and rookie.snapshot.ownedTrainLiveries.GoldenPolar
		and rookie.snapshot.adventAvailableAt == 0,
	"Advent grants usable class and paint rewards and stops at Day 12"
)
local ornaments = rookie.snapshot.ornaments
attempt({ PlayerId = 12, ProductId = 104, PurchaseId = "late-advent" }, decisions.PurchaseGranted)
advance(4)
assert(
	rookie.snapshot.ornaments == ornaments + modules.MonetizationConfig.Advent.CompletionOrnamentsPerCredit,
	"a paid receipt delivered after Day 12 gets its configured fallback"
)
shopAction("GoldenPolar", "EquipTrainLivery")
assert(rookie.snapshot.selectedTrainLivery == "GoldenPolar", "owned Advent livery is selectable")

rookie:SetAttribute("ExpressRunId", "first-wipe")
assert(
	settlement.Finish(rookie, "first-wipe", "first-wipe-receipt", result),
	"a wipe counts as a completed run"
)
assert(
	runReports[#runReports].starterOffer == true,
	"starter offer appears on the first saved results payload"
)
local reportCount = #runReports
assert(
	settlement.Finish(rookie, "first-wipe", "first-wipe-receipt", result),
	"duplicate settlement is idempotent"
)
assert(#runReports == reportCount and rookie.snapshot.runsCompleted == 1, "a replay produces no second offer")
shopAction("WelcomePack")
assert(prompts[#prompts].id == 104, "welcome pack prompts only at the lodge")
rookie:SetAttribute("ExpressRunId", nil)
shopAction("WelcomePack")
assert(prompts[#prompts].id == 105, "welcome pack is available after the first run")
local welcomeReceipt = { PlayerId = 12, ProductId = 105, PurchaseId = "welcome-pack" }
attempt(welcomeReceipt, decisions.PurchaseGranted)
advance(4)
local balanceAfterWelcome = rookie.snapshot.ornaments
attempt(welcomeReceipt, decisions.PurchaseGranted)
advance(4)
promptCount = #prompts
shopAction("WelcomePack")
assert(
	rookie.snapshot.starterPackBought
		and #prompts == promptCount
		and rookie.snapshot.ornaments == balanceAfterWelcome,
	"welcome pack is durable and cannot be prompted again"
)
leave(rookie)
rookie = enter(12, "Rookie")
advance(1)
assert(
	rookie.snapshot.adventClaimed == 12
		and rookie.snapshot.starterPackBought
		and rookie.snapshot.selectedTrainLivery == "GoldenPolar",
	"Advent, paint, and the starter entitlement survive rejoin"
)

print(
	string.format(
		"Commerce stress passed: %d receipt attempts, prompt gating, pass recovery, offline gifts, run checkpoints, profile migration, lore, Advent, and starter offer persistence",
		count * 5 + 8
	)
)
