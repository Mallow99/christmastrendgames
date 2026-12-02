--!strict

export type Metric =
	"kidsRescued"
	| "farthestKm"
	| "nightsSurvived"
	| "sanctuaryWins"
	| "mimicsExposed"
	| "vaultsOpened"
	| "nutcrackerWins"
	| "nightmare60Wins"
	| "notesFound"
export type Quest = { id: string, metric: Metric, target: number, text: string, ornaments: number }
export type Milestone = {
	id: string,
	metric: Metric,
	target: number,
	text: string,
	ornaments: number,
	title: string,
}

local rotations: { { Quest } } = {
	{
		{ id = "Rescue5", metric = "kidsRescued", target = 5, text = "Rescue 5 kids", ornaments = 10 },
		{ id = "Reach10", metric = "farthestKm", target = 10, text = "Reach 10 km", ornaments = 12 },
		{ id = "Night2", metric = "nightsSurvived", target = 2, text = "Survive 2 nights", ornaments = 15 },
	},
	{
		{ id = "Rescue8", metric = "kidsRescued", target = 8, text = "Rescue 8 kids", ornaments = 12 },
		{ id = "Reach15", metric = "farthestKm", target = 15, text = "Reach 15 km", ornaments = 16 },
		{ id = "Night3", metric = "nightsSurvived", target = 3, text = "Survive 3 nights", ornaments = 18 },
	},
	{
		{ id = "Rescue10", metric = "kidsRescued", target = 10, text = "Rescue 10 kids", ornaments = 15 },
		{ id = "Reach20", metric = "farthestKm", target = 20, text = "Reach 20 km", ornaments = 20 },
		{ id = "Night4", metric = "nightsSurvived", target = 4, text = "Survive 4 nights", ornaments = 21 },
	},
}

local milestones: { Milestone } = {
	{
		id = "FirstTeam",
		metric = "kidsRescued",
		target = 10,
		text = "Rescue 10 kids",
		ornaments = 15,
		title = "Rescue Crew",
	},
	{
		id = "Halfway",
		metric = "farthestKm",
		target = 10,
		text = "Travel 10 km",
		ornaments = 25,
		title = "Winter Ranger",
	},
	{
		id = "FirstVictory",
		metric = "sanctuaryWins",
		target = 1,
		text = "Win a Sanctuary run",
		ornaments = 50,
		title = "Sanctuary Guard",
	},
	{
		id = "NightWatch",
		metric = "nightsSurvived",
		target = 12,
		text = "Survive 12 nights",
		ornaments = 65,
		title = "Midnight Watch",
	},
	{
		id = "HundredKids",
		metric = "kidsRescued",
		target = 100,
		text = "Rescue 100 kids",
		ornaments = 100,
		title = "North Pole Hero",
	},
	{
		id = "MimicDetective",
		metric = "mimicsExposed",
		target = 5,
		text = "Expose 5 Mimics",
		ornaments = 35,
		title = "Mimic Detective",
	},
	{
		id = "VaultBreaker",
		metric = "vaultsOpened",
		target = 1,
		text = "Open Santa’s Lost Vault",
		ornaments = 50,
		title = "Vault Breaker",
	},
	{
		id = "Reach40",
		metric = "farthestKm",
		target = 40,
		text = "Travel 40 km",
		ornaments = 60,
		title = "Frost Seal Runner",
	},
	{
		id = "NutcrackerSlayer",
		metric = "nutcrackerWins",
		target = 1,
		text = "Defeat the Nutcracker King",
		ornaments = 80,
		title = "Nutcracker Slayer",
	},
	{
		id = "LoreCollector",
		metric = "notesFound",
		target = 12,
		text = "Discover all 12 field notes",
		ornaments = 60,
		title = "Lore Collector",
	},
	{
		id = "MasterElf",
		metric = "sanctuaryWins",
		target = 10,
		text = "Win 10 Sanctuary runs",
		ornaments = 120,
		title = "Master Elf",
	},
	{
		id = "NightmareSurvivor",
		metric = "nightmare60Wins",
		target = 1,
		text = "Win a 60 km Nightmare run",
		ornaments = 150,
		title = "60 km Nightmare Survivor",
	},
}

for _, rotation in rotations do
	for _, quest in rotation do
		table.freeze(quest)
	end
	table.freeze(rotation)
end
for _, milestone in milestones do
	table.freeze(milestone)
end

local QuestConfig = { Milestones = table.freeze(milestones) }

function QuestConfig.ForDay(day: number): { Quest }
	return rotations[day % #rotations + 1]
end

return table.freeze(QuestConfig)
