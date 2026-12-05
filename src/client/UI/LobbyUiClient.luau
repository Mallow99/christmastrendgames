--!strict

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local SocialConfig = require(ReplicatedStorage.Contracts.SocialConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local Ui = require("./Ui")
local ClientState = require("./ClientState")
local LobbyUiClient = {}

local waitingMessages: { [Types.DepartureBlocker]: string } = {
	Seats = "Waiting for the rest of your crew.",
	Profile = "Waiting for every crew member’s save to be ready.",
	Platform = "Another crew is boarding. Wait for the platform to clear.",
}

function LobbyUiClient.Start(
	screen: Ui.Screen,
	cue: (string, number) -> (),
	inviteFriends: () -> (),
	openSettings: (() -> ())?
)
	local events = Remotes.Get()
	local remote = events.PartyAction
	local player = Players.LocalPlayer
	local size = 1
	local friendsOnly = false
	local difficulty: Types.Difficulty = "Normal"
	local parties: { Types.PartyView } = {}
	local ownId: number? = nil
	screen.OnClose("Boarding", function()
		size, friendsOnly, difficulty = 1, false, "Normal"
	end)

	local function send(action: string, id: number?)
		remote:FireServer({
			action = action,
			id = id,
			size = size,
			friendsOnly = friendsOnly,
			difficulty = difficulty,
		})
	end

	local function difficultySummary(diff: Types.Difficulty): string
		local info = GameConfig.DifficultyInfo[diff]
		if info then
			return info.Summary
		end
		return diff
	end

	local function difficultyTag(diff: Types.Difficulty): string
		local info = GameConfig.DifficultyInfo[diff]
		if info then
			return string.format("%s · %.1fx", info.Label, info.RewardMultiplier)
		end
		return diff
	end

	local function sendConfigure(nextSize: number, nextDiff: Types.Difficulty, nextFriends: boolean)
		remote:FireServer({
			action = "Configure",
			size = nextSize,
			difficulty = nextDiff,
			friendsOnly = nextFriends,
		})
	end

	local function addDifficultyRows(
		body: ScrollingFrame,
		prefix: string,
		current: Types.Difficulty,
		onSelect: (Types.Difficulty) -> ()
	)
		local row1 = Ui.Row(body, prefix .. "1", 44)
		local easy: Types.Difficulty = "Easy"
		local normal: Types.Difficulty = "Normal"
		Ui.Split(
			Ui.Button(row1, difficultyTag(easy), function()
				onSelect(easy)
			end, current == easy),
			2
		)
		Ui.Split(
			Ui.Button(row1, difficultyTag(normal), function()
				onSelect(normal)
			end, current == normal),
			2
		)
		local row2 = Ui.Row(body, prefix .. "2", 44)
		local hard: Types.Difficulty = "Hard"
		local nightmare: Types.Difficulty = "Nightmare"
		Ui.Split(
			Ui.Button(row2, difficultyTag(hard), function()
				onSelect(hard)
			end, current == hard),
			2
		)
		Ui.Split(
			Ui.Button(row2, difficultyTag(nightmare), function()
				onSelect(nightmare)
			end, current == nightmare),
			2
		)
		local tip =
			Ui.Label(body, "Nightmare is best played with a crew of four elves.", 0, 14, Ui.Color.Muted)
		tip.AutomaticSize = Enum.AutomaticSize.Y
	end

	local function open()
		screen.Open("Boarding", "Boarding Station", function(body)
			local profile = ClientState.Get()
			local title = if profile.title ~= "" then "  ·  " .. profile.title else ""
			Ui.Label(
				body,
				string.format("%s  ·  %d Ornaments%s", player.DisplayName, profile.ornaments, title),
				35,
				16,
				Ui.Color.Gold
			)
			Ui.Button(body, "Invite friends to the lodge", inviteFriends)
			if openSettings then
				Ui.Button(body, "Settings", openSettings)
			end
			if SocialConfig.GroupId > 0 then
				if player:GetAttribute("ExpressFrostGroup") == true then
					Ui.Label(body, "Frost Aura · Group earnings bonus active", 28, 14, Ui.Color.Ice)
				else
					Ui.Button(
						body,
						string.format(
							"Join group · +%g%% run Ornaments",
							SocialConfig.GroupOrnamentsBonus * 100
						),
						function()
							local ok = pcall(GroupService.PromptJoinAsync, GroupService, SocialConfig.GroupId)
							if ok then
								task.delay(1, function()
									events.ShopAction:FireServer({ action = "RefreshGroup" })
								end)
							else
								screen.Notice("The Roblox group prompt could not open.")
							end
						end
					)
				end
			end

			for _, party in parties do
				local isOwn = party.leaderId == player.UserId or ownId == party.id
				if isOwn then
					if party.phase == "Lobby" then
						if party.departureBlocker then
							Ui.Label(body, waitingMessages[party.departureBlocker], 40, 14, Ui.Color.Muted)
						elseif party.leaderId == player.UserId then
							Ui.Button(body, "Depart now", function()
								send("Depart", nil)
							end, true)
						else
							Ui.Label(body, "Crew ready. Your leader can depart.", 36, 14, Ui.Color.Ice)
						end
					end
					local padPrefix = if party.padId then string.format("Pad %d · ", party.padId) else ""
					Ui.Label(
						body,
						string.format(
							"%s%s · %d / %d players%s",
							padPrefix,
							difficultyTag(party.difficulty),
							#party.memberNames,
							party.size,
							if party.friendsOnly then " · Friends" else ""
						),
						32,
						16,
						Ui.Color.Ice
					)
					Ui.Label(body, difficultySummary(party.difficulty), 24, 13, Ui.Color.Gold)
					Ui.Label(body, "Crew: " .. table.concat(party.memberNames, ", "), 34, 14, Ui.Color.Muted)
					if party.phase == "Arrival" then
						Ui.Label(body, "Santa's Sleigh is arriving at Track 01.", 48, 16, Ui.Color.Gold)
					else
						if party.leaderId == player.UserId then
							Ui.Label(
								body,
								if party.padId
									then "Maximum crew on this pad"
									else "Seats to fill before departure",
								24,
								14
							)
							local sizeRow = Ui.Row(body, "LiveCrewSize", 44)
							for _, value in GameConfig.PartySizes do
								local allowed = value >= #party.memberNames
								local btn = Ui.Button(
									sizeRow,
									if value == 1 then "1 (Solo)" else tostring(value),
									function()
										sendConfigure(value, party.difficulty, party.friendsOnly)
									end,
									party.size == value,
									allowed
								)
								Ui.Split(btn, #GameConfig.PartySizes)
							end

							Ui.Label(body, "Difficulty & reward modifier", 24, 14)
							addDifficultyRows(body, "LiveDiffRow", party.difficulty, function(nextDiff)
								sendConfigure(party.size, nextDiff, party.friendsOnly)
							end)

							Ui.Button(
								body,
								if party.friendsOnly then "Privacy: Friends only" else "Privacy: Everyone",
								function()
									sendConfigure(party.size, party.difficulty, not party.friendsOnly)
								end
							)
						end

						Ui.Button(body, "Leave crew", function()
							send("Leave", nil)
						end)
					end
					return
				end
			end

			Ui.Button(body, "Create crew", function()
				send("Create", nil)
			end, true)
			Ui.Label(body, "Create a crew (or step on a Boarding Pad)", 26, 16)
			Ui.Label(body, difficultySummary(difficulty), 24, 13, Ui.Color.Gold)

			local sizes = Ui.Row(body, "CrewSize", 44)
			for _, value in GameConfig.PartySizes do
				local button = Ui.Button(sizes, if value == 1 then "1 (Solo)" else tostring(value), function()
					size = value
					open()
				end, size == value)
				Ui.Split(button, #GameConfig.PartySizes)
			end
			addDifficultyRows(body, "DiffRow", difficulty, function(nextDiff)
				difficulty = nextDiff
				open()
			end)
			Ui.Button(body, if friendsOnly then "Privacy: Friends only" else "Privacy: Everyone", function()
				friendsOnly = not friendsOnly
				open()
			end)

			Ui.Label(body, "Open crews", 30, 17)
			local found = false
			for _, party in parties do
				if party.phase == "Lobby" and #party.memberNames < party.size then
					found = true
					local padLabel = if party.padId then string.format("Pad %d · ", party.padId) else ""
					Ui.Button(
						body,
						string.format(
							"%s%s · %d / %d · %s%s",
							padLabel,
							party.leaderName,
							#party.memberNames,
							party.size,
							difficultyTag(party.difficulty),
							if party.friendsOnly then " · Friends" else ""
						),
						function()
							send("Join", party.id)
						end
					)
				end
			end
			if not found then
				Ui.Label(body, "No open crews in this server.", 30, 14, Ui.Color.Muted)
			end
		end)
	end

	screen.Track(remote.OnClientEvent:Connect(function(payload)
		if payload.kind == "Parties" then
			parties = payload.parties
			ownId = payload.ownId
			if screen.Active() == "Boarding" then
				open()
			end
		elseif payload.kind == "PadEntered" then
			if screen.Active() == nil and player:GetAttribute("ExpressRunId") == nil then
				open()
			end
		elseif payload.kind == "Arrival" then
			screen.Close()
			cue("Santa's Sleigh is pulling in at Track 01.", payload.seconds)
		elseif payload.kind == "Message" then
			if
				payload.reopenBoarding
				and screen.Active() == nil
				and player:GetAttribute("ExpressRunId") == nil
			then
				open()
			end
			screen.Notice(payload.text)
		end
	end))
	local function refresh()
		if screen.Active() == "Boarding" then
			open()
		end
	end
	screen.Track(ClientState.Changed:Connect(refresh))
	screen.Track(player:GetAttributeChangedSignal("ExpressFrostGroup"):Connect(refresh))
	send("Sync", nil)
	return open
end

return table.freeze(LobbyUiClient)
