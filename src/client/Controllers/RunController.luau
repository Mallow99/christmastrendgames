--!strict
-- The run on screen (docs/BIBLE.md, Dec 3), from the Shop snapshot's Run block:
--   Season:    a badge with the date and what's owed on Payment Day (red in the last three weeks).
--   OffSeason: the Payment Day summary, off-season upgrades, warehouse production, and "Open next season".
--   Bankrupt:  how far the run got, Legacy earned, permanent unlocks to buy, and Solo / Partner restart.
--   Start:     a plain start panel while Config/Shop.Run.BasicStartButton is on (replaced when an
--              OpeningController owns that phase).
-- The server decides everything; buttons only send StartRun, OpenSeason, BuyUpgrade, SetProduction and BuyUnlock.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local config = ReplicatedStorage:WaitForChild("Config")
local utils = ReplicatedStorage:WaitForChild("Utils")
config:WaitForChild("Currency")
config:WaitForChild("Shop")
config:WaitForChild("Theme")
utils:WaitForChild("HudLayout")
ReplicatedStorage:WaitForChild("LoopClient")

local Currency = require(ReplicatedStorage.Config.Currency)
local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local Shop = require(ReplicatedStorage.Config.Shop)
local Theme = require(ReplicatedStorage.Config.Theme)
local HudLayout = require(ReplicatedStorage.Utils.HudLayout)

local LOOP_ID = "Shop"
local CONNECT_TIMEOUT_SECONDS = 60
local RUN_PANEL = HudLayout.RunPanel

type Snapshot = { [string]: any }

local gui: ScreenGui? = nil
local badge: TextLabel? = nil
local panel: Frame? = nil
local body: ScrollingFrame? = nil
local connection: LoopClient.Connection? = nil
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

local function line(parent: Instance, text: string, order: number, isTitle: boolean?): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.new(1, 0, 0, if isTitle then 34 else 22)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.FontFace = if isTitle then Theme.Fonts.Title else Theme.Fonts.Bold
	label.TextColor3 = Theme.Roles.Text
	label.TextSize = if isTitle then 26 else 16
	label.TextWrapped = true
	label.Text = text
	label.Parent = parent
	return label
end

local function button(parent: Instance, text: string, order: number, enabled: boolean, onPress: () -> ())
	local press = Instance.new("TextButton")
	press.LayoutOrder = order
	press.Size = UDim2.new(1, 0, 0, RUN_PANEL.ButtonHeight)
	press.BackgroundColor3 = if enabled then Theme.Roles.Confirm else Theme.Roles.MutedText
	press.TextColor3 = Theme.Roles.ConfirmText
	press.FontFace = Theme.Fonts.Bold
	press.TextScaled = true
	press.TextWrapped = true
	press.AutoButtonColor = enabled
	press.Text = text
	corner(press)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = press
	textBounds(press, 12, 18)
	press.Activated:Connect(function()
		if enabled then
			onPress()
		end
	end)
	press.Parent = parent
end

local function request(action: string, payload: any?)
	local joined = connection
	if joined then
		joined:Request(action, payload)
	end
end

local function syncModal(open: boolean)
	local player = Players.LocalPlayer
	if not player then
		return
	end
	if open then
		if player:GetAttribute(HudLayout.ModalAttribute) ~= "Run" then
			player:SetAttribute(HudLayout.ModalAttribute, "Run")
		end
	elseif player:GetAttribute(HudLayout.ModalAttribute) == "Run" then
		player:SetAttribute(HudLayout.ModalAttribute, "")
	end
end

local function positionBadge()
	local screen, label = gui, badge
	if not screen or not label then
		return
	end
	local rect = HudLayout.CalendarRect(screen.AbsoluteSize.X)
	if rect.Compact then
		label.AnchorPoint = Vector2.new(0, 0)
		label.Position = UDim2.fromOffset(rect.X, rect.Y)
		label.Size = UDim2.new(1, -HudLayout.Margin * 2, 0, rect.Height)
	else
		label.AnchorPoint = Vector2.new(1, 0)
		label.Position = UDim2.new(1, -HudLayout.Margin, 0, rect.Y)
		label.Size = UDim2.fromOffset(rect.Width, rect.Height)
	end
end

local function render(snapshot: Snapshot?)
	local label, frame, content = badge, panel, body
	if not label or not frame or not content then
		return
	end
	if not snapshot or type(snapshot.Run) ~= "table" then
		label.Visible = false
		frame.Visible = false
		syncModal(false)
		return
	end
	local runView = snapshot.Run
	for _, child in content:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	local phase = runView.Phase
	label.Visible = phase == "Season"
	if phase == "Season" then
		local who = if type(snapshot.Helping) == "string"
			then `Helping {snapshot.Helping} · `
			elseif type(snapshot.Partner) == "string" then `With {snapshot.Partner} · `
			else ""
		label.Text = `{who}{runView.Month} {runView.Day} · owe {runView.Owed} by Payment Day`
		label.BackgroundColor3 = if runView.Warning then Theme.Roles.Wrong else Theme.Roles.Panel
		label.TextColor3 = if runView.Warning then Theme.Roles.ConfirmText else Theme.Roles.Text
	end

	local summary = runView.Summary
	local modalVisible = false
	if phase == "OffSeason" and type(summary) == "table" then
		line(content, "Payment Day!", 1, true)
		line(content, `You paid the bank {summary.Owed} {Currency.Name} and kept {summary.After}.`, 2)
		line(content, `Year {runView.Year + 1} will owe {runView.NextOwed}.`, 3)
		local order = 4
		-- The big buy on offer: pay now, or borrow it from the bank.
		local upgrade = runView.NextUpgrade
		if type(upgrade) == "table" then
			local key = upgrade.Key
			line(content, `Next big buy: {upgrade.Name}`, order)
			button(content, `Buy · {upgrade.Cost} {Currency.Name}`, order + 1, true, function()
				request("BuyUpgrade", { Key = key })
			end)
			button(
				content,
				`Borrow it · {upgrade.Installment} a year for {upgrade.Years} years`,
				order + 2,
				true,
				function()
					request("BuyUpgrade", { Key = key, Borrow = true })
				end
			)
			order += 3
		end
		-- What each warehouse makes next year: press to switch to the next gift line.
		local gifts = {}
		for _, entry in snapshot.Lines or {} do
			if entry.Kind == "Gift" then
				table.insert(gifts, entry)
			end
		end
		for _, warehouse in runView.Warehouses or {} do
			local current = 0
			for index, entry in gifts do
				if entry.Key == warehouse.Line then
					current = index
				end
			end
			local name = if current > 0 then gifts[current].Name else "best seller"
			local nextGift = gifts[current % math.max(1, #gifts) + 1]
			local key = warehouse.Key
			button(content, `Warehouse makes: {name} ▸`, order, nextGift ~= nil, function()
				if nextGift then
					request("SetProduction", { Warehouse = key, Line = nextGift.Key })
				end
			end)
			order += 1
		end
		button(content, "Open next season", order, true, function()
			request("OpenSeason")
		end)
		modalVisible = true
	elseif phase == "Bankrupt" then
		line(content, "Bankrupt", 1, true)
		if type(summary) == "table" then
			line(content, `The bank wanted {summary.Owed} {Currency.Name} in year {summary.Year}.`, 2)
			line(content, `Legacy earned: {summary.Legacy}. You have {runView.Legacy}.`, 3)
		end
		local order = 4
		for _, unlock in runView.Unlocks or {} do
			local affordable = not unlock.Owned and runView.Legacy >= unlock.Cost
			local text = if unlock.Owned then `{unlock.Name} ✓` else `{unlock.Name} · {unlock.Cost} Legacy`
			local key = unlock.Key
			button(content, text, order, affordable, function()
				request("BuyUnlock", key)
			end)
			order += 1
		end
		button(content, "Start a new business (Solo)", order, true, function()
			request("StartRun", { Mode = "Solo" })
		end)
		button(content, "Start with a Partner", order + 1, true, function()
			request("StartRun", { Mode = "Partner" })
		end)
		modalVisible = true
	elseif phase == "Start" and Shop.Run.BasicStartButton then
		line(content, "Gift Wrap Rush", 1, true)
		line(content, `The bank will lend you {Shop.Run.OpeningLoan} {Currency.Name} to open your shop.`, 2)
		button(content, "Start Solo", 3, true, function()
			request("StartRun", { Mode = "Solo" })
		end)
		button(content, "Start with a Partner", 4, true, function()
			request("StartRun", { Mode = "Partner" })
		end)
		line(content, "A friend in this server can join at your front door.", 5)
		modalVisible = true
	end

	frame.Visible = modalVisible
	syncModal(modalVisible)
end

local function build(playerGui: Instance)
	local screen = Instance.new("ScreenGui")
	screen.Name = "Run"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ClipToDeviceSafeArea = true
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = HudLayout.DisplayOrder.Run

	local label = Instance.new("TextLabel")
	label.Name = "Calendar"
	label.AnchorPoint = Vector2.new(1, 0)
	label.Position = UDim2.new(1, -HudLayout.Margin, 0, HudLayout.HeaderTop)
	label.Size = UDim2.fromOffset(HudLayout.CalendarMaxWidth, HudLayout.CalendarHeight)
	label.BackgroundColor3 = Theme.Roles.Panel
	label.TextColor3 = Theme.Roles.Text
	label.FontFace = Theme.Fonts.Bold
	label.TextScaled = true
	label.Visible = false
	corner(label)
	stroke(label)
	local badgePad = Instance.new("UIPadding")
	badgePad.PaddingLeft = UDim.new(0, 10)
	badgePad.PaddingRight = UDim.new(0, 10)
	badgePad.PaddingTop = UDim.new(0, 4)
	badgePad.PaddingBottom = UDim.new(0, 4)
	badgePad.Parent = label
	textBounds(label, 11, 16)
	label.Parent = screen

	local frame = Instance.new("Frame")
	frame.Name = "RunPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(RUN_PANEL.WidthScale, RUN_PANEL.HeightScale)
	frame.BackgroundColor3 = Theme.Roles.Panel
	frame.Active = true
	frame.Visible = false
	corner(frame)
	stroke(frame)
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MinSize = Vector2.new(RUN_PANEL.MinWidth, RUN_PANEL.MinHeight)
	sizeLimit.MaxSize = Vector2.new(RUN_PANEL.MaxWidth, RUN_PANEL.MaxHeight)
	sizeLimit.Parent = frame
	frame.Parent = screen

	local padding = RUN_PANEL.Padding
	local content = Instance.new("ScrollingFrame")
	content.Name = "Body"
	content.Position = UDim2.fromOffset(padding, padding)
	content.Size = UDim2.new(1, -padding * 2, 1, -padding * 2)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.CanvasSize = UDim2.new()
	content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	content.ScrollingDirection = Enum.ScrollingDirection.Y
	content.ScrollBarThickness = 6
	content.ScrollBarImageColor3 = Theme.Roles.MutedText
	content.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = content
	content.Parent = frame

	screen.Parent = playerGui
	gui = screen
	badge = label
	panel = frame
	body = content

	positionBadge()
	table.insert(connections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(positionBadge))
end

-- Optional feature: runs on its own thread so an error shows in Output without stopping the Lifecycle.
local function run()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	if destroyed then
		return
	end
	build(playerGui)
	local joined = LoopClient.Connect(LOOP_ID, function(snapshot)
		render(snapshot)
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
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if gui then
		gui:Destroy()
		gui = nil
		badge = nil
		panel = nil
		body = nil
	end
end

local RunController: Lifecycle.System = {
	Name = "RunController",
	Start = start,
	Destroy = destroy,
}

return RunController
