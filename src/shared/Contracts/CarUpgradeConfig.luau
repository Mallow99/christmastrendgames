--!strict

export type SpecialCar = {
	DisplayName: string,
	Description: string,
	Tier: string,
	WhereFound: string,
	Cost: number,
	Length: number,
	MaxHealth: number,
	Seats: number,
}

local special: { [string]: SpecialCar } = {
	CoalTender = {
		DisplayName = "Coal Tender Car",
		Description = "Load fuel into a 60% reserve. The hopper feeds the furnace below 40%.",
		Tier = "Utility",
		WhereFound = "Train Shop during a run",
		Cost = 225,
		Length = 20,
		MaxHealth = 450,
		Seats = 0,
	},
	WorkshopCar = {
		DisplayName = "Workshop Car",
		Description = "Craft Ammo Boxes, Repair Planks, and Present Bombs with Jingle Bucks or spare salvage.",
		Tier = "Utility",
		WhereFound = "Train Shop during a run",
		Cost = 315,
		Length = 22,
		MaxHealth = 500,
		Seats = 0,
	},
	MimicQuarantineCar = {
		DisplayName = "Medbay & Quarantine Car",
		Description = "Heals crew onboard. Lock a suspicious rider in the cage until nightfall.",
		Tier = "Co-op",
		WhereFound = "Train Shop during a run",
		Cost = 410,
		Length = 22,
		MaxHealth = 650,
		Seats = 0,
	},
}
for _, car in special do
	table.freeze(car)
end

return table.freeze({
	Special = table.freeze(special),
	SpecialOrder = table.freeze({ "CoalTender", "WorkshopCar", "MimicQuarantineCar" }),
	Tender = table.freeze({ Capacity = 0.60, FeedBelow = 40, FeedPerSecond = 2 }),
	Medbay = table.freeze({ HealPerSecond = 3, ContainedHealth = 0.5 }),
	Recipes = table.freeze({
		table.freeze({ Id = "AmmoBox", Name = "Ammo Box", Cost = 25, Salvage = 18 }),
		table.freeze({ Id = "RepairPlanks", Name = "Repair Planks", Cost = 60, Salvage = 45 }),
		table.freeze({ Id = "PresentBomb", Name = "Present Bomb", Cost = 90, Salvage = 65 }),
	}),
	PassengerCar = table.freeze({
		Name = "Passenger Car",
		AdditionalSeats = 4,
		JingleBucks = 150,
		StartingPass = "StartingPassengerCar",
		Robux = 199,
	}),
	ArmoredCaboose = table.freeze({
		Name = "Armored Caboose",
		AdditionalSeats = 2,
		Barricades = true,
		TurretMount = true,
		StartingPass = "ArmoredCaboose",
		Robux = 299,
	}),
})
