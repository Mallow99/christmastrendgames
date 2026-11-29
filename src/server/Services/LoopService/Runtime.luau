--!strict

export type Save = { [string]: any }
export type Snapshot = { [string]: any }
export type ProfileData = {
	Version: number,
	Coins: number,
	Charges: { [string]: number },
	Receipts: { [string]: boolean },
	Loops: { [string]: any },
}

export type DataService = {
	GetProfile: (self: any, player: Player) -> unknown,
	GetData: (self: any, player: Player) -> ProfileData?,
	AddCoins: (self: any, player: Player, amount: number) -> (boolean, string?),
	TrySpendCoins: (self: any, player: Player, amount: number) -> (boolean, string?),
	Update: (self: any, player: Player, edit: (ProfileData) -> (boolean, string?)) -> (boolean, string?),
}

export type Session = {
	Player: Player,
	IsActive: (self: Session) -> boolean,
	GetSave: (self: Session) -> Save?,
	AwardCoins: (self: Session, amount: number) -> (boolean, string?),
	TrySpendCoins: (self: Session, amount: number) -> (boolean, string?),
	Update: (
		self: Session,
		edit: (draft: ProfileData, save: Save) -> (boolean, string?)
	) -> (boolean, string?),
	Publish: (self: Session) -> boolean,
}

export type Request = {
	Validate: (payload: unknown) -> (boolean, any),
	Handle: (session: Session, state: any, payload: any) -> (),
}

export type Definition = {
	Id: string,
	Start: ((systems: { [string]: any }) -> ())?,
	Stop: (() -> ())?,
	CreateState: (session: Session) -> any,
	DestroyState: ((session: Session, state: any) -> ())?,
	GetSnapshot: ((session: Session, state: any) -> Snapshot)?,
	Requests: { [string]: Request }?,
}

type Entry = {
	Profile: unknown,
	Session: Session,
	State: any,
	RequestTokens: number,
	LastRequestAt: number,
}

type SendSnapshot = (player: Player, snapshot: Snapshot?) -> ()
type Fields = {
	_definition: Definition,
	_data: DataService,
	_sendSnapshot: SendSnapshot,
	_clock: () -> number,
	_entries: { [Player]: Entry },
	_running: boolean,
}

local requestBurst = 12
local requestsPerSecond = 12

local Runtime = {}
Runtime.__index = Runtime

function Runtime.new(
	definition: Definition,
	data: DataService,
	sendSnapshot: SendSnapshot,
	clock: (() -> number)?
): Runtime
	assert(type(definition.Id) == "string" and #definition.Id > 0, "Loop needs a nonempty Id")
	assert(type(definition.CreateState) == "function", "Loop needs CreateState")
	local fields: Fields = {
		_definition = definition,
		_data = data,
		_sendSnapshot = sendSnapshot,
		_clock = clock or os.clock,
		_entries = {},
		_running = false,
	}
	return setmetatable(fields, Runtime)
end

function Runtime.Start(self: Runtime, systems: { [string]: any })
	assert(not self._running, "Loop is already running")
	self._running = true
	local start = self._definition.Start
	if start then
		start(systems)
	end
end

function Runtime.RemovePlayer(self: Runtime, player: Player)
	local entry = self._entries[player]
	if not entry then
		return
	end
	self._entries[player] = nil

	local destroyState = self._definition.DestroyState
	if destroyState and entry.State ~= nil then
		local ok, problem = pcall(function()
			destroyState(entry.Session, entry.State)
			return true
		end)
		if not ok then
			warn(`[{self._definition.Id}.DestroyState] {problem}`)
		end
	end
	if self._definition.GetSnapshot then
		self._sendSnapshot(player, nil)
	end
end

function Runtime.Stop(self: Runtime)
	if not self._running then
		return
	end
	self._running = false
	for player in self._entries do
		self:RemovePlayer(player)
	end
	local stop = self._definition.Stop
	if stop then
		stop()
	end
end

function Runtime.RefreshPlayer(self: Runtime, player: Player)
	if not self._running then
		return
	end

	local data = self._data
	local profile = data:GetProfile(player)
	local current = self._entries[player]
	if current and current.Profile == profile then
		return
	end
	self:RemovePlayer(player)
	if profile == nil then
		return
	end

	local definition = self._definition
	local playerSession: Session = table.freeze({
		Player = player,
		IsActive = function(session: Session): boolean
			local entry = self._entries[player]
			return self._running
				and entry ~= nil
				and entry.Session == session
				and data:GetProfile(player) == profile
		end,
		GetSave = function(session: Session): Save?
			local profileData = if session:IsActive() then data:GetData(player) else nil
			local save = if profileData then profileData.Loops[definition.Id] else nil
			return if type(save) == "table" then save else nil
		end,
		AwardCoins = function(session: Session, amount: number): (boolean, string?)
			if not session:IsActive() then
				return false, "DataUnavailable"
			end
			return data:AddCoins(player, amount)
		end,
		TrySpendCoins = function(session: Session, amount: number): (boolean, string?)
			if not session:IsActive() then
				return false, "DataUnavailable"
			end
			return data:TrySpendCoins(player, amount)
		end,
		Update = function(
			session: Session,
			edit: (ProfileData, Save) -> (boolean, string?)
		): (boolean, string?)
			if not session:IsActive() then
				return false, "DataUnavailable"
			end
			return data:Update(player, function(draft)
				local save = draft.Loops[definition.Id]
				if save == nil then
					save = {}
					draft.Loops[definition.Id] = save
				elseif type(save) ~= "table" then
					return false, "InvalidLoopSave"
				end
				return edit(draft, save)
			end)
		end,
		Publish = function(session: Session): boolean
			local entry = self._entries[player]
			local getSnapshot = definition.GetSnapshot
			if not entry or entry.State == nil or not getSnapshot or not session:IsActive() then
				return false
			end
			local snapshot = getSnapshot(session, entry.State)
			if not session:IsActive() then
				return false
			end
			self._sendSnapshot(player, snapshot)
			return true
		end,
	})

	local entry: Entry = {
		Profile = profile,
		Session = playerSession,
		State = nil,
		RequestTokens = requestBurst,
		LastRequestAt = self._clock(),
	}
	self._entries[player] = entry
	local ok, state = pcall(definition.CreateState, playerSession)
	if not ok or state == nil then
		warn(`[{definition.Id}.CreateState] {if ok then "Expected a state value" else tostring(state)}`)
		self:RemovePlayer(player)
		return
	end
	entry.State = state
	playerSession:Publish()
end

function Runtime.Receive(self: Runtime, player: Player, action: string?, payload: unknown)
	local entry = self._entries[player]
	if not entry or entry.State == nil or not entry.Session:IsActive() then
		return
	end

	local now = self._clock()
	entry.RequestTokens =
		math.min(requestBurst, entry.RequestTokens + (now - entry.LastRequestAt) * requestsPerSecond)
	entry.LastRequestAt = now
	if entry.RequestTokens < 1 then
		return
	end
	entry.RequestTokens -= 1

	if action == nil then
		entry.Session:Publish()
		return
	end
	local requests = self._definition.Requests
	local request = if requests then requests[action] else nil
	if request == nil then
		return
	end
	local valid, decoded = request.Validate(payload)
	if valid and entry.Session:IsActive() then
		request.Handle(entry.Session, entry.State, decoded)
	end
end

export type Runtime = typeof(setmetatable({} :: Fields, Runtime))

return Runtime
