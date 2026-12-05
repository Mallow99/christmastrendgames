--!nocheck
-- Builds every non-NPC model with the real server code (through the headless engine mock) and writes them as
-- JSON for the preview renderer:  lune run tools/preview/dump_world.luau <out.json> [groups]
-- Groups (comma list, default all): weapons, deployables, items, cars, lobby, houses, pois, town, station.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Engine = require("../../tests/support/ExpressEngine")

local ROOT = string.gsub(process.cwd, "/$", "")
local out = process.args[1] or "world.json"
local wanted = {}
for group in
	string.gmatch(process.args[2] or "weapons,deployables,items,cars,lobby,houses,pois,town,station", "[^,]+")
do
	wanted[group] = true
end

local game = Engine.newGame()
Engine.game = game
local SSS = game:GetService("ServerScriptService")
Engine.buildTree(game, ROOT)
local workspace = game:GetService("Workspace")

-- The lobby's own loops never run here.
local inertTask = {
	spawn = function() end,
	defer = function() end,
	delay = function() end,
	wait = function()
		return 0
	end,
}
local originalEnv = Engine.makeEnv
function Engine.makeEnv(scriptInstance)
	local environment = originalEnv(scriptInstance)
	if scriptInstance == SSS.Core.LobbyBuilder or scriptInstance == SSS.Core.SeasonalLobby then
		environment.task = inertTask
	end
	return environment
end

local Gameplay = SSS.Gameplay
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

local function dump(name, group, root)
	local parts, index = {}, {}
	local list = root:GetDescendants()
	if root:IsA("BasePart") then
		table.insert(list, 1, root)
	end
	for _, d in list do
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
			})
			index[d] = #parts - 1
		end
	end
	return { name = name, group = group, scale = 1, parts = parts, welds = {}, motors = {} }
end

local models = {}
local origin = roblox.CFrame.new(0, 0, 0)

if wanted.weapons then
	local WeaponFactory = Engine.require(Gameplay.WeaponFactory)
	local Arsenal = Engine.require(game:GetService("ReplicatedStorage").Contracts.ArsenalConfig)
	local ids = {}
	for id in ExpressConfig.Weapons do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in Arsenal.Order do
		table.insert(ids, id)
	end
	for _, id in ids do
		if WeaponFactory.Has(id) then
			local tool = WeaponFactory.Create(id)
			table.insert(models, dump(id, "weapons", tool))
		end
	end
end

if wanted.deployables then
	local WeaponFactory = Engine.require(Gameplay.WeaponFactory)
	local turret = WeaponFactory.BuildTurret(origin, true)
	table.insert(models, dump("SnowballTurret (deployed)", "deployables", turret))
	table.insert(models, dump("PresentBomb (thrown)", "deployables", WeaponFactory.BuildBomb(origin)))
	local SurvivalTools = Engine.require(Gameplay.SurvivalTools)
	if SurvivalTools.BuildMine then
		table.insert(models, dump("FrostMine (placed)", "deployables", SurvivalTools.BuildMine(origin)))
	end
	if WeaponFactory.BuildGlobe then
		table.insert(models, dump("SnowGlobe (thrown)", "deployables", WeaponFactory.BuildGlobe(origin)))
	end
end

if wanted.items then
	local ItemFactory = Engine.require(Gameplay.ItemFactory)
	local ids = {}
	for id in ExpressConfig.Items do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local ok, item = pcall(ItemFactory.Create, id, origin, Engine.Random.new(7))
		if ok then
			table.insert(models, dump(id, "items", item))
		else
			print("item " .. id .. " failed: " .. tostring(item))
		end
	end
end

if wanted.cars then
	Engine.require(SSS.Train.ExtraCarManager).RegisterCars() -- merges the special cars into ExpressConfig.Cars
	local TrainBuilder = Engine.require(SSS.Train.TrainBuilder)
	local ids = {}
	for id in ExpressConfig.Cars do
		table.insert(ids, id)
	end
	table.sort(ids)
	local CarUpgrade = Engine.require(game:GetService("ReplicatedStorage").Contracts.CarUpgradeConfig)
	for _, id in CarUpgrade.SpecialOrder do
		if not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	for _, id in ids do
		local ok, car = pcall(TrainBuilder.Build, id, origin)
		if ok then
			table.insert(models, dump(id, "cars", car))
		else
			print("car " .. id .. " failed: " .. tostring(car))
		end
	end
end

if wanted.lobby then
	local LobbyBuilder = Engine.require(SSS.Core.LobbyBuilder)
	local ok, err = pcall(LobbyBuilder.Build)
	if not ok then
		print("lobby failed: " .. tostring(err))
	end
	local town = workspace:FindFirstChild("Midnight Dream Town")
	if town then
		table.insert(models, dump("Midnight Dream Town", "lobby", town))
		-- The arrival train parks off the end of the rails; dump it again where it stops at the platform.
		local train = town:FindFirstChild("Midnight Arrival Train", true)
			or town:FindFirstChild("Midnight Arrival Sleigh", true)
		if train then
			train:PivotTo(train:GetPivot() + roblox.Vector3.new(106, 0, 0))
			table.insert(models, dump("Arrival Train (at platform)", "lobbytrain", train))
		end
	end
end

-- Route buildings (World/*), each at the origin facing the track (-Z), for roof and silhouette checks.
if wanted.houses then
	local HouseService = Engine.require(SSS.World.HouseService)
	local fake = setmetatable({ run = { seed = 7 } }, HouseService)
	local ok, built = pcall(function()
		return HouseService._build(fake, {
			id = "PreviewHouse",
			family = "Preview",
			origin = origin,
			lights = {},
			notice = {},
			asleep = true,
			delivered = 0,
			wants = 3,
		})
	end)
	if ok then
		table.insert(models, dump("House", "houses", built))
	else
		print("house failed: " .. tostring(built))
	end
end
if wanted.pois then
	local PoiFactory = Engine.require(SSS.World.PoiFactory)
	Engine.require(SSS.World.PlaceBuilder)
	for _, kind in { "SnowedInCabin", "AbandonedToyShop", "FrozenDepot" } do
		local ok, layout = pcall(PoiFactory.Build, kind, origin, Engine.Random.new(7))
		if ok then
			table.insert(models, dump(kind, "pois", layout.model))
		else
			print("poi " .. kind .. " failed: " .. tostring(layout))
		end
	end
end
if wanted.town then
	local TownService = Engine.require(SSS.World.TownService)
	local ok, town = pcall(TownService.Build, TownService.Sites[1], origin)
	if ok then
		table.insert(models, dump("Snow Town", "town", town))
	else
		print("town failed: " .. tostring(town))
	end
end
-- Safe Stops (World/SafeStopBuilder) at the origin, the platform on +X, guards and keepers included.
if wanted.station then
	local SafeStopBuilder = Engine.require(SSS.World.SafeStopBuilder)
	local SafeZoneService = Engine.require(SSS.World.SafeZoneService)
	local items = {}
	for _, entry in SafeZoneService.ShopEntries do
		table.insert(items, { key = entry.key, label = entry.label, price = SafeZoneService.PriceOf(entry) })
	end
	for _, theme in { "Junction", "Fort" } do
		local ok, layout = pcall(SafeStopBuilder.Build, origin, {
			name = theme,
			theme = ExpressConfig.StationThemes[theme],
			items = items,
			healCost = ExpressConfig.SafeZones.HealCost,
			repairCost = ExpressConfig.SafeZones.RepairCost,
			rng = Engine.Random.new(7),
		})
		if ok then
			table.insert(models, dump(`SafeStop_{theme}`, "station", layout.model))
		else
			print("station " .. theme .. " failed: " .. tostring(layout))
		end
	end
end
fs.writeFile(out, serde.encode("json", models))
local counts = {}
for _, m in models do
	counts[m.group] = (counts[m.group] or 0) + 1
end
for group, n in counts do
	print(`{group}: {n}`)
end
print(`wrote {#models} models to {out}`)
