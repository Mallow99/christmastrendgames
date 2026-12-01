--!strict

export type Class = {
	Name: string,
	Ornaments: number,
	Robux: number,
	Description: string,
	GameplayClass: string,
}

local classes: { [string]: Class } = {
	Traveler = {
		Name = "Traveler",
		Ornaments = 0,
		Robux = 0,
		Description = "Standard gear and 100 health.",
	},
	Conductor = {
		Name = "Conductor",
		Ornaments = 50,
		Robux = 99,
		Description = "The crew burns 20% less fuel. Start with a Snowball Turret.",
	},
	SantasGuard = {
		Name = "Santa's Guard",
		Ornaments = 100,
		Robux = 199,
		Description = "Deal 25% more ranged damage. Start with 115 health and an Icicle Shotgun.",
	},
	ElfMedic = {
		Name = "Elf Medic",
		Ornaments = 75,
		Robux = 149,
		Description = "Revive teammates faster and start with 110 health.",
	},
	KrampusHunter = {
		Name = "Krampus Hunter",
		Ornaments = 150,
		Robux = 249,
		Description = "Deal 50% more melee damage and 35% more boss damage. Start with 135 health and Present Bombs.",
	},
	RichKid = {
		Name = "Rich Kid",
		Ornaments = 125,
		Robux = 199,
		Description = "Add 150 Jingle Bucks to the crew wallet at departure. Earn 30% more when selling loot.",
	},
}

for _, class in classes do
	table.freeze(class)
end

return table.freeze({
	Order = table.freeze({ "Traveler", "Conductor", "SantasGuard", "ElfMedic", "KrampusHunter", "RichKid" }),
	ById = table.freeze(classes),
	Default = "Traveler",
})
