--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local SocialConfig = require(ReplicatedStorage.Contracts.SocialConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local ClassShop = require("./ClassShopUiClient")
local Codex = require("./CodexUiClient")
local ClientState = require("./ClientState")
local DailyReward = require("./DailyRewardUiClient")
local Donations = require("./DonationUiClient")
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
local openJournal = Codex.Start(screen)
local cue = Hud.Start(screen, openTrain, openJournal)
local openLobby = Lobby.Start(screen, cue)
local openClasses = ClassShop.Start(screen)
local openDaily = DailyReward.Start(screen)
local openDonations = Donations.Start(screen)
local openQuests = Quest.Start(screen)
local openGifts = Gift.Start(screen)
Revive.Start(screen)
MobileControls.Start(screen)
local openGuide = StoryBanner.Start(screen, cue)
local openHoliday, openCodes = Holiday.Start(screen)

local function openGroupPerk()
	screen.Open("GroupPerk", "Roblox Group perk", function(body)
		Ui.Label(
			body,
			string.format("+%g%% Ornaments on run rewards", SocialConfig.GroupOrnamentsBonus * 100),
			38,
			18,
			Ui.Color.Gold
		)
		local hint = Ui.Label(
			body,
			if SocialConfig.GroupId > 0
				then "Join the game’s Roblox Group from the experience page to claim the perk."
				else "The Group perk will be available when the launch group is linked.",
			0,
			15
		)
		hint.AutomaticSize = Enum.AutomaticSize.Y
	end)
end

local musicMuted = false
local lobbyMusic: Sound? = nil
if AssetIds.LobbyMusic > 0 then
	local track = Instance.new("Sound")
	track.Name = "ExpressLobbyMusic"
	track.SoundId = "rbxassetid://" .. tostring(AssetIds.LobbyMusic)
	track.Looped = true
	track.Volume = 0.25
	track.Parent = SoundService
	lobbyMusic = track
end

local function updateLobbyMusic()
	if not lobbyMusic then
		return
	end
	local shouldPlay = not musicMuted and player:GetAttribute("ExpressRunId") == nil
	if shouldPlay then
		if not lobbyMusic.IsPlaying then
			lobbyMusic:Play()
		end
	elseif lobbyMusic.IsPlaying then
		lobbyMusic:Pause()
	end
end

local destinations: { [string]: () -> () } = {
	ExpressClasses = openClasses,
	ExpressTrainShop = openTrain,
	ExpressBoarding = openLobby,
	ExpressPlatform = openLobby,
	ExpressGuide = openGuide,
	ExpressDonations = openDonations,
	ExpressDaily = openDaily,
	ExpressQuests = openQuests,
	ExpressGifts = openGifts,
	ExpressHoliday = openHoliday,
	ExpressCodes = openCodes,
	ExpressGroupPerk = openGroupPerk,
}

local function openTownMenu()
	screen.Open("TownMenu", "Town menu", function(body)
		for _, item in
			{
				{ name = "Holiday calendar", open = openDaily },
				{ name = "Quests", open = openQuests },
				{ name = "Field Journal", open = openJournal },
				{ name = "Donations", open = openDonations },
				{ name = "Gifts", open = openGifts },
				{ name = "Holiday shop", open = openHoliday },
				{ name = "Codes & Updates", open = openCodes },
				{ name = "Travel guide", open = openGuide },
			}
		do
			Ui.Button(body, item.name, item.open)
		end
		if lobbyMusic then
			Ui.Button(body, if musicMuted then "Lobby music: Off" else "Lobby music: On", function()
				musicMuted = not musicMuted
				updateLobbyMusic()
				openTownMenu()
			end)
		end
	end)
end

local dock = Ui.Frame(screen.Gui, "LobbyMenu", UDim2.new(0.94, 0, 0, 90))
dock.AnchorPoint = Vector2.new(0.5, 0)
dock.Position = UDim2.new(0.5, 0, 0, 8)
dock.BackgroundColor3 = Ui.Color.Night
dock.BackgroundTransparency = 0.15
Ui.Trim(dock, 12)
Ui.Pad(dock, 8)
Ui.Stack(dock, nil, 4)
local bounds = Instance.new("UISizeConstraint")
bounds.MaxSize = Vector2.new(490, 90)
bounds.Parent = dock
local title = Ui.Label(dock, GameConfig.Title, 26, 17, Ui.Color.Gold)
title.Font = Enum.Font.GothamBlack
title.LayoutOrder = 0
title.TextXAlignment = Enum.TextXAlignment.Center
local nav = Ui.Row(dock, "Navigation", 44)
nav.LayoutOrder = 1
for _, item in
	{
		{ name = "Boarding", open = openLobby },
		{ name = "Classes", open = openClasses },
		{ name = "Train Shop", open = openTrain },
		{ name = "Menu", open = openTownMenu },
	}
do
	Ui.Split(Ui.Button(nav, item.name, item.open, item.name == "Boarding"), 4)
end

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
	dock.Size = UDim2.new(0.94, 0, 0, if compact then 60 else 90)
	local inRun = player:GetAttribute("ExpressRunId") ~= nil
	dock.Visible = not inRun and screen.Active() == nil
	updateLobbyMusic()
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
	local town = workspace:FindFirstChild("Midnight Dream Town")
	local open = destinations[prompt.Name]
	if town and open and prompt:IsDescendantOf(town) then
		open()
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
