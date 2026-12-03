--!strict
-- Route tracker: a small collapsible panel on the left edge showing where the crew is on the 60 km route and
-- what they are working on. Reads the run folder attributes published by the server:
--   RouteLeg, RouteLegName      (WorldStreamer)
--   TownAheadName, TownAheadMetres (RunManager)
--   CrossingName, CrossingKind, CrossingMetres (RunManager)
--   SideQuests                  (SideQuestService, one quest per line)
--   HiredHands                  (HiredHandService, comma-separated)
--   VaultTimer, VaultPaused     (RareFindService, while a vault alarm runs)
-- Presentation only; refreshes twice a second on Heartbeat. The toggle button is 44 px for phones.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ClientRun = require(script.Parent.ClientRun)

local RouteTrackerClient = {}

local started = false
local connection: RBXScriptConnection? = nil
local sinceRefresh = 0
local gui: ScreenGui? = nil
local body: TextLabel? = nil
local frame: Frame? = nil
local collapsed = false

local LEG_COUNT = 6
local NIGHT_EVENT_LABELS: { [string]: string } = {
	SilentBlizzard = "Silent Blizzard",
	BlueFrostMoon = "Blue Frost Moon",
	CrimsonAurora = "Crimson Aurora",
	CracklingStorm = "Crackling Storm",
}

local function make(className: string, props: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className)
	for key, value in props do
		(instance :: any)[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local function build()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local screen = make("ScreenGui", {
		Name = "ExpressRouteTracker",
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		DisplayOrder = 4,
		Enabled = false,
	}, playerGui)
	local panel = make("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.45, 0),
		Size = UDim2.fromScale(0.3, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(16, 22, 34),
		BackgroundTransparency = 0.3,
	}, screen)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
	}, panel)
	make("UISizeConstraint", { MinSize = Vector2.new(180, 0), MaxSize = Vector2.new(320, math.huge) }, panel)
	local text = make("TextLabel", {
		Name = "Body",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 14,
		TextWrapped = true,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = Color3.fromRGB(235, 240, 250),
		Text = "",
	}, panel)
	local toggle = make("TextButton", {
		Name = "Toggle",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.45, -70),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = Color3.fromRGB(118, 18, 26),
		TextColor3 = Color3.fromRGB(240, 190, 60),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		Text = "≡",
	}, screen)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, toggle)
	toggle.Activated:Connect(function()
		collapsed = not collapsed
		panel.Visible = not collapsed
	end)
	gui, frame, body = screen, panel, text
end

local function escape(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

-- The panel text for a run folder (exposed for the headless client test).
function RouteTrackerClient.Compose(folder: Instance): string
	local lines = {}
	local leg = folder:GetAttribute("RouteLeg")
	local legName = folder:GetAttribute("RouteLegName")
	if type(leg) == "number" then
		table.insert(lines, `<b>Leg {leg}/{LEG_COUNT}</b> · {escape(tostring(legName or ""))}`)
	end
	local town = folder:GetAttribute("TownAheadName")
	local metres = folder:GetAttribute("TownAheadMetres")
	if type(town) == "string" and type(metres) == "number" then
		local detail = if metres <= 50 then "Trackside" else string.format("%d m ahead", metres)
		table.insert(lines, `<b>{escape(town)}</b> · {detail}`)
	end
	local crossing = folder:GetAttribute("CrossingName")
	local kind = folder:GetAttribute("CrossingKind")
	local gap = folder:GetAttribute("CrossingMetres")
	if type(crossing) == "string" and type(gap) == "number" then
		local detail = if gap > 0
			then string.format("%d m ahead", gap)
			elseif kind == "Tunnel" then "In tunnel"
			else "On bridge"
		table.insert(lines, `<b>{escape(crossing)}</b> · {detail}`)
	end
	local nightEvent = folder:GetAttribute("NightEvent")
	if type(nightEvent) == "string" and nightEvent ~= "" and nightEvent ~= "None" then
		local eventLabel = NIGHT_EVENT_LABELS[nightEvent] or nightEvent
		local color = if nightEvent == "CracklingStorm" then "#F0BE3C" else "#7DD3FC"
		table.insert(lines, `<font color="{color}"><b>NIGHT EVENT:</b> {escape(eventLabel)}</font>`)
	end
	if folder:GetAttribute("SiegeActive") == true then
		local progress = folder:GetAttribute("SiegeProgress")
		local wave = folder:GetAttribute("SiegeWave")
		local paused = folder:GetAttribute("SiegePaused") == true
		local pct = math.round(math.clamp(if type(progress) == "number" then progress else 0, 0, 1) * 100)
		local waveNum = if type(wave) == "number" then wave else 1
		table.insert(
			lines,
			`<font color="#F87171"><b>DRAWBRIDGE SIEGE</b> · Wave {waveNum} · {pct}%{if paused
				then " — RETURN TO CRANK!"
				else " (HOLD!)"}</font>`
		)
	elseif folder:GetAttribute("SiegeOpened") == true then
		table.insert(
			lines,
			`<font color="#86EFAC"><b>DRAWBRIDGE OPEN!</b> Drive across to the Sanctuary!</font>`
		)
	end
	local timer = folder:GetAttribute("VaultTimer")
	if type(timer) == "number" then
		local paused = folder:GetAttribute("VaultPaused") == true
		table.insert(
			lines,
			`<font color="#F0BE3C"><b>VAULT</b> {timer}s{if paused then " — get back to the vault!" else ""}</font>`
		)
	end
	local quests = folder:GetAttribute("SideQuests")
	if type(quests) == "string" and quests ~= "" then
		table.insert(lines, "<b>Side quests</b>")
		for _, line in string.split(quests, "\n") do
			table.insert(lines, `• {escape(line)}`)
		end
	end
	local hands = folder:GetAttribute("HiredHands")
	if type(hands) == "string" and hands ~= "" then
		table.insert(lines, `<b>Hands:</b> {escape(hands)}`)
	end
	return table.concat(lines, "\n")
end

local function refresh()
	local screen, label, panel = gui, body, frame
	if not screen or not label or not panel then
		return
	end
	local folder = ClientRun.GetRunFolder()
	if not folder then
		screen.Enabled = false
		return
	end
	local text = RouteTrackerClient.Compose(folder)
	screen.Enabled = text ~= ""
	label.Text = text
	panel.Visible = not collapsed
end

function RouteTrackerClient.Start()
	if started then
		return
	end
	started = true
	build()
	connection = RunService.Heartbeat:Connect(function(dt: number)
		sinceRefresh += dt
		if sinceRefresh < 0.5 then
			return
		end
		sinceRefresh = 0
		local ok, message = pcall(function()
			refresh()
		end)
		if not ok then
			warn(`[RouteTrackerClient] {message}`)
		end
	end)
end

function RouteTrackerClient.Stop()
	started = false
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
end

return RouteTrackerClient
