--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local LobbyBuilder = require("./LobbyBuilder")
local RateLimiter = require("./RateLimiter")
local RunBridge = require("./RunBridge")

type Party = {
	id: number,
	members: { Player },
	size: number,
	friendsOnly: boolean,
	difficulty: Types.Difficulty,
	phase: "Lobby" | "Arrival",
}

type PlayerOptions = { classId: string, startingCar: boolean, armoredCaboose: boolean }
type GetOptions = (Player) -> PlayerOptions?
local PartyService = {}

function PartyService.Start(lobby: LobbyBuilder.Lobby, getOptions: GetOptions)
	local remote = Remotes.Get().PartyAction
	local allow = RateLimiter.New(6, 3)
	local parties: { [number]: Party } = {}
	local membership: { [Player]: Party } = {}
	local nextId = 0
	local arriving = false

	local function optionsFor(party: Party): Types.RunOptions?
		local options: Types.RunOptions = {
			difficulty = party.difficulty,
			classes = {},
			startingPassengerCars = 0,
			armoredCaboose = false,
		}
		for _, member in party.members do
			local selection = getOptions(member)
			if not selection then
				return nil
			end
			options.classes[member.UserId] = selection.classId
			options.startingPassengerCars = if selection.startingCar then 1 else options.startingPassengerCars
			options.armoredCaboose = options.armoredCaboose or selection.armoredCaboose
		end
		return options
	end

	local function departureBlocker(party: Party): Types.DepartureBlocker?
		if #party.members ~= party.size then
			return "Seats"
		elseif not optionsFor(party) then
			return "Profile"
		elseif arriving then
			return "Platform"
		end
		return nil
	end

	local function sendList(target: Player?)
		local views: { Types.PartyView } = {}
		for _, party in parties do
			local leader = party.members[1]
			if leader then
				local names = {}
				for _, member in party.members do
					table.insert(names, member.DisplayName)
				end
				table.insert(views, {
					id = party.id,
					leaderId = leader.UserId,
					leaderName = leader.DisplayName,
					memberNames = names,
					size = party.size,
					friendsOnly = party.friendsOnly,
					difficulty = party.difficulty,
					phase = party.phase,
					departureBlocker = if party.phase == "Lobby" then departureBlocker(party) else nil,
				})
			end
		end
		table.sort(views, function(a, b)
			return a.id < b.id
		end)
		if target then
			local own = membership[target]
			remote:FireClient(
				target,
				{ kind = "Parties", parties = views, ownId = if own then own.id else nil }
			)
		else
			for _, player in Players:GetPlayers() do
				local own = membership[player]
				remote:FireClient(
					player,
					{ kind = "Parties", parties = views, ownId = if own then own.id else nil }
				)
			end
		end
	end

	local function message(player: Player, content: string, reopenBoarding: boolean?)
		if player.Parent == Players then
			remote:FireClient(player, { kind = "Message", text = content, reopenBoarding = reopenBoarding })
		end
	end

	local function leave(player: Player)
		local party = membership[player]
		if not party then
			return
		end
		membership[player] = nil
		local index = table.find(party.members, player)
		if index then
			table.remove(party.members, index)
		end
		if #party.members == 0 then
			parties[party.id] = nil
		end
		sendList(nil)
	end

	local blockerMessages: { [string]: string } = {
		Seats = "Fill every crew seat before departing.",
		Profile = "Every crew member needs a writable save before departure.",
		Platform = "Another crew is boarding. Try again in a moment.",
	}

	local function depart(player: Player, party: Party)
		if party.members[1] ~= player or party.phase ~= "Lobby" then
			return
		end
		local blocker = departureBlocker(party)
		if blocker then
			message(player, blockerMessages[blocker])
			return
		end

		arriving = true
		party.phase = "Arrival"
		sendList(nil)
		for _, member in party.members do
			remote:FireClient(member, { kind = "Arrival", seconds = GameConfig.ArrivalSeconds })
		end

		task.spawn(function()
			local members = table.clone(party.members)
			local ok, started, reason = pcall(function(): (boolean, string?)
				lobby.Arrival()
				local options = optionsFor(party)
				members = table.clone(party.members)
				if #members ~= party.size or not options then
					return false,
						"Boarding reopened because a crew member left or their save became unavailable."
				end
				return RunBridge.StartRun(members, options)
			end)
			local reset, resetError = pcall(function()
				lobby.ResetArrival()
				return nil
			end)
			arriving = false
			if not reset then
				warn("[North Pole Express] Station reset failed: " .. tostring(resetError))
			end

			if ok and started == true then
				parties[party.id] = nil
				for _, member in members do
					membership[member] = nil
				end
			else
				if not ok then
					warn("[North Pole Express] Boarding failed: " .. tostring(started))
				end
				party.phase = "Lobby"
				for _, member in party.members do
					message(
						member,
						if ok and reason then reason else "The station could not finish boarding. Try again.",
						true
					)
				end
			end
			sendList(nil)
		end)
	end

	remote.OnServerEvent:Connect(function(player, request)
		if not allow(player) or type(request) ~= "table" then
			return
		end
		if request.action == "Sync" then
			sendList(player)
			return
		end
		if player:GetAttribute("ExpressRunId") ~= nil then
			message(player, "Return to the lodge to board another train.")
			return
		end
		local party = membership[player]
		if request.action == "Create" and not party then
			local size, difficulty = request.size, request.difficulty
			if
				not table.find(GameConfig.PartySizes, size)
				or not table.find(GameConfig.Difficulties, difficulty)
				or type(request.friendsOnly) ~= "boolean"
			then
				return
			end
			nextId += 1
			local created: Party = {
				id = nextId,
				members = { player },
				size = size,
				friendsOnly = request.friendsOnly,
				difficulty = difficulty,
				phase = "Lobby",
			}
			parties[nextId] = created
			membership[player] = created
			sendList(nil)
		elseif
			request.action == "Join"
			and not party
			and type(request.id) == "number"
			and request.id % 1 == 0
		then
			local target = parties[request.id]
			if not target or target.phase ~= "Lobby" or #target.members >= target.size then
				message(player, "This crew no longer has an open seat.")
				return
			end
			local leader = target.members[1]
			if target.friendsOnly then
				local ok, friend = pcall(function()
					return player:IsFriendsWithAsync(leader.UserId)
				end)
				if not ok or not friend then
					message(player, "This crew is open to the leader's friends.")
					return
				end
			end
			if
				player.Parent ~= Players
				or player:GetAttribute("ExpressRunId") ~= nil
				or membership[player]
				or parties[target.id] ~= target
				or target.phase ~= "Lobby"
				or target.members[1] ~= leader
				or #target.members >= target.size
			then
				return
			end
			table.insert(target.members, player)
			membership[player] = target
			sendList(nil)
		elseif request.action == "Leave" and party and party.phase == "Lobby" then
			leave(player)
		elseif request.action == "Depart" and party then
			depart(player, party)
		end
	end)

	Players.PlayerRemoving:Connect(leave)

	local function returnToLobby(player: Player)
		if player.Parent ~= Players then
			return
		end
		player:SetAttribute("ExpressRunId", nil)
		player.RespawnLocation = lobby.Spawn
		task.spawn(function()
			local ok, reason = pcall(function()
				player:LoadCharacterAsync()
			end)
			if not ok and player.Parent == Players then
				warn("[North Pole Express] Lobby spawn failed: " .. tostring(reason))
			end
		end)
	end

	local function added(player: Player)
		player:GetAttributeChangedSignal("ExpressDataReady"):Connect(function()
			if membership[player] then
				sendList(nil)
			end
		end)
		local function onCharacter(character: Model)
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and humanoid:IsA("Humanoid") then
				humanoid.Died:Connect(function()
					task.delay(3, function()
						if player.Character == character and player:GetAttribute("ExpressRunId") == nil then
							returnToLobby(player)
						end
					end)
				end)
			end
		end
		player.CharacterAdded:Connect(onCharacter)
		if not player.Character then
			returnToLobby(player)
		end
	end
	Players.PlayerAdded:Connect(added)
	for _, player in Players:GetPlayers() do
		added(player)
	end
	return returnToLobby
end

return table.freeze(PartyService)
