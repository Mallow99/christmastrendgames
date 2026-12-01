--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClassShop = require("./ClassShopUiClient")
local ClientState = require("./ClientState")
local DailyReward = require("./DailyRewardUiClient")
local Hud = require("./HudClient")
local Gift = require("./GiftUiClient")
local Holiday = require("./HolidayUiClient")
local Lobby = require("./LobbyUiClient")
local MobileControls = require("./MobileControlsClient")
local Revive = require("./ReviveUiClient")
local Quest = require("./QuestUiClient")
local TrainShop = require("./TrainShopUiClient")
local StoryBanner = require("./StoryBannerClient")
local Ui = require("./Ui")

local player = Players.LocalPlayer
local screen = Ui.Create()
local openTrain = TrainShop.Start(screen)
local cue = Hud.Start(screen, openTrain)
local openLobby = Lobby.Start(screen, cue)
local openClasses = ClassShop.Start(screen)
local openDaily = DailyReward.Start(screen)
local openQuests = Quest.Start(screen)
local openGifts = Gift.Start(screen)
Revive.Start(screen)
MobileControls.Start(screen)
StoryBanner.Start(screen, cue)

local dock = Ui.Frame(screen.Gui, "LobbyMenu", UDim2.new(0.93, 0, 0, 170))
dock.AnchorPoint = Vector2.new(0.5, 0)
dock.Position = UDim2.new(0.5, 0, 0, 8)
dock.BackgroundColor3 = Ui.Color.Night
dock.BackgroundTransparency = 0.06
Ui.Trim(dock, 12)
Ui.Pad(dock, 8)
Ui.Stack(dock, nil, 5)
local bounds = Instance.new("UISizeConstraint")
bounds.MaxSize = Vector2.new(610, 170)
bounds.Parent = dock
local title = Ui.Label(dock, GameConfig.Title, 28, 20, Ui.Color.Gold)
title.Font = Enum.Font.GothamBlack
title.LayoutOrder = 0
title.TextXAlignment = Enum.TextXAlignment.Center
local nav = Ui.Row(dock, "Navigation", 44)
nav.LayoutOrder = 1
local extras = Ui.Row(dock, "More", 44)
extras.LayoutOrder = 2
local openHoliday = Holiday.Start(screen, dock)
for _, item in
	{
		{ name = "Boarding", open = openLobby },
		{ name = "Classes", open = openClasses },
		{ name = "Train shop", open = openTrain },
		{ name = "Daily rewards", open = openDaily },
		{ name = "Quests", open = openQuests },
	}
do
	Ui.Split(Ui.Button(nav, item.name, item.open, item.name == "Boarding"), 4)
end

Ui.Split(Ui.Button(extras, "Quests", openQuests), 3)
Ui.Split(Ui.Button(extras, "Holiday shop", openHoliday), 3)
Ui.Split(Ui.Button(extras, "Gifts", openGifts), 3)

local saveBanner = Ui.Label(
	screen.Gui,
	"Saved data is read-only. Purchases and new departures are paused.",
	38,
	14,
	Ui.Color.Gold
)
saveBanner.Name = "SaveStatus"
saveBanner.AnchorPoint = Vector2.new(0.5, 1)
saveBanner.Size = UDim2.new(0.91, 0, 0, 38)
saveBanner.TextXAlignment = Enum.TextXAlignment.Center
saveBanner.BackgroundColor3 = Ui.Color.Night
saveBanner.BackgroundTransparency = 0.04
saveBanner.ZIndex = 25
Ui.Trim(saveBanner, 8)
Ui.Outline(saveBanner, Ui.Color.Gold)
Ui.Pad(saveBanner, 5)
local bannerBounds = Instance.new("UISizeConstraint")
bannerBounds.MaxSize = Vector2.new(570, 38)
bannerBounds.Parent = saveBanner

local function refresh()
	local viewport = screen.Gui.AbsoluteSize
	local compact = viewport.Y < 370
	title.Visible = not compact
	dock.Size = UDim2.new(0.93, 0, 0, if compact then 137 else 170)
	local inRun = player:GetAttribute("ExpressRunId") ~= nil
	dock.Visible = not inRun and screen.Active() == nil
	saveBanner.Visible = ClientState.Get().status == "ReadOnly"
	local aboveControls = inRun
		and screen.Active() == nil
		and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	saveBanner.Position =
		UDim2.new(0.5, 0, 1, if aboveControls then (if viewport.Y > viewport.X then -168 else -115) else -8)
end
screen.Changed:Connect(refresh)
screen.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
player:GetAttributeChangedSignal("ExpressRunId"):Connect(refresh)
ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= player or player:GetAttribute("ExpressRunId") ~= nil then
		return
	end
	if prompt.Name == "ExpressClasses" then
		openClasses()
	elseif prompt.Name == "ExpressBoarding" or prompt.Name == "ExpressPlatform" then
		openLobby()
	end
end)
Remotes.Get().ShopAction.OnClientEvent:Connect(function(payload)
	if payload.kind == "Message" and type(payload.text) == "string" then
		screen.Notice(payload.text)
	elseif payload.kind == "ProductGranted" then
		screen.Notice("Purchase added to your balance.")
	end
end)
ClientState.Changed:Connect(refresh)
ClientState.Start()
refresh()
script:SetAttribute("Ready", true)
