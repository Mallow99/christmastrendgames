--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local LoopProtocol = require(ReplicatedStorage.LoopProtocol)
local Runtime = require(script.Runtime)

local LoopService = { Name = "LoopService" }

local _systems: { [string]: any }
local _definition: Runtime.Definition?
local _runtime: Runtime.Runtime?
local _remotes: Folder?
local _connections: { RBXScriptConnection } = {}
local _readiness: { [Player]: RBXScriptConnection } = {}

function LoopService.Init(_self: any, systems: { [string]: any })
	_systems = systems
	local loops = ServerScriptService:FindFirstChild("Loops")
	local active = if loops then loops:FindFirstChild("Active") else nil
	if not active then
		return
	end
	assert(active:IsA("ModuleScript"), "ServerScriptService.Loops.Active must be a ModuleScript")
	_definition = (require :: any)(active)
	assert(type(_definition) == "table", "ServerScriptService.Loops.Active must return a loop definition")
	assert(systems.DataService ~= nil, "LoopService requires DataService")
end

function LoopService.Start(_self: any)
	local definition = _definition
	if not definition then
		return
	end

	local snapshotRemote: RemoteEvent?
	local runtime = Runtime.new(definition, _systems.DataService, function(player, snapshot)
		if snapshotRemote and player.Parent == Players then
			snapshotRemote:FireClient(player, snapshot)
		end
	end)
	_runtime = runtime
	runtime:Start(_systems)

	if definition.GetSnapshot or definition.Requests then
		assert(not ReplicatedStorage:FindFirstChild(LoopProtocol.FolderName), "LoopRemotes already exists")
		local folder = Instance.new("Folder")
		folder.Name = LoopProtocol.FolderName
		folder:SetAttribute("LoopId", definition.Id)
		_remotes = folder

		local requests = Instance.new("RemoteEvent")
		requests.Name = LoopProtocol.RequestName
		requests.Parent = folder
		local snapshots = Instance.new("RemoteEvent")
		snapshots.Name = LoopProtocol.SnapshotName
		snapshots.Parent = folder
		snapshotRemote = snapshots

		table.insert(
			_connections,
			requests.OnServerEvent:Connect(function(player, action: unknown, payload: unknown, ...)
				if
					type(action) ~= "string"
					or #action > LoopProtocol.MaxActionLength
					or select("#", ...) > 0
				then
					return
				end
				if action == LoopProtocol.SyncAction then
					if payload == nil then
						runtime:Receive(player, nil, nil)
					end
					return
				end
				runtime:Receive(player, action, payload)
			end)
		)
		folder.Parent = ReplicatedStorage
	end

	local function watchPlayer(player: Player)
		if _readiness[player] then
			return
		end
		_readiness[player] = player:GetAttributeChangedSignal("DataReady"):Connect(function()
			runtime:RefreshPlayer(player)
		end)
		runtime:RefreshPlayer(player)
	end
	local function removePlayer(player: Player)
		local connection = _readiness[player]
		if connection then
			connection:Disconnect()
			_readiness[player] = nil
		end
		runtime:RemovePlayer(player)
	end
	table.insert(_connections, Players.PlayerAdded:Connect(watchPlayer))
	table.insert(_connections, Players.PlayerRemoving:Connect(removePlayer))
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

function LoopService.Destroy(_self: any)
	for _, connection in _connections do
		connection:Disconnect()
	end
	table.clear(_connections)
	for _, connection in _readiness do
		connection:Disconnect()
	end
	table.clear(_readiness)

	local runtime = _runtime
	_runtime = nil
	local stopped, problem = pcall(function()
		if runtime then
			runtime:Stop()
		end
	end)
	if _remotes then
		_remotes:Destroy()
		_remotes = nil
	end
	_definition = nil
	_systems = {}
	if not stopped then
		error(problem, 0)
	end
end

return LoopService
