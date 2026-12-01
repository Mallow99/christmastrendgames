--!strict

export type Class = { Name: string, Ornaments: number, Robux: number, Description: string }

local classes: { [string]: Class } = {
	Traveler = {
		Name = "Traveler",
		Ornaments = 0,
		Robux = 0,
		Description = "A free seat on the last rescue train.",
	},
	Conductor = {
		Name = "Conductor",
		Ornaments = 50,
		Robux = 99,
		Description = "For crew who take the controls.",
	},
	SantasGuard = {
		Name = "Santa's Guard",
		Ornaments = 100,
		Robux = 199,
		Description = "For crew who hold the line.",
	},
	ElfMedic = {
		Name = "Elf Medic",
		Ornaments = 75,
		Robux = 149,
		Description = "For crew who watch each other's backs.",
	},
	KrampusHunter = {
		Name = "Krampus Hunter",
		Ornaments = 150,
		Robux = 249,
		Description = "For crew who track the monsters.",
	},
	RichKid = {
		Name = "Rich Kid",
		Ornaments = 125,
		Robux = 199,
		Description = "For crew with a taste for train upgrades.",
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
