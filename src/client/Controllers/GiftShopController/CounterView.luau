--!strict
-- The counter's phone UI: ticket, paper and ribbon rows, Wrap, the next-fixture button, cues and pops.
-- Colours and fonts come from Theme and the materials data, so a restyle never edits this file's logic.
-- Placeholder layout for a landscape phone (about 844 x 390 points): one bottom bar holds the paper and
-- ribbon groups side by side so the controls take under 30% of the height, matching the camera framing.
-- Touch targets stay at least 44 px.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Materials = require(ReplicatedStorage.Config.Materials)
local Theme = require(ReplicatedStorage.Config.Theme)

local roles = Theme.Roles
local fonts = Theme.Fonts
local MARGIN = 12
local SWATCH_W, SWATCH_H, GAP = 64, 52, 6
local GROUP_PAD, CAPTION_H = 6, 18
local GROUP_W = 3 * SWATCH_W + 2 * GAP + 2 * GROUP_PAD
local GROUP_H = SWATCH_H + CAPTION_H + GROUP_PAD
local GROUP_SPACING = 16
local WRAP_W, WRAP_H = 140, 100
local TICKET_TOP, TICKET_W, TICKET_H = 60, 176, 122

export type Swatch = {
	Key: string,
	Button: TextButton,
	Stroke: UIStroke,
}

export type View = {
	Gui: ScreenGui,
	TicketPanel: Frame,
	TicketTitle: TextLabel,
	TicketTag: TextLabel,
	TicketPicture: ViewportFrame,
	PaperChip: TextLabel,
	RibbonChip: TextLabel,
	PreviewLabel: TextLabel,
	PaperRow: Frame,
	RibbonRow: Frame,
	PaperStroke: UIStroke,
	RibbonStroke: UIStroke,
	Papers: { Swatch },
	Ribbons: { Swatch },
	WrapButton: TextButton,
	FixtureButton: TextButton,
	CueLabel: TextLabel,
	CoinPop: TextLabel,
	Message: TextLabel,
	RushButton: TextButton,
	EndRushButton: TextButton,
	RushStatus: TextLabel,
	ResultCard: Frame,
	ResultTitle: TextLabel,
	ResultBody: TextLabel,
	TryAgainButton: TextButton,
	BackButton: TextButton,
}

local CounterView = {}

local function corner(parent: GuiObject, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or Theme.Shape.CornerRadius)
	c.Parent = parent
end

local function outline(parent: GuiObject, color: Color3, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Thickness = thickness or Theme.Shape.OutlineThickness
	s.Parent = parent
	return s
end

local function text(
	parent: Instance,
	name: string,
	value: string,
	size: number,
	color: Color3,
	font: Font
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Text = value
	label.TextSize = size
	label.TextColor3 = color
	label.FontFace = font
	label.TextWrapped = true
	label.Parent = parent
	return label
end

local function chip(parent: Instance, name: string, position: UDim2): TextLabel
	local label = text(parent, name, "", 14, roles.Text, fonts.Bold)
	label.BackgroundTransparency = 0
	label.Position = position
	label.Size = UDim2.fromOffset(88, 31)
	label.TextSize = 13
	corner(label, 8)
	outline(label, roles.Outline, 1)
	return label
end

local function swatchGroup(gui: ScreenGui, name: string, title: string, keys: { string }, left: number)
	local group = Instance.new("Frame")
	group.Name = name
	group.AnchorPoint = Vector2.new(0, 1)
	group.Position = UDim2.new(0, left, 1, -MARGIN)
	group.Size = UDim2.fromOffset(GROUP_W, GROUP_H)
	group.BackgroundColor3 = roles.Panel
	group.BackgroundTransparency = 0.15
	corner(group)
	local groupStroke = outline(group, roles.Outline, 0)
	group.Parent = gui

	local caption = text(group, "Caption", title, 13, roles.Text, fonts.Bold)
	caption.Position = UDim2.fromOffset(GROUP_PAD + 2, 1)
	caption.Size = UDim2.fromOffset(GROUP_W - 2 * GROUP_PAD, CAPTION_H - 2)
	caption.TextXAlignment = Enum.TextXAlignment.Left

	local swatches: { Swatch } = {}
	for index, key in keys do
		local material = Materials.ByKey[key]
		local button = Instance.new("TextButton")
		button.Name = key
		button.AutoButtonColor = true
		button.BackgroundColor3 = Color3.fromHex(material.Color)
		button.Position = UDim2.fromOffset(GROUP_PAD + (index - 1) * (SWATCH_W + GAP), CAPTION_H)
		button.Size = UDim2.fromOffset(SWATCH_W, SWATCH_H)
		button.Text = `{material.Symbol}\n{material.Word}`
		button.TextSize = 14
		button.TextWrapped = true
		button.FontFace = fonts.Bold
		button.TextColor3 = Color3.fromHex(material.TextColor)
		corner(button, 10)
		local stroke = outline(button, roles.Outline)
		button.Parent = group
		table.insert(swatches, { Key = key, Button = button, Stroke = stroke })
	end
	return group, groupStroke, swatches
end

function CounterView.create(): View
	local gui = Instance.new("ScreenGui")
	gui.Name = "GiftShopCounter"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ClipToDeviceSafeArea = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Ticket: what the customer wants (below the HUD's Coins ledger)
	local panel = Instance.new("Frame")
	panel.Name = "Ticket"
	panel.Position = UDim2.fromOffset(MARGIN, TICKET_TOP)
	panel.Size = UDim2.fromOffset(TICKET_W, TICKET_H)
	panel.BackgroundColor3 = roles.Card
	corner(panel)
	outline(panel, roles.Outline)
	panel.Parent = gui
	local title = text(panel, "Title", "", 17, roles.Text, fonts.Bold)
	title.Position = UDim2.fromOffset(8, 3)
	title.Size = UDim2.new(1, -16, 0, 22)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local picture = Instance.new("ViewportFrame")
	picture.Name = "Picture"
	picture.Position = UDim2.fromOffset(8, 28)
	picture.Size = UDim2.fromOffset(66, 66)
	picture.BackgroundColor3 = roles.Panel
	picture.Ambient = Color3.fromRGB(200, 200, 200)
	picture.LightColor = Color3.fromRGB(255, 255, 255)
	corner(picture, 8)
	picture.Parent = panel
	local paperChip = chip(panel, "Paper", UDim2.fromOffset(80, 28))
	local ribbonChip = chip(panel, "Ribbon", UDim2.fromOffset(80, 63))
	local tag = text(panel, "Tag", "", 12, roles.MutedText, fonts.Body)
	tag.Position = UDim2.fromOffset(8, 98)
	tag.Size = UDim2.new(1, -16, 0, 20)
	tag.TextXAlignment = Enum.TextXAlignment.Left

	local preview = text(gui, "NextOrder", "", 14, roles.Text, fonts.Bold)
	preview.BackgroundColor3 = roles.Panel
	preview.BackgroundTransparency = 0.1
	preview.Position = UDim2.fromOffset(MARGIN, TICKET_TOP + TICKET_H + 6)
	preview.Size = UDim2.fromOffset(TICKET_W, 26)
	preview.Visible = false
	corner(preview, 8)

	-- Choice rows and Wrap
	local paperRow, paperStroke, papers = swatchGroup(gui, "Papers", "Paper", Materials.Papers, MARGIN)
	local ribbonRow, ribbonStroke, ribbons =
		swatchGroup(gui, "Ribbons", "Ribbon", Materials.Ribbons, MARGIN + GROUP_W + GROUP_SPACING)

	local wrap = Instance.new("TextButton")
	wrap.Name = "Wrap"
	wrap.AnchorPoint = Vector2.new(1, 1)
	wrap.Position = UDim2.new(1, -MARGIN, 1, -MARGIN)
	wrap.Size = UDim2.fromOffset(WRAP_W, WRAP_H)
	wrap.BackgroundColor3 = roles.Confirm
	wrap.Text = "Wrap"
	wrap.TextSize = 28
	wrap.FontFace = fonts.Bold
	wrap.TextColor3 = roles.ConfirmText
	corner(wrap, 18)
	outline(wrap, roles.Outline)
	wrap.Parent = gui

	-- Next fixture, above Wrap and outside its touch area
	local fixture = Instance.new("TextButton")
	fixture.Name = "NextFixture"
	fixture.AnchorPoint = Vector2.new(1, 1)
	fixture.Position = UDim2.new(1, -MARGIN, 1, -(MARGIN + WRAP_H + 10))
	fixture.Size = UDim2.fromOffset(200, 46)
	fixture.BackgroundColor3 = roles.Coin
	fixture.TextColor3 = roles.Text
	fixture.TextSize = 16
	fixture.FontFace = fonts.Bold
	fixture.TextWrapped = true
	fixture.Visible = false
	corner(fixture, 12)
	outline(fixture, roles.Outline)
	fixture.Parent = gui

	local cue = text(gui, "Cue", "", 16, roles.ConfirmText, fonts.Bold)
	cue.AnchorPoint = Vector2.new(0, 1)
	cue.Position = UDim2.new(0, MARGIN, 1, -(MARGIN + GROUP_H + 6))
	cue.Size = UDim2.fromOffset(2 * GROUP_W + GROUP_SPACING, 30)
	cue.BackgroundColor3 = roles.Confirm
	cue.Visible = false
	corner(cue, 10)

	local pop = text(gui, "CoinPop", "", 40, roles.Coin, fonts.Bold)
	pop.AnchorPoint = Vector2.new(0.5, 0.5)
	pop.Position = UDim2.fromScale(0.5, 0.3)
	pop.Size = UDim2.fromOffset(240, 56)
	pop.TextStrokeColor3 = roles.Text
	pop.TextStrokeTransparency = 0.2
	pop.Visible = false

	local message = text(gui, "Message", "", 18, roles.Text, fonts.Bold)
	message.AnchorPoint = Vector2.new(0.5, 0.5)
	message.Position = UDim2.fromScale(0.5, 0.45)
	message.Size = UDim2.fromOffset(420, 80)
	message.BackgroundColor3 = roles.Panel
	message.Visible = false
	corner(message)

	-- Rush: start button above the fixture button, an end button where the (closed) store button sits,
	-- a status line under the ticket, and the result card.
	local function button(name: string, label: string, color: Color3, textColor: Color3): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Text = label
		b.TextSize = 17
		b.FontFace = fonts.Bold
		b.BackgroundColor3 = color
		b.TextColor3 = textColor
		b.Visible = false
		corner(b, 12)
		outline(b, roles.Outline)
		b.Parent = gui
		return b
	end
	local rushButton = button("Rush", "Rush · 60 s", roles.Wrong, roles.ConfirmText)
	rushButton.AnchorPoint = Vector2.new(1, 1)
	rushButton.Position = UDim2.new(1, -MARGIN, 1, -(MARGIN + WRAP_H + 10 + 46 + 8))
	rushButton.Size = UDim2.fromOffset(200, 46)
	local endRush = button("EndRush", "End Rush", roles.Panel, roles.Text)
	endRush.AnchorPoint = Vector2.new(1, 0)
	endRush.Position = UDim2.new(1, -MARGIN, 0, 8)
	endRush.Size = UDim2.fromOffset(120, 44)
	local rushStatus = text(gui, "RushStatus", "", 18, roles.ConfirmText, fonts.Bold)
	rushStatus.BackgroundColor3 = roles.Wrong
	rushStatus.Position = UDim2.fromOffset(MARGIN, TICKET_TOP + TICKET_H + 6)
	rushStatus.Size = UDim2.fromOffset(TICKET_W, 30)
	rushStatus.Visible = false
	corner(rushStatus, 8)

	local card = Instance.new("Frame")
	card.Name = "RushResult"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.42)
	card.Size = UDim2.fromOffset(320, 196)
	card.BackgroundColor3 = roles.Card
	card.Visible = false
	corner(card)
	outline(card, roles.Outline)
	card.Parent = gui
	local resultTitle = text(card, "Title", "", 22, roles.Text, fonts.Bold)
	resultTitle.Position = UDim2.fromOffset(12, 8)
	resultTitle.Size = UDim2.new(1, -24, 0, 28)
	local resultBody = text(card, "Body", "", 15, roles.Text, fonts.Body)
	resultBody.Position = UDim2.fromOffset(12, 40)
	resultBody.Size = UDim2.new(1, -24, 0, 90)
	resultBody.TextYAlignment = Enum.TextYAlignment.Top
	local tryAgain = Instance.new("TextButton")
	tryAgain.Name = "TryAgain"
	tryAgain.Text = "Try again"
	tryAgain.TextSize = 17
	tryAgain.FontFace = fonts.Bold
	tryAgain.BackgroundColor3 = roles.Confirm
	tryAgain.TextColor3 = roles.ConfirmText
	tryAgain.Position = UDim2.fromOffset(12, 138)
	tryAgain.Size = UDim2.fromOffset(140, 46)
	corner(tryAgain, 12)
	tryAgain.Parent = card
	local back = Instance.new("TextButton")
	back.Name = "BackToShop"
	back.Text = "Back to shop"
	back.TextSize = 17
	back.FontFace = fonts.Bold
	back.BackgroundColor3 = roles.Panel
	back.TextColor3 = roles.Text
	back.Position = UDim2.fromOffset(168, 138)
	back.Size = UDim2.fromOffset(140, 46)
	corner(back, 12)
	outline(back, roles.Outline)
	back.Parent = card

	return {
		Gui = gui,
		TicketPanel = panel,
		TicketTitle = title,
		TicketTag = tag,
		TicketPicture = picture,
		PaperChip = paperChip,
		RibbonChip = ribbonChip,
		PreviewLabel = preview,
		PaperRow = paperRow,
		RibbonRow = ribbonRow,
		PaperStroke = paperStroke,
		RibbonStroke = ribbonStroke,
		Papers = papers,
		Ribbons = ribbons,
		WrapButton = wrap,
		FixtureButton = fixture,
		CueLabel = cue,
		CoinPop = pop,
		Message = message,
		RushButton = rushButton,
		EndRushButton = endRush,
		RushStatus = rushStatus,
		ResultCard = card,
		ResultTitle = resultTitle,
		ResultBody = resultBody,
		TryAgainButton = tryAgain,
		BackButton = back,
	}
end

local function paintChip(label: TextLabel, materialKey: string)
	local material = Materials.ByKey[materialKey]
	label.BackgroundColor3 = Color3.fromHex(material.Color)
	label.TextColor3 = Color3.fromHex(material.TextColor)
	label.Text = `{material.Symbol} {material.Word}`
end

function CounterView.SetTicket(view: View, recipe: { [string]: any }?, tag: string)
	local hasRecipe = recipe ~= nil
	view.PaperChip.Visible = hasRecipe
	view.RibbonChip.Visible = hasRecipe
	view.TicketPicture.Visible = hasRecipe
	view.TicketTag.Text = tag
	if recipe then
		view.TicketTitle.Text = recipe.Name
		paintChip(view.PaperChip, recipe.Paper)
		paintChip(view.RibbonChip, recipe.Ribbon)
	else
		view.TicketTitle.Text = "Next customer…"
	end
end

-- Shows a model in the ticket picture (a copy the caller owns), framed to fit.
function CounterView.SetPicture(view: View, model: Model?)
	local picture = view.TicketPicture
	picture:ClearAllChildren()
	corner(picture, 8)
	if not model then
		return
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	camera.Parent = picture
	picture.CurrentCamera = camera
	model.Parent = picture
	local boxCFrame, size = model:GetBoundingBox()
	local radius = size.Magnitude / 2
	local distance = radius / math.tan(math.rad(camera.FieldOfView / 2)) + 0.5
	local center = boxCFrame.Position
	local facing = model:GetPivot().LookVector
	camera.CFrame = CFrame.lookAt(center + facing * distance + Vector3.new(0, radius * 0.35, 0), center)
end

function CounterView.SetSelected(swatches: { Swatch }, selectedKey: string?)
	for _, swatch in swatches do
		local selected = swatch.Key == selectedKey
		swatch.Stroke.Color = if selected then roles.Confirm else roles.Outline
		swatch.Stroke.Thickness = if selected then 5 else Theme.Shape.OutlineThickness
	end
end

-- Highlights a row (cue or wrong choice) or clears both.
function CounterView.HighlightRow(view: View, row: ("Paper" | "Ribbon")?, color: Color3?)
	view.PaperStroke.Thickness = if row == "Paper" then 4 else 0
	view.RibbonStroke.Thickness = if row == "Ribbon" then 4 else 0
	if color then
		view.PaperStroke.Color = color
		view.RibbonStroke.Color = color
	end
end

function CounterView.SetCue(view: View, value: string?, color: Color3?)
	view.CueLabel.Visible = value ~= nil
	view.CueLabel.Text = value or ""
	view.CueLabel.BackgroundColor3 = color or roles.Confirm
end

function CounterView.SetFixture(view: View, label: string?, affordable: boolean, highlight: boolean)
	local button = view.FixtureButton
	button.Visible = label ~= nil
	button.Text = label or ""
	button.AutoButtonColor = affordable
	button.BackgroundTransparency = if affordable then 0 else 0.45
	local stroke = button:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if highlight then roles.Confirm else roles.Outline
		stroke.Thickness = if highlight then 5 else Theme.Shape.OutlineThickness
	end
end

function CounterView.SetPreview(view: View, value: string?)
	view.PreviewLabel.Visible = value ~= nil
	view.PreviewLabel.Text = value or ""
end

function CounterView.SetMessage(view: View, value: string?)
	view.Message.Visible = value ~= nil
	view.Message.Text = value or ""
end

function CounterView.Pop(view: View, value: string, seconds: number)
	local pop = view.CoinPop
	pop.Text = value
	pop.Visible = true
	pop.TextTransparency = 0
	pop.Position = UDim2.fromScale(0.5, 0.32)
	local tween = TweenService:Create(
		pop,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.fromScale(0.5, 0.22), TextTransparency = 1 }
	)
	tween.Completed:Connect(function()
		pop.Visible = false
	end)
	tween:Play()
end

function CounterView.SetInputEnabled(view: View, enabled: boolean)
	view.WrapButton.AutoButtonColor = enabled
	view.WrapButton.BackgroundTransparency = if enabled then 0 else 0.35
end

-- Rush HUD: start button, end button and the "ticket 2 of 6 · 0:41" line.
function CounterView.SetRush(view: View, canStart: boolean, status: string?)
	view.RushButton.Visible = canStart and status == nil
	view.EndRushButton.Visible = status ~= nil
	view.RushStatus.Visible = status ~= nil
	view.RushStatus.Text = status or ""
	view.FixtureButton.Visible = view.FixtureButton.Visible and status == nil
	view.PreviewLabel.Visible = view.PreviewLabel.Visible and status == nil
end

function CounterView.ShowResult(view: View, title: string?, body: string?)
	view.ResultCard.Visible = title ~= nil
	view.ResultTitle.Text = title or ""
	view.ResultBody.Text = body or ""
end

return table.freeze(CounterView)
