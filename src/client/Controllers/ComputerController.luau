--!strict
-- The backroom computer's screen (docs/BIBLE.md, Dec 2): the supplier's catalog with an Order button per line,
-- what's on the truck, new product lines, the bank credit line, and staff to hire. The server opens it (the
-- ShopComputer attribute changes when the player uses the computer's prompt), fills it from the Shop snapshot
-- and does every check and charge; the screen only sends Order, AddLine, Borrow and Hire requests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local config = ReplicatedStorage:WaitForChild("Config")
local utils = ReplicatedStorage:WaitForChild("Utils")
config:WaitForChild("Currency")
config:WaitForChild("Theme")
utils:WaitForChild("FormatCoins")
utils:WaitForChild("HudLayout")
ReplicatedStorage:WaitForChild("LoopClient")

local Currency = require(ReplicatedStorage.Config.Currency)
local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local Theme = require(ReplicatedStorage.Config.Theme)
local formatCoins = require(ReplicatedStorage.Utils.FormatCoins)
local HudLayout = require(ReplicatedStorage.Utils.HudLayout)

local LOOP_ID = "Shop"
local CONNECT_TIMEOUT_SECONDS = 60
local SPEC = HudLayout.ComputerPanel

type Snapshot = { [string]: any }

local gui: ScreenGui? = nil
local panel: Frame? = nil
local headerTitle: TextLabel? = nil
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

local function textBounds(parent: Instance, minSize: number, maxSize: number)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = minSize
	limit.MaxTextSize = maxSize
	limit.Parent = parent
end

local function text(
	parent: Instance,
	value: string,
	size: UDim2,
	position: UDim2,
	maxSize: number?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.FontFace = Theme.Fonts.Bold
	label.TextColor3 = Theme.Roles.Text
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = value
	textBounds(label, 11, maxSize or 17)
	label.Parent = parent
	return label
end

local function sectionHeading(parent: Instance, labelText: string, order: number)
	local heading = Instance.new("TextLabel")
	heading.LayoutOrder = order
	heading.Size = UDim2.new(1, -6, 0, 22)
	heading.BackgroundTransparency = 1
	heading.FontFace = Theme.Fonts.Bold
	heading.TextColor3 = Theme.Roles.MutedText
	heading.TextSize = 14
	heading.TextXAlignment = Enum.TextXAlignment.Left
	heading.Text = labelText
	heading.Parent = parent
end

local function rowButton(
	parent: Instance,
	labelText: string,
	color: Color3,
	textColor: Color3,
	enabled: boolean,
	onPress: () -> ()
)
	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -6, 0.5, 0)
	button.Size = UDim2.new(0.28, 0, 0, SPEC.RowButtonHeight)
	button.BackgroundColor3 = color
	button.TextColor3 = textColor
	button.FontFace = Theme.Fonts.Bold
	button.TextScaled = true
	button.TextWrapped = true
	button.AutoButtonColor = enabled
	button.Text = labelText
	corner(button)
	local minLimit = Instance.new("UISizeConstraint")
	minLimit.MinSize = Vector2.new(SPEC.RowButtonMinWidth, SPEC.RowButtonHeight)
	minLimit.Parent = button
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = button
	textBounds(button, 11, 16)
	button.Activated:Connect(function()
		if enabled then
			onPress()
		end
	end)
	button.Parent = parent
end

local function syncModal(open: boolean)
	local player = Players.LocalPlayer
	if not player then
		return
	end
	if open then
		if player:GetAttribute(HudLayout.ModalAttribute) ~= "Computer" then
			player:SetAttribute(HudLayout.ModalAttribute, "Computer")
		end
	elseif player:GetAttribute(HudLayout.ModalAttribute) == "Computer" then
		player:SetAttribute(HudLayout.ModalAttribute, "")
	end
end

local function closePanel()
	local frame = panel
	if frame then
		frame.Visible = false
	end
	syncModal(false)
end

local function refreshHeader()
	local title = headerTitle
	local player = Players.LocalPlayer
	if not title or not player then
		return
	end
	local coins = player:GetAttribute("Coins")
	if type(coins) == "number" then
		title.Text = `Computer · {formatCoins(coins)} {Currency.Name}`
	else
		title.Text = "Computer · order stock, hire staff"
	end
end

local function render()
	local rows, truckLabel, snapshot = list, truck, latest
	if not rows or not truckLabel or not snapshot then
		return
	end
	refreshHeader()
	for _, child in rows:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end

	local order = 1
	local nextLine = snapshot.NextLine
	if type(nextLine) == "table" then
		sectionHeading(rows, "NEW PRODUCT", order)
		order += 1
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		order += 1
		row.Size = UDim2.new(1, -6, 0, SPEC.RowHeight)
		row.BackgroundColor3 = Theme.Roles.Card
		corner(row)
		text(row, `Add: {nextLine.Name}`, UDim2.new(0.66, -12, 0.72, 0), UDim2.new(0, 10, 0.14, 0))
		local line = nextLine.Line
		rowButton(row, `Add · {nextLine.Cost}`, Theme.Roles.Coin, Theme.Roles.Text, true, function()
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
		sectionHeading(rows, "BANK CREDIT LINE", order)
		order += 1
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		order += 1
		row.Size = UDim2.new(1, -6, 0, SPEC.RowHeight)
		row.BackgroundColor3 = Theme.Roles.Card
		corner(row)
		text(
			row,
			`Borrow {credit.Step} (repay {credit.Repay} on Payment Day)`,
			UDim2.new(0.66, -12, 0.5, 0),
			UDim2.new(0, 10, 0.08, 0),
			15
		)
		local used = text(
			row,
			`borrowed {credit.Drawn} of {credit.Limit}`,
			UDim2.new(0.64, -12, 0.36, 0),
			UDim2.new(0, 10, 0.58, 0),
			13
		)
		used.TextColor3 = Theme.Roles.MutedText
		local room = credit.Drawn + credit.Step <= credit.Limit
		rowButton(
			row,
			if room then `Borrow · {credit.Step}` else "Limit reached",
			if room then Theme.Roles.Confirm else Theme.Roles.MutedText,
			Theme.Roles.ConfirmText,
			room,
			function()
				local joined = connection
				if joined then
					joined:Request("Borrow")
				end
			end
		)
		row.Parent = rows
	end

	local catalog = if type(snapshot.Catalog) == "table" then snapshot.Catalog else {}
	if #catalog > 0 then
		sectionHeading(rows, "SUPPLIER STOCK & SUPPLIES", order)
		order += 1
		for _, item in catalog do
			local row = Instance.new("Frame")
			row.LayoutOrder = order
			order += 1
			row.Size = UDim2.new(1, -6, 0, SPEC.RowHeight)
			row.BackgroundColor3 = Theme.Roles.Card
			corner(row)
			text(
				row,
				`{item.Name} ×{item.Units}`,
				UDim2.new(0.66, -12, 0.5, 0),
				UDim2.new(0, 10, 0.08, 0),
				16
			)
			local have = text(
				row,
				`in backroom: {item.InStock}`,
				UDim2.new(0.64, -12, 0.36, 0),
				UDim2.new(0, 10, 0.58, 0),
				13
			)
			have.TextColor3 = Theme.Roles.MutedText
			local line = item.Line
			rowButton(
				row,
				`Order · {item.Cost}`,
				Theme.Roles.Confirm,
				Theme.Roles.ConfirmText,
				true,
				function()
					local joined = connection
					if joined then
						joined:Request("Order", line)
					end
				end
			)
			row.Parent = rows
		end
	end

	local staff = if type(snapshot.Staff) == "table" then snapshot.Staff else {}
	if #staff > 0 then
		sectionHeading(rows, "HIRE STAFF", order)
		order += 1
		for _, member in staff do
			local row = Instance.new("Frame")
			row.LayoutOrder = order
			order += 1
			row.Size = UDim2.new(1, -6, 0, SPEC.RowHeight)
			row.BackgroundColor3 = Theme.Roles.Card
			corner(row)
			text(
				row,
				`Hire a {string.lower(member.Name)}`,
				UDim2.new(0.66, -12, 0.72, 0),
				UDim2.new(0, 10, 0.14, 0)
			)
			local role = member.Role
			local canHire = not member.Hired
			rowButton(
				row,
				if member.Hired then "Hired" else `Hire · {member.Cost}`,
				if member.Hired then Theme.Roles.MutedText else Theme.Roles.Confirm,
				Theme.Roles.ConfirmText,
				canHire,
				function()
					local joined = connection
					if joined then
						joined:Request("Hire", role)
					end
				end
			)
			row.Parent = rows
		end
	end

	local upgrades = if type(snapshot.Upgrades) == "table" then snapshot.Upgrades else {}
	if #upgrades > 0 then
		sectionHeading(rows, "SHOP UPGRADES", order)
		order += 1
		for _, upgrade in upgrades do
			local row = Instance.new("Frame")
			row.LayoutOrder = order
			order += 1
			row.Size = UDim2.new(1, -6, 0, SPEC.RowHeight)
			row.BackgroundColor3 = Theme.Roles.Card
			corner(row)
			text(row, upgrade.Name, UDim2.new(0.66, -12, 0.5, 0), UDim2.new(0, 10, 0.08, 0), 16)
			if type(upgrade.Description) == "string" and upgrade.Description ~= "" then
				local detail = text(
					row,
					upgrade.Description,
					UDim2.new(0.64, -12, 0.36, 0),
					UDim2.new(0, 10, 0.58, 0),
					13
				)
				detail.TextColor3 = Theme.Roles.MutedText
			end
			local key = upgrade.Key
			local canBuy = not upgrade.Owned
			rowButton(
				row,
				if upgrade.Owned then "Owned" else `Buy · {upgrade.Cost}`,
				if upgrade.Owned then Theme.Roles.MutedText else Theme.Roles.Coin,
				if upgrade.Owned then Theme.Roles.ConfirmText else Theme.Roles.Text,
				canBuy,
				function()
					local joined = connection
					if joined then
						joined:Request("BuyShopUpgrade", key)
					end
				end
			)
			row.Parent = rows
		end
	end

	local pending = if type(snapshot.Pending) == "table" then snapshot.Pending else {}
	if #pending == 0 then
		truckLabel.Text = "Nothing on the truck"
	else
		local names = {}
		for _, item in pending do
			table.insert(names, `{item.Name} ({math.ceil(item.Seconds)} s)`)
		end
		truckLabel.Text = `On the truck: {table.concat(names, ", ")}`
	end
end

local function build(playerGui: Instance)
	local screen = Instance.new("ScreenGui")
	screen.Name = "Computer"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ClipToDeviceSafeArea = true
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = HudLayout.DisplayOrder.Computer

	local frame = Instance.new("Frame")
	frame.Name = "ComputerPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(SPEC.WidthScale, SPEC.HeightScale)
	frame.BackgroundColor3 = Theme.Roles.Panel
	frame.Active = true
	frame.Visible = false
	corner(frame)
	stroke(frame)
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MinSize = Vector2.new(SPEC.MinWidth, SPEC.MinHeight)
	sizeLimit.MaxSize = Vector2.new(SPEC.MaxWidth, SPEC.MaxHeight)
	sizeLimit.Parent = frame
	frame.Parent = screen

	local title = text(
		frame,
		"Computer · order stock, hire staff",
		UDim2.new(1, -(SPEC.CloseSize + SPEC.Padding * 2 + 8), 0, SPEC.CloseSize),
		UDim2.fromOffset(SPEC.Padding, 6),
		22
	)
	title.FontFace = Theme.Fonts.Title

	local close = Instance.new("TextButton")
	close.Name = "CloseComputer"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 6)
	close.Size = UDim2.fromOffset(SPEC.CloseSize, SPEC.CloseSize)
	close.BackgroundColor3 = Theme.Roles.Wrong
	close.TextColor3 = Theme.Roles.ConfirmText
	close.FontFace = Theme.Fonts.Bold
	close.TextSize = 24
	close.Text = "×"
	corner(close)
	close.Activated:Connect(closePanel)
	close.Parent = frame

	local rows = Instance.new("ScrollingFrame")
	rows.Name = "Rows"
	rows.Position = UDim2.fromOffset(SPEC.Padding, SPEC.HeaderHeight)
	rows.Size = UDim2.new(1, -SPEC.Padding * 2, 1, -(SPEC.HeaderHeight + SPEC.FooterHeight + 4))
	rows.BackgroundTransparency = 1
	rows.BorderSizePixel = 0
	rows.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rows.CanvasSize = UDim2.new()
	rows.ScrollingDirection = Enum.ScrollingDirection.Y
	rows.ScrollBarThickness = 6
	rows.ScrollBarImageColor3 = Theme.Roles.MutedText
	rows.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = rows
	rows.Parent = frame

	local truckLabel = text(
		frame,
		"",
		UDim2.new(1, -SPEC.Padding * 2, 0, SPEC.FooterHeight - 8),
		UDim2.new(0, SPEC.Padding, 1, -(SPEC.FooterHeight - 2)),
		14
	)
	truckLabel.TextColor3 = Theme.Roles.MutedText

	screen.Parent = playerGui
	gui = screen
	panel = frame
	headerTitle = title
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
			if not frame then
				return
			end
			if not HudLayout.CanOpenModal(player:GetAttribute(HudLayout.ModalAttribute), "Computer") then
				return
			end
			frame.Visible = true
			syncModal(true)
			render()
		end)
	)
	table.insert(
		connections,
		player:GetAttributeChangedSignal(HudLayout.ModalAttribute):Connect(function()
			local frame = panel
			if frame and frame.Visible and player:GetAttribute(HudLayout.ModalAttribute) ~= "Computer" then
				frame.Visible = false
			end
		end)
	)
	table.insert(
		connections,
		player:GetAttributeChangedSignal("Coins"):Connect(function()
			local frame = panel
			if frame and frame.Visible then
				refreshHeader()
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			local frame = panel
			if gameProcessed or not frame or not frame.Visible then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
				closePanel()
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
	syncModal(false)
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
		headerTitle = nil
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
