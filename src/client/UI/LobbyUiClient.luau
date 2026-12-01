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

function LobbyUiClient.Start(screen: Ui.Screen, cue: (string, number) -> ())
	local events = Remotes.Get()
	local remote = events.PartyAction
	local player = Players.LocalPlayer
	local size = 1
	local friendsOnly = false
	local difficulty: Types.Difficulty = "Normal"
	local parties: { Types.PartyView } = {}
	local ownId: number? = nil

	local function send(action: string, id: number?)
		remote:FireServer({
			action = action,
			id = id,
			size = size,
			friendsOnly = friendsOnly,
			difficulty = difficulty,
		})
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
					Ui.Label(
						body,
						string.format(
							"%s · %d / %d crew%s",
							party.difficulty,
							#party.memberNames,
							party.size,
							if party.friendsOnly then " · Friends" else ""
						),
						32,
						16
					)
					Ui.Label(body, table.concat(party.memberNames, ", "), 40, 14, Ui.Color.Muted)
					if party.phase == "Arrival" then
						Ui.Label(body, "Your train is arriving at Track 01.", 48, 16, Ui.Color.Gold)
					else
						if party.departureBlocker then
							Ui.Label(body, waitingMessages[party.departureBlocker], 48, 14, Ui.Color.Muted)
						elseif party.leaderId == player.UserId then
							Ui.Button(body, "Depart", function()
								send("Depart", nil)
							end, true)
						else
							Ui.Label(body, "Crew ready. Your leader can depart.", 40, 14, Ui.Color.Ice)
						end
						Ui.Button(body, "Leave crew", function()
							send("Leave", nil)
						end)
					end
					return
				end
			end

			Ui.Label(body, "Create a crew", 26, 17)
			Ui.Label(
				body,
				"Friends can join your Roblox server and find your crew here.",
				46,
				14,
				Ui.Color.Muted
			)
			local sizes = Ui.Row(body, "CrewSize", 44)
			for _, value in GameConfig.PartySizes do
				local button = Ui.Button(
					sizes,
					if value == 1 then "Solo" elseif value == 2 then "Duo" else "4 players",
					function()
						size = value
						open()
					end,
					size == value
				)
				Ui.Split(button, #GameConfig.PartySizes)
			end
			local settings = Ui.Row(body, "CrewSettings", 44)
			Ui.Split(
				Ui.Button(settings, if friendsOnly then "Friends only" else "Everyone", function()
					friendsOnly = not friendsOnly
					open()
				end),
				2
			)
			Ui.Split(
				Ui.Button(settings, difficulty, function()
					difficulty = if difficulty == "Normal" then "Hard" else "Normal"
					open()
				end),
				2
			)
			Ui.Button(body, "Create crew", function()
				send("Create", nil)
			end, true)

			Ui.Label(body, "Open crews", 30, 17)
			local found = false
			for _, party in parties do
				if party.phase == "Lobby" and #party.memberNames < party.size then
					found = true
					Ui.Button(
						body,
						string.format(
							"%s · %d / %d · %s%s",
							party.leaderName,
							#party.memberNames,
							party.size,
							party.difficulty,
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

	remote.OnClientEvent:Connect(function(payload)
		if payload.kind == "Parties" then
			parties = payload.parties
			ownId = payload.ownId
			if screen.Active() == "Boarding" then
				open()
			end
		elseif payload.kind == "Arrival" then
			screen.Close()
			cue("The North Pole Express is pulling in at Track 01.", payload.seconds)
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
	end)
	local function refresh()
		if screen.Active() == "Boarding" then
			open()
		end
	end
	ClientState.Changed:Connect(refresh)
	player:GetAttributeChangedSignal("ExpressFrostGroup"):Connect(refresh)
	send("Sync", nil)
	return open
end

return table.freeze(LobbyUiClient)
