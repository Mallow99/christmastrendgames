--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

-- Wait for shared ReplicatedStorage folders and sibling PlayerScripts folders before requiring modules.
ReplicatedStorage:WaitForChild("Config")
ReplicatedStorage:WaitForChild("Contracts")
ReplicatedStorage:WaitForChild("Shop")
ReplicatedStorage:WaitForChild("Utils")
local playerScripts = script.Parent and script.Parent.Parent
if playerScripts then
	playerScripts:WaitForChild("Controllers"):WaitForChild("SoundController")
	playerScripts:WaitForChild("Gameplay"):WaitForChild("DragClient")
end

local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
local ParticleBudget = require(ReplicatedStorage.Utils.ParticleBudget)
local SocialService = game:GetService("SocialService")
local SocialConfig = require(ReplicatedStorage.Contracts.SocialConfig)
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local BoardingScreen = require("./BoardingScreen")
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
local PixelStyle = require("./PixelStyle")
local Revive = require("./ReviveUiClient")
local RunSummary = require("./RunSummaryUiClient")
local Quest = require("./QuestUiClient")
local Settings = require("./SettingsUiClient")
local Sack = require("./SackUiClient")
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local TrainShop = require("./TrainShopUiClient")
local StoryBanner = require("./StoryBannerClient")
local Ui = require("./Ui")

local player = Players.LocalPlayer
local screen = Ui.Create()
SoundController.Start()
Settings.Start(screen)
Sack.Start(screen)
local stopLobbyFireworks = ParticleBudget.StartLobbyFireworks()
local openTrain = TrainShop.Start(screen)
local openJournal = Codex.Start(screen)
local cue = Hud.Start(screen, openTrain, openJournal, Settings.Open)
local checkingInvite = false
local function inviteFriends()
	if checkingInvite then
		return
	end
	checkingInvite = true
	local ok, eligible = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	if player:GetAttribute("ExpressRunId") == nil then
		if ok and eligible then
			local opened = pcall(function()
				SocialService:PromptGameInvite(player)
			end)
			if not opened then
				screen.Notice("The invite window couldn't open. Try again from the lodge.")
			end
		else
			screen.Notice(
				"Invites are unavailable here. Friends with play access can join from the experience page."
			)
		end
	end
	checkingInvite = false
end
local openLobby = Lobby.Start(screen, cue, inviteFriends, Settings.Open)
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

local lobbyMusic: Sound? = nil
if AssetIds.LobbyMusic > 0 then
	local track = Instance.new("Sound")
	track.Name = "ExpressLobbyMusic"
	track.SoundId = "rbxassetid://" .. tostring(AssetIds.LobbyMusic)
	track.Looped = true
	track.Volume = 0.25
	SoundController.AssignGroup(track, "Music")
	track.Parent = SoundService
	lobbyMusic = track
end

local function updateLobbyMusic()
	if not lobbyMusic then
		return
	end
	local shouldPlay = player:GetAttribute("ExpressRunId") == nil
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
				{ name = "Settings", open = Settings.Open },
			}
		do
			Ui.Button(body, item.name, item.open)
		end
	end)
end

local dock = Ui.Frame(screen.Gui, "LobbyMenu", UDim2.fromOffset(196, 174))
dock.AnchorPoint = Vector2.new(1, 0)
dock.Position = UDim2.new(1, -8, 0, 8)
dock.BackgroundColor3 = Ui.Color.Night
dock.BackgroundTransparency = 0
Ui.Trim(dock, 20)
Ui.Outline(dock, Ui.Color.Gold).Thickness = 2
Ui.Pad(dock, 6)
Ui.Stack(dock, nil, 6)

local lights = Ui.ChristmasLights(dock, 6)
lights.LayoutOrder = -1

local collapsed = false
local actions = Ui.Frame(dock, "Actions", UDim2.new(1, 0, 0, 94))
Ui.Stack(actions, nil, 6)
local boardRow = Ui.Row(actions, "Crew", 44)
Ui.Split(Ui.Button(boardRow, "Boarding", openLobby, true), 2)
Ui.Split(Ui.Button(boardRow, "Invite friends", inviteFriends), 2)
local shopRow = Ui.Row(actions, "Shops", 44)
Ui.Split(Ui.Button(shopRow, "Classes", openClasses), 2)
Ui.Split(Ui.Button(shopRow, "Train shop", openTrain), 2)
local menuRow = Ui.Row(dock, "Navigation", 44)
menuRow.LayoutOrder = 1
local menu = Ui.Button(menuRow, "Town menu", openTownMenu)
Ui.Split(menu, 2)
local toggle: TextButton
toggle = Ui.Button(menuRow, "Hide", function()
	collapsed = not collapsed
	actions.Visible = not collapsed
	menu.Visible = not collapsed
	toggle.Text = if collapsed then "Show menu" else "Hide"
	dock.Size = if collapsed then UDim2.fromOffset(100, 74) else UDim2.fromOffset(196, 174)
	if collapsed then
		toggle.Size = UDim2.fromScale(1, 1)
	else
		Ui.Split(toggle, 2)
	end
end)
Ui.Split(toggle, 2)

local saveBanner = Ui.Label(
	screen.Gui,
	"Saved data is read-only. Purchases and new departures are paused.",
	44,
	14,
	Ui.Color.Gold
)
saveBanner.Name = "SaveStatus"
saveBanner.AnchorPoint = Vector2.new(0.5, 1)
local lobbyBannerSize = UDim2.new(0.91, 0, 0, 44)
saveBanner.Size = lobbyBannerSize
saveBanner.TextXAlignment = Enum.TextXAlignment.Center
saveBanner.BackgroundColor3 = Ui.Color.Night
saveBanner.BackgroundTransparency = 0
saveBanner.ZIndex = 25
Ui.Trim(saveBanner, 8)
Ui.Outline(saveBanner, Ui.Color.Gold)
Ui.Pad(saveBanner, 5)
local bannerBounds = Instance.new("UISizeConstraint")
bannerBounds.MaxSize = Vector2.new(570, 44)
bannerBounds.Parent = saveBanner
local notice = screen.Gui:FindFirstChild("Notice") :: TextLabel

local function refresh()
	local viewport = screen.Gui.AbsoluteSize
	local inRun = player:GetAttribute("ExpressRunId") ~= nil
	dock.Visible = not inRun and screen.Active() == nil
	updateLobbyMusic()
	saveBanner.Visible = ClientState.Get().status == "ReadOnly" and not notice.Visible
	screen.Gui:SetAttribute("RunSaveStatusVisible", saveBanner.Visible)
	if inRun and screen.Active() == nil then
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local lane = PixelStyle.Layout(viewport.X, viewport.Y, touch).Subtitle
		saveBanner.Position = UDim2.fromOffset(lane.X + lane.Width / 2, lane.Y + lane.Height)
		saveBanner.Size = UDim2.fromOffset(lane.Width, lane.Height)
	else
		saveBanner.Position = UDim2.new(0.5, 0, 1, -8)
		saveBanner.Size = lobbyBannerSize
	end
end
screen.Track(notice:GetPropertyChangedSignal("Visible"):Connect(refresh))
screen.Track(screen.Changed:Connect(refresh))
screen.Track(screen.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh))
screen.Track(UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh))
screen.Track(player:GetAttributeChangedSignal("ExpressRunId"):Connect(refresh))
screen.Track(ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
	if who ~= player or player:GetAttribute("ExpressRunId") ~= nil then
		return
	end
	local town = workspace:FindFirstChild("Midnight Dream Town")
	local open = destinations[prompt.Name]
	if town and open and prompt:IsDescendantOf(town) then
		open()
	end
end))
screen.Track(Remotes.Get().ShopAction.OnClientEvent:Connect(function(payload)
	if payload.kind == "Message" and type(payload.text) == "string" then
		screen.Notice(payload.text)
	elseif payload.kind == "ProductGranted" then
		screen.Notice("Purchase added to your balance.")
	end
end))
screen.Track(ClientState.Changed:Connect(refresh))
screen.OnDestroy(function()
	Settings.Destroy()
	Sack.Destroy()
	stopLobbyFireworks()
	if lobbyMusic then
		lobbyMusic:Destroy()
	end
	SoundController.Destroy()
end)
script.Destroying:Once(screen.Destroy)
ClientState.Start()
refresh()
BoardingScreen.Install()
-- Back from a reserved run server: reopen the run report the crew saw as the train pulled in.
local arriving = if workspace:GetAttribute("ExpressServerMode") == "Run"
	then nil
	else BoardingScreen.ArrivingReport(BoardingScreen.LocalTeleportData())
if arriving then
	task.delay(1.5, function()
		if player:GetAttribute("ExpressRunId") == nil then
			RunSummary.Render(screen, arriving.result :: any, arriving.rewardRecorded, arriving.starterOffer)
		end
	end)
end
script:SetAttribute("Ready", true)
