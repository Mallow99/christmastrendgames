--!nocheck
local Engine = require("./support/ExpressEngine")
local checkGeometry = require("./support/StopGeometry")
local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, require("@lune/process").cwd)
local server = game:GetService("ServerScriptService")
local config = Engine.require(server.Gameplay.ExpressConfig)
local service = Engine.require(server.World.SafeZoneService)
local folder = game:GetService("Workspace")
local zones = setmetatable({
	run = {
		modifiers = {},
		laneX = 920,
		seed = 41,
		world = {
			GetFeatureFolder = function()
				return folder
			end,
		},
	},
	builtListeners = {},
}, service)
for theme in config.StationThemes do
	local station = { index = 1, name = theme, theme = theme, z = 8000 }
	local model = zones:_buildStation(station)
	checkGeometry(model, 700)
	assert(
		model:FindFirstChild("SellPad")
			and model:FindFirstChild("Stand_Coal")
			and model:FindFirstChild("KidDeliveryZone"),
		"station services"
	)
	model:Destroy()
end
local sanctuary =
	{ index = 6, name = "Sanctuary", theme = "Junction", z = config.Track.FinishZ, isSanctuary = true }
local terminal = zones:_buildSanctuary(sanctuary)
checkGeometry(terminal, 700)
print("All station themes and Sanctuary pass geometry and budget.")
