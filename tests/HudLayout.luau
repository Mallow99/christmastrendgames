--!strict
-- Mobile HUD geometry, >= 44 px touch targets, non-overlapping top-row rects, responsive modal clamps,
-- and modal precedence rules.

local Currency = require("../src/shared/Config/Currency")
local HudLayout = require("../src/shared/Utils/HudLayout")

local function overlaps(a: HudLayout.Rect, b: HudLayout.Rect): boolean
	return a.X < b.X + b.Width and b.X < a.X + a.Width and a.Y < b.Y + b.Height and b.Y < a.Y + a.Height
end

assert(Currency.Name == "Bucks", "HUD currency label must be Bucks")

-- Touch targets meet the 44 px mobile floor.
assert(HudLayout.MinTouch >= 44, "MinTouch must be >= 44")
assert(HudLayout.LedgerRect().Height >= 44, "CoinLedger height must be >= 44")
assert(HudLayout.StoreTabRect().Height >= 44, "StoreTab height must be >= 44")
assert(HudLayout.StoreTabRect().Width >= 44, "StoreTab width must be >= 44")
assert(HudLayout.RunPanel.ButtonHeight >= 44, "Run modal buttons must be >= 44")
assert(HudLayout.ComputerPanel.CloseSize >= 44, "Computer close button must be >= 44")
assert(HudLayout.ComputerPanel.RowButtonHeight >= 44, "Computer row buttons must be >= 44")
assert(HudLayout.ComputerPanel.RowButtonMinWidth >= 44, "Computer row buttons min width must be >= 44")

-- Top-row HUD items never collide on portrait phones, narrow landscape phones, or desktop.
local ledger = HudLayout.LedgerRect()
local storeTab = HudLayout.StoreTabRect()
assert(not overlaps(ledger, storeTab), "CoinLedger and StoreTab must not overlap")

for _, width in { 320, 360, 429, 430, 440, 500, 720, 1024, 1280 } do
	local calendar = HudLayout.CalendarRect(width)
	assert(
		calendar.X >= 0 and calendar.X + calendar.Width <= width,
		`Calendar out of bounds at width {width}`
	)
	assert(not overlaps(ledger, calendar), `Calendar overlaps CoinLedger at width {width}`)
	assert(not overlaps(storeTab, calendar), `Calendar overlaps StoreTab at width {width}`)
	local hintTop = HudLayout.HintTop(width)
	assert(hintTop >= ledger.Y + ledger.Height, `ShopHint overlaps CoinLedger at width {width}`)
	assert(hintTop >= calendar.Y + calendar.Height, `ShopHint overlaps Calendar at width {width}`)
	assert(
		HudLayout.HintTop(width, true) >= hintTop + HudLayout.HolidayHeight + HudLayout.TopGap,
		`ShopHint overlaps the holiday badge at width {width}`
	)
end

-- Responsive modals fit inside small landscape phone safe areas (500 x 280 and 720 x 330).
for _, viewport in { { 500, 280 }, { 720, 330 }, { 360, 640 }, { 1280, 720 } } do
	local vw, vh = viewport[1], viewport[2]
	local rw, rh = HudLayout.PanelSize(vw, vh, HudLayout.RunPanel)
	assert(rw <= vw and rh <= vh, `RunPanel overflows {vw}x{vh}: {rw}x{rh}`)
	local cw, ch = HudLayout.PanelSize(vw, vh, HudLayout.ComputerPanel)
	assert(cw <= vw and ch <= vh, `ComputerPanel overflows {vw}x{vh}: {cw}x{ch}`)
end

-- ScreenGui layer ordering keeps notices above all modals and phase modals above Store/Computer.
assert(HudLayout.DisplayOrder.Hud < HudLayout.DisplayOrder.Computer, "Computer above Hud")
assert(HudLayout.DisplayOrder.Computer < HudLayout.DisplayOrder.Run, "Run above Computer")
assert(HudLayout.DisplayOrder.Run < HudLayout.DisplayOrder.Opening, "Opening above Run")
assert(HudLayout.DisplayOrder.Opening < HudLayout.DisplayOrder.Notices, "Notices above all modals")

-- Modal precedence rules.
assert(HudLayout.CanOpenModal(nil, "Store"), "Store opens when no modal is active")
assert(HudLayout.CanOpenModal("", "Computer"), "Computer opens when no modal is active")
assert(HudLayout.CanOpenModal("Store", "Computer"), "Computer can replace Store")
assert(HudLayout.CanOpenModal("Computer", "Store"), "Store can replace Computer")
assert(HudLayout.CanOpenModal("Computer", "Run"), "Run preempts Computer")
assert(HudLayout.CanOpenModal("Store", "Run"), "Run preempts Store")
assert(not HudLayout.CanOpenModal("Run", "Computer"), "Computer cannot open over Run")
assert(not HudLayout.CanOpenModal("Run", "Store"), "Store cannot open over Run")
assert(HudLayout.CanOpenModal("Run", "Opening"), "Opening preempts Run")
assert(not HudLayout.CanOpenModal("Opening", "Run"), "Run cannot open over Opening")
assert(not HudLayout.CanOpenModal("", "UnknownModal"), "Unknown modal rejected")

print("HUD layout, >=44px touch targets, and modal precedence passed")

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
local textService = service("TextService")
Engine.method("GetTextSize", function(self)
	return roblox.Vector2.new(260, self.__measuredHeight or 15)
end, "TextService")
local input = service("UserInputService")
input.PreferredInput = roblox.Enum.PreferredInput.KeyboardAndMouse
Engine.method("IsServer", function()
	return false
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
for _, viewport in
	{
		{ 320, 568 },
		{ 360, 640 },
		{ 480, 320 },
		{ 500, 280 },
		{ 720, 330 },
		{ 814, 619 },
		{ 900, 600 },
		{ 1280, 720 },
		{ 1920, 1080 },
	}
do
	local width, height = viewport[1], viewport[2]
	for _, touch in { false, true } do
		local layout = PixelStyle.Layout(width, height, touch)
		local function inside(rect)
			return rect.X >= 0
				and rect.Y >= 0
				and rect.X + rect.Width <= width
				and rect.Y + rect.Height <= height
		end
		for _, name in
			{ "Dashboard", "Subtitle", "Boss", "Noticed", "Toasts", "FieldNote", "Currency", "Ammo" }
		do
			assert(inside(layout[name]), name .. " must fit " .. width .. "x" .. height)
		end
		for _, name in { "Boss", "Noticed", "Toasts", "FieldNote" } do
			assert(not overlaps(layout.Dashboard, layout[name]), name .. " overlaps run dashboard")
			assert(not overlaps(layout.Subtitle, layout[name]), name .. " overlaps subtitle")
			assert(not overlaps(layout.Currency, layout[name]), name .. " overlaps currency")
		end
		assert(not overlaps(layout.Dashboard, layout.Subtitle), "dashboard overlaps subtitle")
		if layout.ShowLegend then
			assert(inside(layout.Legend), "legend must fit the safe area")
			assert(not overlaps(layout.Subtitle, layout.Legend), "subtitle / Skip overlaps keybind legend")
		end
		assert(not overlaps(layout.Currency, layout.Ammo), "currency overlaps ammo")
		assert(layout.FieldNote.Height >= 44, "field note must have a usable scrolling window")
	end
end

local Ui = Engine.require(folder.Ui)
local screen = Ui.Create()
screen.Gui.AbsoluteSize = roblox.Vector2.new(1280, 720)
assert(screen.Gui.DisplayOrder == 10, "public screen order must remain 10")
local modal = screen.Gui.ModalLayer
assert(modal.CursorUnlock.Modal == true, "modal must release first-person cursor lock")
local clicked = 0
screen.Open("PixelTest", "STATION LEDGER", function(body)
	Ui.Label(body, "Supplies for the winter frontier.", 40)
	Ui.Button(body, "Board", function()
		clicked += 1
	end, true)
end)
assert(screen.Active() == "PixelTest" and modal.Visible, "public Open must show the modal")
local button = screen.Body:FindFirstChildOfClass("TextButton")
button.Activated:Fire()
assert(clicked == 1, "button callback must remain wired")
assert(button.Size.Y.Offset >= 44, "pixel buttons retain touch target height")
assert(button.PixelShadowBottom.BackgroundTransparency ~= 1, "button shadow must be solid")
button.GuiState = roblox.Enum.GuiState.Press
button:GetPropertyChangedSignal("GuiState"):Fire()
assert(button.PixelShadowBottom.Visible == false, "press removes the hard shadow")
button.GuiState = roblox.Enum.GuiState.Idle
button:GetPropertyChangedSignal("GuiState"):Fire()
assert(button.PixelShadowBottom.Visible == true, "release restores the hard shadow")
screen.Close()
assert(screen.Active() == nil and not modal.Visible, "public Close must hide the cursor unlock layer")

local cue = Engine.require(folder.HudClient).Start(screen, function() end, function() end)
remotes.RunHudUpdate.OnClientEvent:Fire({
	distanceKm = 12.5,
	speed = 45,
	timeRemaining = 123,
	fuelPct = 75,
	passengersOnboard = 2,
	maxSeats = 4,
	jingleBucks = 120,
	isNight = false,
})
assert(
	screen.Gui.RunDashboard.Visible and screen.Gui.RunCurrency.Text == "$120 JB",
	"HUD must render server stats"
)
for _, viewport in { { 360, 640 }, { 500, 280 }, { 1280, 720 } } do
	screen.Gui.AbsoluteSize = roblox.Vector2.new(viewport[1], viewport[2])
	screen.Gui:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	local expected = PixelStyle.Layout(viewport[1], viewport[2], false)
	assert(
		screen.Gui.RunDashboard.Position.X.Offset == expected.Dashboard.X,
		"dashboard must follow shared geometry"
	)
end
cue("Conductor: keep the furnace fed.", 1, true)
assert(screen.Gui.RunSubtitle.Visible, "subtitles must still display")
for _, descendant in screen.Gui:GetDescendants() do
	assert(
		not descendant:IsA("UICorner") and not descendant:IsA("UIGradient"),
		"pixel UI must have no rounded/glossy decoration"
	)
	if descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
		assert(
			descendant.Font == roblox.Enum.Font.Code or descendant.Font == roblox.Enum.Font.Arcade,
			"all UI text uses pixel fonts"
		)
	end
end
remotes.ShopAction.OnClientEvent:Fire({
	kind = "RunResult",
	rewardRecorded = true,
	starterOffer = false,
	result = {
		victory = true,
		distanceKm = 60,
		enemiesKilled = 24,
		candyBonds = 2,
		ornamentsEarned = 66,
		presentsDelivered = 3,
		kidsRescued = 4,
		vaultsOpened = 2,
		wrecksSalvaged = 1,
		bucksEarned = 2450,
		townsVisited = 4,
		auroraCaught = true,
	},
})
assert(screen.Active() == "Results", "settlement opens the run card")
local report = screen.Body.RunCard
local metrics = {
	Distance = "60.00 km",
	["Enemies defeated"] = "24",
	["Candy Bonds"] = "2",
	["Ornaments earned"] = "+66",
	["Presents delivered"] = "3",
	["Passengers rescued"] = "4",
}
local found = 0
for _, row in report:GetChildren() do
	if row.Name == "StatRow" then
		for _, tile in row:GetChildren() do
			local expected = metrics[tile.Name]
			assert(
				expected and tile:FindFirstChildOfClass("TextLabel").Text == expected,
				"run card renders settled stats"
			)
			found += 1
		end
	end
end
assert(found == 6, "run card shows six primary metrics")
-- The Haul section: vaults, wrecks, Jingle Bucks, towns, and the Aurora Reindeer banner when it was caught.
local haul = {
	["Vaults cracked"] = "2",
	["Wrecks salvaged"] = "1",
	["Jingle Bucks earned"] = "2450",
	["Snow Towns reached"] = "4",
}
local haulFound = 0
for _, row in report:GetChildren() do
	if row.Name == "HaulRow" then
		for _, tile in row:GetChildren() do
			local expected = haul[tile.Name]
			assert(
				expected and tile:FindFirstChildOfClass("TextLabel").Text == expected,
				"run card renders the haul"
			)
			haulFound += 1
		end
	end
end
assert(haulFound == 4, "run card shows four haul metrics")
assert(report:FindFirstChild("HaulTitle") ~= nil, "haul section has its heading")
assert(report:FindFirstChild("AuroraBanner") ~= nil, "a caught Aurora Reindeer gets a banner")
screen.Close()
remotes.ShopAction.OnClientEvent:Fire({
	kind = "RunResult",
	rewardRecorded = true,
	starterOffer = false,
	result = { victory = false, distanceKm = 12, ornamentsEarned = 5, kidsRescued = 0 },
})
local plain = screen.Body.RunCard
assert(plain:FindFirstChild("AuroraBanner") == nil, "no Aurora banner when it got away")
local zeros = 0
for _, row in plain:GetChildren() do
	if row.Name == "HaulRow" then
		for _, tile in row:GetChildren() do
			assert(tile:FindFirstChildOfClass("TextLabel").Text == "0", "an older report shows zero haul")
			zeros += 1
		end
	end
end
assert(zeros == 4, "haul rows render even with no haul data")
screen.Close()

textService.__measuredHeight = 60
screen.Notice("Conductor: The Sanctuary gates are open. Santa and the travelers are home.")
local notice = screen.Gui.Notice
notice:GetPropertyChangedSignal("AbsoluteSize"):Fire()
assert(notice.Size.Y.Offset >= 78, "wrapped notices must reserve their measured text height plus padding")
assert(#Engine.warnings == 0, "pixel UI integration must not warn")
print("Pixel HUD lanes, menu API, cursor unlock, button feedback, and fonts passed")
