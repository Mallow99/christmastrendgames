--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")
local Classes = require("../src/shared/Contracts/ClassConfig")
local Arsenal = require("../src/shared/Contracts/ArsenalConfig")
local Cars = require("../src/shared/Contracts/CarUpgradeConfig")
local Lore = require("../src/shared/Contracts/LoreConfig")
local Quests = require("../src/shared/Contracts/QuestConfig")

local path = "docs/WIKI-DATA.md"
local original = fs.readFile(path)
local result = process.exec("lune", { "run", "scripts/export-wiki.luau" })
assert(result.ok, result.stderr)
local generated = fs.readFile(path)
assert(original == generated, "Run lune run scripts/export-wiki.luau and commit the refreshed wiki")
local function hasCard(id: string)
	assert(string.find(generated, "`" .. id .. "`", 1, true), "Wiki is missing " .. id)
end
for _, entries in { Classes.Order, Arsenal.Order, Cars.SpecialOrder } do
	for _, id in entries do
		hasCard(id)
	end
end
for _, note in Lore.Notes do
	hasCard(note.Id)
end
for _, milestone in Quests.Milestones do
	hasCard(milestone.id)
end
for _, id in
	{
		"Pinewood",
		"FrozenDepot",
		"FrostWalker",
		"AbominableSnowman",
		"2026-12-20",
		"2026-12-25",
		"2027-01-01",
		"MidnightKit",
	}
do
	hasCard(id)
end
print(
	"Wiki export: deterministic Markdown with class, gear, car, route, lore, milestone and holiday coverage passed"
)
