--!strict
-- Dead Rails-style Abandoned Derailment & Ghost Sleigh Spurs along the track & via `/wreck`.
-- Streams tilted derailed locomotive/flatbed wrecks on off-track spurs at `laneX - 42`, guarded by
-- lurking enemies, scattered with salvageable loot (`CoalCrate`, `BarbedWire`, `LightningRod`, `GoldIngot`),
-- and anchored by a pry-open `SalvageChest` (`[E] Pry Open Cargo Chest`) spilling bonus supplies.

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette

export type WreckSpec = {
	guards: { string }?,
	loot: { string }?,
	chestLoot: { string }?,
}

export type PlannedSite = {
	z: number,
	name: string,
	guards: { string },
	loot: { string },
	chestLoot: { string },
	spawned: boolean,
}

export type Wreck = {
	model: Model,
	name: string,
	chest: BasePart,
	prompt: ProximityPrompt,
	chestLoot: { string },
	salvaged: boolean,
}

type Fields = {
	run: RunUtil.Run,
	folder: Folder,
	sites: { PlannedSite },
	wrecks: { [Model]: Wreck },
}

local DEFAULT_SITES = {
	{
		z = 16200,
		name = "Frozen Timber Spur",
		guards = { "FrostWalker", "ElfZombie", "FrostWalker" },
		loot = { "CoalCrate", "BarbedWire", "Bandage", "GoldIngot" },
		chestLoot = { "CandyBond", "AmmoBox", "HotCocoa" },
	},
	{
		z = 29400,
		name = "Mile-29 Derailment",
		guards = { "NightBandit", "FrostWalker", "NightBandit" },
		loot = { "CoalCrate", "LightningRod", "AmmoBox", "GoldIngot" },
		chestLoot = { "CandyBond", "GoldIngot", "AmmoBox" },
	},
	{
		z = 46800,
		name = "Krampus Ambush Wreck",
		guards = { "NightBandit", "BountyOutlaw", "FrostWalker" },
		loot = { "CoalCrate", "BarbedWire", "AmmoBox", "GoldIngot" },
		chestLoot = { "CandyBond", "FrostChestplate", "GoldIngot" },
	},
}

local DerailmentService = {}
DerailmentService.__index = DerailmentService

export type DerailmentService = typeof(setmetatable({} :: Fields, DerailmentService))

function DerailmentService.new(run: RunUtil.Run): DerailmentService
	local folder = Instance.new("Folder")
	folder.Name = "Derailments"
	folder.Parent = run.folder
	local sites: { PlannedSite } = {}
	for _, entry in DEFAULT_SITES do
		table.insert(sites, {
			z = entry.z,
			name = entry.name,
			guards = table.clone(entry.guards),
			loot = table.clone(entry.loot),
			chestLoot = table.clone(entry.chestLoot),
			spawned = false,
		})
	end
	return setmetatable(
		{
			run = run,
			folder = folder,
			sites = sites,
			wrecks = {},
		} :: Fields,
		DerailmentService
	)
end

function DerailmentService.GetPlannedSites(self: DerailmentService): { PlannedSite }
	return self.sites
end

function DerailmentService.SalvageChest(self: DerailmentService, model: Model, player: Player): boolean
	local run = self.run
	local wreck = self.wrecks[model]
	if not wreck or wreck.salvaged or run.ended or not RunUtil.IsUp(run, player) then
		return false
	end

	wreck.salvaged = true
	model:SetAttribute("Salvaged", true)
	wreck.prompt.Enabled = false

	local anyRun: any = run
	anyRun.wrecksSalvaged = (anyRun.wrecksSalvaged or 0) + 1
	run.folder:SetAttribute(
		"WrecksSalvaged",
		((run.folder:GetAttribute("WrecksSalvaged") :: number?) or 0) + 1
	)

	RunUtil.Fx(run, { kind = "CarCoupled", position = wreck.chest.Position })
	RunUtil.Toast(run, `{player.DisplayName} pried open the {wreck.name} cargo chest!`, "Good")

	local origin = wreck.chest.Position + Vector3.new(0, 1.4, 0)
	for index, itemId in wreck.chestLoot do
		local angle = index * math.pi * 2 / math.max(1, #wreck.chestLoot)
		local offset = Vector3.new(math.cos(angle) * 2.4, 1.0, math.sin(angle) * 2.4)
		local drop = ItemFactory.Spawn(run, itemId, CFrame.new(origin + offset))
		if drop then
			drop.Anchored = false
			drop.AssemblyLinearVelocity = Vector3.new(math.cos(angle) * 4, 7, math.sin(angle) * 4)
		end
	end
	return true
end

function DerailmentService.SpawnAt(
	self: DerailmentService,
	position: Vector3,
	wreckName: string?,
	spec: WreckSpec?
): Model
	local run = self.run
	local name = if wreckName and wreckName ~= "" then wreckName else "Abandoned Spur Wreck"
	local guards: { string } = if spec and spec.guards then spec.guards else { "FrostWalker", "NightBandit" }
	local loot: { string } = if spec and spec.loot
		then spec.loot
		else { "CoalCrate", "BarbedWire", "GoldIngot", "Bandage" }
	local chestLoot: { string } = if spec and spec.chestLoot
		then spec.chestLoot
		else { "CandyBond", "GoldIngot", "AmmoBox" }

	local baseY = ExpressConfig.Track.GroundY
	local center = Vector3.new(position.X, baseY, position.Z)
	local model = BuildUtil.Model("AbandonedWreck", self.folder)
	model:SetAttribute("WreckName", name)
	model:SetAttribute("Salvaged", false)

	local spurCF = CFrame.new(center) * CFrame.Angles(0, math.rad(8), 0)
	BuildUtil.Static(
		model,
		"SpurRailLeft",
		Vector3.new(0.45, 0.45, 42),
		spurCF * CFrame.new(-3.4, 0.25, 0),
		Palette.Iron,
		Enum.Material.Metal
	)
	BuildUtil.Static(
		model,
		"SpurRailRight",
		Vector3.new(0.45, 0.45, 42),
		spurCF * CFrame.new(3.4, 0.25, 0),
		Palette.Iron,
		Enum.Material.Metal
	)
	for tieIndex = 1, 7 do
		local tieZ = (tieIndex - 4) * 5.6
		BuildUtil.Static(
			model,
			`SpurTie{tieIndex}`,
			Vector3.new(8.2, 0.35, 1.1),
			spurCF * CFrame.new(0, 0.15, tieZ),
			Palette.DarkWood,
			Enum.Material.WoodPlanks
		)
	end
	BuildUtil.Static(
		model,
		"SnowDrift",
		Vector3.new(9, 2.2, 7.5),
		spurCF * CFrame.new(1.2, 1.0, 14.5),
		Palette.Snow,
		Enum.Material.Snow,
		{ ClassName = "WedgePart" }
	)

	local locoCF = CFrame.new(center + Vector3.new(0, 3.0, 4)) * CFrame.Angles(0, math.rad(14), math.rad(15))
	BuildUtil.Static(
		model,
		"WreckBoiler",
		Vector3.new(12, 4.6, 4.6),
		locoCF * CFrame.Angles(0, math.pi * 0.5, 0),
		Palette.Iron,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder }
	)
	local cab = BuildUtil.Static(
		model,
		"WreckCab",
		Vector3.new(6.4, 5.6, 5.4),
		locoCF * CFrame.new(0, 0.6, -7.8),
		Palette.DeepRed,
		Enum.Material.WoodPlanks
	)
	BuildUtil.Static(
		model,
		"WreckStack",
		Vector3.new(3.0, 1.6, 1.6),
		locoCF * CFrame.new(0, 3.2, 3.4) * CFrame.Angles(0, 0, math.pi * 0.5),
		Palette.Coal,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder }
	)
	local embers = BuildUtil.Static(
		model,
		"WreckEmbers",
		Vector3.new(2.8, 1.4, 2.0),
		locoCF * CFrame.new(0, -1.2, -5.6),
		Palette.Warm,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	BuildUtil.PointLight(embers, Palette.Warm, 2.2, 22)

	local flatbedCF = CFrame.new(center + Vector3.new(-1.5, 1.4, -10))
		* CFrame.Angles(0, math.rad(4), math.rad(-11))
	local flatbed = BuildUtil.Static(
		model,
		"WreckFlatbed",
		Vector3.new(6.6, 1.4, 14),
		flatbedCF,
		Palette.DarkWood,
		Enum.Material.WoodPlanks
	)
	BuildUtil.Billboard(cab, `{name} · ABANDONED WRECK`, 4.5, Palette.Gold, 160)

	local chest = BuildUtil.Static(
		model,
		"SalvageChest",
		Vector3.new(3.2, 2.1, 2.2),
		flatbedCF * CFrame.new(0, 1.75, 0),
		Palette.Brass,
		Enum.Material.WoodPlanks
	)
	local prompt = BuildUtil.Prompt(chest, "Pry Open Cargo Chest", name, 1.0, Enum.KeyCode.E, 10)
	prompt.Name = "SalvagePrompt"
	prompt.Triggered:Connect(function(player)
		self:SalvageChest(model, player)
	end)

	model.PrimaryPart = flatbed
	self.wrecks[model] = {
		model = model,
		name = name,
		chest = chest,
		prompt = prompt,
		chestLoot = table.clone(chestLoot),
		salvaged = false,
	}

	for index, itemId in loot do
		local sideX = if index % 2 == 0 then -6.2 else 6.2
		local dropZ = -13 + (index - 1) * 4.5
		ItemFactory.Spawn(run, itemId, CFrame.new(center + Vector3.new(sideX, 1.2, dropZ)))
	end

	if run.enemies then
		for index, kind in guards do
			local angle = index * math.pi * 2 / math.max(1, #guards)
			local guardPos = center + Vector3.new(math.cos(angle) * 11, 0, math.sin(angle) * 11)
			run.enemies:Spawn(kind, CFrame.new(guardPos), { forced = true })
		end
	end

	return model
end

function DerailmentService.Step(self: DerailmentService)
	local run = self.run
	if run.ended or not run.train then
		return
	end
	local frontZ = run.train:FrontZ()
	for _, site in self.sites do
		if not site.spawned and frontZ + 520 >= site.z then
			site.spawned = true
			self:SpawnAt(Vector3.new(run.laneX - 42, ExpressConfig.Track.GroundY, site.z), site.name, {
				guards = site.guards,
				loot = site.loot,
				chestLoot = site.chestLoot,
			})
		end
	end
	local rearCutoff = run.train:RearZ() - 750
	for model in self.wrecks do
		if not model.Parent or (model.PrimaryPart and model.PrimaryPart.Position.Z < rearCutoff) then
			if model.Parent then
				model:Destroy()
			end
			self.wrecks[model] = nil
		end
	end
end

function DerailmentService.Destroy(self: DerailmentService)
	table.clear(self.wrecks)
	if self.folder.Parent then
		self.folder:Destroy()
	end
end

return DerailmentService
