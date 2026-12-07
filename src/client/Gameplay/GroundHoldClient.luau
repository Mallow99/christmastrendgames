--!strict
-- Keeps this player's character frozen in place after the server moves it somewhere new (run start, respawn, a
-- void catch) until the ground under it has actually reached this device. On a live server a phone can receive its
-- moved character before the freshly built depot, and since the phone simulates its own character it would fall
-- straight through. The server marks the root with `ExpressPlaceHold` for a few seconds; while it is set this
-- client anchors the root locally and lets go as soon as a ray straight down hits solid ground.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GroundHoldClient = {}

local HOLD_ATTRIBUTE = "ExpressPlaceHold"
local PROBE_DEPTH = 16 -- studs below the root that count as "standing on something"
local SETTLE_SECONDS = 0.25 -- stay frozen this long after the ground first shows up

local started = false

local function watchCharacter(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root or not root:IsA("BasePart") then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }

	local heldToken: unknown = nil
	local groundSince: number? = nil
	local connection: RBXScriptConnection? = nil

	local function release()
		if heldToken ~= nil then
			root.Anchored = false
		end
		groundSince = nil
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end

	local function hold()
		local token = root:GetAttribute(HOLD_ATTRIBUTE)
		if token == nil then
			release()
			heldToken = nil
			return
		end
		if token == heldToken and connection == nil then
			return -- already released this hold; wait for a new one
		end
		heldToken = token
		groundSince = nil
		root.Anchored = true
		if connection then
			return
		end
		connection = RunService.Heartbeat:Connect(function()
			if not root.Parent then
				release()
				return
			end
			local hit = workspace:Raycast(root.Position, Vector3.new(0, -PROBE_DEPTH, 0), params)
			if hit and hit.Instance.CanCollide then
				local since = groundSince or os.clock()
				groundSince = since
				if os.clock() - since >= SETTLE_SECONDS then
					release()
				end
			else
				groundSince = nil
			end
		end)
	end

	root:GetAttributeChangedSignal(HOLD_ATTRIBUTE):Connect(hold)
	hold()
end

function GroundHoldClient.Start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	if not player then
		return
	end
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
end

return table.freeze(GroundHoldClient)
