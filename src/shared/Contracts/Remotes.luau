--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local names = table.freeze({
	"TrainControl",
	"DragAction",
	"WeaponFire",
	"RescueAction",
	"RunHudUpdate",
	"PlayerDowned",
	"RunEnded",
	"PartyAction",
	"ShopAction",
	"SettingsAction",
	"DailyRewardAction",
	"PlayerDataSync",
})

export type Events = {
	TrainControl: RemoteEvent,
	DragAction: RemoteEvent,
	WeaponFire: RemoteEvent,
	RescueAction: RemoteEvent,
	RunHudUpdate: RemoteEvent,
	PlayerDowned: RemoteEvent,
	RunEnded: RemoteEvent,
	PartyAction: RemoteEvent,
	ShopAction: RemoteEvent,
	SettingsAction: RemoteEvent,
	DailyRewardAction: RemoteEvent,
	PlayerDataSync: RemoteEvent,
}

local Remotes = { Names = names }
local cached: Events? = nil

function Remotes.Get(): Events
	if cached then
		return cached
	end
	local server = RunService:IsServer()
	local folder = if server
		then ReplicatedStorage:FindFirstChild("Remotes")
		else ReplicatedStorage:WaitForChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	assert(folder:IsA("Folder"), "ReplicatedStorage.Remotes must be a Folder")

	local events: { [string]: RemoteEvent } = {}
	for _, name in names do
		local remote = if server then folder:FindFirstChild(name) else folder:WaitForChild(name)
		if not remote then
			remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
		assert(remote:IsA("RemoteEvent"), `Remotes.{name} must be a RemoteEvent`)
		events[name] = remote
	end
	local result = table.freeze(events) :: any
	cached = result
	return result
end

return table.freeze(Remotes)
