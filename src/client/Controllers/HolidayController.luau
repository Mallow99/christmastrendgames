--!strict
-- H3 countdown: a small badge at the top centre while the holiday window is open, reading "Holiday event ·
-- ends in 4d 7h", or "Limited · Sleigh Parcel · ends in …" while the current ticket only exists during the
-- event. It reads the Gift Shop snapshot's Holiday block ({ Open, EndsAt }) through its own LoopClient
-- connection and the synced server clock; the server alone decides what is on offer.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local config = ReplicatedStorage:WaitForChild("Config")
config:WaitForChild("Recipes")
config:WaitForChild("Theme")
ReplicatedStorage:WaitForChild("Utils"):WaitForChild("Countdown")
ReplicatedStorage:WaitForChild("LoopClient")

local Countdown = require(ReplicatedStorage.Utils.Countdown)
local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local Recipes = require(ReplicatedStorage.Config.Recipes)
local Theme = require(ReplicatedStorage.Config.Theme)

local LOOP_ID = "GiftShop"
local CONNECT_TIMEOUT_SECONDS = 60
local REFRESH_SECONDS = 1
local HOLIDAY_UNLOCK = "Holiday"
local TOP_OFFSET = 8
local HEIGHT = 30
local PADDING = 14

type Snapshot = { [string]: any }

local gui: ScreenGui? = nil
local badge: TextLabel? = nil
local connection: LoopClient.Connection? = nil
local latest: Snapshot? = nil
local destroyed = false

local function limitedName(snapshot: Snapshot): string?
	local order = snapshot.Order
	local recipe = if type(order) == "table" then Recipes.ByKey[order.Recipe] else nil
	if recipe and recipe.Unlock == HOLIDAY_UNLOCK then
		return recipe.Name
	end
	return nil
end

local function refresh()
	local label = badge
	if not label then
		return
	end
	local snapshot = latest
	local text = if snapshot
		then Countdown.Label(snapshot.Holiday, Workspace:GetServerTimeNow(), limitedName(snapshot))
		else nil
	label.Visible = text ~= nil
	if text then
		label.Text = text
		local limited = snapshot ~= nil and limitedName(snapshot) ~= nil
		label.BackgroundColor3 = if limited then Theme.Palette.Cranberry else Theme.Palette.Pine
	end
end

local function build(playerGui: Instance)
	local screen = Instance.new("ScreenGui")
	screen.Name = "HolidayCountdown"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local label = Instance.new("TextLabel")
	label.Name = "Badge"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, TOP_OFFSET)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, HEIGHT)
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

	task.spawn(function()
		local joined = LoopClient.Connect(LOOP_ID, function(snapshot)
			latest = snapshot
			refresh()
		end, CONNECT_TIMEOUT_SECONDS)
		if destroyed then
			if joined then
				joined:Disconnect()
			end
			return
		end
		connection = joined
	end)

	-- The text counts down between snapshots; snapshots only arrive when something changes.
	while not destroyed do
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
	if gui then
		gui:Destroy()
		gui = nil
		badge = nil
	end
end

local HolidayController: Lifecycle.System = {
	Name = "HolidayController",
	Start = start,
	Destroy = destroy,
}

return HolidayController
