--!strict
-- Shop upgrades alter the customers drawn to that storefront for the current business.

local Shop = require("../Config/Shop")

local Decor = {}

function Decor.CustomerBonus(customerType: string, owned: { [string]: boolean }?): (number, number)
	local weight, patience = 1, 0
	if owned then
		for key, hasUpgrade in owned do
			local upgrade = (Shop.Upgrades :: any)[key]
			if hasUpgrade and upgrade and upgrade.CustomerType == customerType then
				weight *= upgrade.WeightMultiplier
				patience += upgrade.PatienceBonus or 0
			end
		end
	end
	return weight, patience
end

return table.freeze(Decor)
