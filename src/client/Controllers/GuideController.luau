--!strict
-- The tutorial guide beam (docs/BIBLE.md §7): a glowing beam from the player to where Shop/Guide says to go
-- next: the wrapping-wall roll the first customer wants, then the counter; the computer for the first new line;
-- an empty shelf's crates, then the shelf (Shop/Guide decides; this only draws). Everything here is local to this screen and never sent to the server.
-- Targets follow the Storefront contract (docs/ASSETS.md): WrappingWall parts with Kind and Material attributes,
-- the WrapSpot, Computer and CratePile markers, and Shelves/Shelf<n>/Front.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local config = ReplicatedStorage:WaitForChild("Config")
config:WaitForChild("Theme")
ReplicatedStorage:WaitForChild("Utils"):WaitForChild("HudLayout")
ReplicatedStorage:WaitForChild("Shop"):WaitForChild("Guide")
ReplicatedStorage:WaitForChild("LoopClient")
ReplicatedStorage:WaitForChild("AssetRegistry")

local AssetRegistry = require(ReplicatedStorage.AssetRegistry)
local Guide = require(ReplicatedStorage.Shop.Guide)
local HudLayout = require(ReplicatedStorage.Utils.HudLayout)
local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local Theme = require(ReplicatedStorage.Config.Theme)

local LOOP_ID = "Shop"
local CONNECT_TIMEOUT_SECONDS = 60
local SHOPS_FOLDER = "Shops"
local BEAM_NAME = "ShopGuideBeam"
local FROM_NAME = "ShopGuideFrom"
local TO_NAME = "ShopGuideTo"
local BEAM_WIDTH = 0.35
local TARGET_LIFT = 1.5 -- studs above a roll's or the counter's centre, so the beam doesn't dive into it

local connection: LoopClient.Connection? = nil
local connections: { RBXScriptConnection } = {}
local latest: Guide.Target? = nil
local beam: Beam? = nil
local from: Attachment? = nil
local to: Attachment? = nil
local destroyed = false

-- The shop this player works in: their own, or the one they help in as a co-op partner.
local function myShop(): Model?
	local shops = Workspace:FindFirstChild(SHOPS_FOLDER)
	local me = Players.LocalPlayer.UserId
	if not shops then
		return nil
	end
	local own: Model? = nil
	for _, child in shops:GetChildren() do
		if child:IsA("Model") then
			if child:GetAttribute("PartnerUserId") == me then
				return child
			elseif child:GetAttribute("OwnerUserId") == me then
				own = child
			end
		end
	end
	return own
end

local function targetPart(shop: Model, target: Guide.Target): BasePart?
	if target.Kind == "Counter" then
		return AssetRegistry.Marker(shop, "WrapSpot")
	elseif target.Kind == "Computer" then
		return AssetRegistry.Marker(shop, "Computer")
	elseif target.Kind == "Crates" then
		return AssetRegistry.Marker(shop, "CratePile")
	elseif target.Kind == "Shelf" then
		local shelves = shop:FindFirstChild("Shelves")
		local shelf = if shelves then shelves:FindFirstChild(`Shelf{target.Slot}`) else nil
		local front = if shelf then shelf:FindFirstChild("Front") else nil
		return if front and front:IsA("BasePart") then front else nil
	end
	local wall = shop:FindFirstChild("WrappingWall")
	if not wall then
		return nil
	end
	for _, child in wall:GetChildren() do
		if
			child:IsA("BasePart")
			and child:GetAttribute("Kind") == target.RollKind
			and child:GetAttribute("Material") == target.Material
		then
			return child
		end
	end
	return nil
end

local function hide()
	if beam then
		beam.Enabled = false
	end
end

local function ensureBeam(root: BasePart): (Beam, Attachment)
	local start: Attachment
	local existingStart = from
	if existingStart and existingStart.Parent == root then
		start = existingStart
	else
		if existingStart then
			existingStart:Destroy()
		end
		start = Instance.new("Attachment")
		start.Name = FROM_NAME
		start.Parent = root
		from = start
	end
	local shown: Beam
	local existingBeam = beam
	if existingBeam and existingBeam.Parent == root then
		shown = existingBeam
	else
		if existingBeam then
			existingBeam:Destroy()
		end
		shown = Instance.new("Beam")
		shown.Name = BEAM_NAME
		shown.FaceCamera = true
		shown.LightEmission = 1
		shown.LightInfluence = 0
		shown.Width0 = BEAM_WIDTH
		shown.Width1 = BEAM_WIDTH
		shown.Segments = 12
		shown.CurveSize0 = 2
		shown.CurveSize1 = -2
		shown.Color = ColorSequence.new(Theme.Roles.Coin)
		shown.Transparency = NumberSequence.new(0.15)
		shown.Parent = root
		beam = shown
	end
	return shown, start
end

local function redraw()
	-- Hidden while a screen is up (the computer, the run panel, the opening): the beam is for walking.
	local modal = Players.LocalPlayer:GetAttribute(HudLayout.ModalAttribute)
	local target = if type(modal) == "string" and modal ~= "" then nil else latest
	local character = Players.LocalPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local shop = myShop()
	local part = if target and shop then targetPart(shop, target) else nil
	if not target or not part or not root or not root:IsA("BasePart") then
		hide()
		return
	end
	local shown, start = ensureBeam(root)
	local finish: Attachment
	local existingEnd = to
	if existingEnd and existingEnd.Parent == part then
		finish = existingEnd
	else
		if existingEnd then
			existingEnd:Destroy()
		end
		finish = Instance.new("Attachment")
		finish.Name = TO_NAME
		finish.Position = Vector3.new(0, TARGET_LIFT, 0)
		finish.Parent = part
		to = finish
	end
	shown.Attachment0 = start
	shown.Attachment1 = finish
	shown.Enabled = true
end

local function onSnapshot(snapshot: { [string]: any }?)
	-- A malformed snapshot only hides the guide; it never stops the snapshot stream.
	local ok, target = pcall(Guide.Target, snapshot)
	latest = if ok then target else nil
	redraw()
end

-- Optional feature: runs on its own thread so an error shows in Output without stopping the Lifecycle.
local function run()
	local player = Players.LocalPlayer
	table.insert(
		connections,
		player:GetAttributeChangedSignal(HudLayout.ModalAttribute):Connect(function()
			if not destroyed then
				redraw()
			end
		end)
	)
	table.insert(
		connections,
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart", 10)
			if not destroyed then
				redraw()
			end
		end)
	)
	local joined = LoopClient.Connect(LOOP_ID, onSnapshot, CONNECT_TIMEOUT_SECONDS)
	if destroyed then
		if joined then
			joined:Disconnect()
		end
		return
	end
	connection = joined
end

local function start(_self: any)
	task.spawn(run)
end

local function destroy(_self: any)
	destroyed = true
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for _, instance in { beam, from, to } :: { Instance? } do
		if instance then
			instance:Destroy()
		end
	end
	beam, from, to = nil, nil, nil
end

local GuideController: Lifecycle.System = {
	Name = "GuideController",
	Start = start,
	Destroy = destroy,
}

return GuideController
