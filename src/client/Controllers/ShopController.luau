--!strict
-- The walkable shop on this screen (docs/BIBLE.md, day 1). The server owns every prompt and checks who uses
-- it; this controller only (1) hides walk-up prompts in shops this player doesn't work in (their own, or one
-- they help in as a co-op partner), so the street isn't covered in other people's "Stock shelf" buttons,
-- (2) shows the server's notices ("This shelf is full") as a short toast above modals, and (3) shows the
-- first-sale tutorial hint (the ShopHint attribute) as a wrapped banner below the top HUD row.
-- Shops are Workspace.Shops.<model> with an OwnerUserId attribute (World.luau).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local config = ReplicatedStorage:WaitForChild("Config")
local utils = ReplicatedStorage:WaitForChild("Utils")
config:WaitForChild("Shop")
config:WaitForChild("Theme")
utils:WaitForChild("HudLayout")

local Lifecycle = require(ReplicatedStorage.Lifecycle)
local Shop = require(ReplicatedStorage.Config.Shop)
local Theme = require(ReplicatedStorage.Config.Theme)
local HudLayout = require(ReplicatedStorage.Utils.HudLayout)

local SHOPS_FOLDER = "Shops"
local TOAST_BOTTOM = 0.84 -- the toast's centre, as a share of the screen's height
local BANNER_PAD_X = 14
local BANNER_PAD_Y = 8

local connections: { RBXScriptConnection } = {}
local gui: ScreenGui? = nil
local toast: TextLabel? = nil
local banner: TextLabel? = nil
local shown = 0
local destroyed = false

-- The shop model (a child of Workspace.Shops) an instance belongs to.
local function shopOf(instance: Instance): Instance?
	local shops = Workspace:FindFirstChild(SHOPS_FOLDER)
	local node: Instance? = instance
	while node and node.Parent ~= shops do
		node = node.Parent
	end
	return node
end

-- Who may use a prompt on this screen (World.luau): "ForUserId" prompts are for one player; "Public" prompts
-- (the "Help out" door) are for everyone not working in the shop; the rest are for the owner and a partner.
local function visible(prompt: ProximityPrompt, shop: Instance): boolean
	local me = Players.LocalPlayer.UserId
	local member = shop:GetAttribute("OwnerUserId") == me or shop:GetAttribute("PartnerUserId") == me
	local forUser = prompt:GetAttribute("ForUserId")
	if forUser ~= nil then
		return forUser == me
	elseif prompt:GetAttribute("Public") == true then
		return not member
	end
	return member
end

-- A local change: the server never changes MaxActivationDistance after creating a prompt, so this sticks.
local function filter(instance: Instance)
	if not instance:IsA("ProximityPrompt") then
		return
	end
	local shop = shopOf(instance)
	if shop then
		instance.MaxActivationDistance = if visible(instance, shop) then Shop.World.PromptDistance else 0
	end
end

local watched: { [Instance]: boolean } = {}
local function watchShop(shop: Instance)
	if watched[shop] then
		return
	end
	watched[shop] = true
	-- A partner joining or leaving changes who sees what.
	table.insert(
		connections,
		shop:GetAttributeChangedSignal("PartnerUserId"):Connect(function()
			for _, descendant in shop:GetDescendants() do
				filter(descendant)
			end
		end)
	)
	table.insert(
		connections,
		shop.AncestryChanged:Connect(function()
			if not shop.Parent then
				watched[shop] = nil
			end
		end)
	)
end

local function watchShops(shops: Instance)
	for _, shop in shops:GetChildren() do
		watchShop(shop)
	end
	for _, descendant in shops:GetDescendants() do
		filter(descendant)
	end
	table.insert(connections, shops.ChildAdded:Connect(watchShop))
	table.insert(connections, shops.DescendantAdded:Connect(filter))
end

local function positionHint()
	local screen, label = gui, banner
	if not screen or not label then
		return
	end
	local holidayVisible = Players.LocalPlayer:GetAttribute(HudLayout.HolidayVisibleAttribute) == true
	local top = HudLayout.HintTop(screen.AbsoluteSize.X, holidayVisible)
	label.Position = UDim2.new(0.5, 0, 0, top)
end

local function styleBanner(label: TextLabel, maxWidth: number, maxHeight: number)
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.AutomaticSize = Enum.AutomaticSize.Y
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, BANNER_PAD_X)
	padding.PaddingRight = UDim.new(0, BANNER_PAD_X)
	padding.PaddingTop = UDim.new(0, BANNER_PAD_Y)
	padding.PaddingBottom = UDim.new(0, BANNER_PAD_Y)
	padding.Parent = label
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Shape.CornerRadius)
	corner.Parent = label
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = Theme.Roles.Outline
	outline.Thickness = Theme.Shape.OutlineThickness
	outline.Parent = label
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(120, 40)
	limit.MaxSize = Vector2.new(maxWidth, maxHeight)
	limit.Parent = label
end

local function build(playerGui: Instance)
	local screen = Instance.new("ScreenGui")
	screen.Name = "ShopNotices"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ClipToDeviceSafeArea = true
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = HudLayout.DisplayOrder.Notices

	local label = Instance.new("TextLabel")
	label.Name = "Toast"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, TOAST_BOTTOM)
	label.Size = UDim2.fromScale(0.84, 0)
	label.BackgroundColor3 = Theme.Roles.Panel
	label.TextColor3 = Theme.Roles.Text
	label.FontFace = Theme.Fonts.Bold
	label.TextSize = 16
	label.Text = ""
	label.Visible = false
	styleBanner(label, 460, 110)
	label.Parent = screen

	local hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.new(0.5, 0, 0, HudLayout.HintTop(800))
	hint.Size = UDim2.fromScale(0.9, 0)
	hint.BackgroundColor3 = Theme.Roles.Confirm
	hint.TextColor3 = Theme.Roles.ConfirmText
	hint.FontFace = Theme.Fonts.Bold
	hint.TextSize = 16
	hint.Text = ""
	hint.Visible = false
	styleBanner(hint, 540, 120)
	hint.Parent = screen

	screen.Parent = playerGui
	gui = screen
	toast = label
	banner = hint

	positionHint()
	table.insert(connections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(positionHint))
end

local function showHint(player: Player)
	local label = banner
	if not label then
		return
	end
	local modal = player:GetAttribute(HudLayout.ModalAttribute)
	local modalOpen = type(modal) == "string" and #modal > 0
	local text = player:GetAttribute("ShopHint")
	label.Visible = not modalOpen and type(text) == "string" and #text > 0
	label.Text = if type(text) == "string" then text else ""
end

local function showNotice(player: Player)
	local label = toast
	local text = player:GetAttribute("ShopNotice")
	if not label or type(text) ~= "string" then
		return
	end
	shown += 1
	local mine = shown
	label.Text = text
	label.Visible = true
	task.delay(Shop.World.NoticeSeconds, function()
		if shown == mine and toast == label then
			label.Visible = false
		end
	end)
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
		player:GetAttributeChangedSignal(HudLayout.HolidayVisibleAttribute):Connect(positionHint)
	)
	table.insert(
		connections,
		player:GetAttributeChangedSignal("ShopNoticeCount"):Connect(function()
			showNotice(player)
		end)
	)
	table.insert(
		connections,
		player:GetAttributeChangedSignal("ShopHint"):Connect(function()
			showHint(player)
		end)
	)
	table.insert(
		connections,
		player:GetAttributeChangedSignal(HudLayout.ModalAttribute):Connect(function()
			showHint(player)
		end)
	)
	showHint(player)
	local shops = Workspace:WaitForChild(SHOPS_FOLDER)
	if not destroyed then
		watchShops(shops)
	end
end

local function start(_self: any)
	task.spawn(run)
end

local function destroy(_self: any)
	destroyed = true
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if gui then
		gui:Destroy()
		gui = nil
		toast = nil
		banner = nil
	end
end

local ShopController: Lifecycle.System = {
	Name = "ShopController",
	Start = start,
	Destroy = destroy,
}

return ShopController
