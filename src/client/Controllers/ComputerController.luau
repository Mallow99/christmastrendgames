--!strict
-- The backroom computer's screen (docs/BIBLE.md, Dec 2): the supplier's catalog with an Order button per line,
-- what's on the truck, and staff to hire. The server opens it (the ShopComputer attribute changes when the player uses the
-- computer's prompt), fills it from the Shop snapshot (Catalog, Pending) and does every check and charge; the
-- screen only sends Order and Hire requests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local config = ReplicatedStorage:WaitForChild("Config")
config:WaitForChild("Theme")
ReplicatedStorage:WaitForChild("LoopClient")

local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local Theme = require(ReplicatedStorage.Config.Theme)

local LOOP_ID = "Shop"
local CONNECT_TIMEOUT_SECONDS = 60
local PANEL_SIZE = UDim2.fromOffset(420, 360)
local ROW_HEIGHT = 40
local PADDING = 12

type Snapshot = { [string]: any }

local gui: ScreenGui? = nil
local panel: Frame? = nil
local list: ScrollingFrame? = nil
local truck: TextLabel? = nil
local connection: LoopClient.Connection? = nil
local latest: Snapshot? = nil
local connections: { RBXScriptConnection } = {}
local destroyed = false

local function corner(parent: Instance)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, Theme.Shape.CornerRadius)
	round.Parent = parent
end

local function stroke(parent: Instance)
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = Theme.Roles.Outline
	outline.Thickness = Theme.Shape.OutlineThickness
	outline.Parent = parent
end

local function text(parent: Instance, value: string, size: UDim2, position: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.FontFace = Theme.Fonts.Bold
	label.TextColor3 = Theme.Roles.Text
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = value
	label.Parent = parent
	return label
end

local function render()
	local rows, truckLabel, snapshot = list, truck, latest
	if not rows or not truckLabel or not snapshot then
		return
	end
	for _, child in rows:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local catalog = if type(snapshot.Catalog) == "table" then snapshot.Catalog else {}
	for index, item in catalog do
		local row = Instance.new("Frame")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, -PADDING, 0, ROW_HEIGHT)
		row.BackgroundColor3 = Theme.Roles.Card
		corner(row)
		text(row, `{item.Name} ×{item.Units}`, UDim2.fromScale(0.5, 0.6), UDim2.fromScale(0.04, 0.2))
		local have =
			text(row, `have {item.InStock}`, UDim2.fromScale(0.18, 0.45), UDim2.fromScale(0.54, 0.28))
		have.TextColor3 = Theme.Roles.MutedText
		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -6, 0.5, 0)
		button.Size = UDim2.new(0.26, 0, 1, -8)
		button.BackgroundColor3 = Theme.Roles.Confirm
		button.TextColor3 = Theme.Roles.ConfirmText
		button.FontFace = Theme.Fonts.Bold
		button.TextScaled = true
		button.Text = `Order · {item.Cost}`
		corner(button)
		button.Parent = row
		local line = item.Line
		button.Activated:Connect(function()
			local joined = connection
			if joined then
				joined:Request("Order", line)
			end
		end)
		row.Parent = rows
	end
	local nextLine = snapshot.NextLine
	if type(nextLine) == "table" then
		local row = Instance.new("Frame")
		row.LayoutOrder = 0
		row.Size = UDim2.new(1, -PADDING, 0, ROW_HEIGHT)
		row.BackgroundColor3 = Theme.Roles.Card
		corner(row)
		text(row, `New product: {nextLine.Name}`, UDim2.fromScale(0.6, 0.6), UDim2.fromScale(0.04, 0.2))
		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -6, 0.5, 0)
		button.Size = UDim2.new(0.26, 0, 1, -8)
		button.BackgroundColor3 = Theme.Roles.Coin
		button.TextColor3 = Theme.Roles.Text
		button.FontFace = Theme.Fonts.Bold
		button.TextScaled = true
		button.Text = `Add · {nextLine.Cost}`
		corner(button)
		button.Parent = row
		local line = nextLine.Line
		button.Activated:Connect(function()
			local joined = connection
			if joined then
				joined:Request("AddLine", line)
			end
		end)
		row.Parent = rows
	end
	local runView = snapshot.Run
	local credit = if type(runView) == "table" then runView.Credit else nil
	if type(credit) == "table" and runView.Phase == "Season" then
		local row = Instance.new("Frame")
		row.LayoutOrder = -1
		row.Size = UDim2.new(1, -PADDING, 0, ROW_HEIGHT)
		row.BackgroundColor3 = Theme.Roles.Card
		corner(row)
		text(
			row,
			`Bank: borrow {credit.Step}, pay back {credit.Repay} on Payment Day`,
			UDim2.fromScale(0.62, 0.5),
			UDim2.fromScale(0.04, 0.08)
		)
		local used = text(
			row,
			`borrowed {credit.Drawn} of {credit.Limit}`,
			UDim2.fromScale(0.6, 0.38),
			UDim2.fromScale(0.04, 0.58)
		)
		used.TextColor3 = Theme.Roles.MutedText
		local room = credit.Drawn + credit.Step <= credit.Limit
		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -6, 0.5, 0)
		button.Size = UDim2.new(0.26, 0, 1, -8)
		button.BackgroundColor3 = if room then Theme.Roles.Confirm else Theme.Roles.MutedText
		button.TextColor3 = Theme.Roles.ConfirmText
		button.FontFace = Theme.Fonts.Bold
		button.TextScaled = true
		button.AutoButtonColor = room
		button.Text = if room then `Borrow · {credit.Step}` else "Limit reached"
		corner(button)
		button.Parent = row
		button.Activated:Connect(function()
			local joined = connection
			if joined and room then
				joined:Request("Borrow")
			end
		end)
		row.Parent = rows
	end
	local staff = if type(snapshot.Staff) == "table" then snapshot.Staff else {}
	for index, member in staff do
		local row = Instance.new("Frame")
		row.LayoutOrder = #catalog + index
		row.Size = UDim2.new(1, -PADDING, 0, ROW_HEIGHT)
		row.BackgroundColor3 = Theme.Roles.Card
		corner(row)
		text(row, `Hire a {string.lower(member.Name)}`, UDim2.fromScale(0.6, 0.6), UDim2.fromScale(0.04, 0.2))
		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -6, 0.5, 0)
		button.Size = UDim2.new(0.26, 0, 1, -8)
		button.BackgroundColor3 = if member.Hired then Theme.Roles.MutedText else Theme.Roles.Confirm
		button.TextColor3 = Theme.Roles.ConfirmText
		button.FontFace = Theme.Fonts.Bold
		button.TextScaled = true
		button.Text = if member.Hired then "Hired" else `Hire · {member.Cost}`
		button.AutoButtonColor = not member.Hired
		corner(button)
		button.Parent = row
		local role = member.Role
		button.Activated:Connect(function()
			local joined = connection
			if joined and not member.Hired then
				joined:Request("Hire", role)
			end
		end)
		row.Parent = rows
	end
	local pending = if type(snapshot.Pending) == "table" then snapshot.Pending else {}
	if #pending == 0 then
		truckLabel.Text = "Nothing on the truck"
	else
		local names = {}
		for _, order in pending do
			table.insert(names, `{order.Name} ({math.ceil(order.Seconds)} s)`)
		end
		truckLabel.Text = `On the truck: {table.concat(names, ", ")}`
	end
end

local function build(playerGui: Instance)
	local screen = Instance.new("ScreenGui")
	screen.Name = "Computer"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = PANEL_SIZE
	frame.BackgroundColor3 = Theme.Roles.Panel
	frame.Visible = false
	corner(frame)
	stroke(frame)
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(PANEL_SIZE.X.Offset, PANEL_SIZE.Y.Offset)
	sizeLimit.Parent = frame
	frame.Parent = screen

	local title = text(
		frame,
		"Computer · order stock, hire staff",
		UDim2.new(1, -60, 0, 28),
		UDim2.fromOffset(PADDING, 8)
	)
	title.FontFace = Theme.Fonts.Title

	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 8)
	close.Size = UDim2.fromOffset(32, 32)
	close.BackgroundColor3 = Theme.Roles.Wrong
	close.TextColor3 = Theme.Roles.ConfirmText
	close.FontFace = Theme.Fonts.Bold
	close.TextScaled = true
	close.Text = "×"
	corner(close)
	close.Activated:Connect(function()
		frame.Visible = false
	end)
	close.Parent = frame

	local rows = Instance.new("ScrollingFrame")
	rows.Position = UDim2.fromOffset(PADDING, 44)
	rows.Size = UDim2.new(1, -PADDING * 2, 1, -44 - 44)
	rows.BackgroundTransparency = 1
	rows.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rows.CanvasSize = UDim2.new()
	rows.ScrollBarThickness = 6
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = rows
	rows.Parent = frame

	local truckLabel = text(frame, "", UDim2.new(1, -PADDING * 2, 0, 28), UDim2.new(0, PADDING, 1, -38))
	truckLabel.TextColor3 = Theme.Roles.MutedText

	screen.Parent = playerGui
	gui = screen
	panel = frame
	list = rows
	truck = truckLabel
end

-- Optional feature: runs on its own thread so an error shows in Output without stopping the Lifecycle.
local function run()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	if destroyed then
		return
	end
	build(playerGui)
	table.insert(
		connections,
		player:GetAttributeChangedSignal("ShopComputer"):Connect(function()
			local frame = panel
			if frame then
				frame.Visible = true
				render()
			end
		end)
	)
	local joined = LoopClient.Connect(LOOP_ID, function(snapshot)
		latest = snapshot
		local frame = panel
		if frame and frame.Visible then
			render()
		end
	end, CONNECT_TIMEOUT_SECONDS)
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
	for _, item in connections do
		item:Disconnect()
	end
	table.clear(connections)
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if gui then
		gui:Destroy()
		gui = nil
		panel = nil
		list = nil
		truck = nil
	end
end

local ComputerController: Lifecycle.System = {
	Name = "ComputerController",
	Start = start,
	Destroy = destroy,
}

return ComputerController
