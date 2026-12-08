--!strict
-- Frozen Remains you can see (playtest 1: a dead elf dropped "a plain wooden block"). When a slain enemy leaves
-- remains, its body stays where it fell instead of fading: every Motor6D becomes a BallSocketConstraint, the body
-- freezes over (Ice, pale blue) and the torso becomes the draggable `FrozenRemains` item, with the same fuel and
-- sell value as the old block. Haul it to the stove by the torso; the limbs follow.
--
-- Ragdolls cost physics, so each run keeps at most HitFeel.RagdollCap of them. A new one compacts the oldest
-- loose ragdoll into the old block item (same fuel, no limbs); if every ragdoll is being carried or is welded
-- aboard, the new kill falls back to the block. Item contract (ItemFactory): the torso is the one root part in
-- `run.itemsFolder`; the rest of the body hangs under it, so burning, selling or storing the torso takes all of it.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette

local RagdollRemains = {}

local ITEM_ID = "FrozenRemains"
local ICE_TINT = Color3.fromRGB(196, 228, 248)
local TINT_MIX = 0.65
local LIMBS = table.freeze({
	Torso = true,
	Head = true,
	["Left Arm"] = true,
	["Right Arm"] = true,
	["Left Leg"] = true,
	["Right Leg"] = true,
})

-- Live ragdoll torsos per run, oldest first.
local live: { [RunUtil.Run]: { BasePart } } = setmetatable({}, { __mode = "k" }) :: any

local function cap(): number
	return ExpressConfig.HitFeel.RagdollCap
end

local function listFor(run: RunUtil.Run): { BasePart }
	local list = live[run]
	if not list then
		list = {}
		live[run] = list
	end
	-- Forget ragdolls that were burned, sold, stored or swept.
	for index = #list, 1, -1 do
		if list[index].Parent ~= run.itemsFolder then
			table.remove(list, index)
		end
	end
	return list
end

-- The ragdolls this run currently keeps (tests, debug).
function RagdollRemains.Count(run: RunUtil.Run): number
	return #listFor(run)
end

local function isLoose(torso: BasePart): boolean
	return torso:GetAttribute("HeldBy") == 0 and not torso:GetAttribute("Welded")
end

-- Swaps a ragdoll for the compact block item at the same spot (keeps the fuel).
function RagdollRemains.Compact(run: RunUtil.Run, torso: BasePart): BasePart?
	local list = listFor(run)
	local index = table.find(list, torso)
	if index then
		table.remove(list, index)
	end
	local at = torso.CFrame
	torso:Destroy()
	return ItemFactory.Spawn(run, ITEM_ID, CFrame.new(at.Position + Vector3.new(0, 0.6, 0)))
end

-- Makes room under the cap. False when every kept ragdoll is busy (carried or welded aboard).
local function makeRoom(run: RunUtil.Run): boolean
	local list = listFor(run)
	while #list >= cap() do
		local oldest: BasePart? = nil
		for _, torso in list do
			if isLoose(torso) then
				oldest = torso
				break
			end
		end
		if not oldest then
			return false
		end
		RagdollRemains.Compact(run, oldest)
	end
	return true
end

local function tint(part: BasePart)
	part.Color = part.Color:Lerp(ICE_TINT, TINT_MIX)
	part.Material = Enum.Material.Ice
end

-- Turns a dead enemy's body into ragdoll remains. Returns the torso item, or nil when the body has no R6 torso
-- or no room is left (the caller then drops the block item instead).
function RagdollRemains.Convert(run: RunUtil.Run, model: Model): BasePart?
	local def = ExpressConfig.Items[ITEM_ID]
	local torso = model:FindFirstChild("Torso")
	if run.ended or not def or not torso or not torso:IsA("BasePart") or not makeRoom(run) then
		return nil
	end
	-- Joints: every Motor6D between two body parts becomes a ball socket at the same joint frame.
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Motor6D") then
			local part0, part1 = descendant.Part0, descendant.Part1
			if
				descendant.Name ~= "RootJoint"
				and part0
				and part1
				and LIMBS[part0.Name]
				and LIMBS[part1.Name]
			then
				local a0 = Instance.new("Attachment")
				a0.Name = `{descendant.Name}Socket0`
				a0.CFrame = descendant.C0
				a0.Parent = part0
				local a1 = Instance.new("Attachment")
				a1.Name = `{descendant.Name}Socket1`
				a1.CFrame = descendant.C1
				a1.Parent = part1
				local socket = Instance.new("BallSocketConstraint")
				socket.Name = descendant.Name
				socket.Attachment0 = a0
				socket.Attachment1 = a1
				socket.LimitsEnabled = true
				socket.UpperAngle = 70
				socket.TwistLimitsEnabled = true
				socket.TwistLowerAngle = -40
				socket.TwistUpperAngle = 40
				socket.Parent = part1
				-- Neighbouring limbs overlap at the joint; they must not push each other apart.
				local noCollide = Instance.new("NoCollisionConstraint")
				noCollide.Part0 = part0
				noCollide.Part1 = part1
				noCollide.Parent = part1
			end
			descendant:Destroy()
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root then
		root:Destroy()
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		-- Kept (it is dead), but nameless: the item label below says what this is.
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BillboardGui") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanTouch = false
			if LIMBS[descendant.Name] then
				descendant.CanCollide = true
				descendant.Massless = false
			end
			if descendant.Transparency < 1 then
				tint(descendant)
			end
		end
	end
	-- The torso is the item root (ItemFactory.Create's attributes); the body hangs under it.
	torso.Name = ITEM_ID
	torso.CustomPhysicalProperties = PhysicalProperties.new(0.35, 0.9, 0.05)
	torso:SetAttribute("ItemId", ITEM_ID)
	torso:SetAttribute("Draggable", true)
	torso:SetAttribute("HeldBy", 0)
	torso:SetAttribute("FuelValue", def.Fuel)
	torso:SetAttribute("SellValue", def.Sell)
	torso:SetAttribute("Placeholder", true)
	torso:SetAttribute("RunId", run.id)
	torso:SetAttribute("Ragdoll", true)
	BuildUtil.Billboard(torso, def.DisplayName, 2.2, Palette.Ice, 24)
	torso.Parent = run.itemsFolder
	model.Name = "RagdollBody"
	model.Parent = torso
	table.insert(listFor(run), torso)
	local hook = ItemFactory.OnSpawned
	if hook then
		hook(run, torso)
	end
	return torso
end

return table.freeze(RagdollRemains)
