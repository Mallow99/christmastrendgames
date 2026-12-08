--!strict
-- Starts the North Pole Express gameplay clients. Each module's Start is idempotent, so Agent 2's client
-- bootstrap may also require and start them without double-binding anything.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Wait for shared ReplicatedStorage folders and sibling PlayerScripts folders before requiring modules.
ReplicatedStorage:WaitForChild("Config")
ReplicatedStorage:WaitForChild("Contracts")
ReplicatedStorage:WaitForChild("Utils")
local playerScripts = script.Parent and script.Parent.Parent
if playerScripts then
	playerScripts:WaitForChild("UI"):WaitForChild("PixelStyle")
end

require(ReplicatedStorage.Utils.MaterialOverrides).Apply()

local CameraJuiceClient = require(script.Parent.CameraJuiceClient)
local DragClient = require(script.Parent.DragClient)
local FirstPersonClient = require(script.Parent.FirstPersonClient)
local GroundHoldClient = require(script.Parent.GroundHoldClient)
local LobbyAnimClient = require(script.Parent.LobbyAnimClient)
local PlayerAnimClient = require(script.Parent.PlayerAnimClient)
local RouteTrackerClient = require(script.Parent.RouteTrackerClient)
local TrainRideClient = require(script.Parent.TrainRideClient)
local TrainEffectsClient = require(script.Parent.TrainEffectsClient)
local WeaponClient = require(script.Parent.WeaponClient)

for name, module in
	{
		GroundHoldClient = GroundHoldClient,
		TrainEffectsClient = TrainEffectsClient,
		WeaponClient = WeaponClient,
		DragClient = DragClient,
		FirstPersonClient = FirstPersonClient,
		CameraJuiceClient = CameraJuiceClient,
		TrainRideClient = TrainRideClient,
		RouteTrackerClient = RouteTrackerClient,
		LobbyAnimClient = LobbyAnimClient,
		PlayerAnimClient = PlayerAnimClient,
	} :: { [string]: any }
do
	local ok, message = pcall(function()
		module.Start()
	end)
	if not ok then
		warn(`[NorthPoleExpress] {name}.Start failed: {message}`)
	end
end

script:SetAttribute("Ready", true)
