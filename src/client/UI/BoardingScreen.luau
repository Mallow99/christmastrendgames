--!strict
-- The screen shown while a crew hops between the lodge and its reserved run server, so the teleport reads as
-- boarding the train rather than a disconnect. Set as the teleport GUI here; ReplicatedFirst.TeleportArrival keeps
-- it up on the far side until the destination is ready. Scripts inside a teleport GUI do not run, so it is static.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- Looked up on use: some headless harnesses have no TeleportService, and the screen is optional there.
local function teleportService(): TeleportService
	return game:GetService("TeleportService")
end
local Theme = require(ReplicatedStorage.Config.Theme)

local BoardingScreen = {}
BoardingScreen.Name = "ExpressBoardingScreen"

local COPY = table.freeze({
	Lobby = table.freeze({
		title = "Boarding the North Pole Express...",
		subtitle = "Your crew is climbing aboard. Hold on to your hat!",
	}),
	Run = table.freeze({
		title = "Heading back to Midnight Dream Town...",
		subtitle = "Your run is saved. The lodge fire is warm.",
	}),
})

local function label(parent: Instance, text: string, size: number, color: Color3, y: number): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.AnchorPoint = Vector2.new(0.5, 0.5)
	item.Position = UDim2.new(0.5, 0, 0.5, y)
	item.Size = UDim2.new(0.9, 0, 0, size + 12)
	item.Font = Theme.Express.DisplayFont
	item.Text = text
	item.TextColor3 = color
	item.TextSize = size
	item.TextScaled = false
	item.TextWrapped = true
	item.Parent = parent
	return item
end

function BoardingScreen.Build(mode: string): ScreenGui
	local copy = if mode == "Run" then COPY.Run else COPY.Lobby
	local gui = Instance.new("ScreenGui")
	gui.Name = BoardingScreen.Name
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1000
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.BorderSizePixel = 0
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Theme.Express.Night
	backdrop.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Theme.Express.Night, Theme.Express.Panel)
	gradient.Parent = backdrop
	local lights = label(backdrop, "• • • • • • • • •", 28, Theme.Express.BulbRed, -86)
	lights.Name = "Lights"
	local title = label(backdrop, copy.title, 40, Theme.Express.Gold, -20)
	title.Name = "Title"
	local subtitle = label(backdrop, copy.subtitle, 22, Theme.Express.Muted, 36)
	subtitle.Name = "Subtitle"
	return gui
end

-- Sets the teleport GUI for this server's direction of travel. Safe to call where teleports are unavailable.
function BoardingScreen.Install()
	local function apply()
		local mode = workspace:GetAttribute("ExpressServerMode")
		local ok, problem = pcall(function()
			teleportService():SetTeleportGui(
				BoardingScreen.Build(if mode == "Run" then "Run" else "Lobby") :: any
			)
		end)
		if not ok then
			warn("[North Pole Express] Boarding screen unavailable: " .. tostring(problem))
		end
	end
	apply()
	workspace:GetAttributeChangedSignal("ExpressServerMode"):Connect(apply)
end

export type ArrivingReport = { result: { [string]: any }, rewardRecorded: boolean, starterOffer: boolean }

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

-- The run report a reserved run server sent along with this player's return teleport, if any. Display only:
-- the server already settled and saved every reward before the teleport.
function BoardingScreen.ArrivingReport(teleportData: unknown): ArrivingReport?
	if type(teleportData) ~= "table" then
		return nil
	end
	local reports = (teleportData :: any).runReports
	local player = Players.LocalPlayer
	if type(reports) ~= "table" or not player then
		return nil
	end
	local report = reports[tostring(player.UserId)]
	local result = type(report) == "table" and report.result
	if
		type(result) ~= "table"
		or not finite(result.distanceKm)
		or not finite(result.kidsRescued)
		or not finite(result.ornamentsEarned)
		or type(result.victory) ~= "boolean"
	then
		return nil
	end
	return {
		result = result,
		rewardRecorded = report.rewardRecorded == true,
		starterOffer = report.starterOffer == true,
	}
end

function BoardingScreen.LocalTeleportData(): unknown
	local ok, data = pcall(function()
		return teleportService():GetLocalPlayerTeleportData()
	end)
	return if ok then data else nil
end

return table.freeze(BoardingScreen)
