--!strict

local task = require("@lune/task")
local ProfileSchema = require("../src/server/Data/ProfileSchema")
local ProfileSessions = require("../src/server/Data/ProfileSessions")
local ProfileStoreAdapter = require("../src/server/Data/ProfileStoreAdapter")
local FormatCoins = require("../src/shared/Utils/FormatCoins")
local TestStore = require("./support/DataProfileStoreAdapter")

local function newPlayer(userId: number): any
	return {
		UserId = userId,
		Present = true,
		Attributes = {},
		SetAttribute = function(self, name, value)
			if name == "DataReady" and value == true then
				assert(
					self.Attributes.Coins ~= nil
						and self.Attributes.BonusCharges ~= nil
						and self.Attributes.ReplayCharges ~= nil,
					"Publish Coins and charges before setting DataReady"
				)
			end
			self.Attributes[name] = value
		end,
		Kick = function(self, message)
			self.KickMessage = message
		end,
	}
end

local function waitUntil(condition: () -> boolean)
	local deadline = os.clock() + 3
	while not condition() do
		assert(os.clock() < deadline, "timed out waiting for ProfileStore")
		task.wait(0.005)
	end
end

local function expectFailure(expected: string, ok: boolean, reason: string?)
	assert(not ok, `expected failure {expected}`)
	assert(reason == expected, `expected {expected}, got {tostring(reason)}`)
end

local function newSessions(profileStore: any, isStudio: boolean?)
	return ProfileSessions.new({
		Backend = ProfileStoreAdapter.new(profileStore, isStudio == true),
		ChargeKeys = { "Bonus", "Replay" },
		IsPresent = function(player)
			return (player :: any).Present
		end,
		Issue = function() end,
		LoadTimeoutSeconds = 0.1,
	})
end

local database = TestStore.newDatabase()
local serverA = TestStore.newServer(database, "A")
local serverB = TestStore.newServer(database, "B")
local sessionsA = newSessions(serverA)
local sessionsB = newSessions(serverB)

-- Load, atomically award/buy, save an independent snapshot, and rejoin on another server.
local player = newPlayer(101)
sessionsA:Load(player)
assert(
	player.Attributes.DataReady and player.Attributes.Coins == 0,
	"A new player should load with zero Coins"
)
local profile = assert(sessionsA:GetProfile(player), "The new player should have an active profile")
assert(sessionsA:AddCoins(player, 40), "Award 40 Coins to the new player")
expectFailure("InvalidAmount", sessionsA:AddCoins(player, 0 / 0))
expectFailure("InvalidAmount", sessionsA:TrySpendCoins(player, 1.5))
expectFailure("BalanceOverflow", sessionsA:AddCoins(player, 2 ^ 53 - 1))
expectFailure("InsufficientCoins", sessionsA:TrySpendCoins(player, 41))
assert(
	sessionsA:TrySpendCoins(player, 40) and player.Attributes.Coins == 0,
	"Spending the exact balance should publish zero Coins"
)
expectFailure("InsufficientCoins", sessionsA:TrySpendCoins(player, 40))

local function buyFixture(draft)
	local loopSave = draft.Loops.TestLoop
	if loopSave and loopSave.HasFixture then
		return false, "AlreadyOwned"
	end
	draft.Coins -= 40
	draft.Loops.TestLoop = { HasFixture = true }
	return true
end
assert(sessionsA:AddCoins(player, 40), "Fund the fixture purchase with 40 Coins")
assert(sessionsA:Update(player, buyFixture), "Commit the fixture purchase and its debit together")
expectFailure("AlreadyOwned", sessionsA:Update(player, buyFixture))
expectFailure(
	"EditFailed",
	sessionsA:Update(player, function(draft)
		draft.Coins = 100
		coroutine.yield()
		return true
	end)
)
expectFailure(
	"InvalidData",
	sessionsA:Update(player, function(draft)
		draft.Coins = 100
		draft.Loops.TestLoop[1] = true
		return true
	end)
)
assert(player.Attributes.Coins == 0 and profile.Data.Coins == 0, "Rejected edits must preserve the balance")
assert(sessionsA:AddCoins(player, 25), "Award 25 Coins for the save snapshot")
assert(
	sessionsA:Update(player, function(draft)
		draft.Charges.Bonus = 19
		draft.Receipts["test-purchase"] = true
		return true
	end),
	"Commit the receipt and its remaining charges together"
)
assert(
	profile.LastSavedData.Coins == 0 and player.Attributes.BonusCharges == 19,
	"The charge attribute should update while the saved balance still reflects the prior snapshot"
)
local failedSave = false
local errorConnection = serverA.OnError:Connect(function(_, storeName, key)
	if storeName == "PlayerData" and key == "User_101" then
		failedSave = true
	end
end)
database.FailedKeys.User_101 = true
profile:Save()
waitUntil(function()
	return failedSave
end)
assert(
	profile.LastSavedData.Coins == 0 and profile.LastSavedData.Receipts["test-purchase"] == nil,
	"A failed write must preserve the prior saved balance and receipt state"
)
database.FailedKeys.User_101 = nil
errorConnection:Disconnect()
profile:Save()
waitUntil(function()
	return profile.LastSavedData.Coins == 25
end)
assert(profile.LastSavedData.Receipts["test-purchase"] == true, "The retried write should save the receipt")
assert(profile.LastSavedData ~= profile.Data, "The saved snapshot should be separate from the live profile")
assert(sessionsA:AddCoins(player, 1), "Award another Coin before the session ends")
assert(profile.LastSavedData.Coins == 25, "An in-memory award must leave the saved balance at 25 Coins")
sessionsA:Unload(player)
assert(
	not player.Attributes.DataReady and not profile:IsActive(),
	"Unload should clear readiness and end the session"
)
expectFailure("DataUnavailable", sessionsA:AddCoins(player, 1))
waitUntil(function()
	return profile.LastSavedData.Coins == 26
end)

local rejoined = newPlayer(101)
sessionsB:Load(rejoined)
local rejoinedData = assert(sessionsB:GetData(rejoined), "The second server should load the released profile")
assert(
	rejoined.Attributes.DataReady and rejoinedData.Coins == 26,
	"Rejoin should restore the final 26-Coin balance"
)
assert(
	rejoinedData.Charges.Bonus == 19 and rejoinedData.Receipts["test-purchase"],
	"Rejoin should restore the 19 charges and the receipt"
)
assert(rejoinedData.Loops.TestLoop.HasFixture, "Rejoin should restore the purchased fixture")
sessionsB:Unload(rejoined)

-- Another server requesting a locked key stops if it cannot acquire the session before cancellation.
local incumbent = newPlayer(102)
sessionsA:Load(incumbent)
assert(sessionsA:AddCoins(incumbent, 20), "Award 20 Coins to the first server's active session")
local challenger = newPlayer(102)
sessionsB:Load(challenger)
assert(challenger.KickMessage and not challenger.Attributes.DataReady, "The competing load must fail closed")
expectFailure("DataUnavailable", sessionsB:TrySpendCoins(challenger, 20))
assert(
	sessionsA:GetProfile(incumbent) and incumbent.Attributes.Coins == 20,
	"The competing load must preserve the first server's active profile and balance"
)
sessionsA:Unload(incumbent)

-- Take over a different key externally, then observe loss on the old server's next save.
local losingPlayer = newPlayer(103)
sessionsA:Load(losingPlayer)
local staleProfile =
	assert(sessionsA:GetProfile(losingPlayer), "Load a profile for the session takeover test")
assert(sessionsA:AddCoins(losingPlayer, 25), "Award 25 Coins before transferring the session")
staleProfile:Save()
waitUntil(function()
	return staleProfile.LastSavedData.Coins == 25
end)
local foreignStore = serverB.New("PlayerData", ProfileSchema.New())
local takeover = assert(
	foreignStore:StartSessionAsync("User_103", { Steal = true }),
	"The second server should take over the test session"
)
assert(takeover.Data.Coins == 25, "Takeover should load the first server's saved 25 Coins")
staleProfile:Save()
waitUntil(function()
	return losingPlayer.KickMessage ~= nil
end)
assert(
	not losingPlayer.Attributes.DataReady and losingPlayer.Attributes.Coins == nil,
	"Session loss must clear the published readiness and balance"
)
assert(
	losingPlayer.Attributes.BonusCharges == nil and losingPlayer.Attributes.ReplayCharges == nil,
	"Session loss must clear every configured charge attribute"
)
assert(
	sessionsA:GetProfile(losingPlayer) == nil and sessionsA:GetData(losingPlayer) == nil,
	"Session loss must make the profile and data unavailable"
)
expectFailure("DataUnavailable", sessionsA:TrySpendCoins(losingPlayer, 25))
takeover:EndSession()

-- Store rejection, migration, and corruption all travel through the actual session adapter.
database.FailedKeys.User_104 = true
local failedPlayer = newPlayer(104)
sessionsA:Load(failedPlayer)
assert(
	failedPlayer.KickMessage and not failedPlayer.Attributes.DataReady,
	"A failed backend load must fail closed"
)
assert(sessionsA:GetData(failedPlayer) == nil, "A failed backend load must never expose player data")
expectFailure("DataUnavailable", sessionsA:AddCoins(failedPlayer, 20))

local detachedWhileLoading = newPlayer(105)
database.BeforeUpdate = function(_, key)
	if key == "User_105" then
		database.BeforeUpdate = nil
		detachedWhileLoading.Present = false
		sessionsA:Unload(detachedWhileLoading)
	end
end
sessionsA:Load(detachedWhileLoading)
assert(
	not detachedWhileLoading.KickMessage and not detachedWhileLoading.Attributes.DataReady,
	"Leaving during load should cancel without kicking or publishing a ready profile"
)
local retried = newPlayer(105)
sessionsB:Load(retried)
assert(retried.Attributes.DataReady, "A cancelled load should allow the next join to load the profile")
sessionsB:Unload(retried)

local function seed(userId, data)
	database.Rows.PlayerData[`User_{userId}`] = {
		Data = data,
		MetaData = { ProfileCreateTime = os.time(), SessionLoadCount = 0 },
		GlobalUpdates = { 0, {} },
	}
end

seed(106, { Coins = 32, Loops = { TestLoop = { 1, 2 } } })
local migrated = newPlayer(106)
sessionsA:Load(migrated)
local migratedData = assert(sessionsA:GetData(migrated), "Load the migrated legacy profile")
assert(
	migratedData.Version == 1 and migratedData.Coins == 32,
	"Migration should set version one and keep 32 Coins"
)
assert(
	migratedData.Receipts and migratedData.Loops.TestLoop[2] == 2,
	"Migration should supply missing receipt data and keep the loop's array"
)
assert(
	migrated.Attributes.BonusCharges == 0 and migrated.Attributes.ReplayCharges == 0,
	"Migration should publish zero charges for both configured keys"
)
sessionsA:Unload(migrated)

seed(107, { Version = 2, Coins = 8, NewField = "preserve" })
local future = newPlayer(107)
sessionsA:Load(future)
assert(
	future.KickMessage and not future.Attributes.DataReady,
	"An unsupported future schema must fail closed"
)
assert(
	database.Rows.PlayerData.User_107.Data.NewField == "preserve",
	"Rejecting a future schema must keep its fields"
)
assert(
	database.Rows.PlayerData.User_107.Data.Version == 2,
	"Rejecting a future schema must preserve its version"
)

local badData = ProfileSchema.New()
badData.Charges.Bonus = -1
seed(108, badData)
local corrupt = newPlayer(108)
sessionsA:Load(corrupt)
assert(corrupt.KickMessage and not corrupt.Attributes.DataReady, "A negative charge count must fail closed")
assert(
	database.Rows.PlayerData.User_108.Data.Charges.Bonus == -1,
	"Rejecting a corrupt payload must preserve it for recovery"
)

database.Rows.PlayerData.User_109 = "corrupt envelope"
local badEnvelope = newPlayer(109)
sessionsA:Load(badEnvelope)
assert(
	badEnvelope.KickMessage and not badEnvelope.Attributes.DataReady,
	"A corrupt storage envelope must fail closed"
)
local badEnvelopeRejoin = newPlayer(109)
sessionsB:Load(badEnvelopeRejoin)
assert(
	badEnvelopeRejoin.KickMessage and not badEnvelopeRejoin.Attributes.DataReady,
	"Rejoining on another server must keep the corrupt profile blocked"
)

local studio = TestStore.newServer(database, "Studio", true)
waitUntil(function()
	return studio.DataStoreState == "Access"
end)
local studioSessions = newSessions(studio, true)
local studioPlayer = newPlayer(101)
studioSessions:Load(studioPlayer)
assert(
	studioPlayer.Attributes.Coins == 0 and studioPlayer.Attributes.DataReady,
	"Studio should load a separate fresh profile for the live player ID"
)
assert(studioSessions:AddCoins(studioPlayer, 999), "Award 999 Coins to the Studio profile")
studioSessions:Destroy()
assert(
	database.Rows.PlayerData_Studio.User_101.Data.Coins == 999,
	"Studio should save 999 Coins to its own store"
)
assert(
	database.Rows.PlayerData.User_101.Data.Coins == 26,
	"Studio must preserve the live store's 26-Coin balance"
)

sessionsA:Destroy()
sessionsB:Destroy()

assert(FormatCoins(0) == "0", "Format zero without a suffix")
assert(FormatCoins(999) == "999", "Format values under a thousand without a suffix")
assert(FormatCoins(1000) == "1K", "Format whole thousands without a decimal")
assert(FormatCoins(1200) == "1.2K", "Format fractional thousands with one decimal")
assert(FormatCoins(3_400_000) == "3.4M", "Format fractional millions with one decimal")
assert(FormatCoins(999_999) == "1M", "Promote rounded values to the next suffix")

print("DataProfile passed (real ProfileStore save/rejoin, locking, failures, loss, and Studio isolation)")
