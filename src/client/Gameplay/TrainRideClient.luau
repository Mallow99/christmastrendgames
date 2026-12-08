--!strict
-- Moving-platform carry for the "ClientDelta" ride mode (run folder attribute `CarryMode`).
-- Each frame, before the camera updates, a rider standing on the train (or in the air above it for a moment,
-- mid-jump or between cars) is moved by exactly how far the lead car moved since the previous frame, and so is the
-- item they carry. In the "Conveyor" mode this module does nothing (Roblox carries riders by the chassis velocity).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ClientRun = require(script.Parent.ClientRun)
local DragClient = require(script.Parent.DragClient)

local TrainRideClient = {}

local localPlayer = Players.LocalPlayer
local started = false
local trainControlRemote: RemoteEvent? = nil

-- The track is straight and every car is laid out rigidly behind the lead car, so the lead chassis is one stable
-- reference for the whole train: walking between cars never loses a frame of carry.
local PROBE_DEPTH = 14 -- studs below the root; covers standing, crouching and the top of a normal jump
local AIR_GRACE = 1.5 -- seconds a rider stays carried while nothing is under them (jumps, falls between cars)
local SIDE_MARGIN = 3 -- studs beyond the car sides that still count as aboard while airborne
local END_MARGIN = 4 -- studs beyond the front and rear cars that still count as aboard while airborne

local lastLead: BasePart? = nil
local lastLeadCFrame: CFrame? = nil
local aboardUntil = 0

type TrainBounds = { lead: BasePart, minZ: number, maxZ: number, halfWidth: number }

local function trainBounds(train: Instance): TrainBounds?
	local lead: BasePart? = nil
	local leadIndex = math.huge
	local minZ, maxZ = math.huge, -math.huge
	local halfWidth = 0
	for _, car in train:GetChildren() do
		local chassis = if car:IsA("Model") then car.PrimaryPart else nil
		if chassis then
			local index = (car:GetAttribute("CarIndex") :: number?) or math.huge - 1
			if index < leadIndex or lead == nil then
				lead, leadIndex = chassis, index
			end
			local z, halfLength = chassis.Position.Z, chassis.Size.Z / 2
			minZ = math.min(minZ, z - halfLength)
			maxZ = math.max(maxZ, z + halfLength)
			halfWidth = math.max(halfWidth, chassis.Size.X / 2)
		end
	end
	if not lead then
		return nil
	end
	return { lead = lead, minZ = minZ, maxZ = maxZ, halfWidth = halfWidth }
end

local GROUND_DEPTH = 5 -- studs below the root that count as standing on the world

-- "train" when a car is below the rider (through any loose items or players standing on it), "ground" when they
-- stand on the world, "air" otherwise (mid-jump or falling between cars).
local function probe(train: Instance, character: Model, root: BasePart): string
	local trainParams = RaycastParams.new()
	trainParams.FilterType = Enum.RaycastFilterType.Include
	trainParams.FilterDescendantsInstances = { train }
	if workspace:Raycast(root.Position, Vector3.new(0, -PROBE_DEPTH, 0), trainParams) then
		return "train"
	end
	local worldParams = RaycastParams.new()
	worldParams.FilterType = Enum.RaycastFilterType.Exclude
	worldParams.FilterDescendantsInstances = { character, train }
	local result = workspace:Raycast(root.Position, Vector3.new(0, -GROUND_DEPTH, 0), worldParams)
	local hit = result and result.Instance
	if hit and (hit:IsA("Terrain") or (hit:IsA("BasePart") and hit.Anchored)) then
		return "ground"
	end
	return "air"
end

local function withinFootprint(bounds: TrainBounds, position: Vector3): boolean
	return math.abs(position.X - bounds.lead.Position.X) <= bounds.halfWidth + SIDE_MARGIN
		and position.Z >= bounds.minZ - END_MARGIN
		and position.Z <= bounds.maxZ + END_MARGIN
end

local function resetCarry()
	lastLead, lastLeadCFrame, aboardUntil = nil, nil, 0
end

-- Unstuck: a rider wedged inside solid train geometry (playtest: between the caboose roof and its cupola, inside the
-- cab) is set back down on one of the sleigh's spawn points. Automatic after a moment, or from the Options panel.
local UNSTUCK_COOLDOWN = 10
local STUCK_SECONDS = 1.2
local STUCK_PROBE_INTERVAL = 0.2
local STUCK_BOX = Vector3.new(1.2, 2.6, 0.6) -- the torso, clear of the floor under the rider's feet
local lastUnstuck = -math.huge
local stuckFor = 0
local nextStuckProbe = 0

local function embedded(train: Instance, root: BasePart): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { train }
	for _, part in workspace:GetPartBoundsInBox(root.CFrame * CFrame.new(0, 0.4, 0), STUCK_BOX, params) do
		if part.CanCollide and part.Name ~= "Chassis" and part.Name ~= "Gangway" then
			return true
		end
	end
	return false
end

local function spawnNearest(lead: BasePart, position: Vector3): CFrame?
	local best: CFrame? = nil
	local bestDistance = math.huge
	for index = 1, 8 do
		local attachment = lead:FindFirstChild(`Spawn{index}`)
		if attachment and attachment:IsA("Attachment") then
			local distance = (attachment.WorldPosition - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = attachment.WorldCFrame, distance
			end
		end
	end
	return best
end

-- Returns whether the rider was moved, and a short reason when not.
function TrainRideClient.Unstuck(): (boolean, string?)
	local now = os.clock()
	if now - lastUnstuck < UNSTUCK_COOLDOWN then
		return false, `Unstuck is ready again in {math.ceil(UNSTUCK_COOLDOWN - (now - lastUnstuck))}s.`
	end
	local folder = ClientRun.GetRunFolder()
	local character, humanoid, root = ClientRun.GetCharacterParts()
	local train = folder and folder:FindFirstChild("Train")
	if not train or not character or not humanoid or not root or humanoid.Health <= 0 then
		return false, "Unstuck works on a run, aboard or near the train."
	end
	if ClientRun.IsDowned() or root.Anchored then
		return false, "You can't move right now."
	end
	local bounds = trainBounds(train)
	local spot = bounds and spawnNearest(bounds.lead, root.Position)
	if not spot then
		return false, "No safe spot aboard right now."
	end
	if humanoid.SeatPart then
		humanoid.Sit = false
	end
	character:PivotTo(spot * CFrame.new(0, 3.2, 0))
	root.AssemblyLinearVelocity = Vector3.zero
	lastUnstuck, stuckFor = now, 0
	aboardUntil = now + AIR_GRACE
	return true, nil
end

local function stepStuck(train: Instance, humanoid: Humanoid, root: BasePart)
	local now = os.clock()
	if now < nextStuckProbe then
		return
	end
	nextStuckProbe = now + STUCK_PROBE_INTERVAL
	if humanoid.SeatPart ~= nil or root.Anchored or ClientRun.IsDowned() or not embedded(train, root) then
		stuckFor = 0
		return
	end
	stuckFor += STUCK_PROBE_INTERVAL
	if stuckFor >= STUCK_SECONDS and now - lastUnstuck >= UNSTUCK_COOLDOWN then
		TrainRideClient.Unstuck()
	end
end

local function step()
	local folder = ClientRun.GetRunFolder()
	if not folder or folder:GetAttribute("CarryMode") ~= "ClientDelta" then
		resetCarry()
		return
	end
	local character, humanoid, root = ClientRun.GetCharacterParts()
	local train = folder:FindFirstChild("Train")
	if not character or not root or not humanoid or humanoid.Health <= 0 or not train then
		resetCarry()
		return
	end
	local bounds = trainBounds(train)
	if not bounds then
		resetCarry()
		return
	end
	local lead = bounds.lead
	local previous = if lastLead == lead then lastLeadCFrame else nil
	lastLead, lastLeadCFrame = lead, lead.CFrame
	stepStuck(train, humanoid, root)

	-- A seated rider is welded to the car and moves with it; an anchored root is held by GroundHoldClient.
	if humanoid.SeatPart ~= nil or root.Anchored then
		aboardUntil = 0
		return
	end

	local now = os.clock()
	local surface = probe(train, character, root)
	if surface == "train" then
		aboardUntil = now + AIR_GRACE
	elseif surface == "ground" or not withinFootprint(bounds, root.Position) then
		aboardUntil = 0
	end
	if now >= aboardUntil or not previous then
		return
	end
	local delta = lead.CFrame * (previous :: CFrame):Inverse()
	local moved = delta.Position.Magnitude
	if moved > 0.0005 and moved < 50 then
		root.CFrame = delta * root.CFrame
		-- The carried item is ours to simulate while held: move it with us, or it trails behind a fast train.
		local held = DragClient.GetHeld()
		if held and held.Parent and not held.Anchored then
			held.CFrame = delta * held.CFrame
		end
	end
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
	-- Carry before the camera updates, so the view never trails the car it is riding.
	RunService:BindToRenderStep("TrainRideCarry", Enum.RenderPriority.Camera.Value - 1, step)
	localPlayer.CharacterAdded:Connect(resetCarry)
end

return TrainRideClient
