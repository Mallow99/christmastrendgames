--!strict
-- Moving-platform carry for the "ClientDelta" ride mode (run folder attribute `CarryMode`).
-- Each frame, if the local character stands on a train car, it is moved by exactly how far that car moved since
-- the previous frame, so riders never slip regardless of speed or network jitter. In the default "Conveyor" mode
-- this module does nothing (Roblox carries riders by the chassis velocity instead).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ClientRun = require(script.Parent.ClientRun)

local TrainRideClient = {}

local localPlayer = Players.LocalPlayer
local started = false
local lastChassis: BasePart? = nil
local lastCFrame: CFrame? = nil
local trainControlRemote: RemoteEvent? = nil

local function chassisUnder(train: Instance, root: BasePart): BasePart?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { train }
	local result = workspace:Raycast(root.Position, Vector3.new(0, -7, 0), params)
	if not result then
		return nil
	end
	-- Every car part is welded to its chassis, so track the chassis: one stable reference per car.
	local current: Instance? = result.Instance
	while current and current.Parent ~= train do
		current = current.Parent
	end
	if current and current:IsA("Model") then
		return current.PrimaryPart
	end
	return nil
end

local function step()
	local folder = ClientRun.GetRunFolder()
	if not folder or folder:GetAttribute("CarryMode") ~= "ClientDelta" then
		lastChassis, lastCFrame = nil, nil
		return
	end
	local _, humanoid, root = ClientRun.GetCharacterParts()
	local train = folder:FindFirstChild("Train")
	if not root or not humanoid or humanoid.Health <= 0 or not train then
		lastChassis, lastCFrame = nil, nil
		return
	end
	local chassis = chassisUnder(train, root)
	if chassis and chassis == lastChassis and lastCFrame then
		local delta = chassis.CFrame * (lastCFrame :: CFrame):Inverse()
		if delta.Position.Magnitude > 0.0005 and delta.Position.Magnitude < 50 then
			root.CFrame = delta * root.CFrame
		end
	end
	lastChassis = chassis
	lastCFrame = if chassis then chassis.CFrame else nil
end

local function isDriving(): boolean
	local folder = ClientRun.GetRunFolder()
	if not folder or ClientRun.IsDowned() then
		return false
	end
	local _, humanoid = ClientRun.GetCharacterParts()
	local seat = humanoid and humanoid.SeatPart
	local train = folder:FindFirstChild("Train")
	return seat ~= nil and seat.Name == "DriverSeat" and train ~= nil and seat:IsDescendantOf(train)
end

local function onDriverInput(input: InputObject, processed: boolean)
	if processed or not isDriving() then
		return
	end
	local remote = trainControlRemote
	if not remote then
		return
	end
	if input.KeyCode == Enum.KeyCode.W or input.KeyCode == Enum.KeyCode.Up then
		remote:FireServer({ action = "Throttle", value = "UP" })
	elseif input.KeyCode == Enum.KeyCode.S or input.KeyCode == Enum.KeyCode.Down then
		remote:FireServer({ action = "Throttle", value = "DOWN" })
	elseif input.KeyCode == Enum.KeyCode.H then
		remote:FireServer({ action = "Horn" })
	elseif input.KeyCode == Enum.KeyCode.L then
		remote:FireServer({ action = "Headlight" })
	end
end

function TrainRideClient.Start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		trainControlRemote = ClientRun.GetRemote("TrainControl")
	end)
	UserInputService.InputBegan:Connect(onDriverInput)
	RunService.Heartbeat:Connect(step)
	localPlayer.CharacterAdded:Connect(function()
		lastChassis, lastCFrame = nil, nil
	end)
end

return TrainRideClient
