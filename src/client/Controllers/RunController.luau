--!strict
-- The run on screen (docs/BIBLE.md, Dec 3), from the Shop snapshot's Run block:
--   Season:    a badge with the date and what's owed on Payment Day (red in the last three weeks).
--   OffSeason: the Payment Day summary and "Open next season".
--   Bankrupt:  how far the run got, Legacy earned, permanent unlocks to buy, and "Start a new business".
--   Start:     a plain "Start Solo" button while Config/Shop.Run.BasicStartButton is on (the real start screen
--              and loan letter are ChatGPT's OpeningController).
-- The server decides everything; buttons only send StartRun, OpenSeason and BuyUnlock requests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local config = ReplicatedStorage:WaitForChild("Config")
config:WaitForChild("Shop")
config:WaitForChild("Theme")
ReplicatedStorage:WaitForChild("LoopClient")

local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local Shop = require(ReplicatedStorage.Config.Shop)
local Theme = require(ReplicatedStorage.Config.Theme)

local LOOP_ID = "Shop"
local CONNECT_TIMEOUT_SECONDS = 60
local PANEL_SIZE = UDim2.fromOffset(440, 470)
local BADGE_SIZE = UDim2.fromOffset(380, 34)
local ROW_HEIGHT = 40
local PADDING = 14

type Snapshot = { [string]: any }

local gui: ScreenGui? = nil
local badge: TextLabel? = nil
local panel: Frame? = nil
local body: Frame? = nil
local connection: LoopClient.Connection? = nil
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

local function line(parent: Instance, text: string, order: number, height: number?): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.new(1, 0, 0, height or 28)
	label.BackgroundTransparency = 1
	label.FontFace = Theme.Fonts.Bold
	label.TextColor3 = Theme.Roles.Text
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = text
	label.Parent = parent
	return label
end

local function button(parent: Instance, text: string, order: number, enabled: boolean, onPress: () -> ())
	local press = Instance.new("TextButton")
	press.LayoutOrder = order
	press.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	press.BackgroundColor3 = if enabled then Theme.Roles.Confirm else Theme.Roles.MutedText
	press.TextColor3 = Theme.Roles.ConfirmText
	press.FontFace = Theme.Fonts.Bold
	press.TextScaled = true
	press.AutoButtonColor = enabled
	press.Text = text
	corner(press)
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

local function render(snapshot: Snapshot?)
	local label, frame, content = badge, panel, body
	if not label or not frame or not content then
		return
	end
	if not snapshot or type(snapshot.Run) ~= "table" then
		label.Visible = false
		frame.Visible = false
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
	if phase == "OffSeason" and type(summary) == "table" then
		line(content, "Payment Day!", 1, 40).FontFace = Theme.Fonts.Title
		line(content, `You paid the bank {summary.Owed} Bucks and kept {summary.After}.`, 2)
		line(content, `Year {runView.Year + 1} will owe {runView.NextOwed}.`, 3)
		local order = 4
		-- The big buy on offer: pay now, or borrow it from the bank.
		local upgrade = runView.NextUpgrade
		if type(upgrade) == "table" then
			local key = upgrade.Key
			line(content, `Next big buy: {upgrade.Name}`, order)
			button(content, `Buy · {upgrade.Cost} Bucks`, order + 1, true, function()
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
		frame.Visible = true
	elseif phase == "Bankrupt" then
		line(content, "Bankrupt", 1, 40).FontFace = Theme.Fonts.Title
		if type(summary) == "table" then
			line(content, `The bank wanted {summary.Owed} Bucks in year {summary.Year}.`, 2)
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
		button(content, "Start a new business", order, true, function()
			request("StartRun", { Mode = "Solo" })
		end)
		frame.Visible = true
	elseif phase == "Start" and Shop.Run.BasicStartButton then
		line(content, "Gift Wrap Rush", 1, 40).FontFace = Theme.Fonts.Title
		line(content, `The bank will lend you {Shop.Run.OpeningLoan} Bucks to open your shop.`, 2)
		button(content, "Start Solo", 3, true, function()
			request("StartRun", { Mode = "Solo" })
		end)
		button(content, "Start with a Partner", 4, true, function()
			request("StartRun", { Mode = "Partner" })
		end)
		line(content, "A friend in this server can join at your front door.", 5)
		frame.Visible = true
	else
		frame.Visible = false
	end
end

local function build(playerGui: Instance)
	local screen = Instance.new("ScreenGui")
	screen.Name = "Run"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local label = Instance.new("TextLabel")
	label.Name = "Calendar"
	label.AnchorPoint = Vector2.new(1, 0)
	label.Position = UDim2.new(1, -8, 0, 8)
	label.Size = BADGE_SIZE
	label.BackgroundColor3 = Theme.Roles.Panel
	label.TextColor3 = Theme.Roles.Text
	label.FontFace = Theme.Fonts.Bold
	label.TextScaled = true
	label.Visible = false
	corner(label)
	stroke(label)
	label.Parent = screen

	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = PANEL_SIZE
	frame.BackgroundColor3 = Theme.Roles.Panel
	frame.Visible = false
	corner(frame)
	stroke(frame)
	frame.Parent = screen

	local content = Instance.new("Frame")
	content.Position = UDim2.fromOffset(PADDING, PADDING)
	content.Size = UDim2.new(1, -PADDING * 2, 1, -PADDING * 2)
	content.BackgroundTransparency = 1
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
