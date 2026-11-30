--!strict
-- Counts down the walkable holiday window against the synced server clock.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local config = ReplicatedStorage:WaitForChild("Config")
config:WaitForChild("Theme")
local utils = ReplicatedStorage:WaitForChild("Utils")
utils:WaitForChild("Countdown")
utils:WaitForChild("HudLayout")
ReplicatedStorage:WaitForChild("LoopClient")

local Countdown = require(ReplicatedStorage.Utils.Countdown)
local HudLayout = require(ReplicatedStorage.Utils.HudLayout)
local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local Theme = require(ReplicatedStorage.Config.Theme)

local LOOP_ID = "Shop"
local CONNECT_TIMEOUT_SECONDS = 60
local REFRESH_SECONDS = 1
local PADDING = 14

local gui: ScreenGui? = nil
local badge: TextLabel? = nil
local connection: LoopClient.Connection? = nil
local latest: (Countdown.Holiday & { LimitedName: string? })? = nil
local connections: { RBXScriptConnection } = {}
local destroyed = false

local function refresh()
	local label = badge
	if not label then
		return
	end
	local player = Players.LocalPlayer
	local modal = player:GetAttribute(HudLayout.ModalAttribute)
	local limitedName = if latest then latest.LimitedName else nil
	local text = if modal == nil or modal == ""
		then Countdown.Label(latest, Workspace:GetServerTimeNow(), limitedName)
		else nil
	local visible = text ~= nil
	if label.Visible ~= visible then
		label.Visible = visible
		player:SetAttribute(HudLayout.HolidayVisibleAttribute, if visible then true else nil)
	end
	if text then
		label.Text = text
		label.BackgroundColor3 = if limitedName then Theme.Palette.Cranberry else Theme.Palette.Pine
	end
end

local function build(playerGui: Instance)
	local screen = Instance.new("ScreenGui")
	screen.Name = "HolidayCountdown"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ClipToDeviceSafeArea = true
	screen.DisplayOrder = HudLayout.DisplayOrder.Holiday
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local label = Instance.new("TextLabel")
	label.Name = "Badge"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, HudLayout.HolidayHeight)
	label.BackgroundColor3 = Theme.Palette.Pine
	label.TextColor3 = Theme.Roles.ConfirmText
	label.FontFace = Theme.Fonts.Bold
	label.TextSize = 15
	label.Text = ""
	label.Visible = false
	label.Parent = screen

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, PADDING)
	padding.PaddingRight = UDim.new(0, PADDING)
	padding.Parent = label
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = label
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = Theme.Roles.Outline
	outline.Thickness = Theme.Shape.OutlineThickness
	outline.Transparency = 0.6
	outline.Parent = label

	screen.Parent = playerGui
	gui = screen
	badge = label

	local function position()
		label.Position = UDim2.new(0.5, 0, 0, HudLayout.HintTop(screen.AbsoluteSize.X))
	end
	position()
	table.insert(connections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(position))
end

-- Optional feature: everything runs on its own thread, so an error here shows in Output but can't stop the
-- client Lifecycle (which tears down every controller when a Start fails).
local function run()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	if destroyed then
		return
	end
	build(playerGui)
	table.insert(connections, player:GetAttributeChangedSignal(HudLayout.ModalAttribute):Connect(refresh))

	local joined = LoopClient.Connect(LOOP_ID, function(snapshot)
		latest = if snapshot then snapshot.Holiday else nil
		refresh()
	end, CONNECT_TIMEOUT_SECONDS)
	if destroyed then
		if joined then
			joined:Disconnect()
		end
		return
	end
	connection = joined

	-- The text counts down between snapshots; snapshots only arrive when something changes.
	while connection and not destroyed do
		refresh()
		task.wait(REFRESH_SECONDS)
	end
end

local function start(_self: any)
	task.spawn(run)
end

local function destroy(_self: any)
	destroyed = true
	if connection then
		connection:Disconnect()
		connection = nil
	end
	for _, signal in connections do
		signal:Disconnect()
	end
	table.clear(connections)
	if badge and badge.Visible then
		Players.LocalPlayer:SetAttribute(HudLayout.HolidayVisibleAttribute, nil)
	end
	if gui then
		gui:Destroy()
		gui = nil
		badge = nil
	end
	latest = nil
end

local HolidayController: Lifecycle.System = {
	Name = "HolidayController",
	Start = start,
	Destroy = destroy,
}

return HolidayController
