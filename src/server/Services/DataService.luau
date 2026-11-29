--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Analytics = require(script.Parent.AnalyticsService)
local Data = script.Parent.Parent.Data
local ProfileSchema = require(Data.ProfileSchema)
local ProfileSessions = require(Data.ProfileSessions)
local ProfileStoreAdapter = require(Data.ProfileStoreAdapter)
local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore) :: any
local Offers = require(ReplicatedStorage.Config.Offers)
local Tuning = require(ReplicatedStorage.Config.Tuning)

local sessions: ProfileSessions.Sessions? = nil
local connections: { RBXScriptConnection } = {}

local DataService = { Name = "DataService" }

function DataService.Init(_self: any, _systems: { [string]: any })
	local chargeKeys: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, offer in Offers do
		local grant = offer.ChargeGrant
		if grant and not seen[grant.Key] then
			seen[grant.Key] = true
			table.insert(chargeKeys, grant.Key)
		end
	end

	sessions = ProfileSessions.new({
		Backend = ProfileStoreAdapter.new(ProfileStore, RunService:IsStudio()),
		ChargeKeys = chargeKeys,
		IsPresent = function(player)
			return player.Parent == Players
		end,
		Issue = function(message, player)
			warn(`[DataService] {message}`)
			if player then
				Analytics:Event(player, "SaveError")
			end
		end,
		LoadTimeoutSeconds = Tuning.Data.LoadTimeoutSeconds,
	})
end

function DataService.Start(_self: any)
	local current = assert(sessions, "Initialize DataService before starting it")
	table.insert(
		connections,
		ProfileStore.OnError:Connect(function(_message: string, store: string, key: string)
			local userId = tonumber(string.match(key, "^User_(%d+)$"))
			local player = if userId then Players:GetPlayerByUserId(userId) else nil
			local profile = if player then current:GetProfile(player) else nil
			if player and profile and profile.Key == key and profile.ProfileStore.Name == store then
				Analytics:Event(player, "SaveError")
			end
		end)
	)
	local function loadPlayer(player: Player)
		current:Load(player)
	end
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player)
			current:Unload(player)
		end)
	)
	table.insert(connections, Players.PlayerAdded:Connect(loadPlayer))
	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end
end

function DataService.Destroy(_self: any)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local current = sessions
	sessions = nil
	if current then
		current:Destroy()
	end
end

function DataService:GetProfile(player: Player): ProfileStoreAdapter.Profile?
	return if sessions then sessions:GetProfile(player) else nil
end

function DataService:GetData(player: Player): ProfileSchema.Data?
	return if sessions then sessions:GetData(player) else nil
end

function DataService:Publish(player: Player)
	if sessions then
		sessions:Publish(player)
	end
end

function DataService:AddCoins(player: Player, amount: number): (boolean, string?)
	if not sessions then
		return false, "DataUnavailable"
	end
	return sessions:AddCoins(player, amount)
end

function DataService:TrySpendCoins(player: Player, amount: number): (boolean, string?)
	if not sessions then
		return false, "DataUnavailable"
	end
	return sessions:TrySpendCoins(player, amount)
end

function DataService:Update(player: Player, edit: ProfileSessions.Edit): (boolean, string?)
	if not sessions then
		return false, "DataUnavailable"
	end
	return sessions:Update(player, edit)
end

return table.freeze(DataService)
