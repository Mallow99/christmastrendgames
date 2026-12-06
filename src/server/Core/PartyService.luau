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
	padId: number?,
	countdownEndsAt: number?,
}

type PlayerOptions = { classId: string, startingCar: boolean, armoredCaboose: boolean }
type GetOptions = (Player) -> PlayerOptions?
-- Starts a departing crew's run: in this server (Studio lanes) by default, or by teleport to a reserved run server.
export type Launch = ({ Player }, Types.RunOptions, number) -> (boolean, string?)
local PartyService = {}

-- A player whose teleport to a run server is under way. They stay in the lodge until it completes.
local function isBoarding(player: Player): boolean
	return player:GetAttribute("ExpressBoarding") ~= nil
end

local PAD_OPEN_COLOR = Color3.fromRGB(123, 211, 232)
local PAD_WAIT_COLOR = Color3.fromRGB(255, 208, 129)
local PAD_READY_COLOR = Color3.fromRGB(94, 219, 144)
local PAD_DEPART_COLOR = Color3.fromRGB(240, 108, 96)

function PartyService.Start(
	lobby: LobbyBuilder.Lobby,
	getOptions: GetOptions,
	recordBoardedCrew: ((Player) -> ())?,
	launch: Launch?
)
	local startCrew: Launch = launch
		or function(members: { Player }, options: Types.RunOptions, _partyId: number): (boolean, string?)
			return RunBridge.StartRun(members, options)
		end
	local remote = Remotes.Get().PartyAction
	local allow = RateLimiter.New(6, 3)
	local rateNoticeAt: { [Player]: number } = {}
	local parties: { [number]: Party } = {}
	local membership: { [Player]: Party } = {}
	local padParties: { [number]: Party } = {}
	local padNoticeAt: { [Player]: number } = {}
	-- A physical boarder must step out before the pad can pick them up again.
	local standingPad: { [Player]: number } = {}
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
		-- A pad's size is its maximum ("Max players in your square"); a crew made from the panel reserves seats.
		local short = if party.padId then #party.members == 0 else #party.members ~= party.size
		if short then
			return "Seats"
		elseif not optionsFor(party) then
			return "Profile"
		elseif arriving then
			return "Platform"
		end
		return nil
	end

	local function refreshPads()
		if not lobby.Pads then
			return
		end
		for _, pad in lobby.Pads do
			local party = padParties[pad.id]
			local color = PAD_OPEN_COLOR
			local text = string.format("BOARDING PAD %d\nStep in to host a crew", pad.id)
			if party and party.members[1] then
				local info = GameConfig.DifficultyInfo[party.difficulty]
				local mult = if info then string.format("%.1fx", info.RewardMultiplier) else "1.0x"
				local lock = if party.friendsOnly then " · Friends" else ""
				local remaining = if party.countdownEndsAt
					then math.max(1, math.ceil(party.countdownEndsAt - os.clock()))
					else nil
				local status = if party.phase == "Arrival"
					then "Train arriving!"
					elseif departureBlocker(party) == nil then (if remaining
						then string.format("Departing in %ds...", remaining)
						else "Ready to depart!")
					else "Waiting for crew..."
				text = string.format(
					"PAD %d · %s\n%d / %d Players · %s (%s)%s\n%s",
					pad.id,
					party.members[1].DisplayName,
					#party.members,
					party.size,
					party.difficulty,
					mult,
					lock,
					status
				)
				if party.phase == "Arrival" then
					color = PAD_DEPART_COLOR
				elseif departureBlocker(party) == nil then
					color = PAD_READY_COLOR
				else
					color = PAD_WAIT_COLOR
				end
			end
			pad.label.Text = text
			for _, strip in pad.trim do
				strip.Color = color
			end
		end
	end

	local function sendList(target: Player?)
		refreshPads()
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
					padId = party.padId,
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
			if party.padId and padParties[party.padId] == party then
				padParties[party.padId] = nil
			end
		end
		sendList(nil)
	end

	local function createParty(
		player: Player,
		size: number,
		difficulty: Types.Difficulty,
		friendsOnly: boolean,
		padId: number?
	): Party
		nextId += 1
		local created: Party = {
			id = nextId,
			members = { player },
			size = size,
			friendsOnly = friendsOnly,
			difficulty = difficulty,
			phase = "Lobby",
			padId = padId,
		}
		parties[nextId] = created
		membership[player] = created
		if recordBoardedCrew then
			recordBoardedCrew(player)
		end
		if padId then
			padParties[padId] = created
		end
		sendList(nil)
		return created
	end

	local function joinParty(player: Player, target: Party, quietOnReject: boolean?): boolean
		if target.phase ~= "Lobby" or #target.members >= target.size then
			if not quietOnReject then
				message(player, "This crew no longer has an open seat.")
			end
			return false
		end
		local leader = target.members[1]
		if not leader then
			return false
		end
		if target.friendsOnly then
			local ok, friend = pcall(function()
				return player:IsFriendsWithAsync(leader.UserId)
			end)
			if not ok or not friend then
				if not quietOnReject then
					message(player, "This crew is open to the leader's friends.")
				end
				return false
			end
		end
		if
			player.Parent ~= Players
			or player:GetAttribute("ExpressRunId") ~= nil
			or isBoarding(player)
			or membership[player]
			or parties[target.id] ~= target
			or target.phase ~= "Lobby"
			or target.members[1] ~= leader
			or #target.members >= target.size
		then
			return false
		end
		table.insert(target.members, player)
		membership[player] = target
		if recordBoardedCrew then
			recordBoardedCrew(player)
		end
		sendList(nil)
		return true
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
		party.countdownEndsAt = nil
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
				local seatsShort = if party.padId then #members == 0 else #members ~= party.size
				if seatsShort or not options then
					return false,
						"Boarding reopened because a crew member left or their save became unavailable."
				end
				if recordBoardedCrew then
					for _, member in members do
						recordBoardedCrew(member)
					end
				end
				return startCrew(members, options, party.id)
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
				if party.padId and padParties[party.padId] == party then
					padParties[party.padId] = nil
				end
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
		if type(request) ~= "table" or type(request.action) ~= "string" then
			return
		end
		if not allow(player) then
			local now = os.clock()
			if now - (rateNoticeAt[player] or -math.huge) >= 2 then
				rateNoticeAt[player] = now
				message(player, "Boarding requests are coming in too fast. Please slow down and try again.")
			end
			return
		end
		if request.action == "Sync" then
			sendList(player)
			return
		end
		if request.action == "LeaveRun" then
			local left, reason = RunBridge.LeaveRun(player)
			message(
				player,
				if left then "You hopped off the train and headed back to the lodge." else reason or ""
			)
			return
		end
		if player:GetAttribute("ExpressRunId") ~= nil then
			message(player, "Return to the lodge to board another train.")
			return
		end
		if isBoarding(player) then
			message(player, "Your train is boarding. Hold on a moment.")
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
			createParty(player, size, difficulty, request.friendsOnly, nil)
		elseif
			request.action == "Configure"
			and party
			and party.phase == "Lobby"
			and party.members[1] == player
		then
			local changed = false
			if table.find(GameConfig.PartySizes, request.size) then
				if request.size < #party.members then
					message(
						player,
						string.format("Cannot set max players below current crew (%d).", #party.members)
					)
				elseif party.size ~= request.size then
					party.size = request.size
					changed = true
				end
			end
			if
				table.find(GameConfig.Difficulties, request.difficulty)
				and party.difficulty ~= request.difficulty
			then
				party.difficulty = request.difficulty
				changed = true
			end
			if type(request.friendsOnly) == "boolean" and party.friendsOnly ~= request.friendsOnly then
				party.friendsOnly = request.friendsOnly
				changed = true
			end
			if changed then
				party.countdownEndsAt = nil
				sendList(nil)
			end
		elseif
			request.action == "Join"
			and not party
			and type(request.id) == "number"
			and request.id % 1 == 0
		then
			local target = parties[request.id]
			if not target then
				message(player, "This crew no longer has an open seat.")
				return
			end
			joinParty(player, target, false)
		elseif request.action == "Leave" and party and party.phase == "Lobby" then
			leave(player)
		elseif request.action == "Depart" and party then
			depart(player, party)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		padNoticeAt[player] = nil
		rateNoticeAt[player] = nil
		standingPad[player] = nil
		leave(player)
	end)

	local function playerPosition(player: Player): Vector3?
		local character = player.Character
		if not character then
			return nil
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			return root.Position
		end
		return nil
	end

	local function insidePad(position: Vector3, pad: LobbyBuilder.QueuePad, margin: number): boolean
		local dx = math.abs(position.X - pad.center.X)
		local dz = math.abs(position.Z - pad.center.Z)
		local dy = math.abs(position.Y - pad.center.Y)
		return dx <= pad.halfSize + margin and dz <= pad.halfSize + margin and dy <= 10
	end

	local function notifyPad(player: Player, text: string)
		local now = os.clock()
		if now - (padNoticeAt[player] or -math.huge) >= 3 then
			padNoticeAt[player] = now
			message(player, text)
		end
	end

	if lobby.Pads and #lobby.Pads > 0 then
		refreshPads()
		task.spawn(function()
			while true do
				task.wait(0.25)
				for _, player in Players:GetPlayers() do
					if player:GetAttribute("ExpressRunId") == nil and not isBoarding(player) then
						local pos = playerPosition(player)
						if pos then
							local current = membership[player]
							local padId = standingPad[player]
							if padId and not insidePad(pos, lobby.Pads[padId], 1.5) then
								standingPad[player] = nil
								if current and current.padId == padId and current.phase == "Lobby" then
									leave(player)
								end
							elseif not current and not padId then
								for _, pad in lobby.Pads do
									if insidePad(pos, pad, 0) then
										local existing = padParties[pad.id]
										if not existing then
											standingPad[player] = pad.id
											createParty(player, 4, "Normal", false, pad.id)
											remote:FireClient(player, { kind = "PadEntered", padId = pad.id })
										elseif existing.phase == "Lobby" then
											if #existing.members >= existing.size then
												notifyPad(
													player,
													string.format(
														"Pad %d is full (%d/%d).",
														pad.id,
														#existing.members,
														existing.size
													)
												)
											elseif joinParty(player, existing, true) then
												standingPad[player] = pad.id
												remote:FireClient(
													player,
													{ kind = "PadEntered", padId = pad.id }
												)
											elseif existing.friendsOnly then
												notifyPad(
													player,
													"This square is open to the leader's friends."
												)
											end
										end
										break
									end
								end
							end
						end
					end
				end
				local padsDirty = false
				local now = os.clock()
				for _, pad in lobby.Pads do
					local party = padParties[pad.id]
					if party and party.phase == "Lobby" and departureBlocker(party) == nil then
						-- Open seats get a longer wait so friends can hop on; a full pad leaves sooner.
						local target = now
							+ if #party.members >= party.size
								then GameConfig.PadAutoDepartSeconds
								else GameConfig.PadOpenSeatSeconds
						if not party.countdownEndsAt or target < party.countdownEndsAt then
							party.countdownEndsAt = target
							padsDirty = true
						elseif now >= party.countdownEndsAt then
							party.countdownEndsAt = nil
							local leader = party.members[1]
							if leader then
								depart(leader, party)
							end
						else
							padsDirty = true
						end
					elseif party and party.countdownEndsAt then
						party.countdownEndsAt = nil
						padsDirty = true
					end
				end
				if padsDirty then
					refreshPads()
				end
			end
		end)
	end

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
