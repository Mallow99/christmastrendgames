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
		GameplayClass = "Conductor",
	},
	Conductor = {
		Name = "Conductor",
		Ornaments = 50,
		Robux = 99,
		Description = "The crew burns 20% less fuel. Start with a Snowball Turret.",
		GameplayClass = "Engineer",
	},
	SantasGuard = {
		Name = "Santa's Guard",
		Ornaments = 100,
		Robux = 199,
		Description = "Deal 25% more ranged damage. Start with an Icicle Shotgun.",
		GameplayClass = "Gunner",
	},
	ElfMedic = {
		Name = "Elf Medic",
		Ornaments = 75,
		Robux = 149,
		Description = "Revive teammates faster and start with 110 health.",
		GameplayClass = "Medic",
	},
	KrampusHunter = {
		Name = "Krampus Hunter",
		Ornaments = 150,
		Robux = 249,
		Description = "Deal 50% more melee damage. Start with 135 health and Present Bombs.",
		GameplayClass = "Brawler",
	},
	RichKid = {
		Name = "Rich Kid",
		Ornaments = 125,
		Robux = 199,
		Description = "Earn 30% more Jingle Bucks when you sell loot.",
		GameplayClass = "Scavenger",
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
