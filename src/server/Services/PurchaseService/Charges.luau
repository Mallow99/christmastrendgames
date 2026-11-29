--!strict

export type Data = {
	Charges: { [string]: number },
}

local Charges = {}

function Charges.Get(data: Data, chargeKey: string): number
	return data.Charges[chargeKey] or 0
end

function Charges.Consume(data: Data, chargeKey: string): boolean
	local count = Charges.Get(data, chargeKey)
	if count < 1 then
		return false
	end

	data.Charges[chargeKey] = count - 1
	return true
end

return Charges
