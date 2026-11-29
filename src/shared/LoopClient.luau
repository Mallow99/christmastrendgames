--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LoopProtocol = require(script.Parent.LoopProtocol)

export type Snapshot = { [string]: any }
export type Connection = {
	Request: (self: Connection, action: string, payload: unknown?) -> (),
	Disconnect: (self: Connection) -> (),
}

local LoopClient = {}

function LoopClient.Connect(
	loopId: string,
	onSnapshot: (Snapshot?) -> (),
	timeoutSeconds: number?
): Connection?
	local timeout = timeoutSeconds or 10
	local folder = ReplicatedStorage:WaitForChild(LoopProtocol.FolderName, timeout)
	if not folder or not folder:IsA("Folder") or folder:GetAttribute("LoopId") ~= loopId then
		return nil
	end
	local request = folder:WaitForChild(LoopProtocol.RequestName, timeout)
	local snapshot = folder:WaitForChild(LoopProtocol.SnapshotName, timeout)
	if not request or not request:IsA("RemoteEvent") or not snapshot or not snapshot:IsA("RemoteEvent") then
		return nil
	end

	local connection = snapshot.OnClientEvent:Connect(function(value: unknown)
		if value == nil then
			onSnapshot(nil)
		elseif type(value) == "table" then
			onSnapshot(value :: Snapshot)
		end
	end)
	request:FireServer(LoopProtocol.SyncAction)
	return {
		Request = function(_, action, payload)
			if connection.Connected and action ~= LoopProtocol.SyncAction then
				request:FireServer(action, payload)
			end
		end,
		Disconnect = function()
			connection:Disconnect()
		end,
	}
end

return LoopClient
