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
		screen.Open("Boarding", "Midnight departure", function(body)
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
						Ui.Label(
							body,
							"Your train is arriving. Meet by the front door.",
							48,
							16,
							Ui.Color.Gold
						)
					else
						if party.leaderId == player.UserId and #party.memberNames == party.size then
							Ui.Button(body, "Depart", function()
								send("Depart", nil)
							end, true)
						end
						Ui.Button(body, "Leave crew", function()
							send("Leave", nil)
						end)
					end
					return
				end
			end

			Ui.Label(body, "Create a crew", 26, 17)
			local sizes = Ui.Row(body, "CrewSize", 44)
			for _, value in GameConfig.PartySizes do
				local button = Ui.Button(
					sizes,
					if value == 1 then "Solo" else string.format("%d players", value),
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
			cue("A horn cuts through the snowfall. The North Pole Express has arrived.", payload.seconds)
		elseif payload.kind == "Message" then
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
