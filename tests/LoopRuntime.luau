--!strict

local Example = require("../src/server/Loops/Example")
local Runtime = require("../src/server/Services/LoopService/Runtime")

type Profile = { Data: Runtime.ProfileData }
type Message = { Player: Player, Snapshot: Runtime.Snapshot? }

local first: Player = { Name = "First" } :: any
local second: Player = { Name = "Second" } :: any
local profiles: { [Player]: Profile } = {}
local messages: { Message } = {}
local sessions: { [Player]: Runtime.Session } = {}
local states: { [Player]: any } = {}
local stoppedPlayers: { [Player]: number } = {}
local now = 0
local running = false
local grants = 0

local function loadProfile(player: Player, coins: number)
	profiles[player] = {
		Data = { Version = 1, Coins = coins, Charges = {}, Receipts = {}, Loops = {} },
	}
end

local data: Runtime.DataService = {
	GetProfile = function(_, player)
		return profiles[player]
	end,
	GetData = function(_, player)
		local profile = profiles[player]
		return if profile then profile.Data else nil
	end,
	AddCoins = function(_, player, amount)
		grants += 1
		profiles[player].Data.Coins += amount
		return true, nil
	end,
	TrySpendCoins = function(_, player, amount)
		local profileData = profiles[player].Data
		if profileData.Coins < amount then
			return false, "InsufficientCoins"
		end
		profileData.Coins -= amount
		return true, nil
	end,
	Update = function(_, player, edit)
		local profile = profiles[player]
		local draft = table.clone(profile.Data)
		draft.Loops = table.clone(draft.Loops)
		for key, save in draft.Loops do
			draft.Loops[key] = table.clone(save)
		end
		local ok, reason = edit(draft)
		if ok then
			profile.Data = draft
		end
		return ok, reason
	end,
}

local selected = table.clone(Example)
selected.Start = function(systems)
	assert(systems.DataService == data, "Start receives the registered services")
	running = true
end
selected.Stop = function()
	running = false
end
selected.CreateState = function(session)
	assert(running, "loop starts before mounting players")
	sessions[session.Player] = session
	local state = Example.CreateState(session)
	states[session.Player] = state
	return state
end
selected.DestroyState = function(session, state)
	assert(not session:IsActive(), "DestroyState receives an inactive session")
	assert(states[session.Player] == state, "DestroyState receives the player's original state")
	stoppedPlayers[session.Player] = (stoppedPlayers[session.Player] or 0) + 1
	states[session.Player] = nil
end

local runtime = Runtime.new(selected, data, function(player, snapshot)
	table.insert(messages, { Player = player, Snapshot = snapshot })
end, function()
	return now
end)
runtime:Start({ DataService = data })

local function snapshotAt(index: number, expectedPlayer: Player): Runtime.Snapshot
	local message = assert(messages[index], `Expected message {index}`)
	assert(message.Player == expectedPlayer, `Message {index} went to a different player`)
	return assert(message.Snapshot, `Message {index} has no snapshot`)
end

runtime:RefreshPlayer(first)
runtime:Receive(first, nil, nil)
runtime:Receive(first, "Claim", nil)
assert(grants == 0 and #messages == 0 and sessions[first] == nil, "unloaded players cannot start or earn")
loadProfile(first, 20)
runtime:RefreshPlayer(first)
assert(snapshotAt(1, first).Claimed == false, "late data readiness mounts")

loadProfile(second, 10)
runtime:RefreshPlayer(second)
assert(snapshotAt(2, second).Claimed == false, "the newly loaded second player starts unclaimed")
assert(states[first] ~= states[second], "players get distinct state objects")

runtime:Receive(first, nil, nil)
assert(#messages == 3 and messages[3].Player == first, "late client sync responds privately")
runtime:Receive(first, "Claim", { Amount = 500, Player = second })
runtime:Receive(first, "Pay", nil)
assert(grants == 0 and #messages == 3, "unvalidated or unregistered actions are discarded")
runtime:Receive(first, "Claim", nil)
runtime:Receive(first, "Claim", nil)
assert(
	grants == 1 and profiles[first].Data.Coins == 21 and profiles[second].Data.Coins == 10,
	"claim pays its sender exactly once"
)
assert(#messages == 4 and snapshotAt(4, first).Claimed == true, "private UI reflects the claim")
assert(states[second].Claimed == false, "one player's accepted action leaves the other state alone")

local session = sessions[first]
assert(session:GetSave() == nil, "no loop save exists before the first update")
local ok, reason = session:Update(function(draft, save)
	draft.Coins += 5
	save.Completed = true
	return false, "Rejected"
end)
assert(
	not ok and reason == "Rejected" and session:GetSave() == nil and profiles[first].Data.Coins == 21,
	"a declined update changes nothing"
)
local committed = session:Update(function(draft, save)
	draft.Coins += 5
	save.Completed = true
	return true, nil
end)
assert(committed, "the valid update commits")
local save = assert(session:GetSave(), "the committed update creates the loop save")
assert(
	save.Completed == true and profiles[first].Data.Coins == 26,
	"the wallet and saved state commit together"
)
assert(session:TrySpendCoins(26) and profiles[first].Data.Coins == 0, "exact-balance spending succeeds")
assert(not session:TrySpendCoins(1) and profiles[first].Data.Coins == 0, "insufficient balances cannot spend")

for _ = 1, 12 do
	runtime:Receive(second, "UnknownAction", nil)
end
runtime:Receive(second, "Claim", nil)
assert(grants == 1, "requests are bounded per player")
now += 1
runtime:Receive(second, "Claim", nil)
assert(grants == 2 and profiles[second].Data.Coins == 11, "the request budget refills")

profiles[first] = nil
assert(not session:AwardCoins(100), "closed profiles are checked before readiness signals arrive")
runtime:RefreshPlayer(first)
assert(stoppedPlayers[first] == 1 and states[first] == nil, "profile loss tears down the player's state")
assert(messages[#messages].Player == first and messages[#messages].Snapshot == nil, "clear the stale UI")
loadProfile(first, 7)
runtime:RefreshPlayer(first)
assert(
	sessions[first] ~= session and states[first].Claimed == false,
	"a replacement profile mounts fresh runtime state"
)
assert(
	not session:AwardCoins(100) and not session:Publish() and profiles[first].Data.Coins == 7,
	"old sessions cannot modify a replacement profile"
)

runtime:RemovePlayer(first)
runtime:Stop()
runtime:Stop()
assert(
	not running and stoppedPlayers[first] == 2 and stoppedPlayers[second] == 1,
	"departure and stop unmount each session once"
)
assert(
	not sessions[second]:AwardCoins(100) and profiles[second].Data.Coins == 11,
	"shutdown invalidates remaining sessions"
)
runtime:Receive(second, "Claim", nil)
assert(grants == 2, "shutdown prevents any new payout")

print(
	"Loop runtime: readiness, private snapshots, authoritative payout, per-player state and teardown passed"
)
