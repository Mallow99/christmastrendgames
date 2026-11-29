--!strict

local Charges = require("../src/server/Services/PurchaseService/Charges")
local PassOwnership = require("../src/server/Services/PurchaseService/PassOwnership")
local ReceiptProcessor = require("../src/server/Services/PurchaseService/ReceiptProcessor")

local passId = 101
local productId = 202
local offerKey = "TestPass"
local chargeKey = "TestCharge"
local grantSize = 20
local receipt = { ProductId = productId, PurchaseId = "purchase-1" }
local laterReceipt = { ProductId = productId, PurchaseId = "purchase-2" }

type ProfileData = {
	Charges: { [string]: number },
	Receipts: { [string]: boolean },
}

local function snapshot(data: ProfileData): ProfileData
	return {
		Charges = table.clone(data.Charges),
		Receipts = table.clone(data.Receipts),
	}
end

type TestProfile = {
	Data: ProfileData,
	LastSavedData: { [string]: any },
	Active: boolean,
	SaveRequests: number,
	ThrowOnSave: boolean,
	IsActive: (self: TestProfile) -> boolean,
	Save: (self: TestProfile) -> (),
	Commit: (self: TestProfile) -> ProfileData,
}

local function makeProfile(saved: ProfileData?): TestProfile
	local lastSavedData: { [string]: any } = if saved then snapshot(saved) :: { [string]: any } else {}
	return {
		Data = if saved then snapshot(saved) else { Charges = {}, Receipts = {} },
		LastSavedData = lastSavedData,
		Active = true,
		SaveRequests = 0,
		ThrowOnSave = false,
		IsActive = function(self: TestProfile)
			return self.Active
		end,
		Save = function(self: TestProfile)
			self.SaveRequests += 1
			if self.ThrowOnSave then
				error("Simulated failure while requesting a save")
			end
		end,
		Commit = function(self: TestProfile)
			local data = snapshot(self.Data)
			self.LastSavedData = data :: { [string]: any }
			return data
		end,
	}
end

local function makeProcessor()
	local time = 0
	local processor = ReceiptProcessor.new(
		{
			[productId] = { Key = chargeKey, Amount = grantSize },
			[0] = { Key = chargeKey, Amount = grantSize },
		},
		4,
		1,
		function()
			return time
		end,
		function(seconds)
			coroutine.yield(seconds)
		end
	)
	return processor, function(seconds: number)
		time += seconds
	end
end

local function begin(handle: () -> (boolean, boolean, boolean))
	local run = { Saved = nil :: boolean?, Changed = nil :: boolean?, Confirmed = nil :: boolean? }
	local thread = coroutine.create(function()
		run.Saved, run.Changed, run.Confirmed = handle()
	end)
	function run:Step()
		local ok, result = coroutine.resume(thread)
		assert(ok, tostring(result))
	end
	run:Step()
	return run
end

-- Duplicates wait on the same request. An old successful save and the unsaved marker are insufficient.
do
	local profile = makeProfile()
	local processor = makeProcessor()
	local function handle()
		return processor:Process(receipt, function()
			return profile, true
		end)
	end
	local first = begin(handle)
	local duplicate = begin(handle)
	assert(first.Saved == nil and duplicate.Saved == nil, "Receipts must wait for persistence")
	assert(profile.SaveRequests == 1, "Concurrent duplicates should share a save request")
	assert(profile.Data.Receipts[receipt.PurchaseId] == true, "The pending grant needs a receipt marker")
	assert(Charges.Get(profile.Data, chargeKey) == grantSize, "Concurrent retries must only add one grant")

	profile.LastSavedData = { Receipts = { unrelated = true } }
	first:Step()
	duplicate:Step()
	assert(
		first.Saved == nil and duplicate.Saved == nil,
		"An unrelated save cannot acknowledge these receipts"
	)

	profile:Commit()
	duplicate:Step()
	first:Step()
	assert(
		first.Saved == true and first.Changed == true,
		"The original callback acknowledges its durable grant"
	)
	assert(
		duplicate.Saved == true and duplicate.Changed == false,
		"The duplicate can acknowledge the same grant"
	)
	assert(first.Confirmed == true and duplicate.Confirmed == false, "Only the original reports the purchase")

	local replayed, changed, confirmed = handle()
	assert(
		replayed and not changed and profile.SaveRequests == 1,
		"A durable replay should skip another save"
	)
	assert(confirmed == false, "A replay is never reported")
end

-- Distinct simultaneous purchases each add charges and await their own marker.
do
	local profile = makeProfile()
	local processor = makeProcessor()
	local function lookup()
		return profile, true
	end
	local first = begin(function()
		return processor:Process(receipt, lookup)
	end)
	local second = begin(function()
		return processor:Process(laterReceipt, lookup)
	end)
	assert(first.Saved == nil and second.Saved == nil, "Both grants start without a durable result")
	assert(Charges.Get(profile.Data, chargeKey) == grantSize * 2, "Distinct purchases stack")

	profile.LastSavedData = { Receipts = { [laterReceipt.PurchaseId] = true } }
	first:Step()
	second:Step()
	assert(first.Saved == nil and second.Saved == true, "Each callback must see its own receipt marker")
	profile:Commit()
	first:Step()
	assert(first.Saved == true, "Both receipts can be acknowledged after they save")
end

-- A timed-out write leaves the grant in memory so a subsequent callback can request another save.
do
	local profile = makeProfile()
	local processor, advance = makeProcessor()
	local function handle()
		return processor:Process(receipt, function()
			return profile, true
		end)
	end
	local failed = begin(handle)
	advance(4)
	failed:Step()
	assert(failed.Saved == false and failed.Changed == true, "A save timeout must leave the receipt pending")
	assert(failed.Confirmed == false, "An unsaved grant is not reported yet")
	assert(Charges.Get(profile.Data, chargeKey) == grantSize, "The pending receipt stages the grant")

	profile.ThrowOnSave = true
	local saved, changed, confirmedEarly = handle()
	assert(not saved and not changed, "A thrown save request must leave the receipt pending")
	assert(confirmedEarly == false, "Still not reported while unsaved")
	assert(profile.SaveRequests == 2, "The retry should attempt a new save")

	profile.ThrowOnSave = false
	local recovered = begin(handle)
	profile:Commit()
	recovered:Step()
	assert(
		recovered.Saved == true and recovered.Changed == false,
		"Retry should save the previously staged grant"
	)
	assert(recovered.Confirmed == true, "A grant whose save lands on a retry is reported then, once")
	local _, _, again = handle()
	assert(again == false, "and never again")
	assert(Charges.Get(profile.Data, chargeKey) == grantSize, "A failed save must not duplicate charges")
end

-- A leaving profile may finish its save before the player rejoins. Replay after consuming a charge stays idempotent.
do
	local profile = makeProfile()
	local processor = makeProcessor()
	local waiting = begin(function()
		return processor:Process(receipt, function()
			return profile, true
		end)
	end)
	profile.Active = false
	waiting:Step()
	assert(waiting.Saved == false, "An inactive unsaved session cannot acknowledge")

	local rejoined = makeProfile(profile:Commit())
	assert(Charges.Consume(rejoined.Data, chargeKey), "An available charge can be used on a validated payout")
	local saved, changed, confirmed = processor:Process(receipt, function()
		return rejoined, true
	end)
	assert(saved and not changed and rejoined.SaveRequests == 0, "Rejoin acknowledges the persisted receipt")
	assert(confirmed == true, "The grant this server staged is reported once its save is confirmed")
	local _, _, replay = processor:Process(receipt, function()
		return rejoined, true
	end)
	assert(replay == false, "and a later replay is not")
	assert(Charges.Get(rejoined.Data, chargeKey) == grantSize - 1, "A replay must not restore spent charges")
	assert(not Charges.Consume(rejoined.Data, "Missing"), "An empty charge bucket cannot be spent")

	local draft = snapshot(rejoined.Data)
	draft.Charges[chargeKey] = 1
	assert(Charges.Consume(draft, chargeKey), "The final charge can be spent")
	assert(not Charges.Consume(draft, chargeKey), "A repeat attempt cannot go below zero")
	assert(
		Charges.Get(rejoined.Data, chargeKey) == grantSize - 1,
		"A draft edit is independent of live profile data"
	)
end

-- If the player leaves before loading, pending retries must wait for a subsequent session.
do
	local profile = makeProfile()
	local processor, advance = makeProcessor()
	local current: ReceiptProcessor.Profile? = nil
	local present = true
	local function handle()
		return processor:Process(receipt, function()
			return current, present
		end)
	end
	local cancelled = begin(handle)
	present = false
	cancelled:Step()
	assert(cancelled.Saved == false and cancelled.Changed == false, "Leave during load cancels processing")
	assert(profile.SaveRequests == 0, "A missing profile must not be changed")

	present = true
	local timedOut = begin(handle)
	advance(4)
	timedOut:Step()
	assert(timedOut.Saved == false and timedOut.Changed == false, "A stuck load must leave receipts pending")

	local retry = begin(handle)
	current = profile
	retry:Step()
	assert(
		retry.Saved == nil and profile.SaveRequests == 1,
		"A receipt arriving on join waits for the active profile"
	)
	profile:Commit()
	retry:Step()
	assert(
		retry.Saved == true and Charges.Get(profile.Data, chargeKey) == grantSize,
		"A loaded retry grants once"
	)
end

do
	local processor = makeProcessor()
	for _, product in { 0, 999, math.huge } do
		local saved, changed = processor:Process({ ProductId = product, PurchaseId = "unknown" }, function()
			error("A placeholder or unknown product cannot use a profile")
		end)
		assert(not saved and not changed, "An unmapped product cannot acknowledge or grant")
	end
	local saved, changed = processor:Process({ ProductId = productId, PurchaseId = "" }, function()
		error("An empty receipt ID cannot use a profile")
	end)
	assert(not saved and not changed, "An empty receipt ID cannot acknowledge or grant")
end

-- Use the actual server cache with controlled async lookups to verify prompt races and leave cleanup.
do
	local player = {} :: any
	local platformOwns = false
	local platformFails = false
	local requests = 0
	local pending: { () -> () } = {}
	local cache = PassOwnership.new({ [offerKey] = passId, Placeholder = 0 }, function(subject, id)
		assert(subject == player and id == passId, "Only the configured pass should be queried")
		requests += 1
		if platformFails then
			error("Simulated ownership API error")
		end
		return platformOwns
	end, function(callback)
		table.insert(pending, callback)
	end)
	local function check(expectedOwned: boolean, expectedKnown: boolean, key: string?)
		local owned, known = cache:OwnsPass(player, key or offerKey)
		assert(owned == expectedOwned and known == expectedKnown, "Unexpected pass ownership state")
	end
	local function finish(index: number)
		local callback = table.remove(pending, index)
		assert(callback, "Expected a queued ownership check")
		callback()
	end

	cache:AddPlayer(player)
	check(false, false)
	check(false, true, "Placeholder")
	check(false, true, "Missing")
	cache:PromptFinished(player, 0)
	cache:PromptFinished(player, 999)
	assert(#pending == 1, "Zero and unknown passes must not reach the platform")
	finish(1)
	check(false, true)
	check(false, true)
	assert(requests == 1, "A confirmed negative should be cached")

	cache:PromptFinished(player, passId)
	check(false, false)
	finish(1)
	check(false, true) -- Cancelled pass prompt: the platform still reports no ownership.
	assert(requests == 2, "Prompt close should recheck platform ownership even on cancel")

	cache:PromptFinished(player, passId)
	platformOwns = true
	finish(1)
	check(true, true)
	check(true, true)
	assert(requests == 3, "A confirmed positive should be cached")

	cache:PromptFinished(player, passId)
	cache:PromptFinished(player, passId)
	finish(2)
	platformOwns = false
	finish(1)
	check(true, true) -- An older negative cannot overwrite a newer positive.

	cache:PromptFinished(player, passId)
	platformFails = true
	finish(1)
	check(false, false)
	platformFails = false
	finish(1)
	check(false, true) -- Failure is unknown and can be retried.

	cache:PromptFinished(player, passId)
	cache:RemovePlayer(player)
	cache:AddPlayer(player)
	finish(2)
	platformOwns = true
	finish(1)
	check(false, true) -- The old session's pending positive cannot leak into the new session.
	cache:Clear()
	check(false, false)
	assert(#pending == 0, "The cleared cache should not launch a lookup for an absent player")
end

-- Purchase reporting (analytics): only a prompt that closes as bought and that the platform confirms as new
-- ownership is reported, once per player and pass; earlier ownership never is; a failing reporter is ignored.
do
	local alice, bob = {} :: any, {} :: any
	local owns: { [any]: boolean } = { [alice] = true, [bob] = false }
	local pending: { () -> () } = {}
	local reported: { any } = {}
	local reporterFails = false
	local cache = PassOwnership.new({ [offerKey] = passId }, function(subject, _id)
		return owns[subject]
	end, function(callback)
		table.insert(pending, callback)
	end, function(subject, id)
		assert(id == passId, "Reports carry the pass ID")
		table.insert(reported, subject)
		if reporterFails then
			error("Simulated analytics failure")
		end
	end)
	local function drain()
		while #pending > 0 do
			table.remove(pending, 1)()
		end
	end

	cache:AddPlayer(alice) -- owned before joining
	drain()
	cache:PromptFinished(alice, passId, true)
	drain()
	assert(#reported == 0, "Ownership from before this session is never reported")

	cache:AddPlayer(bob)
	drain()
	cache:PromptFinished(bob, passId, false)
	drain()
	cache:PromptFinished(bob, passId, true) -- claims a purchase the platform doesn't confirm
	drain()
	assert(#reported == 0, "Cancelled or unconfirmed prompts are not reported")
	owns[bob] = true
	reporterFails = true
	cache:PromptFinished(bob, passId, true)
	drain()
	assert(#reported == 1 and reported[1] == bob, "A verified purchase is reported")
	assert(cache:OwnsPass(bob, offerKey), "A failing reporter doesn't stop the cache recording ownership")
	reporterFails = false
	cache:PromptFinished(bob, passId, true)
	drain()
	assert(#reported == 1, "A pass is reported once per session")

	-- Ownership found by an ordinary lookup (not a prompt) is not a purchase
	local carol = {} :: any
	owns[carol] = false
	cache:AddPlayer(carol)
	drain()
	owns[carol] = true
	cache:RemovePlayer(carol)
	cache:AddPlayer(carol)
	drain()
	cache:PromptFinished(carol, passId, true)
	drain()
	assert(#reported == 1, "A pass already owned at join is not reported, even after a prompt")
end

print("Commerce checks passed")
