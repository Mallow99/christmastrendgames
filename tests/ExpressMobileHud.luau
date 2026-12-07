--!strict
-- Exercise the live Express UI entry points with a deterministic Roblox harness.
-- Track A run UI: test the actual client layout and modal API against the lightweight Roblox harness.
local Engine = require("./support/ExpressEngine")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local game = Engine.newGame()
Engine.game = game
local new = Engine.Mock.new
local function service(name)
	local instance = new(name, name)
	instance.Parent = game
	game.__services[name] = instance
	return instance
end
local guiService = service("GuiService")
guiService.ReducedMotionEnabled = true
service("SoundService")
service("ContextActionService")
local marketplace = service("MarketplaceService")
marketplace.PromptGamePassPurchaseFinished = Engine.Signal.new("PromptGamePassPurchaseFinished")
marketplace.PromptProductPurchaseFinished = Engine.Signal.new("PromptProductPurchaseFinished")
service("TextService")
Engine.method("GetTextSize", function(self)
	return roblox.Vector2.new(260, self.__measuredHeight or 15)
end, "TextService")
local input = service("UserInputService")
input.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
Engine.method("IsServer", function()
	return false
end, "RunService")
Engine.method("IsStudio", function()
	return true
end, "RunService")
Engine.method("GetPropertyChangedSignal", function(self, key)
	self.__propertySignals = self.__propertySignals or {}
	self.__propertySignals[key] = self.__propertySignals[key] or Engine.Signal.new(key)
	return self.__propertySignals[key]
end)
Engine.method("Fire", function(self, ...)
	self.Event:Fire(...)
end, "BindableEvent")
local defaultIsA = new("Frame").IsA
Engine.method("IsA", function(self, className)
	if
		className == "GuiObject"
		and (
			self.ClassName == "TextButton"
			or self.ClassName == "TextBox"
			or self.ClassName == "ScrollingFrame"
		)
	then
		return true
	end
	return defaultIsA(self, className)
end)
local makeEnv = Engine.makeEnv
Engine.makeEnv = function(module)
	local env = makeEnv(module)
	local create = env.Instance.new
	env.Instance.new = function(className)
		local instance = create(className)
		instance.ZIndex = 1
		if className == "TextButton" then
			for _, event in { "MouseEnter", "MouseLeave", "SelectionGained", "SelectionLost" } do
				instance[event] = Engine.Signal.new(event)
			end
		elseif className == "BindableEvent" then
			instance.Event = Engine.Signal.new("Event")
		end
		return instance
	end
	return env
end

local replicated = game:GetService("ReplicatedStorage")
Engine.mount(process.cwd .. "/src/shared", replicated)
local folder = new("Folder", "UI")
Engine.mount(process.cwd .. "/src/client/UI", folder)
local player = Engine.newPlayer(game, 909, "PixelTester")
game:GetService("Players").LocalPlayer = player
local playerGui = new("PlayerGui", "PlayerGui")
playerGui.Parent = player
local remotes = new("Folder", "Remotes")
remotes.Parent = replicated
for _, name in Engine.require(replicated.Contracts.Remotes).Names do
	local remote = new("RemoteEvent", name)
	remote.Parent = remotes
end

local PixelStyle = Engine.require(folder.PixelStyle)
Engine.method("FireServer", function(self, payload)
	self.__lastSent = payload
end, "RemoteEvent")
local Ui = Engine.require(folder.Ui)
local screen = Ui.Create()
screen.Gui.AbsoluteSize = roblox.Vector2.new(1280, 720)
local playerModule = Engine.require(folder.ClientState)
playerModule.Start()
local Gameplay = new("Folder", "Gameplay")
local root = new("Folder", "Client")
folder.Parent = root
Gameplay.Parent = root
Engine.mount(process.cwd .. "/src/client/Gameplay", Gameplay)

Engine.method("GetMouse", function()
	return new("Mouse", "Mouse")
end, "Player")
local checks = 0
local failures = {}
local function check(ok, message)
	checks += 1
	if not ok then
		table.insert(failures, message)
	end
end
local function intersect(a, b)
	return a.X < b.X + b.Width and a.X + a.Width > b.X and a.Y < b.Y + b.Height and a.Y + a.Height > b.Y
end
local function rect(x, y, w, h)
	return { X = x, Y = y, Width = w, Height = h }
end
local function geometry(gui, w, h)
	local size = gui.Size
	local position = gui.Position or roblox.UDim2.fromOffset(0, 0)
	local anchor = gui.AnchorPoint or roblox.Vector2.zero
	local width, height = size.X.Scale * w + size.X.Offset, size.Y.Scale * h + size.Y.Offset
	return rect(
		position.X.Scale * w + position.X.Offset - anchor.X * width,
		position.Y.Scale * h + position.Y.Offset - anchor.Y * height,
		width,
		height
	)
end
local function findText(parent, text)
	for _, node in parent:GetDescendants() do
		if node.Text == text then
			return node
		end
	end
	return nil
end

local optionsOpened = 0
local cue = Engine.require(folder.HudClient).Start(screen, function() end, function() end, function()
	optionsOpened += 1
end)
local runService = game:GetService("RunService")
local tracker = Engine.require(Gameplay.RouteTrackerClient)
tracker.Start()
Engine.require(folder.MobileControlsClient).Start(screen)
local runs = new("Folder", "ExpressRuns")
runs.Parent = game:GetService("Workspace")
local run = new("Folder", "test")
run.Parent = runs
run:SetAttribute("RouteLeg", 6)
run:SetAttribute("RouteLegName", "The North Pole Sanctuary")
run:SetAttribute("SideQuests", string.rep("Deliver presents to the Sanctuary\n", 12))
run:SetAttribute("CandyBonds", 30)
player:SetAttribute("CargoWeight", 140)
player:SetAttribute("KnitHelmet", true)
player:SetAttribute("PaddedCoat", true)
player:SetAttribute("ExpressRunId", "test")
local update = {
	distanceKm = 59.9,
	routeDistanceKm = 60,
	speed = 150,
	timeRemaining = 100,
	fuelPct = 60,
	passengersOnboard = 20,
	maxSeats = 20,
	jingleBucks = 99999,
	isNight = false,
}
for _, viewport in
	{
		{ "Phone landscape", 844, 390, true },
		{ "Landscape safe area", 780, 354, true },
		{ "Phone portrait", 390, 844, true },
		{ "Tablet", 1024, 768, true },
		{ "Desktop", 1280, 720, false },
	}
do
	local name, w, h, touch = table.unpack(viewport)
	local route = playerGui.ExpressRouteTracker
	route.AbsoluteSize = roblox.Vector2.new(w, h)
	screen.Gui.AbsoluteSize = roblox.Vector2.new(w, h)
	input.PreferredInput = if touch
		then roblox.Enum.PreferredInput.Touch
		else roblox.Enum.PreferredInput.KeyboardAndMouse
	screen.Gui:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	runService.Heartbeat:Fire(1)
	remotes.RunHudUpdate.OnClientEvent:Fire(update)
	cue("Conductor · Entering the North Pole Sanctuary. Watch the line ahead.", 6, true)
	local layout = PixelStyle.Layout(w, h, touch)
	local gui = screen.Gui
	local widgets = {
		{ "Dashboard", geometry(gui.RunDashboard, w, h) },
		{ "Currency", geometry(gui.RunCurrency, w, h) },
		{ "Badges", geometry(gui.RunBadges, w, h) },
		{ "Subtitle", geometry(gui.RunSubtitle, w, h) },
		{ "RouteToggle", geometry(route.Toggle, w, h) },
		{ "RouteTracker", geometry(route.Panel, w, h) },
		{ "Boss", layout.Boss },
		{ "Noticed", layout.Noticed },
		{ "Toasts", layout.Toasts },
		{ "Ammo", layout.Ammo },
	}
	if touch then
		table.insert(widgets, { "TouchControls", geometry(gui.TouchControls, w, h) })
	end
	local aim = rect(w / 2 - 30, h / 2 - 20, 60, 40)
	local thumb, jump = rect(0, h - 170, 170, 170), rect(w - 124, h - 170, 124, 170)
	for index, widget in widgets do
		local key, bounds = table.unpack(widget)
		check(
			bounds.X >= 0 and bounds.Y >= 0 and bounds.X + bounds.Width <= w and bounds.Y + bounds.Height <= h,
			name .. " " .. key .. " exceeds the safe area"
		)
		if bounds.Height > 0 then
			check(not intersect(bounds, aim), name .. " " .. key .. " crosses the aim zone")
			if touch then
				check(not intersect(bounds, thumb), name .. " " .. key .. " intrudes on the thumbstick")
				check(not intersect(bounds, jump), name .. " " .. key .. " intrudes on jump")
			end
			for otherIndex = index + 1, #widgets do
				local otherKey, otherBounds = table.unpack(widgets[otherIndex])
				if otherBounds.Height > 0 then
					check(not intersect(bounds, otherBounds), name .. " " .. key .. " overlaps " .. otherKey)
				end
			end
		end
	end
	check(
		route.Enabled and route.Panel.Visible and route.Panel:IsA("ScrollingFrame"),
		name .. " Route details can scroll"
	)
	check(
		route.Panel.AutomaticCanvasSize == roblox.Enum.AutomaticSize.None,
		name .. " Route details use explicit canvas"
	)
	check(not intersect(layout.FieldNote, aim), name .. " field note leaves the aim clear")
	if touch then
		local function checkButtons(parent, width, height)
			for _, button in parent:GetChildren() do
				if button:IsA("TextButton") then
					local size = geometry(button, width, height)
					check(
						size.Width >= 44 and size.Height >= 44,
						name .. " " .. button.Text .. " target is below 44px"
					)
				end
			end
		end
		checkButtons(gui.TouchControls.Interact, layout.TouchControls.Width, 44)
		checkButtons(gui.TouchControls.Train, layout.TouchControls.Width, 44)
		checkButtons(gui.RunDashboard.PassengersAndCash, layout.Dashboard.Width - 12, 44)
		checkButtons(gui.RunSubtitle, layout.Subtitle.Width, layout.Subtitle.Height)
		check(
			layout.RouteToggle.Width >= 44 and layout.RouteToggle.Height >= 44,
			name .. " Route target is below 44px"
		)
	end
	local modalAim = layout.RunModal
	check(not intersect(modalAim, aim), name .. " active gameplay panels leave the aim clear")
end

findText(screen.Gui.RunDashboard, "Options").Activated:Fire()
check(optionsOpened == 1, "Gameplay Options invokes the settings entry point")
screen.Gui:SetAttribute("RunSaveStatusVisible", true)
check(not screen.Gui.RunSubtitle.Visible, "The save banner has first claim on the subtitle lane")
screen.Gui:SetAttribute("RunSaveStatusVisible", false)
check(screen.Gui.RunSubtitle.Visible, "A cleared save banner gives the lane back to the active subtitle")
screen.Notice("Purchase added to your balance.")
check(
	screen.Gui.Notice.Visible and not screen.Gui.RunSubtitle.Visible,
	"The notice has first claim on the subtitle lane"
)

local leave = findText(screen.Gui.RunDashboard, "Leave")
leave.Activated:Fire()
check(screen.Active() == "LeaveRun", "Leave opens confirmation")
local staleLeave = findText(screen.Body, "Back to the lodge")
player:SetAttribute("Downed", true)
check(screen.Active() ~= "LeaveRun", "Downed clears the open leave confirmation")
staleLeave.Activated:Fire()
check(remotes.PartyAction.__lastSent == nil, "A stale leave button cannot dispatch LeaveRun")
check(screen.Active() ~= "LeaveRun", "Stale confirmation never reopens")
player:SetAttribute("Downed", false)
player:SetAttribute("ExpressRunId", nil)

local gift = Engine.require(folder.GiftUiClient).Start(screen)
local profile = table.clone(playerModule.Get())
profile.status = "Ready"
profile.giftCredits = { StartingPassengerCar = 1 }
remotes.PlayerDataSync.OnClientEvent:Fire(profile)
gift()
local recipient = screen.Body.GiftRecipient
recipient.Text = "AnotherPlayer"
recipient:GetPropertyChangedSignal("Text"):Fire()
screen.Open("Replacement", "A different menu", function() end)
gift()
check(screen.Body.GiftRecipient.Text == "", "Changing panels clears the gift recipient draft")
check(
	screen.Body.AutomaticCanvasSize == roblox.Enum.AutomaticSize.None,
	"Shared modal uses an explicit scrolling canvas"
)
local list = screen.Body:FindFirstChildOfClass("UIListLayout")
list.AbsoluteContentSize = roblox.Vector2.new(320, 618)
list:GetPropertyChangedSignal("AbsoluteContentSize"):Fire()
check(screen.Body.CanvasSize.Y.Offset == 650, "Shared canvas includes the last row and bottom padding")

local scroller = new("ScrollingFrame", "ScaledCanvas")
local scaledList = new("UIListLayout", "ScaleFixture")
local scale = new("UIScale", "ScaleFixture")
scale.Scale = 0.8
scaledList.AbsoluteContentSize = roblox.Vector2.new(200, 400)
Ui.BindCanvas(scroller, scaledList, 32, scale)
check(
	scroller.CanvasSize.Y.Offset == 532,
	"A canvas under 0.8 UIScale converts screen pixels back to canvas pixels"
)

local shop = Engine.require(folder.ShopButton)
local buy = nil
screen.Open("PurchaseProbe", "Purchase", function(body)
	buy = shop.Create(screen, body, "BuyProduct", "ExtraCarInstant", "1 car credit")
end)
buy.Activated:Fire()
check(
	buy.Text == "1 car credit · Pending" and not buy.Interactable,
	"A request immediately disables the purchase"
)
local requested = remotes.ShopAction.__lastSent
buy.Activated:Fire()
check(remotes.ShopAction.__lastSent == requested, "Tapping Pending cannot issue another request")
screen.Close()
screen.Open("PurchaseProbe", "Purchase", function(body)
	buy = shop.Create(screen, body, "BuyProduct", "ExtraCarInstant", "1 car credit")
end)
check(buy.Text == "1 car credit · Pending", "A submitted checkout survives changing panels")
local extraCarId = Engine.require(replicated.Contracts.MonetizationConfig).DevProducts.ExtraCarInstant.Id
-- The cancel arrives with the live product ID, which the pending checkout must match.
marketplace.PromptProductPurchaseFinished:Fire(player.UserId, extraCarId, false)
check(buy.Interactable and buy.Text == "1 car credit · 49 Robux", "Cancel restores the purchase button")
buy.Activated:Fire()
remotes.ShopAction.OnClientEvent:Fire({ kind = "ProductGranted", key = "ExtraCarInstant" })
check(buy.Interactable, "Receipt confirmation releases the purchase lock")

local dashboard = screen.Gui.RunDashboard
tracker.Stop()
screen.Destroy()
remotes.RunHudUpdate.OnClientEvent:Fire(update)
check(screen.Gui.Parent == nil and not dashboard.Visible, "Destroy disconnects later HUD updates")
check(#Engine.warnings == 0, "Headless Express UI completes without warnings")

for _, failure in failures do
	print("FAIL: " .. failure)
end
assert(#failures == 0, string.format("%d of %d mobile HUD checks failed", #failures, checks))
print(string.format("%d mobile HUD checks passed", checks))
