--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DevClock = require(ReplicatedStorage.Utils.DevClock)
local HolidayConfig = require(ReplicatedStorage.Contracts.HolidayConfig)
local DataService = require("./DataService")

local PromoCodes = require(ReplicatedStorage.Contracts.PromoCodesConfig)

local CodeService = {}

function CodeService.Redeem(player: Player, entered: string): (boolean, string?)
	if #entered > 32 then
		return false, "That code is unavailable."
	end
	local code = string.upper(string.match(entered, "^%s*(.-)%s*$") or "")
	local reward = PromoCodes.RewardFor(code)
	if not reward or not PromoCodes.IsActive(code, DevClock.Epoch()) then
		return false, "That code is unavailable."
	end
	local description = if reward.reviveTokens
		then "1 revive token"
		else string.format("%d Ornaments", reward.ornaments or 0)
	return DataService.Edit(player, function(data)
		if data.RedeemedCodes[code] then
			return false, "You already redeemed this code."
		end
		data.RedeemedCodes[code] = true
		data.Ornaments += reward.ornaments or 0
		data.ReviveTokens += reward.reviveTokens or 0
		return true, "Code redeemed. You received " .. description .. "."
	end)
end

function CodeService.Purchase(player: Player, id: string): (boolean, string?)
	local offer = HolidayConfig.Offers[id]
	if not offer or not HolidayConfig.IsOpen(DevClock.Epoch()) then
		return false, "This holiday offer is unavailable."
	end
	return DataService.Edit(player, function(data)
		if data.Ornaments < offer.price then
			return false, "You need more Ornaments."
		end
		data.Ornaments -= offer.price
		data.ReviveTokens += offer.reviveTokens or 0
		data.ExtraCarCredits += offer.carCredits or 0
		return true, "Holiday supplies added to your balance."
	end)
end

return table.freeze(CodeService)
