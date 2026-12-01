--!strict
-- Client-side lookups shared by the North Pole Express gameplay clients: contract remotes, the presentation
-- channel, and the local player's run folder (workspace.ExpressRuns[<ExpressRunId>]).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientRun = {}

local localPlayer = Players.LocalPlayer

function ClientRun.GetRemote(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild("Remotes")
	return (folder:WaitForChild(name) :: any) :: RemoteEvent
end

function ClientRun.GetFxRemote(): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild("ExpressGameplay")
	return (folder:WaitForChild("ExpressFx") :: any) :: RemoteEvent
end

function ClientRun.GetRunId(): string?
	local id = localPlayer:GetAttribute("ExpressRunId")
	return if type(id) == "string" then id else nil
end

function ClientRun.GetRunFolder(): Folder?
	local id = ClientRun.GetRunId()
	if not id then
		return nil
	end
	local runs = workspace:FindFirstChild("ExpressRuns")
	local folder = runs and runs:FindFirstChild(id)
	if folder and folder:IsA("Folder") then
		return folder
	end
	return nil
end

function ClientRun.GetChild(name: string): Instance?
	local folder = ClientRun.GetRunFolder()
	return if folder then folder:FindFirstChild(name) else nil
end

function ClientRun.IsDowned(): boolean
	return localPlayer:GetAttribute("Downed") == true
end

function ClientRun.GetCharacterParts(): (Model?, Humanoid?, BasePart?)
	local character = localPlayer.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	return character, humanoid, if root and root:IsA("BasePart") then root else nil
end

function ClientRun.EquippedTool(): Tool?
	local character = localPlayer.Character
	return if character then character:FindFirstChildOfClass("Tool") else nil
end

-- Ray from the camera through the pointer (mouse, last touch, or screen centre for gamepads).
function ClientRun.PointerRay(screenPosition: Vector2?): Ray
	local camera = workspace.CurrentCamera
	local position = screenPosition
	if not position then
		local UserInputService = game:GetService("UserInputService")
		if UserInputService.MouseEnabled then
			position = UserInputService:GetMouseLocation()
		else
			position = camera.ViewportSize / 2
		end
	end
	local point = position :: Vector2
	return camera:ViewportPointToRay(point.X, point.Y)
end

return ClientRun
