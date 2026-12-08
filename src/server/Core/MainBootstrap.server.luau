--!strict
-- One place, two modes (see ServerMode):
--   Lobby: Midnight Dream Town. Published lobbies teleport each departing crew to its own reserved run server;
--          Studio (and the ReservedRunServers = false fallback) runs every crew in this server on its own lane.
--   Run:   a reserved server for one crew. No lodge, pads or leaderboards; saves, purchases, daily rewards and gifts
--          still work. When the run ends the crew is saved and sent back to a public lobby together.

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local MaterialOverrides = require(ReplicatedStorage.Utils.MaterialOverrides)
local DailyRewardService = require("./DailyRewardService")
local DataService = require("./DataService")
local GiftService = require("./GiftService")
local GroupBonusService = require("./GroupBonusService")
local LeaderboardService = require("./LeaderboardService")
local LobbyBuilder = require("./LobbyBuilder")
local MonetizationService = require("./MonetizationService")
local PartyService = require("./PartyService")
local RateLimiter = require("./RateLimiter")
local RunBridge = require("./RunBridge")
local RunManifest = require("./RunManifest")
local RunServer = require("./RunServer")
local RunSettlement = require("./RunSettlement")
local RunTeleport = require("./RunTeleport")
local ServerMode = require("./ServerMode")

local facts = ServerMode.Facts()
local mode = if GameConfig.ReservedRunServers then ServerMode.Detect(facts) else "Lobby"
local teleports = GameConfig.ReservedRunServers and ServerMode.TeleportsDepartures(facts)
workspace:SetAttribute("ExpressServerMode", mode)
Remotes.Get()
local partyRemote = Remotes.Get().PartyAction

local function isPresent(player: Player): boolean
	return player.Parent == Players
end

local function manifestStore(): RunManifest.Store?
	local ok, map = pcall(function()
		return MemoryStoreService:GetHashMap(GameConfig.RunManifestStore)
	end)
	if not ok then
		warn("[North Pole Express] Run manifest store unavailable: " .. tostring(map))
		return nil
	end
	return map :: any
end

local function teleportDeps(store: RunManifest.Store?): RunTeleport.Deps
	return {
		placeId = game.PlaceId,
		store = store,
		teleport = function(placeId: number, players: { Player }, options: any)
			return TeleportService:TeleportAsync(placeId, players, options)
		end,
		newOptions = function(reservedServerId: string?, teleportData: any?): any
			local options = Instance.new("TeleportOptions")
			if reservedServerId then
				options.ReservedServerId = reservedServerId
			end
			if teleportData ~= nil then
				options:SetTeleportData(teleportData)
			end
			return options
		end,
		generateId = function(): string
			return HttpService:GenerateGUID(false)
		end,
		now = os.time,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		delay = function(seconds: number, callback: () -> ())
			task.delay(seconds, callback)
		end,
		notify = function(player: Player, text: string)
			if isPresent(player) then
				partyRemote:FireClient(player, { kind = "Message", text = text, reopenBoarding = true })
			end
		end,
		kick = function(player: Player, text: string)
			player:Kick(text)
		end,
		isPresent = isPresent,
	}
end

local function startCommonServices()
	MaterialOverrides.Apply()
	GroupBonusService.Start()
	DailyRewardService.Start()
	GiftService.Start()
	MonetizationService.Start()
	DataService.Start()
end

local function startLobby()
	local launch: PartyService.Launch? = nil
	if teleports then
		local store = manifestStore()
		local departure = RunTeleport.NewDeparture(teleportDeps(store))
		launch = function(members: { Player }, options, partyId: number): (boolean, string?)
			if not store then
				-- MemoryStore is down: keep the game playable by running this crew on a lane here.
				warn(
					"[North Pole Express] No run manifest store; crew runs on a lodge lane instead of its own server"
				)
				return RunBridge.StartRun(members, options)
			end
			return departure:Launch(members, options, partyId)
		end
		TeleportService.TeleportInitFailed:Connect(function(player, result, message)
			task.spawn(function()
				departure:OnInitFailed(player, result, message)
			end)
		end)
		Players.PlayerRemoving:Connect(function(player)
			departure:Forget(player)
		end)
	end

	local lobby = LobbyBuilder.Build()
	local returnToLobby = PartyService.Start(lobby, function(player)
		local data = DataService.Get(player)
		if data and DataService.IsWritable(player) then
			return {
				classId = data.SelectedClass,
				startingCar = data.Entitlements.StartingPassengerCar == true,
				armoredCaboose = data.Entitlements.ArmoredCaboose == true,
			}
		end
		return nil
	end, function(player)
		DataService.RecordOnboarding(player, "BoardedCrew")
	end, launch)
	RunBridge.Start(returnToLobby)
	LeaderboardService.Start(lobby)
	startCommonServices()
end

local function startRunServer()
	local store = manifestStore()
	local back = RunTeleport.NewReturn(teleportDeps(store))
	TeleportService.TeleportInitFailed:Connect(function(player, result, message)
		task.spawn(function()
			back:OnInitFailed(player, result, message)
		end)
	end)

	local reports: { [Player]: any } = {}
	RunSettlement.ObserveReports(function(player, report)
		reports[player] = report
	end)
	Players.PlayerRemoving:Connect(function(player)
		reports[player] = nil
		back:Forget(player)
	end)

	local function sendToLobby(players: { Player }, reason: string?)
		if reason then
			for _, player in players do
				if isPresent(player) then
					partyRemote:FireClient(player, { kind = "Message", text = reason })
				end
			end
		end
		back:Send(players, nil)
	end

	local returnToLobby = RunServer.NewReturnQueue({
		saveFirst = function(player: Player, receiptId: string?)
			if receiptId then
				DataService.SaveUntil(player, function(snapshot)
					return snapshot.ProcessedRuns[receiptId] == true
				end)
			end
		end,
		reportFor = function(player: Player): any?
			return reports[player]
		end,
		send = function(players: { Player }, teleportData: any?)
			back:Send(players, teleportData)
		end,
		isPresent = isPresent,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		spawn = function(callback: () -> ())
			task.spawn(callback)
		end,
		gatherSeconds = 0.5,
	})
	RunBridge.Start(returnToLobby)

	-- The run HUD's Leave button still works here: leaving the train means heading back to a lobby.
	local allow = RateLimiter.New(4, 2)
	partyRemote.OnServerEvent:Connect(function(player, request)
		if type(request) ~= "table" or request.action ~= "LeaveRun" or not allow(player) then
			return
		end
		local left, reason = RunBridge.LeaveRun(player)
		partyRemote:FireClient(player, {
			kind = "Message",
			text = if left then "You hopped off the train. Heading back to the lodge..." else reason or "",
		})
	end)

	startCommonServices()

	local fallbackStore: RunManifest.Store = {
		SetAsync = function()
			return false
		end,
		GetAsync = function()
			return nil
		end,
		RemoveAsync = function()
			return nil
		end,
	}
	RunServer.Start({
		serverId = game.PrivateServerId,
		store = store or fallbackStore,
		getPlayers = function()
			return Players:GetPlayers()
		end,
		playerAdded = Players.PlayerAdded,
		playerRemoving = Players.PlayerRemoving,
		isPresent = isPresent,
		isReady = function(player: Player): boolean
			return DataService.Get(player) ~= nil
		end,
		startRun = function(players: { Player }, options: any): (boolean, string?)
			local started, problem = RunBridge.StartRun(players, options)
			if started then
				print(
					string.format(
						"[North Pole Express] Run server %s: crew of %d departed",
						game.PrivateServerId,
						#players
					)
				)
				for _, player in players do
					if isPresent(player) then
						partyRemote:FireClient(player, { kind = "Message", text = RunServer.OwnTrainMessage })
					end
				end
			end
			return started, problem
		end,
		addToRun = RunBridge.AddCrewMember,
		sendToLobby = sendToLobby,
		now = os.clock,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		spawn = function(callback: () -> ())
			task.spawn(callback)
		end,
	})
end

if mode == "Run" then
	startRunServer()
else
	startLobby()
end
script:SetAttribute("Ready", true)
