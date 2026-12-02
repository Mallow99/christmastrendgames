--!nocheck
-- Builds NPC models with the real server code (through the headless engine mock) and writes them as JSON for
-- the offline preview renderer:  lune run tools/preview/dump_models.luau <out.json>
-- Each model lists its parts (rest CFrame, size, shape, colour, material), welds and Motor6Ds.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Engine = require("../../tests/support/ExpressEngine")

local ROOT = string.gsub(process.cwd, "/$", "")
local out = process.args[1] or "models.json"

local game = Engine.newGame()
Engine.game = game
Engine.buildTree(game, ROOT)
local Gameplay = game:GetService("ServerScriptService").Gameplay
local EnemyModels = Engine.require(Gameplay.EnemyModels)
local NpcBuilder = Engine.require(Gameplay.NpcBuilder)
local ExpressConfig = Engine.require(Gameplay.ExpressConfig)

local function cf12(cf)
	return { cf:GetComponents() }
end

local function enumName(value)
	if value == nil then
		return nil
	end
	return string.match(tostring(value), "([%w]+)$")
end

local function dump(model)
	local parts, index = {}, {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local mesh = d:FindFirstChildOfClass("SpecialMesh")
			table.insert(parts, {
				name = d.Name,
				class = d.ClassName,
				shape = enumName(d.__props.Shape) or "Block",
				size = { d.Size.X, d.Size.Y, d.Size.Z },
				cf = cf12(d.CFrame),
				color = { d.Color.R, d.Color.G, d.Color.B },
				material = enumName(d.__props.Material) or "SmoothPlastic",
				transparency = d.__props.Transparency or 0,
				reflectance = d.__props.Reflectance or 0,
				mesh = if mesh then enumName(mesh.MeshType) else nil,
				canQuery = d.__props.CanQuery ~= false,
			})
			index[d] = #parts - 1 -- 0-based for Python
		end
	end
	local welds, motors = {}, {}
	for _, d in model:GetDescendants() do
		if d.ClassName == "WeldConstraint" and d.Part0 and d.Part1 then
			table.insert(welds, { index[d.Part0], index[d.Part1] })
		elseif d.ClassName == "Motor6D" then
			table.insert(motors, {
				name = d.Name,
				p0 = index[d.Part0],
				p1 = index[d.Part1],
				c0 = cf12(d.C0),
				c1 = cf12(d.C1),
			})
		end
	end
	return {
		name = model.Name,
		scale = model:GetAttribute("RigScale") or 1,
		parts = parts,
		welds = welds,
		motors = motors,
	}
end

local feet = roblox.CFrame.new(0, 0, 0)
local models = {}
local kinds = {}
for kind in ExpressConfig.Enemies do
	table.insert(kinds, kind)
end
table.sort(kinds)
for _, kind in kinds do
	table.insert(models, dump(EnemyModels.Build(kind, feet)))
end
-- Every variant of kinds that roll one per spawn.
for _, kind in kinds do
	for _, variant in EnemyModels.Variants(kind) or {} do
		local m = EnemyModels.Build(kind, feet, { variant = variant })
		m.Name = `{kind}:{variant}`
		table.insert(models, dump(m))
	end
end
-- A sample passenger on the plain rig.
local Palette = Engine.require(Gameplay.BuildUtil).Palette
table.insert(
	models,
	dump(NpcBuilder.Build({
		name = "Passenger",
		scale = 1,
		skin = Palette.Skin,
		shirt = Palette.Green,
		pants = Palette.DarkWood,
		hat = "Beanie",
		hatColor = Palette.Red,
		scarf = Palette.Red,
		humanoid = false,
	}, feet))
)
-- The lobby characters (LobbyBuilder dresses NpcBuilder rigs the same way).
for _, lobby in {
	{ "LobbyElf", 0.95, { skin = Palette.Skin, shirt = Palette.Green, pants = Palette.Green, hat = "ElfHat", hatColor = Palette.Red } },
	{ "LobbyConductor", 1.05, { skin = Palette.Skin, shirt = Palette.DeepRed, pants = Palette.Iron, hat = "None", scarf = Palette.Red } },
} do
	local look = lobby[3]
	local npc = NpcBuilder.Build({
		name = lobby[1],
		scale = lobby[2],
		skin = look.skin,
		shirt = look.shirt,
		pants = look.pants,
		hat = look.hat,
		hatColor = look.hatColor,
		scarf = look.scarf,
		humanoid = false,
	}, feet)
	EnemyModels.Costume(npc, lobby[1], look, lobby[2])
	table.insert(models, dump(npc))
end
fs.writeFile(out, serde.encode("json", models))
print(`wrote {#models} models to {out}`)
