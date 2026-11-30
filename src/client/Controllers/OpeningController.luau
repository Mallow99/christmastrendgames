--!strict
-- Start screen and skippable solo opening cutscene (docs/BIBLE.md §4):
--   Menu:   Start Solo or Start with a Partner (replaces RunController's BasicStartButton).
--   Letter: Great-aunt's gift shop & bank loan notice (reads Config/Shop.Run.OpeningLoan + Currency.Name).
--   Sweep:  Short skippable camera glide from over Holly Lane down to the player's shop front door.
-- The server owns Run.Phase and Run.IntroSeen; this controller only sends SeenIntro and StartRun requests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local config = ReplicatedStorage:WaitForChild("Config")
local shopFolder = ReplicatedStorage:WaitForChild("Shop")
local utils = ReplicatedStorage:WaitForChild("Utils")
config:WaitForChild("Currency")
config:WaitForChild("Shop")
config:WaitForChild("Theme")
shopFolder:WaitForChild("OpeningFlow")
utils:WaitForChild("HudLayout")
ReplicatedStorage:WaitForChild("LoopClient")

local Currency = require(ReplicatedStorage.Config.Currency)
local Lifecycle = require(ReplicatedStorage.Lifecycle)
local LoopClient = require(ReplicatedStorage.LoopClient)
local OpeningFlow = require(ReplicatedStorage.Shop.OpeningFlow)
local Shop = require(ReplicatedStorage.Config.Shop)
local Theme = require(ReplicatedStorage.Config.Theme)
local HudLayout = require(ReplicatedStorage.Utils.HudLayout)

local LOOP_ID = "Shop"
local CONNECT_TIMEOUT_SECONDS = 60
local CAMERA_BIND_NAME = "GiftWrapRushOpeningSweep"
local PANEL = HudLayout.RunPanel

type Snapshot = { [string]: any }

local flow = OpeningFlow.New()
local gui: ScreenGui? = nil
local menuCard: Frame? = nil
local letterCard: Frame? = nil
local skipBar: TextButton? = nil
local connection: LoopClient.Connection? = nil
local connections: { RBXScriptConnection } = {}
local letterToken = 0
local sweeping = false
local destroyed = false

local function corner(parent: Instance, radius: number?)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, radius or Theme.Shape.CornerRadius)
	round.Parent = parent
end

local function stroke(parent: Instance, color: Color3?)
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = color or Theme.Roles.Outline
	outline.Thickness = Theme.Shape.OutlineThickness
	outline.Parent = parent
end

local function textBounds(parent: Instance, minSize: number, maxSize: number)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = minSize
	limit.MaxTextSize = maxSize
	limit.Parent = parent
end

local function syncModal(open: boolean)
	local player = Players.LocalPlayer
	if not player then
		return
	end
	if open then
		if player:GetAttribute(HudLayout.ModalAttribute) ~= "Opening" then
			player:SetAttribute(HudLayout.ModalAttribute, "Opening")
		end
	elseif player:GetAttribute(HudLayout.ModalAttribute) == "Opening" then
		player:SetAttribute(HudLayout.ModalAttribute, "")
	end
end

local function stopSweepCamera()
	if not sweeping then
		return
	end
	sweeping = false
	pcall(function()
		RunService:UnbindFromRenderStep(CAMERA_BIND_NAME)
	end)
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		local player = Players.LocalPlayer
		local character = if player then player.Character else nil
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

local function send(action: string, payload: any?)
	local joined = connection
	if joined then
		joined:Request(action, payload)
	end
end

local function myShop(): Model?
	local player = Players.LocalPlayer
	local shops = Workspace:FindFirstChild("Shops")
	if not player or not shops then
		return nil
	end
	for _, child in shops:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("OwnerUserId") == player.UserId then
			return child
		end
	end
	return nil
end

local function updateViews()
	local menu, letter, skip = menuCard, letterCard, skipBar
	if not menu or not letter or not skip then
		return
	end
	local stage = flow.Stage
	menu.Visible = stage == "Menu"
	letter.Visible = stage == "Letter"
	skip.Visible = stage == "Sweep"
	local modalOpen = stage == "Menu" or stage == "Letter" or stage == "Sweep"
	syncModal(modalOpen)
	if stage ~= "Sweep" then
		stopSweepCamera()
	end
end

local function completeRun(result: OpeningFlow.CompletionResult?)
	letterToken += 1
	stopSweepCamera()
	updateViews()
	if not result then
		return
	end
	if result.MarkIntroSeen then
		send("SeenIntro")
	end
	send("StartRun", { Mode = result.Mode })
end

local function startSweep()
	if not OpeningFlow.AdvanceLetter(flow) then
		return
	end
	letterToken += 1
	updateViews()

	local camera = Workspace.CurrentCamera
	local shop = myShop()
	if not camera or not shop then
		completeRun(OpeningFlow.FinishSweep(flow))
		return
	end

	local markers = shop:FindFirstChild("Markers")
	local outside = if markers then markers:FindFirstChild("Outside") else nil
	local spawnMarker = if markers then markers:FindFirstChild("PlayerSpawn") else nil
	local pivot = shop:GetPivot()
	local doorTarget = if outside and outside:IsA("BasePart")
		then outside.Position + Vector3.new(0, 2.5, 0)
		else pivot.Position + Vector3.new(0, 4, 15)
	local endPos = if spawnMarker and spawnMarker:IsA("BasePart")
		then spawnMarker.Position + Vector3.new(0, 6, 10)
		else doorTarget + Vector3.new(8, 6, 12)
	local startPos = pivot.Position + Vector3.new(-26, 26, 42)
	local startCFrame = CFrame.lookAt(startPos, pivot.Position + Vector3.new(0, 5, 4))
	local endCFrame = CFrame.lookAt(endPos, doorTarget)

	local startedAt = os.clock()
	local duration = OpeningFlow.Timings.SweepSeconds
	sweeping = true
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = startCFrame

	RunService:BindToRenderStep(CAMERA_BIND_NAME, Enum.RenderPriority.Camera.Value + 1, function()
		if destroyed or flow.Stage ~= "Sweep" then
			stopSweepCamera()
			return
		end
		local activeCamera = Workspace.CurrentCamera
		if not activeCamera then
			completeRun(OpeningFlow.FinishSweep(flow))
			return
		end
		local alpha = math.clamp((os.clock() - startedAt) / duration, 0, 1)
		local eased = 1 - (1 - alpha) * (1 - alpha)
		activeCamera.CameraType = Enum.CameraType.Scriptable
		activeCamera.CFrame = startCFrame:Lerp(endCFrame, eased)
		if alpha >= 1 then
			completeRun(OpeningFlow.FinishSweep(flow))
		end
	end)
end

local function chooseMode(mode: OpeningFlow.Mode)
	local choice = OpeningFlow.ChooseMode(flow, mode)
	if not choice then
		return
	end
	if choice.Action == "StartNow" then
		updateViews()
		send("StartRun", { Mode = choice.Mode })
		return
	end
	updateViews()
	letterToken += 1
	local myToken = letterToken
	task.delay(OpeningFlow.Timings.LetterAutoSeconds, function()
		if not destroyed and myToken == letterToken and flow.Stage == "Letter" then
			startSweep()
		end
	end)
end

local function makeScrollCard(
	screen: ScreenGui,
	name: string,
	bg: Color3,
	maxHeight: number
): (Frame, ScrollingFrame)
	local card = Instance.new("Frame")
	card.Name = name
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromScale(PANEL.WidthScale, PANEL.HeightScale)
	card.BackgroundColor3 = bg
	card.Active = true
	card.Visible = false
	corner(card)
	stroke(card)
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(PANEL.MinWidth, PANEL.MinHeight)
	limit.MaxSize = Vector2.new(PANEL.MaxWidth, maxHeight)
	limit.Parent = card
	card.Parent = screen

	local pad = PANEL.Padding
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Content"
	scroll.Position = UDim2.fromOffset(pad, pad)
	scroll.Size = UDim2.new(1, -pad * 2, 1, -pad * 2)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Theme.Roles.MutedText
	scroll.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = scroll
	scroll.Parent = card
	return card, scroll
end

local function addText(
	parent: Instance,
	value: string,
	order: number,
	font: Font,
	size: number,
	color: Color3
): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.new(1, 0, 0, size + 6)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.FontFace = font
	label.TextSize = size
	label.TextColor3 = color
	label.TextWrapped = true
	label.Text = value
	label.Parent = parent
	return label
end

local function addButton(
	parent: Instance,
	name: string,
	value: string,
	order: number,
	bg: Color3,
	fg: Color3,
	height: number,
	onPress: () -> ()
): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.LayoutOrder = order
	button.Size = UDim2.new(1, 0, 0, math.max(height, HudLayout.MinTouch))
	button.BackgroundColor3 = bg
	button.TextColor3 = fg
	button.FontFace = Theme.Fonts.Bold
	button.TextScaled = true
	button.TextWrapped = true
	button.Text = value
	corner(button)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = button
	textBounds(button, 13, 20)
	button.Activated:Connect(onPress)
	button.Parent = parent
	return button
end

local function build(playerGui: Instance)
	local screen = Instance.new("ScreenGui")
	screen.Name = "Opening"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ClipToDeviceSafeArea = true
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = HudLayout.DisplayOrder.Opening

	-- 1. Start Menu card
	local menu, menuBody = makeScrollCard(screen, "StartMenu", Theme.Roles.Panel, 380)
	addText(menuBody, "Gift Wrap Rush", 1, Theme.Fonts.Title, 30, Theme.Roles.Text)
	addText(
		menuBody,
		`Holly Lane Christmas Shop · {Shop.Run.OpeningLoan} {Currency.Name} opening loan`,
		2,
		Theme.Fonts.Bold,
		15,
		Theme.Roles.MutedText
	)
	addButton(
		menuBody,
		"StartSolo",
		"Start Solo",
		3,
		Theme.Roles.Confirm,
		Theme.Roles.ConfirmText,
		48,
		function()
			chooseMode("Solo")
		end
	)
	addButton(
		menuBody,
		"StartPartner",
		"Start with a Partner",
		4,
		Theme.Roles.Coin,
		Theme.Roles.Text,
		48,
		function()
			chooseMode("Partner")
		end
	)
	addText(
		menuBody,
		"A Roblox friend in this server can join at your front door to share one shop and one run.",
		5,
		Theme.Fonts.Body,
		14,
		Theme.Roles.MutedText
	)

	-- 2. Solo loan-letter card
	local copy = OpeningFlow.LetterCopy()
	local letter, letterBody = makeScrollCard(screen, "LoanLetter", Theme.Palette.Paper, 400)
	stroke(letter, Theme.Palette.Walnut)
	addText(letterBody, copy.Heading, 1, Theme.Fonts.Title, 24, Theme.Palette.Walnut)
	addText(letterBody, copy.Body, 2, Theme.Fonts.Bold, 17, Theme.Roles.Text)
	addText(letterBody, copy.Footer, 3, Theme.Fonts.Body, 15, Theme.Roles.MutedText)
	addButton(
		letterBody,
		"OpenShop",
		"Open My Shop",
		4,
		Theme.Roles.Confirm,
		Theme.Roles.ConfirmText,
		48,
		startSweep
	)
	addButton(
		letterBody,
		"SkipLetter",
		"Skip Intro",
		5,
		Theme.Palette.Walnut,
		Theme.Roles.ConfirmText,
		44,
		function()
			completeRun(OpeningFlow.Skip(flow))
		end
	)

	-- 3. Skip button during camera sweep
	local skip = Instance.new("TextButton")
	skip.Name = "SkipSweep"
	skip.AnchorPoint = Vector2.new(1, 0)
	skip.Position = UDim2.new(1, -HudLayout.Margin, 0, HudLayout.HeaderTop)
	skip.Size = UDim2.fromOffset(104, HudLayout.MinTouch)
	skip.BackgroundColor3 = Theme.Roles.Panel
	skip.TextColor3 = Theme.Roles.Text
	skip.FontFace = Theme.Fonts.Bold
	skip.TextSize = 16
	skip.Text = "Skip ›"
	skip.Visible = false
	corner(skip)
	stroke(skip)
	skip.Activated:Connect(function()
		completeRun(OpeningFlow.Skip(flow))
	end)
	skip.Parent = screen

	screen.Parent = playerGui
	gui = screen
	menuCard = menu
	letterCard = letter
	skipBar = skip
end

local function onSnapshot(snapshot: Snapshot?)
	local runView = if type(snapshot) == "table" then snapshot.Run else nil
	OpeningFlow.SyncSnapshot(flow, runView)
	updateViews()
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
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then
				return
			end
			if flow.Stage == "Letter" or flow.Stage == "Sweep" then
				if
					input.KeyCode == Enum.KeyCode.Escape
					or input.KeyCode == Enum.KeyCode.ButtonB
					or input.KeyCode == Enum.KeyCode.Space
				then
					completeRun(OpeningFlow.Skip(flow))
				end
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
	letterToken += 1
	stopSweepCamera()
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
		menuCard = nil
		letterCard = nil
		skipBar = nil
	end
end

local OpeningController: Lifecycle.System = {
	Name = "OpeningController",
	Start = start,
	Destroy = destroy,
}

return OpeningController
