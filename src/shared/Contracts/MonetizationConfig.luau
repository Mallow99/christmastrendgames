--!strict

local ClassConfig = require("./ClassConfig")
local CarUpgradeConfig = require("./CarUpgradeConfig")

export type Product = {
	Id: number,
	Robux: number,
	Ornaments: number?,
	Revives: number?,
	Cars: number?,
	GiftPass: string?,
	DonationRobux: number?,
	Label: string?,
}
export type Pass = { Id: number, Robux: number, ClassId: string? }

local products: { [string]: Product } = {
	Revive = { Id = 0, Robux = 39, Revives = 1 },
	StarterPack = { Id = 0, Robux = 99, Ornaments = 75, Revives = 1, Cars = 1 },
	ExtraCarInstant = { Id = 0, Robux = 49, Cars = 1 },
	OrnamentsSmall = { Id = 0, Robux = 49, Ornaments = 30 },
	OrnamentsMed = { Id = 0, Robux = 149, Ornaments = 110 },
	OrnamentsLarge = { Id = 0, Robux = 399, Ornaments = 350 },
	Donate10 = { Id = 0, Robux = 10, DonationRobux = 10, Label = "Hot Cocoa Tip" },
	Donate50 = { Id = 0, Robux = 50, DonationRobux = 50, Label = "Warm Hearth Tip" },
	Donate250 = { Id = 0, Robux = 250, DonationRobux = 250, Label = "Golden Bell Gift" },
	Donate1000 = { Id = 0, Robux = 1000, DonationRobux = 1000, Label = "Express Patron" },
	Donate5000 = { Id = 0, Robux = 5000, DonationRobux = 5000, Label = "Santa's Benefactor" },
}

local donationOrder = table.freeze({
	"Donate10",
	"Donate50",
	"Donate250",
	"Donate1000",
	"Donate5000",
})

local passes: { [string]: Pass } = {
	DoubleOrnaments = { Id = 0, Robux = 149 },
	StartingPassengerCar = { Id = 0, Robux = CarUpgradeConfig.PassengerCar.Robux },
	ArmoredCaboose = { Id = 0, Robux = CarUpgradeConfig.ArmoredCaboose.Robux },
}

for classId, class in ClassConfig.ById do
	if class.Robux and class.Robux > 0 then
		passes[classId] = { Id = 0, Robux = class.Robux, ClassId = classId }
	end
end

for key, pass in passes do
	products["Gift" .. key] = { Id = 0, Robux = pass.Robux, GiftPass = key }
end

for _, product in products do
	table.freeze(product)
end
for _, pass in passes do
	table.freeze(pass)
end

local function indexIds<T>(
	offers: { [string]: T },
	getId: (T) -> number
): ({ [number]: string }, { [number]: boolean })
	local index: { [number]: string } = {}
	local duplicates: { [number]: boolean } = {}
	for key, offer in offers do
		local id = getId(offer)
		if id > 0 and id < math.huge and id % 1 == 0 then
			if index[id] or duplicates[id] then
				index[id] = nil
				duplicates[id] = true
			else
				index[id] = key
			end
		end
	end
	return index, duplicates
end

return table.freeze({
	DevProducts = table.freeze(products),
	Gamepasses = table.freeze(passes),
	DonationOrder = donationOrder,
	IndexIds = indexIds,
})
