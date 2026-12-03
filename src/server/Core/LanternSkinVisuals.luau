--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetRegistry = require(ReplicatedStorage.AssetRegistry)

local SKIN_NAME = "LanternSkin"

local function apply(tool: Tool, modelKey: string)
	if tool:GetAttribute("WeaponId") ~= "WarmthLantern" or tool:FindFirstChild(SKIN_NAME) then
		return
	end
	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	local skin = AssetRegistry.Clone("Cosmetics", modelKey)
	if not skin then
		return
	end
	skin.Name = SKIN_NAME
	skin:PivotTo(handle.CFrame)
	for _, piece in skin:GetDescendants() do
		if piece:IsA("BasePart") then
			piece.Anchored = false
			piece.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = piece
			weld.Parent = piece
		end
	end
	skin.Parent = tool
	handle.Transparency = 1
end

-- The server observes native loadouts, pickups and respawns without changing tool behavior or run rules.
local function watch(player: Player, runId: string, modelKey: string)
	local connections: { RBXScriptConnection } = {}
	local backpackConnection: RBXScriptConnection?
	local characterConnection: RBXScriptConnection?
	local function applyTool(child: Instance)
		if child:IsA("Tool") and player:GetAttribute("ExpressRunId") == runId then
			apply(child, modelKey)
		end
	end
	local function watchContainer(container: Instance): RBXScriptConnection
		for _, child in container:GetChildren() do
			applyTool(child)
		end
		return container.ChildAdded:Connect(applyTool)
	end
	local function watchBackpack(child: Instance)
		if child:IsA("Backpack") then
			if backpackConnection then
				backpackConnection:Disconnect()
			end
			backpackConnection = watchContainer(child)
		end
	end
	local function watchCharacter(character: Model)
		if characterConnection then
			characterConnection:Disconnect()
		end
		characterConnection = watchContainer(character)
	end
	local function stop()
		if backpackConnection then
			backpackConnection:Disconnect()
		end
		if characterConnection then
			characterConnection:Disconnect()
		end
		for _, connection in connections do
			connection:Disconnect()
		end
	end
	table.insert(connections, player.ChildAdded:Connect(watchBackpack))
	table.insert(connections, player.CharacterAdded:Connect(watchCharacter))
	table.insert(
		connections,
		player:GetAttributeChangedSignal("ExpressRunId"):Connect(function()
			if player:GetAttribute("ExpressRunId") ~= runId then
				stop()
			end
		end)
	)
	table.insert(
		connections,
		player.AncestryChanged:Connect(function()
			if player.Parent == nil then
				stop()
			end
		end)
	)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		watchBackpack(backpack)
	end
	if player.Character then
		watchCharacter(player.Character)
	end
end

return table.freeze({ Watch = watch })
