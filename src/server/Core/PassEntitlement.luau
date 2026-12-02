--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local Types = require(ReplicatedStorage.Contracts.Types)

local PassEntitlement = {}

function PassEntitlement.Has(data: Types.Profile, key: string, pass: Config.Pass): boolean
	return data.Entitlements[key] == true or (pass.ClassId ~= nil and data.OwnedClasses[pass.ClassId] == true)
end

function PassEntitlement.Grant(data: Types.Profile, key: string, pass: Config.Pass)
	data.Entitlements[key] = true
	if pass.ClassId then
		data.OwnedClasses[pass.ClassId] = true
	end
	if pass.LiveryId then
		data.OwnedTrainLiveries[pass.LiveryId] = true
	end
end

return table.freeze(PassEntitlement)
