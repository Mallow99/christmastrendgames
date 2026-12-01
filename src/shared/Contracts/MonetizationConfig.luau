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
}
export type Pass = { Id: number, Robux: number, ClassId: string? }

local products: { [string]: Product } = {
	Revive = { Id = 0, Robux = 39, Revives = 1 },
	StarterPack = { Id = 0, Robux = 99, Ornaments = 75, Revives = 1, Cars = 1 },
	ExtraCarInstant = { Id = 0, Robux = 49, Cars = 1 },
	OrnamentsSmall = { Id = 0, Robux = 49, Ornaments = 30 },
	OrnamentsMed = { Id = 0, Robux = 149, Ornaments = 110 },
	OrnamentsLarge = { Id = 0, Robux = 399, Ornaments = 350 },
}

local passes: { [string]: Pass } = {
	DoubleOrnaments = { Id = 0, Robux = 149 },
	StartingPassengerCar = { Id = 0, Robux = CarUpgradeConfig.PassengerCar.Robux },
	ArmoredCaboose = { Id = 0, Robux = CarUpgradeConfig.ArmoredCaboose.Robux },
}

for classId, class in ClassConfig.ById do
	if class.Robux > 0 then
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

return table.freeze({
	DevProducts = table.freeze(products),
	Gamepasses = table.freeze(passes),
})
