--!strict

type Offer = typeof(require(game:GetService("ReplicatedStorage").Config.Offers)[1])

type ChargeDisplay = {
	AttributeName: string,
	Label: TextLabel,
}

export type OfferCard = {
	Offer: Offer,
	Price: TextLabel,
	Charges: ChargeDisplay?,
	PriceLoaded: boolean,
}

export type View = {
	Gui: ScreenGui,
	Balance: TextLabel,
	StoreButton: TextButton,
	CloseButton: TextButton,
	StorePanel: Frame,
	Cards: { OfferCard },
}

-- Colours and fonts come from the shared theme so a restyle never touches this view (docs/ASSETS.md).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Currency = require(ReplicatedStorage.Config.Currency)
local Theme = require(ReplicatedStorage.Config.Theme)
local HudLayout = require(ReplicatedStorage.Utils.HudLayout)
local palette = Theme.Palette
local bodyFont = Theme.Fonts.Body
local boldFont = Theme.Fonts.Bold
local titleFont = Theme.Fonts.Title

local margin = HudLayout.Margin
local headerTop = HudLayout.HeaderTop

local function round(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function stroke(parent: GuiObject, color: Color3, transparency: number)
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = color
	outline.Transparency = transparency
	outline.Parent = parent
end

local function label(
	parent: GuiObject,
	name: string,
	value: string,
	size: number,
	color: Color3,
	font: Font
): TextLabel
	local result = Instance.new("TextLabel")
	result.Name = name
	result.Text = value
	result.FontFace = font
	result.TextSize = size
	result.TextColor3 = color
	result.TextXAlignment = Enum.TextXAlignment.Left
	result.BackgroundTransparency = 1
	result.Parent = parent
	return result
end

local function button(
	parent: Instance,
	name: string,
	value: string,
	width: number,
	tapHeight: number
): TextButton
	local result = Instance.new("TextButton")
	result.Name = name
	result.Text = value
	result.FontFace = boldFont
	result.TextSize = 16
	result.TextColor3 = palette.Paper
	result.BackgroundColor3 = palette.Pine
	result.BorderSizePixel = 0
	result.Size = UDim2.fromOffset(math.max(width, tapHeight), tapHeight)
	round(result, 10)
	result.Parent = parent
	return result
end

local function buildCoins(gui: ScreenGui, tapHeight: number): TextLabel
	local ledger = Instance.new("Frame")
	ledger.Name = "CoinLedger"
	ledger.Position = UDim2.fromOffset(margin, headerTop)
	ledger.Size = UDim2.fromOffset(HudLayout.LedgerWidth, tapHeight)
	ledger.BackgroundColor3 = palette.Ivory
	ledger.BorderSizePixel = 0
	round(ledger, 12)
	stroke(ledger, palette.Walnut, 0.45)
	ledger.Parent = gui

	local coin = Instance.new("Frame")
	coin.Name = "CoinMark"
	coin.AnchorPoint = Vector2.new(0, 0.5)
	coin.Position = UDim2.new(0, 10, 0.5, 0)
	coin.Size = UDim2.fromOffset(22, 22)
	coin.BackgroundColor3 = palette.Amber
	coin.BorderSizePixel = 0
	round(coin, 11)
	stroke(coin, palette.Walnut, 0.15)
	coin.Parent = ledger

	local coinStamp = Instance.new("Frame")
	coinStamp.Name = "Stamp"
	coinStamp.AnchorPoint = Vector2.new(0.5, 0.5)
	coinStamp.Position = UDim2.fromScale(0.5, 0.5)
	coinStamp.Size = UDim2.fromOffset(7, 7)
	coinStamp.Rotation = 45
	coinStamp.BackgroundTransparency = 1
	stroke(coinStamp, palette.Walnut, 0.12)
	coinStamp.Parent = coin

	local caption = label(ledger, "Caption", Currency.Name, 14, palette.Walnut, bodyFont)
	caption.Position = UDim2.fromOffset(40, 4)
	caption.Size = UDim2.new(1, -48, 0, 16)

	local balance = label(ledger, "Balance", "—", 19, palette.Ink, boldFont)
	balance.Position = UDim2.fromOffset(40, 19)
	balance.Size = UDim2.new(1, -48, 0, 22)
	return balance
end

local function verticalList(parent: GuiObject, spacing: number)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, spacing)
	layout.Parent = parent
end

local function buildOffer(offer: Offer, order: number, parent: Frame): OfferCard
	local card = Instance.new("Frame")
	card.Name = offer.Key
	card.LayoutOrder = order
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = palette.Paper
	card.BorderSizePixel = 0
	round(card, 10)
	stroke(card, palette.Walnut, 0.72)
	card.Parent = parent

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 10)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = card
	verticalList(card, 4)

	local title = label(card, "OfferName", offer.Name, 17, palette.Ink, boldFont)
	title.Size = UDim2.new(1, 0, 0, 22)
	title.LayoutOrder = 1

	local description = label(card, "Effect", offer.Description, 15, palette.Ink, bodyFont)
	description.Size = UDim2.new(1, 0, 0, 19)
	description.AutomaticSize = Enum.AutomaticSize.Y
	description.TextWrapped = true
	description.LayoutOrder = 2

	local price = label(card, "PlatformPrice", "Price unavailable", 14, palette.Pine, boldFont)
	price.Size = UDim2.new(1, 0, 0, 18)
	price.LayoutOrder = 3

	local charges: ChargeDisplay? = nil
	local grant = offer.ChargeGrant
	if grant then
		local chargeCount = label(card, "ChargesLeft", "Charges left: —", 14, palette.Walnut, bodyFont)
		chargeCount.Size = UDim2.new(1, 0, 0, 18)
		chargeCount.AutomaticSize = Enum.AutomaticSize.Y
		chargeCount.TextWrapped = true
		chargeCount.LayoutOrder = 4
		charges = {
			AttributeName = grant.Key .. "Charges",
			Label = chargeCount,
		}
	end

	return {
		Offer = offer,
		Price = price,
		Charges = charges,
		PriceLoaded = false,
	}
end

local HudView = {}

function HudView.create(offers: { Offer }, purchasesEnabled: boolean, tapHeight: number): View
	local headerHeight = headerTop + tapHeight + 4
	local panelTop = headerHeight + 8
	local panelHeaderHeight = tapHeight + 20

	local gui = Instance.new("ScreenGui")
	gui.Name = "BaseHUD"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ClipToDeviceSafeArea = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = HudLayout.DisplayOrder.Hud
	gui:SetAttribute("StoreOpen", false)

	-- Gameplay keeps the area below the top HUD band while an order is active.
	local balance = buildCoins(gui, tapHeight)
	local storeButton = button(gui, "StoreTab", "Store", HudLayout.StoreTabWidth, tapHeight)
	storeButton.AnchorPoint = Vector2.new(0, 0)
	storeButton.Position = UDim2.fromOffset(HudLayout.StoreTabLeft, headerTop)
	storeButton.Visible = false

	local panel = Instance.new("Frame")
	panel.Name = "StorePanel"
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0, panelTop)
	panel.Size = UDim2.new(1, -2 * margin, 1, -panelTop - margin)
	panel.BackgroundColor3 = palette.Ivory
	panel.BorderSizePixel = 0
	panel.Active = true
	panel.Visible = false
	round(panel, 16)
	stroke(panel, palette.Walnut, 0.35)
	panel.Parent = gui

	local panelLimit = Instance.new("UISizeConstraint")
	panelLimit.MaxSize = Vector2.new(492, 540)
	panelLimit.Parent = panel

	local title = label(panel, "Title", "Store", 27, palette.Ink, titleFont)
	title.Position = UDim2.fromOffset(16, if purchasesEnabled then 13 else 8)
	title.Size = UDim2.new(1, -116, 0, 32)

	if not purchasesEnabled then
		local status = label(panel, "PurchaseStatus", "Purchases unavailable", 14, palette.Walnut, bodyFont)
		status.Position = UDim2.fromOffset(16, 35)
		status.Size = UDim2.new(1, -116, 0, 18)
	end

	local close = button(panel, "CloseStore", "Close", 76, tapHeight)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -margin, 0, 10)

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Position = UDim2.fromOffset(margin, panelHeaderHeight)
	divider.Size = UDim2.new(1, -2 * margin, 0, 2)
	divider.BackgroundColor3 = palette.Cranberry
	divider.BorderSizePixel = 0
	divider.Parent = panel

	local list = Instance.new("ScrollingFrame")
	list.Name = "Offers"
	list.Position = UDim2.fromOffset(margin, panelHeaderHeight + 8)
	list.Size = UDim2.new(1, -2 * margin, 1, -panelHeaderHeight - 8 - margin)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = palette.Walnut
	list.VerticalScrollBarInset = Enum.ScrollBarInset.Always
	list.Parent = panel

	local cardsFrame = Instance.new("Frame")
	cardsFrame.Name = "Cards"
	cardsFrame.Position = UDim2.fromOffset(1, 1)
	cardsFrame.Size = UDim2.new(1, -6, 0, 0)
	cardsFrame.AutomaticSize = Enum.AutomaticSize.Y
	cardsFrame.BackgroundTransparency = 1
	cardsFrame.Parent = list
	verticalList(cardsFrame, 8)

	local cards = {}
	for order, offer in offers do
		cards[order] = buildOffer(offer, order, cardsFrame)
	end

	return {
		Gui = gui,
		Balance = balance,
		StoreButton = storeButton,
		CloseButton = close,
		StorePanel = panel,
		Cards = cards,
	}
end

return HudView
