--!strict

local task = require("@lune/task")
local TestStore = require("./support/DataProfileStoreAdapter")
local ProfileStoreAdapter = require("../src/server/Data/ProfileStoreAdapter")
local ProfileSessions = require("../src/server/Data/ProfileSessions")
local ReceiptProcessor = require("../src/server/Services/PurchaseService/ReceiptProcessor")
local Runtime = require("../src/server/Services/LoopService/Runtime")
local Example = require("../src/server/Loops/Example")

local database = TestStore.newDatabase()
local player: any = {
	UserId = 77,
	SetAttribute = function() end,
	Kick = function(_, reason)
		error(reason)
	end,
}
local function mount(jobId: string)
	local store = TestStore.newServer(database, jobId)
	local sessions = ProfileSessions.new({
		Backend = ProfileStoreAdapter.new(store, false),
		ChargeKeys = { "TestCharge" },
		IsPresent = function()
			return true
		end,
		Issue = function(message)
			error(message)
		end,
		LoadTimeoutSeconds = 1,
	})
	sessions:Load(player)
	return sessions
end

local first = mount("original")
local runtime = Runtime.new(Example, first :: any, function() end)
runtime:Start({})
runtime:RefreshPlayer(player)
runtime:Receive(player, "Claim", nil)
runtime:Receive(player, "Claim", nil)
local profile = assert(first:GetProfile(player), "first server must own the profile")
assert(profile.Data.Coins == 1, "the selected example must pay exactly once in its session")

local processor =
	ReceiptProcessor.new({ [7] = { Key = "TestCharge", Amount = 20 } }, 1, 0.005, os.clock, task.wait)
local receipt = { ProductId = 7, PurchaseId = "test:durable" }
local saved, granted = processor:Process(receipt, function()
	return first:GetProfile(player) :: any, true
end)
assert(saved and granted, "the product grant must reach the durable ProfileStore snapshot")
assert(profile.LastSavedData.Coins == 1, "the same write preserves the loop payout")
runtime:Stop()
first:Destroy()

local second = mount("rejoin")
local restored = assert(second:GetProfile(player), "another server must acquire the released lock")
local savedAgain, addedAgain = processor:Process(receipt, function()
	return second:GetProfile(player) :: any, true
end)
assert(savedAgain and not addedAgain, "receipt replay after rejoin must acknowledge the original save")
assert(restored.Data.Charges.TestCharge == 20 and restored.Data.Coins == 1, "rejoin must retain both grants")
second:Destroy()
print("Selected loop, ProfileStore save/rejoin and durable receipt replay passed together")
