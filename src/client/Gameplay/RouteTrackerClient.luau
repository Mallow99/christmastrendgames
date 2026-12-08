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
local UserInputService = game:GetService("UserInputService")
local PixelStyle = require(script.Parent.Parent.UI.PixelStyle)

local ClientRun = require(script.Parent.ClientRun)

local RouteTrackerClient = {}

local started = false
local connections: { RBXScriptConnection } = {}
local sinceRefresh = 0
local gui: ScreenGui? = nil
local body: TextLabel? = nil
local frame: ScrollingFrame? = nil
local toggle: TextButton? = nil
local routeRun: string? = nil
local collapsed = false

local LEG_COUNT = 6
local NIGHT_EVENT_LABELS: { [string]: string } = {
	SilentBlizzard = "Silent Blizzard",
	BlueFrostMoon = "Blue Frost Moon",
	CrimsonAurora = "Crimson Aurora",
	CracklingStorm = "Crackling Storm",
}

local function place()
	local screen, panel, control = gui, frame, toggle
	if not screen or not panel or not control then
		return
	end
	local view = screen.AbsoluteSize
	if typeof(view) ~= "Vector2" or view.X <= 0 or view.Y <= 0 then
		return
	end
	local layout =
		PixelStyle.Layout(view.X, view.Y, UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	PixelStyle.Place(panel, layout.RouteTracker)
	PixelStyle.Place(control, layout.RouteToggle)
	panel.Visible = not collapsed and layout.RouteTracker.Height >= 44
end

local function build()
	local color = PixelStyle.Color
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local screen = Instance.new("ScreenGui")
	screen.Name = "ExpressRouteTracker"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.DisplayOrder = 4
	screen.Enabled = false
	screen.Parent = playerGui

	local panel = Instance.new("ScrollingFrame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = color.Night
	panel.BackgroundTransparency = 0.12
	panel.VerticalScrollBarInset = Enum.ScrollBarInset.Always
	panel.ScrollBarThickness = 4
	panel.ScrollingDirection = Enum.ScrollingDirection.Y
	panel.Parent = screen
	PixelStyle.Outline(panel, color.Edge)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.Parent = panel
	local list = Instance.new("UIListLayout")
	list.Parent = panel
	PixelStyle.BindCanvas(panel, list, 12)
	local text = Instance.new("TextLabel")
	text.Name = "Body"
	text.Size = UDim2.fromScale(1, 0)
	text.AutomaticSize = Enum.AutomaticSize.Y
	text.BackgroundTransparency = 1
	text.Font = color.BodyFont
	text.TextSize = 13
	text.TextColor3 = color.Ink
	text.TextWrapped = true
	text.RichText = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Parent = panel

	local control = Instance.new("TextButton")
	control.Name = "Toggle"
	control.Text = "Route"
	control.Font = color.BodyFont
	control.TextSize = 13
	control.BackgroundColor3 = color.Pine
	control.TextColor3 = color.Ink
	control.Parent = screen
	PixelStyle.Outline(control, color.Gold)
	PixelStyle.Bezel(control, color.Edge)
	PixelStyle.PressFeedback(control)
	control.Activated:Connect(function()
		collapsed = not collapsed
		place()
	end)
	gui, frame, body, toggle = screen, panel, text, control
	table.insert(connections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
	table.insert(connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(place))
	place()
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
	local runId = ClientRun.GetRunId()
	if runId ~= routeRun then
		routeRun = runId
		collapsed = false
		panel.CanvasPosition = Vector2.zero
	end
	local player = Players.LocalPlayer
	local text = RouteTrackerClient.Compose(folder)
	screen.Enabled = text ~= ""
		and player:GetAttribute("ExpressHudHidden") ~= true
		and not ClientRun.IsDowned()
		and not PixelStyle.ModalOpen(player:FindFirstChildOfClass("PlayerGui"))
	label.Text = text
	place()
end

function RouteTrackerClient.Start()
	if started then
		return
	end
	started = true
	build()
	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt: number)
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
	)
end

function RouteTrackerClient.Stop()
	started = false
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	sinceRefresh = 0
	routeRun = nil
	collapsed = false
	if gui then
		gui:Destroy()
		gui, frame, body, toggle = nil, nil, nil, nil
	end
end

return RouteTrackerClient
