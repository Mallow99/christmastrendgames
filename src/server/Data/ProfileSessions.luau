--!strict

local ProfileSchema = require("./ProfileSchema")
local ProfileStoreAdapter = require("./ProfileStoreAdapter")

type Profile = ProfileStoreAdapter.Profile
type Entry = {
	profile: Profile?,
	ended: ProfileStoreAdapter.Connection?,
	editing: boolean,
}

type Dependencies = {
	Backend: ProfileStoreAdapter.Backend,
	ChargeKeys: { string },
	IsPresent: (player: Player) -> boolean,
	Issue: (message: string, player: Player?) -> (),
	LoadTimeoutSeconds: number,
}

export type Edit = (draft: ProfileSchema.Data) -> (boolean, string?)

local ProfileSessions = {}
ProfileSessions.__index = ProfileSessions

function ProfileSessions.new(dependencies: Dependencies)
	return setmetatable({
		_dependencies = dependencies,
		_entries = {} :: { [Player]: Entry },
		_closed = false,
	}, ProfileSessions)
end

export type Sessions = typeof(ProfileSessions.new(... :: Dependencies))

local function clearAttributes(player: Player, chargeKeys: { string })
	player:SetAttribute("DataReady", false)
	player:SetAttribute("Coins", nil)
	for _, key in chargeKeys do
		player:SetAttribute(key .. "Charges", nil)
	end
end

function ProfileSessions.GetProfile(self: Sessions, player: Player): Profile?
	local entry = self._entries[player]
	local profile = entry and entry.profile
	if profile and not self._closed and self._dependencies.IsPresent(player) and profile:IsActive() then
		return profile
	end
	return nil
end

function ProfileSessions.GetData(self: Sessions, player: Player): ProfileSchema.Data?
	local profile = self:GetProfile(player)
	return if profile then profile.Data else nil
end

function ProfileSessions.Publish(self: Sessions, player: Player)
	local profile = self:GetProfile(player)
	local chargeKeys = self._dependencies.ChargeKeys
	if profile then
		local data = profile.Data
		player:SetAttribute("Coins", data.Coins)
		for _, key in chargeKeys do
			player:SetAttribute(key .. "Charges", data.Charges[key] or 0)
		end
		if self:GetProfile(player) == profile then
			player:SetAttribute("DataReady", true)
			return
		end
	end
	clearAttributes(player, chargeKeys)
end

function ProfileSessions.Unload(self: Sessions, player: Player)
	local entry = self._entries[player]
	if not entry then
		return
	end
	self._entries[player] = nil
	if entry.ended then
		entry.ended:Disconnect()
	end
	clearAttributes(player, self._dependencies.ChargeKeys)
	if entry.profile and entry.profile:IsActive() then
		entry.profile:EndSession()
	end
end

function ProfileSessions.Load(self: Sessions, player: Player)
	local dependencies = self._dependencies
	if self._closed or self._entries[player] or not dependencies.IsPresent(player) then
		return
	end

	local entry: Entry = { editing = false }
	self._entries[player] = entry
	clearAttributes(player, dependencies.ChargeKeys)
	local deadline = os.clock() + dependencies.LoadTimeoutSeconds
	local function stillPresent()
		return self._entries[player] == entry and not self._closed and dependencies.IsPresent(player)
	end

	local ok, result = pcall(dependencies.Backend.StartSession, `User_{player.UserId}`, function()
		return not stillPresent() or os.clock() >= deadline
	end)
	local profile = if ok then result else nil
	if not stillPresent() then
		if profile and profile:IsActive() then
			profile:EndSession()
		end
		return
	end

	local data, failure
	if profile and profile:IsActive() then
		data, failure = ProfileSchema.Load(profile.Data)
	else
		failure = if ok then "DataUnavailable" else tostring(result)
	end
	if not data or not profile then
		entry.profile = profile
		self:Unload(player)
		dependencies.Issue(`Profile load failed for user {player.UserId}: {tostring(failure)}`, player)
		player:Kick("Your save could not be loaded. Please rejoin.")
		return
	end

	profile.Data = data
	profile:AddUserId(player.UserId)
	entry.profile = profile
	entry.ended = profile.OnSessionEnd:Connect(function()
		if self._entries[player] == entry then
			self:Unload(player)
			if not self._closed and dependencies.IsPresent(player) then
				dependencies.Issue(`Profile session ended for user {player.UserId}`, player)
				player:Kick("Your save session ended. Please rejoin.")
			end
		end
	end)
	self:Publish(player)
end

function ProfileSessions.Destroy(self: Sessions)
	self._closed = true
	for player in self._entries do
		self:Unload(player)
	end
	self._dependencies.Backend.Destroy()
end

local function adjustCoins(
	self: Sessions,
	player: Player,
	amount: number,
	spending: boolean
): (boolean, string?)
	if not ProfileSchema.IsCount(amount) or amount == 0 then
		return false, "InvalidAmount"
	end

	local profile = self:GetProfile(player)
	local entry = self._entries[player]
	if not profile or not entry then
		return false, "DataUnavailable"
	end
	if entry.editing then
		return false, "EditInProgress"
	end
	local balance = profile.Data.Coins
	if not ProfileSchema.IsCount(balance) then
		return false, "InvalidData"
	end
	if spending and amount > balance then
		return false, "InsufficientCoins"
	end
	local remaining = if spending then balance - amount else balance + amount
	if not ProfileSchema.IsCount(remaining) then
		return false, "BalanceOverflow"
	end

	profile.Data.Coins = remaining
	self:Publish(player)
	return true, nil
end

function ProfileSessions.AddCoins(self: Sessions, player: Player, amount: number): (boolean, string?)
	return adjustCoins(self, player, amount, false)
end

function ProfileSessions.TrySpendCoins(self: Sessions, player: Player, amount: number): (boolean, string?)
	return adjustCoins(self, player, amount, true)
end

-- The callback is synchronous and may mutate only its draft. Reacquire data after a commit.
function ProfileSessions.Update(self: Sessions, player: Player, edit: Edit): (boolean, string?)
	local profile = self:GetProfile(player)
	local entry = self._entries[player]
	if not profile or not entry then
		return false, "DataUnavailable"
	end
	if entry.editing then
		return false, "EditInProgress"
	end

	local draft = ProfileSchema.Copy(profile.Data)
	if not draft then
		return false, "InvalidData"
	end

	entry.editing = true
	local thread = coroutine.create(edit)
	local ok, accepted, reason = coroutine.resume(thread, draft)
	local yielded = coroutine.status(thread) ~= "dead"
	if yielded then
		coroutine.close(thread)
	end
	entry.editing = false
	if not ok or yielded then
		self._dependencies.Issue(
			`Profile edit failed: {if yielded then "callback yielded" else tostring(accepted)}`,
			nil
		)
		return false, "EditFailed"
	end
	if accepted ~= true then
		return false, reason
	end

	local committed = ProfileSchema.Copy(draft)
	if not committed then
		return false, "InvalidData"
	end
	if self:GetProfile(player) ~= profile then
		return false, "DataUnavailable"
	end
	profile.Data = committed
	self:Publish(player)
	return true, nil
end

return table.freeze(ProfileSessions)
