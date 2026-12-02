--!strict
-- Brings Midnight Dream Town to life on this client: the lobby NPCs (LobbyBuilder rigs tagged `LobbyNpc`) play
-- their idle clips through NpcAnimator and wave while the local player is close, and decor models with a
-- `Wobble` attribute (degrees) rock gently about their base. Presentation only; the server never sees it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local NpcAnimator = require(script.Parent.NpcAnimator)

local LobbyAnimClient = {}

local TOWN_NAME = "Midnight Dream Town"
local WAVE_DISTANCE = 16
local MAX_DISTANCE = 220

local started = false
local npcs: { Model } = {}
local wobblers: { { model: Model, base: CFrame, offset: CFrame, degrees: number, phase: number } } = {}
local scanned: Instance? = nil
local clock = 0

local function scan(town: Instance)
	table.clear(npcs)
	table.clear(wobblers)
	for _, descendant in town:GetDescendants() do
		if descendant:IsA("Model") then
			if descendant:GetAttribute("LobbyNpc") then
				table.insert(npcs, descendant)
			end
			local degrees = descendant:GetAttribute("Wobble")
			if type(degrees) == "number" then
				local _, size = descendant:GetBoundingBox()
				local pivot = descendant:GetPivot()
				-- Rock about the bottom centre so the base stays planted.
				local base = CFrame.new(pivot.Position - Vector3.new(0, size.Y / 2, 0)) * pivot.Rotation
				table.insert(wobblers, {
					model = descendant,
					base = base,
					offset = base:ToObjectSpace(pivot),
					degrees = degrees,
					phase = #wobblers * 1.7,
				})
			end
		end
	end
	scanned = town
end

local function step(dt: number)
	local town = workspace:FindFirstChild(TOWN_NAME)
	if not town then
		return
	end
	if scanned ~= town then
		scan(town)
	end
	local camera = workspace.CurrentCamera
	local cameraPosition = camera.CFrame.Position
	if #npcs > 0 and (npcs[1]:GetPivot().Position - cameraPosition).Magnitude > MAX_DISTANCE then
		return -- the player is out on the run; the town can rest
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	for _, npc in npcs do
		local near = false
		if root and root:IsA("BasePart") then
			near = (root.Position - npc:GetPivot().Position).Magnitude <= WAVE_DISTANCE
		end
		if (npc:GetAttribute("Waving") == true) ~= near then
			npc:SetAttribute("Waving", if near then true else nil) -- local only: each player sees their own wave
		end
	end
	NpcAnimator.StepModels(npcs, dt, cameraPosition, workspace:GetServerTimeNow())

	clock += dt
	for _, wobbler in wobblers do
		if wobbler.model.Parent then
			local t = clock * 1.3 + wobbler.phase
			local tilt = CFrame.Angles(
				math.rad(wobbler.degrees * math.sin(t)),
				math.rad(wobbler.degrees * 0.6 * math.sin(t * 0.7)),
				math.rad(wobbler.degrees * 0.5 * math.cos(t * 1.1))
			)
			wobbler.model:PivotTo(wobbler.base * tilt * wobbler.offset)
		end
	end
end

function LobbyAnimClient.Start()
	if started then
		return
	end
	started = true
	RunService.RenderStepped:Connect(step)
end

-- For tests: one frame of the loop.
LobbyAnimClient._Step = step

return LobbyAnimClient
