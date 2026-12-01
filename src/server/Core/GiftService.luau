--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local DataService = require("./DataService")
local PassEntitlement = require("./PassEntitlement")

type Message = { kind: "Gift" | "GiftAck", id: string, fromUserId: number, pass: string }
type InboxItem = { message: Message, processed: { () -> () }, retryAt: number, announce: boolean }
type Worker = "inbox" | "outbox"
type State = {
	inbox: { [string]: InboxItem },
	retryAt: { [string]: number },
	working: { [Worker]: boolean },
}

local GiftService = {}
local states: { [Player]: State } = {}
local sending: { [Player]: boolean } = {}
local policies: { [Player]: { allowed: boolean, expires: number } } = {}
local isStudio = RunService:IsStudio()

function GiftService.CanSend(player: Player): boolean
	if player.Parent ~= Players then
		return false
	end
	if isStudio then
		return true
	end
	local now = os.clock()
	local cached = policies[player]
	if cached and cached.expires > now then
		return cached.allowed
	end
	local ok, policy = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	if ok and player.Parent == Players then
		local allowed = policy.IsPaidItemTradingAllowed == true
		policies[player] = { allowed = allowed, expires = now + 300 }
		return allowed
	end
	return false
end

local function validUserId(userId: any): boolean
	return type(userId) == "number"
		and userId % 1 == 0
		and math.abs(userId) < 2 ^ 53
		and (userId > 0 or (isStudio and userId < 0))
end

local function notify(player: Player, message: string)
	if player.Parent == Players then
		Remotes.Get().ShopAction:FireClient(player, { kind = "Message", text = message })
	end
end

local function handle(player: Player, item: InboxItem): boolean
	local message = item.message
	local data = DataService.Get(player)
	if not data or not DataService.IsWritable(player) then
		return false
	end
	local id, key = message.id, message.pass
	if message.kind == "GiftAck" then
		local pending = data.GiftOutbox[id]
		if pending and (pending.userId ~= message.fromUserId or pending.pass ~= key) then
			return true
		end
		if pending then
			local removed = DataService.Edit(player, function(draft)
				draft.GiftOutbox[id] = nil
				return true
			end)
			if not removed then
				return false
			end
		end
		return DataService.SaveUntil(player, function(snapshot)
			return snapshot.GiftOutbox[id] == nil
		end)
	end

	if not data.ReceivedGifts[id] then
		local edited = DataService.Edit(player, function(draft)
			local pass = Config.Gamepasses[key]
			if PassEntitlement.Has(draft, key, pass) then
				-- An already-owned gift remains available as a transferable credit.
				draft.GiftCredits[key] = (draft.GiftCredits[key] or 0) + 1
			else
				PassEntitlement.Grant(draft, key, pass)
			end
			draft.ReceivedGifts[id] = true
			return true
		end)
		if not edited then
			return false
		end
		item.announce = true
	end
	local saved = DataService.SaveUntil(player, function(snapshot)
		return snapshot.ReceivedGifts[id] == true
	end)
	if not saved then
		return false
	end
	if item.announce then
		item.announce = false
		notify(player, "A train gift arrived. Check your classes, upgrades or gift credits.")
	end
	-- Keep the sender's outbox entry until the destination's grant is durable.
	return DataService.Message(message.fromUserId, {
		kind = "GiftAck",
		id = id,
		fromUserId = player.UserId,
		pass = key,
	})
end

local function deliverInbox(player: Player, state: State)
	if states[player] ~= state or not DataService.IsWritable(player) then
		return
	end
	local now = os.clock()
	for key, item in state.inbox do
		if item.retryAt <= now then
			item.retryAt = now + 24
			if handle(player, item) then
				for _, processed in item.processed do
					processed()
				end
				state.inbox[key] = nil
				if item.message.kind == "GiftAck" then
					state.retryAt[item.message.id] = nil
				end
			end
			return
		end
	end
end

local function deliverOutbox(player: Player, state: State)
	if states[player] ~= state then
		return
	end
	local data = DataService.Get(player)
	if not data or not DataService.IsWritable(player) then
		return
	end
	local now = os.time()
	for id, gift in data.GiftOutbox do
		local retryAt = state.retryAt[id] or ((gift.lastSentAt or 0) + 120)
		if retryAt <= now then
			state.retryAt[id] = now + 20
			if
				DataService.SaveUntil(player, function(snapshot)
					return snapshot.GiftOutbox[id] ~= nil
				end)
				and DataService.Message(gift.userId, {
					kind = "Gift",
					id = id,
					fromUserId = player.UserId,
					pass = gift.pass,
				})
			then
				local current = DataService.Get(player)
				if current and current.GiftOutbox[id] then
					state.retryAt[id] = now + 120
					DataService.EditEarned(player, function(draft)
						draft.GiftOutbox[id].lastSentAt = now
						return true
					end)
				else
					state.retryAt[id] = nil
				end
			end
			break
		end
	end
end

local function startWork(player: Player, state: State, worker: Worker, deliver: (Player, State) -> ())
	if state.working[worker] then
		return
	end
	state.working[worker] = true
	task.spawn(function()
		local ok, reason = pcall(function()
			deliver(player, state)
			return nil
		end)
		state.working[worker] = false
		if not ok then
			warn("[North Pole Express] Gift delivery deferred: " .. tostring(reason))
		end
	end)
end

local function schedule(player: Player, state: State)
	if next(state.inbox) then
		startWork(player, state, "inbox", deliverInbox)
	end
	local data = DataService.Get(player)
	if data and next(data.GiftOutbox) then
		startWork(player, state, "outbox", deliverOutbox)
	end
end

function GiftService.Send(player: Player, passId: string, entered: any): (boolean, string?)
	if sending[player] or not DataService.IsWritable(player) or not Config.Gamepasses[passId] then
		return false, "Gift sending is unavailable right now."
	end
	if type(entered) ~= "string" or #entered > 24 then
		return false, "Enter a Roblox username."
	end
	local username = string.match(entered, "^%s*([%w_]+)%s*$")
	if not username or #username > 20 then
		return false, "Enter a Roblox username."
	end
	local current = DataService.Get(player)
	if not current or (current.GiftCredits[passId] or 0) < 1 then
		return false, "Buy a matching gift credit first."
	end

	sending[player] = true
	if not GiftService.CanSend(player) then
		sending[player] = nil
		return false, "Roblox gifting is unavailable for this account right now."
	end
	local inServer = Players:FindFirstChild(username)
	local userId: number? = nil
	if inServer and inServer:IsA("Player") then
		userId = inServer.UserId
	else
		local ok, found = pcall(Players.GetUserIdFromNameAsync, Players, username)
		if ok then
			userId = found
		end
	end
	sending[player] = nil
	if not userId or not validUserId(userId) or userId == player.UserId then
		return false, "Enter the username of another Roblox player."
	end
	local targetId = userId
	local id = HttpService:GenerateGUID(false)
	local accepted, reason = DataService.Edit(player, function(data)
		local available = data.GiftCredits[passId] or 0
		if available < 1 then
			return false, "You have no matching gift credit."
		end
		local pendingCount = 0
		for _ in data.GiftOutbox do
			pendingCount += 1
		end
		if pendingCount >= 10 then
			return false, "You have 10 gifts awaiting delivery. Try again later."
		end
		data.GiftCredits[passId] = available - 1
		data.GiftOutbox[id] = { userId = targetId, pass = passId, lastSentAt = 0 }
		return true, "Gift queued for " .. username .. "."
	end)
	local state = states[player]
	if accepted and state then
		schedule(player, state)
	end
	return accepted, reason
end

function GiftService.Start()
	DataService.Loaded:Connect(function(player: Player)
		local state: State = { inbox = {}, retryAt = {}, working = { inbox = false, outbox = false } }
		states[player] = state
		DataService.HandleMessages(player, function(raw, processed)
			if states[player] ~= state or type(raw) ~= "table" then
				return
			end
			if raw.kind ~= "Gift" and raw.kind ~= "GiftAck" then
				return
			end
			if
				type(raw.id) ~= "string"
				or #raw.id ~= 36
				or not validUserId(raw.fromUserId)
				or type(raw.pass) ~= "string"
				or not Config.Gamepasses[raw.pass]
			then
				processed()
				return
			end
			local key = raw.kind .. ":" .. raw.id
			local item = state.inbox[key]
			if item then
				table.insert(item.processed, processed)
			else
				state.inbox[key] =
					{ message = raw :: Message, processed = { processed }, retryAt = 0, announce = false }
			end
			schedule(player, state)
		end)
		schedule(player, state)
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		sending[player] = nil
		policies[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(8)
			for player, state in states do
				local data = DataService.Get(player)
				if data and (next(state.inbox) or next(data.GiftOutbox)) then
					schedule(player, state)
				end
			end
		end
	end)
end

return table.freeze(GiftService)
