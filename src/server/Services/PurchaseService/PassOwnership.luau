--!strict

type CheckOwnership = (Player, number) -> boolean
type Spawn = (() -> ()) -> ()

type Entry = {
	Owned: boolean?,
	Loading: boolean,
}

type PlayerPasses = { [number]: Entry }

local PassOwnership = {}
PassOwnership.__index = PassOwnership

function PassOwnership.new(passIdsByKey: { [string]: number }, check: CheckOwnership, spawn: Spawn): Cache
	local keys: { [string]: number } = {}
	local ids: { [number]: boolean } = {}
	for key, passId in passIdsByKey do
		if passId > 0 and passId % 1 == 0 then
			keys[key] = passId
			ids[passId] = true
		end
	end
	return setmetatable({
		_keys = keys,
		_ids = ids,
		_check = check,
		_spawn = spawn,
		_players = {},
	}, PassOwnership)
end

function PassOwnership._refresh(self: Cache, player: Player, entries: PlayerPasses, passId: number)
	local entry: Entry = { Loading = true }
	entries[passId] = entry
	self._spawn(function()
		local ok, owned = pcall(self._check, player, passId)
		-- A prompt refresh or a player removal can supersede a yielding lookup.
		if self._players[player] == entries and entries[passId] == entry then
			if ok then
				entry.Owned = owned
			end
			entry.Loading = false
		end
	end)
end

function PassOwnership.AddPlayer(self: Cache, player: Player)
	if self._players[player] then
		return
	end
	local entries: PlayerPasses = {}
	self._players[player] = entries
	for passId in self._ids do
		self:_refresh(player, entries, passId)
	end
end

function PassOwnership.RemovePlayer(self: Cache, player: Player)
	self._players[player] = nil
end

function PassOwnership.Clear(self: Cache)
	table.clear(self._players)
end

function PassOwnership.PromptFinished(self: Cache, player: Player, passId: number)
	local entries = self._players[player]
	if entries and self._ids[passId] then
		self:_refresh(player, entries, passId)
	end
end

-- The second result tells the caller whether a platform lookup has resolved.
function PassOwnership.OwnsPass(self: Cache, player: Player, offerKey: string): (boolean, boolean)
	local passId = self._keys[offerKey]
	if not passId then
		return false, true
	end
	local entries = self._players[player]
	if not entries then
		return false, false
	end

	local entry = entries[passId]
	if entry and entry.Owned ~= nil then
		return entry.Owned, true
	end
	if not entry or not entry.Loading then
		self:_refresh(player, entries, passId)
	end
	return false, false
end

type Fields = {
	_keys: { [string]: number },
	_ids: { [number]: boolean },
	_check: CheckOwnership,
	_spawn: Spawn,
	_players: { [Player]: PlayerPasses },
}

export type Cache = typeof(setmetatable({} :: Fields, PassOwnership))

return PassOwnership
