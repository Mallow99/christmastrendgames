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
				assert(self.Attributes.Coins ~= nil and self.Attributes.ExtraTipsCharges ~= nil)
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
assert(player.Attributes.DataReady and player.Attributes.Coins == 0)
local profile = assert(sessionsA:GetProfile(player))
assert(sessionsA:AddCoins(player, 40))
expectFailure("InvalidAmount", sessionsA:AddCoins(player, 0 / 0))
expectFailure("InvalidAmount", sessionsA:TrySpendCoins(player, 1.5))
expectFailure("BalanceOverflow", sessionsA:AddCoins(player, 2 ^ 53 - 1))
expectFailure("InsufficientCoins", sessionsA:TrySpendCoins(player, 41))
assert(sessionsA:TrySpendCoins(player, 40) and player.Attributes.Coins == 0)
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
assert(sessionsA:AddCoins(player, 40))
assert(sessionsA:Update(player, buyFixture))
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
assert(player.Attributes.Coins == 0 and profile.Data.Coins == 0)
assert(sessionsA:AddCoins(player, 25))
assert(sessionsA:Update(player, function(draft)
	draft.Charges.ExtraTips = 19
	draft.Receipts["test-purchase"] = true
	return true
end))
assert(profile.LastSavedData.Coins == 0 and player.Attributes.ExtraTipsCharges == 19)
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
assert(profile.LastSavedData.Coins == 0 and profile.LastSavedData.Receipts["test-purchase"] == nil)
database.FailedKeys.User_101 = nil
errorConnection:Disconnect()
profile:Save()
waitUntil(function()
	return profile.LastSavedData.Coins == 25
end)
assert(profile.LastSavedData.Receipts["test-purchase"] == true)
assert(profile.LastSavedData ~= profile.Data)
assert(sessionsA:AddCoins(player, 1))
assert(profile.LastSavedData.Coins == 25)
sessionsA:Unload(player)
assert(not player.Attributes.DataReady and not profile:IsActive())
expectFailure("DataUnavailable", sessionsA:AddCoins(player, 1))
waitUntil(function()
	return profile.LastSavedData.Coins == 26
end)

local rejoined = newPlayer(101)
sessionsB:Load(rejoined)
local rejoinedData = assert(sessionsB:GetData(rejoined))
assert(rejoined.Attributes.DataReady and rejoinedData.Coins == 26)
assert(rejoinedData.Charges.ExtraTips == 19 and rejoinedData.Receipts["test-purchase"])
assert(rejoinedData.Loops.TestLoop.HasFixture)
sessionsB:Unload(rejoined)

-- Another server requesting a locked key stops if it cannot acquire the session before cancellation.
local incumbent = newPlayer(102)
sessionsA:Load(incumbent)
assert(sessionsA:AddCoins(incumbent, 20))
local challenger = newPlayer(102)
sessionsB:Load(challenger)
assert(challenger.KickMessage and not challenger.Attributes.DataReady)
expectFailure("DataUnavailable", sessionsB:TrySpendCoins(challenger, 20))
assert(sessionsA:GetProfile(incumbent) and incumbent.Attributes.Coins == 20)
sessionsA:Unload(incumbent)

-- Take over a different key externally, then observe loss on the old server's next save.
local losingPlayer = newPlayer(103)
sessionsA:Load(losingPlayer)
local staleProfile = assert(sessionsA:GetProfile(losingPlayer))
assert(sessionsA:AddCoins(losingPlayer, 25))
staleProfile:Save()
waitUntil(function()
	return staleProfile.LastSavedData.Coins == 25
end)
local foreignStore = serverB.New("PlayerData", ProfileSchema.New())
local takeover = assert(foreignStore:StartSessionAsync("User_103", { Steal = true }))
assert(takeover.Data.Coins == 25)
staleProfile:Save()
waitUntil(function()
	return losingPlayer.KickMessage ~= nil
end)
assert(not losingPlayer.Attributes.DataReady and losingPlayer.Attributes.Coins == nil)
assert(sessionsA:GetProfile(losingPlayer) == nil and sessionsA:GetData(losingPlayer) == nil)
expectFailure("DataUnavailable", sessionsA:TrySpendCoins(losingPlayer, 25))
takeover:EndSession()

-- Store rejection, migration, and corruption all travel through the actual session adapter.
database.FailedKeys.User_104 = true
local failedPlayer = newPlayer(104)
sessionsA:Load(failedPlayer)
assert(failedPlayer.KickMessage and not failedPlayer.Attributes.DataReady)
assert(sessionsA:GetData(failedPlayer) == nil)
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
assert(not detachedWhileLoading.KickMessage and not detachedWhileLoading.Attributes.DataReady)
local retried = newPlayer(105)
sessionsB:Load(retried)
assert(retried.Attributes.DataReady)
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
local migratedData = assert(sessionsA:GetData(migrated))
assert(migratedData.Version == 1 and migratedData.Coins == 32)
assert(migratedData.Receipts and migratedData.Loops.TestLoop[2] == 2)
assert(migrated.Attributes.ExtraTipsCharges == 0)
sessionsA:Unload(migrated)

seed(107, { Version = 2, Coins = 8, NewField = "preserve" })
local future = newPlayer(107)
sessionsA:Load(future)
assert(future.KickMessage and not future.Attributes.DataReady)
assert(database.Rows.PlayerData.User_107.Data.NewField == "preserve")
assert(database.Rows.PlayerData.User_107.Data.Version == 2)

local badData = ProfileSchema.New()
badData.Charges.ExtraTips = -1
seed(108, badData)
local corrupt = newPlayer(108)
sessionsA:Load(corrupt)
assert(corrupt.KickMessage and not corrupt.Attributes.DataReady)
assert(database.Rows.PlayerData.User_108.Data.Charges.ExtraTips == -1)

database.Rows.PlayerData.User_109 = "corrupt envelope"
local badEnvelope = newPlayer(109)
sessionsA:Load(badEnvelope)
assert(badEnvelope.KickMessage and not badEnvelope.Attributes.DataReady)
local badEnvelopeRejoin = newPlayer(109)
sessionsB:Load(badEnvelopeRejoin)
assert(badEnvelopeRejoin.KickMessage and not badEnvelopeRejoin.Attributes.DataReady)

local studio = TestStore.newServer(database, "Studio", true)
waitUntil(function()
	return studio.DataStoreState == "Access"
end)
local studioSessions = newSessions(studio, true)
local studioPlayer = newPlayer(101)
studioSessions:Load(studioPlayer)
assert(studioPlayer.Attributes.Coins == 0 and studioPlayer.Attributes.DataReady)
assert(studioSessions:AddCoins(studioPlayer, 999))
studioSessions:Destroy()
assert(database.Rows.PlayerData_Studio.User_101.Data.Coins == 999)
assert(database.Rows.PlayerData.User_101.Data.Coins == 26)

sessionsA:Destroy()
sessionsB:Destroy()

assert(FormatCoins(0) == "0")
assert(FormatCoins(999) == "999")
assert(FormatCoins(1000) == "1K")
assert(FormatCoins(1200) == "1.2K")
assert(FormatCoins(3_400_000) == "3.4M")
assert(FormatCoins(999_999) == "1M")

print("DataProfile passed (real ProfileStore save/rejoin, locking, failures, loss, and Studio isolation)")
