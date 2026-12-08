--!nocheck
-- Copies AI-generated assets made in Roblox Studio out of a saved place into the repo, so Rojo builds them in:
--   * NPC avatars in Workspace.GeneratedNpcs -> assets/Characters/Npcs/<NameWithoutSpaces>.rbxm
--     (ReplicatedStorage.Assets.Characters.Npcs, used by Gameplay/NpcTemplates)
--   * MaterialService.ExpressMaterials (MaterialVariants) -> materials/ExpressMaterials.rbxm
--     (mapped into MaterialService by default.project.json, which also sets the base-material overrides)
-- In Studio: put the avatars and the variants there and save the place, then run:
--   lune run tools/rbx/export_generated "C:\Users\poyob\Documents\NorthPoleExpress.rbxl"

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local placePath = process.args[1] or "C:\Users\poyob\Documents\NorthPoleExpress.rbxl"
local game = roblox.deserializePlace(fs.readFile(placePath))

local npcs = game:GetService("Workspace"):FindFirstChild("GeneratedNpcs")
local count = 0
if npcs then
	for _, model in npcs:GetChildren() do
		if model:IsA("Model") then
			local name = string.gsub(model.Name, "[^%w]", "")
			fs.writeFile(`assets/Characters/Npcs/{name}.rbxm`, roblox.serializeModel({ model }))
			print(`exported {model.Name} -> assets/Characters/Npcs/{name}.rbxm ({#model:GetDescendants()} instances)`)
			count += 1
		end
	end
end
print(`{count} NPC models exported`)

local materials = game:GetService("MaterialService"):FindFirstChild("ExpressMaterials")
if materials then
	if not fs.isDir("materials") then
		fs.writeDir("materials")
	end
	fs.writeFile("materials/ExpressMaterials.rbxm", roblox.serializeModel({ materials }))
	print(`exported {#materials:GetChildren()} material variants -> materials/ExpressMaterials.rbxm`)
end
