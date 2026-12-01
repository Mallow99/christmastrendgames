--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local DailyRewardService = require("./DailyRewardService")
local DataService = require("./DataService")
local GiftService = require("./GiftService")
local GroupBonusService = require("./GroupBonusService")
local LeaderboardService = require("./LeaderboardService")
local LobbyBuilder = require("./LobbyBuilder")
local MonetizationService = require("./MonetizationService")
local PartyService = require("./PartyService")
local RunSettlement = require("./RunSettlement")

Remotes.Get()
local lobby = LobbyBuilder.Build()
local returnToLobby = PartyService.Start(lobby, function(player)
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
RunSettlement.SetLobbyReturn(returnToLobby)
LeaderboardService.Start(lobby)
GroupBonusService.Start()
DailyRewardService.Start()
GiftService.Start()
MonetizationService.Start()
DataService.Start()
script:SetAttribute("Ready", true)
