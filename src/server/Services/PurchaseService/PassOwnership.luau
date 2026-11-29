--!strict

type CheckOwnership = (Player, number) -> boolean
type Spawn = (() -> ()) -> ()
type OnPurchased = (Player, number) -> ()

type Entry = {
	Owned: boolean?,
	Loading: boolean,
}

type PlayerPasses = { [number]: Entry }

local PassOwnership = {}
PassOwnership.__index = PassOwnership

-- onPurchased (analytics) runs once per player and pass when a purchase prompt closes as bought and the
-- platform confirms ownership the player didn't already have. Grants never depend on it.
function PassOwnership.new(
	passIdsByKey: { [string]: number },
	check: CheckOwnership,
	spawn: Spawn,
	onPurchased: OnPurchased?
): Cache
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
		_onPurchased = onPurchased,
		_players = {},
		_owned = {},
	}, PassOwnership)
end

function PassOwnership._refresh(
	self: Cache,
	player: Player,
	entries: PlayerPasses,
	passId: number,
	bought: boolean?
)
	local entry: Entry = { Loading = true }
	entries[passId] = entry
	self._spawn(function()
		local ok, owned = pcall(self._check, player, passId)
		-- A prompt refresh or a player removal can supersede a yielding lookup.
		if self._players[player] == entries and entries[passId] == entry then
			if ok then
				entry.Owned = owned
				local seen = self._owned[player]
				if owned == true and seen and not seen[passId] then
					seen[passId] = true
					local report = self._onPurchased
					if bought and report then
						pcall(report, player, passId)
					end
				end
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
	self._owned[player] = {}
	for passId in self._ids do
		self:_refresh(player, entries, passId)
	end
end

function PassOwnership.RemovePlayer(self: Cache, player: Player)
	self._players[player] = nil
	self._owned[player] = nil
end

function PassOwnership.Clear(self: Cache)
	table.clear(self._players)
	table.clear(self._owned)
end

-- bought is the prompt's own result; only a platform lookup decides ownership.
function PassOwnership.PromptFinished(self: Cache, player: Player, passId: number, bought: boolean?)
	local entries = self._players[player]
	if entries and self._ids[passId] then
		self:_refresh(player, entries, passId, bought == true)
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
	_onPurchased: OnPurchased?,
	_players: { [Player]: PlayerPasses },
	-- Passes seen owned this session, so a purchase is reported once and earlier ownership never is.
	_owned: { [Player]: { [number]: boolean } },
}

export type Cache = typeof(setmetatable({} :: Fields, PassOwnership))

return PassOwnership
