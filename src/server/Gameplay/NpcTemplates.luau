--!strict
-- Named NPCs drawn from AI-generated R15 avatars (playtest 1: "better textures/models for npcs like nurses,
-- tinkerers, etc."). The avatars live in assets/Characters/Npcs/<NameWithoutSpaces>.rbxm (tools/rbx/export_npcs) and
-- reach the game as ReplicatedStorage.Assets.Characters.Npcs. Place() clones one standing on `feet`, plays the
-- stock Roblox idle animation, and returns it; callers fall back to NpcBuilder's Part-built body when it returns nil.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NpcTemplates = {}

-- Roblox's own R15 idle (owned by Roblox, so it plays in any experience).
local IDLE_ANIMATION = "rbxassetid://507766388"

local function key(name: string): string
	return (string.gsub(name, "[^%w]", ""))
end

local function folder(): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local characters = assets and assets:FindFirstChild("Characters")
	return characters and characters:FindFirstChild("Npcs")
end

function NpcTemplates.Has(name: string): boolean
	local npcs = folder()
	local template = npcs and npcs:FindFirstChild(key(name))
	return template ~= nil and template:IsA("Model")
end

-- A clone of `name`'s avatar standing with its feet on `feet` (facing feet's look vector), or nil if there is none.
-- Only the root is anchored; the body hangs off it on its Motor6Ds, so welding the root to a car carries it.
function NpcTemplates.Place(name: string, feet: CFrame, scale: number?): Model?
	local npcs = folder()
	local template = npcs and npcs:FindFirstChild(key(name))
	if not template or not template:IsA("Model") then
		return nil
	end
	local model = template:Clone()
	model.Name = name
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	model.PrimaryPart = root
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = part == root
			part.CanTouch = false
			part.CanCollide = part == root
			part.Massless = part ~= root
		end
	end
	if scale and math.abs(scale - 1) > 0.01 then
		model:ScaleTo(scale)
	end
	-- Stand the feet on `feet`: the bounding box's bottom is the soles.
	model:PivotTo(feet)
	local box, size = model:GetBoundingBox()
	local lift = feet.Position.Y - (box.Position.Y - size.Y / 2)
	model:PivotTo(feet + Vector3.new(0, lift, 0))
	model:SetAttribute("TemplateNpc", true)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
		animator.Parent = humanoid
		-- An Animator only plays inside the world, so start the idle once the caller parents the model there.
		local connection: RBXScriptConnection? = nil
		local function startIdle()
			if not model:IsDescendantOf(workspace) then
				return
			end
			if connection then
				connection:Disconnect()
				connection = nil
			end
			local idle = Instance.new("Animation")
			idle.AnimationId = IDLE_ANIMATION
			local ok, track = pcall(function()
				return animator:LoadAnimation(idle)
			end)
			if ok and track then
				track.Looped = true
				track:Play()
			end
		end
		connection = model.AncestryChanged:Connect(startIdle)
	end
	return model
end

return table.freeze(NpcTemplates)
