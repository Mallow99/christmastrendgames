--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local DailyRewardService = require("./DailyRewardService")
local DataService = require("./DataService")
local LobbyBuilder = require("./LobbyBuilder")
local MonetizationService = require("./MonetizationService")
local PartyService = require("./PartyService")

Remotes.Get()
local lobby = LobbyBuilder.Build()
PartyService.Start(lobby, function(player)
	local data = DataService.Get(player)
	if data and DataService.IsWritable(player) then
		return {
			classId = data.SelectedClass,
			startingCar = data.Entitlements.StartingPassengerCar == true,
			armoredCaboose = data.Entitlements.ArmoredCaboose == true,
		}
	end
	return nil
end)
DailyRewardService.Start()
MonetizationService.Start()
DataService.Start()
script:SetAttribute("Ready", true)
