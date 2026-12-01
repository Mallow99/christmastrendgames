--!strict
-- Rare Finds: one or two per run, never the same kind twice, well away from stations and boss gates.
--   Santa's Lost Vault  — crack it (a hold; faster with more elves at the door), survive the guard wave, loot it.
--   Gilded Steam Wreck  — a guarded derailed engine full of Starlight Coal and salvage.
--   Aurora Shrine       — pray once: full train repair, crew healed, whiteout lifted, a Golden Present.
-- Definitions and numbers: ExpeditionConfig.RareFinds.

local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local CombatService = require(script.Parent.Parent.Gameplay.CombatService)
local CrewService = require(script.Parent.Parent.Gameplay.CrewService)
local ExpeditionConfig = require(script.Parent.Parent.Gameplay.ExpeditionConfig)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local ItemFactory = require(script.Parent.Parent.Gameplay.ItemFactory)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)

local Palette = BuildUtil.Palette
local FindConfig = ExpeditionConfig.RareFinds

local RareFindService = {}
RareFindService.__index = RareFindService

export type Find = {
	id: string,
	kind: string,
	def: ExpeditionConfig.RareFindDef,
	z: number,
	origin: CFrame,
	state: string, -- "Sealed" | "Guarded" | "Looted"
	announced: boolean,
	guards: { Model },
	prompt: ProximityPrompt?,
	model: Model?,
}

type Fields = {
	run: RunUtil.Run,
	finds: { Find },
	byId: { [string]: Find },
}

export type RareFindService = typeof(setmetatable({} :: Fields, RareFindService))

local function clearOfLandmarks(run: RunUtil.Run, z: number): boolean
	local clearance = FindConfig.StationClearance
	if run.safeZones then
		for _, station in run.safeZones:GetStations() do
			if math.abs(station.z - z) < clearance then
				return false
			end
		end
	end
	for _, boss in ExpressConfig.Bosses do
		if math.abs(boss.GateZ - z) < clearance or math.abs(boss.SpawnAtTrainZ - z) < clearance then
			return false
		end
	end
	return z > FindConfig.FirstZ and z < ExpressConfig.Track.FinishZ - clearance
end

function RareFindService.new(run: RunUtil.Run): RareFindService
	local self = setmetatable({ run = run, finds = {}, byId = {} } :: Fields, RareFindService)
	local rng = Random.new(run.seed + 307)
	local wanted = rng:NextInteger(FindConfig.PerRunMin, FindConfig.PerRunMax)
	local weights: { [string]: number } = {}
	for kind, def in FindConfig.Kinds do
		weights[kind] = def.Weight
	end
	local placedZ: { number } = {}
	local attempts = 0
	while #self.finds < wanted and attempts < 60 do
		attempts += 1
		local kind = RunUtil.WeightedPick(rng, weights)
		if not kind then
			break
		end
		local def = FindConfig.Kinds[kind]
		local z = rng:NextNumber(FindConfig.FirstZ, ExpressConfig.Track.FinishZ - FindConfig.StationClearance)
		local spaced = true
		for _, other in placedZ do
			if math.abs(other - z) < FindConfig.MinGap then
				spaced = false
			end
		end
		if spaced and clearOfLandmarks(run, z) then
			local side = if rng:NextNumber() < 0.5 then -1 else 1
			local x = side * rng:NextNumber(FindConfig.MinOffset, FindConfig.MaxOffset)
			for shift = 0, 4 do
				local fz = z + shift * 60
				local fp = {
					xMin = x - def.Footprint.X / 2,
					xMax = x + def.Footprint.X / 2,
					zMin = fz - def.Footprint.Y / 2,
					zMax = fz + def.Footprint.Y / 2,
				}
				if run.world:IsAreaFree(fp.xMin, fp.xMax, fp.zMin, fp.zMax, 20) then
					local feature =
						run.world:AddFeature("RareFind", fz, side, { kind = kind, offsetX = x }, fp)
					local find: Find = {
						id = feature.id,
						kind = kind,
						def = def,
						z = fz,
						origin = CFrame.lookAt(
							Vector3.new(run.laneX + x, ExpressConfig.Track.GroundY, fz),
							Vector3.new(run.laneX, ExpressConfig.Track.GroundY, fz)
						),
						state = "Sealed",
						announced = false,
						guards = {},
						prompt = nil,
						model = nil,
					}
					table.insert(self.finds, find)
					self.byId[feature.id] = find
					table.insert(placedZ, fz)
					weights[kind] = nil -- no duplicates per run
					break
				end
			end
		end
	end
	table.sort(self.finds, function(a, b)
		return a.z < b.z
	end)
	run.world:RegisterHandler("RareFind", {
		Spawn = function(feature)
			return (self :: any):_spawn(feature)
		end,
		Despawn = function(feature)
			local find = self.byId[feature.id]
			if find then
				find.model = nil
				find.prompt = nil
			end
		end,
	})
	return self
end

function RareFindService.GetFinds(self: RareFindService): { Find }
	return self.finds
end

-- The next unlooted find ahead of `z` within `range` studs (Quartermaster rumours).
function RareFindService.NextAhead(self: RareFindService, z: number, range: number): Find?
	for _, find in self.finds do
		if find.state ~= "Looted" and find.z > z and find.z - z <= range then
			return find
		end
	end
	return nil
end

local function piece(
	model: Model,
	origin: CFrame,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	options: { [string]: any }?
): BasePart
	local part = BuildUtil.Static(model, name, size, origin * offset, color, material, options)
	part:SetAttribute("Placeholder", true)
	return part
end

local function buildVault(model: Model, origin: CFrame): BasePart
	piece(
		model,
		origin,
		"VaultBase",
		Vector3.new(20, 1, 16),
		CFrame.new(0, 0.5, 0),
		Palette.Stone,
		Enum.Material.Slate
	)
	for _, side in { -1, 1 } do
		piece(
			model,
			origin,
			"VaultWall",
			Vector3.new(1.5, 12, 14),
			CFrame.new(side * 8, 7, 1),
			Palette.Steel,
			Enum.Material.DiamondPlate
		)
	end
	piece(
		model,
		origin,
		"VaultBack",
		Vector3.new(16, 12, 1.5),
		CFrame.new(0, 7, 7.5),
		Palette.Steel,
		Enum.Material.DiamondPlate
	)
	piece(
		model,
		origin,
		"VaultRoof",
		Vector3.new(18, 1.5, 16),
		CFrame.new(0, 13.5, 1),
		Palette.Steel,
		Enum.Material.DiamondPlate
	)
	local door = piece(
		model,
		origin,
		"VaultDoor",
		Vector3.new(1, 9, 9),
		CFrame.new(0, 5.5, -6) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Brass,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder }
	)
	piece(
		model,
		origin,
		"VaultWheel",
		Vector3.new(0.6, 4, 4),
		CFrame.new(0, 5.5, -6.7) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Gold,
		Enum.Material.Neon,
		{ Shape = Enum.PartType.Cylinder, CanCollide = false }
	)
	local sign = piece(
		model,
		origin,
		"VaultSign",
		Vector3.new(10, 2, 0.4),
		CFrame.new(0, 11, -6.4),
		Palette.DeepRed,
		Enum.Material.Wood
	)
	BuildUtil.Sign(sign, "SANTA'S WORKSHOP · VAULT 7", Enum.NormalId.Front, Palette.Gold)
	return door
end

local function buildWreck(model: Model, origin: CFrame): BasePart
	local tilt = CFrame.Angles(0, 0, math.rad(18))
	piece(
		model,
		origin,
		"WreckBoiler",
		Vector3.new(16, 6, 6),
		CFrame.new(0, 3, 0) * tilt * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Gold,
		Enum.Material.Foil,
		{ Shape = Enum.PartType.Cylinder }
	)
	piece(
		model,
		origin,
		"WreckCab",
		Vector3.new(7, 7, 7),
		CFrame.new(0, 3.5, 9) * tilt,
		Palette.DeepRed,
		Enum.Material.Metal
	)
	piece(
		model,
		origin,
		"WreckStack",
		Vector3.new(1.6, 5, 1.6),
		CFrame.new(-1.5, 7, -5) * tilt,
		Palette.Brass,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder }
	)
	for index = 1, 4 do
		piece(
			model,
			origin,
			"WreckWheel",
			Vector3.new(0.8, 4, 4),
			CFrame.new(3.6, 2, -6 + index * 3.4) * tilt,
			Palette.Iron,
			Enum.Material.Metal,
			{ Shape = Enum.PartType.Cylinder }
		)
	end
	local plate = piece(
		model,
		origin,
		"WreckPlate",
		Vector3.new(6, 1.5, 0.3),
		CFrame.new(0, 6, -9.2),
		Palette.Gold,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	BuildUtil.Sign(plate, "THE GILDED STAR", Enum.NormalId.Front, Palette.DeepRed)
	return plate
end

local function buildShrine(model: Model, origin: CFrame): BasePart
	piece(
		model,
		origin,
		"ShrineDais",
		Vector3.new(1.5, 14, 14),
		CFrame.new(0, 0.75, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Stone,
		Enum.Material.Slate,
		{ Shape = Enum.PartType.Cylinder }
	)
	local stone = piece(
		model,
		origin,
		"ShrineStone",
		Vector3.new(3, 9, 2),
		CFrame.new(0, 6, 0),
		Palette.Ice,
		Enum.Material.Ice
	)
	for index = 1, 6 do
		local angle = index / 6 * math.pi * 2
		local colour = Color3.fromRGB(80, 255, 170):Lerp(Color3.fromRGB(150, 90, 255), index / 6)
		local orb = piece(
			model,
			origin,
			"AuroraOrb",
			Vector3.new(1, 1, 1),
			CFrame.new(math.cos(angle) * 5, 9 + math.sin(angle * 2), math.sin(angle) * 5),
			colour,
			Enum.Material.Neon,
			{ Shape = Enum.PartType.Ball, CanCollide = false }
		)
		orb.CastShadow = false
	end
	BuildUtil.PointLight(stone, Color3.fromRGB(120, 255, 200), 2, 30)
	return stone
end

function RareFindService._spawn(self: RareFindService, feature: any): Instance?
	local find = self.byId[feature.id]
	if not find then
		return nil
	end
	local run = self.run
	local model = BuildUtil.Model(`RareFind_{find.kind}`, run.world:GetFeatureFolder())
	model:SetAttribute("RareFind", find.kind)
	model:SetAttribute("Placeholder", true)
	local anchor: BasePart
	if find.kind == "SantasLostVault" then
		anchor = buildVault(model, find.origin)
	elseif find.kind == "GildedSteamWreck" then
		anchor = buildWreck(model, find.origin)
	else
		anchor = buildShrine(model, find.origin)
	end
	local label = piece(
		model,
		find.origin,
		"LabelAnchor",
		Vector3.one,
		CFrame.new(0, 20, 0),
		Palette.White,
		nil,
		{ Transparency = 1, CanCollide = false, CanQuery = false }
	)
	BuildUtil.Billboard(label, `✦ {find.def.DisplayName} ✦`, 0, Palette.Gold, 600)
	find.model = model

	if find.state == "Looted" then
		return model
	end
	if find.kind == "SantasLostVault" and find.state == "Sealed" then
		local prompt = BuildUtil.Prompt(
			anchor,
			"Crack the Vault",
			find.def.DisplayName,
			FindConfig.VaultCrackSeconds,
			Enum.KeyCode.E,
			12
		)
		prompt.Triggered:Connect(function(player: Player)
			self:CrackVault(find, player)
		end)
		find.prompt = prompt
	elseif find.kind == "AuroraShrine" then
		local prompt =
			BuildUtil.Prompt(anchor, "Pray at the Shrine", find.def.DisplayName, 1.5, Enum.KeyCode.E, 12)
		prompt.Triggered:Connect(function(player: Player)
			self:Pray(find, player)
		end)
		find.prompt = prompt
	elseif find.kind == "GildedSteamWreck" and find.state == "Sealed" then
		-- Salvage lies around the wreck from the start; the guards come when the crew gets close.
		find.state = "Looted"
		for index, itemId in
			{ "StarlightCoal", "StarlightCoal", "SteelShutter", "RepairPlanks", "GoldenGift" }
		do
			local angle = index / 5 * math.pi * 2
			ItemFactory.Spawn(
				run,
				itemId,
				find.origin * CFrame.new(math.cos(angle) * 9, 1.5, math.sin(angle) * 6 - 4)
			)
		end
		if run.enemies then
			local points = {}
			for index = 1, 4 do
				local angle = index / 4 * math.pi * 2
				table.insert(points, find.origin * CFrame.new(math.cos(angle) * 18, 3, math.sin(angle) * 14))
			end
			run.enemies:RegisterAmbush(
				feature.id,
				find.origin.Position,
				points,
				{ "Nutcracker", "FrostWalker", "ElfZombie", "Nutcracker" },
				120
			)
		end
	end
	return model
end

local function crewNear(run: RunUtil.Run, position: Vector3, radius: number): { Player }
	local list = {}
	for player in run.players do
		local root = RunUtil.GetRoot(player)
		if RunUtil.IsUp(run, player) and root and (root.Position - position).Magnitude <= radius then
			table.insert(list, player)
		end
	end
	return list
end

function RareFindService.CrackVault(self: RareFindService, find: Find, player: Player): boolean
	local run = self.run
	if find.state ~= "Sealed" or RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player) then
		return false
	end
	find.state = "Guarded"
	if find.prompt then
		find.prompt:Destroy()
		find.prompt = nil
	end
	RunUtil.Toast(run, "The vault alarm wails! Hold off the guards to claim the treasure!", "Danger")
	RunUtil.Fx(run, { kind = "Bell", position = find.origin.Position })
	table.clear(find.guards)
	if run.enemies then
		for index, kind in FindConfig.VaultGuards do
			local angle = index / #FindConfig.VaultGuards * math.pi * 2
			local at = find.origin * CFrame.new(math.cos(angle) * 24, 3, math.sin(angle) * 24)
			local guard = run.enemies:Spawn(kind, at, { forced = true })
			if guard then
				table.insert(find.guards, guard)
			end
		end
	end
	return true
end

function RareFindService._openVault(self: RareFindService, find: Find)
	local run = self.run
	find.state = "Looted"
	for index, itemId in
		{ "GoldenGift", "GoldenGift", "StarlightCoal", "StarlightCoal", "AmmoBox", "AmmoBox" }
	do
		local angle = index / 6 * math.pi * 2
		ItemFactory.Spawn(
			run,
			itemId,
			find.origin * CFrame.new(math.cos(angle) * 3, 1.5, math.sin(angle) * 3 + 1)
		)
	end
	local ornaments = RunUtil.Payout(run, FindConfig.VaultOrnaments)
	RunUtil.AddOrnaments(run, ornaments)
	-- Top-tier gear for every elf who held the line.
	for _, player in crewNear(run, find.origin.Position, 80) do
		CombatService.GiveTool(run, player, "IcicleShotgun")
	end
	RunUtil.Toast(
		run,
		`Santa's Lost Vault is open! Golden Presents, Starlight Coal and Icicle Shotguns. +{ornaments} Ornaments`,
		"Good"
	)
	RunUtil.Fx(run, { kind = "Delivered", position = find.origin.Position, amount = 0 })
	if find.model then
		local door = find.model:FindFirstChild("VaultDoor")
		if door then
			door:Destroy()
		end
	end
end

function RareFindService.Pray(self: RareFindService, find: Find, player: Player): boolean
	local run = self.run
	if find.state ~= "Sealed" or RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player) then
		return false
	end
	find.state = "Looted"
	if find.prompt then
		find.prompt:Destroy()
		find.prompt = nil
	end
	run.train:RepairAll(1)
	CrewService.HealAll(run)
	if run.hazards and run.hazards:IsWhiteout() then
		run.hazards:_endWhiteout()
	end
	ItemFactory.Spawn(run, "GoldenGift", find.origin * CFrame.new(0, 2, -5))
	local ornaments = RunUtil.Payout(run, FindConfig.ShrineOrnaments)
	RunUtil.AddOrnaments(run, ornaments)
	RunUtil.Toast(
		run,
		`The Aurora Shrine answers: the train is whole, the crew restored. +{ornaments} Ornaments`,
		"Good"
	)
	RunUtil.Fx(run, { kind = "Heal", position = find.origin.Position })
	return true
end

function RareFindService.Step(self: RareFindService, _dt: number)
	local run = self.run
	if run.ended then
		return
	end
	local front = run.train:FrontZ()
	for _, find in self.finds do
		if not find.announced and find.z - front <= 350 and find.z - front > 0 then
			find.announced = true
			RunUtil.Toast(run, `Something glints off the line: {find.def.DisplayName}!`, "Tip")
		end
		if find.state == "Guarded" then
			local standing = 0
			for _, guard in find.guards do
				local enemy = run.enemies and run.enemies:GetEnemy(guard)
				if enemy and not enemy.dead then
					standing += 1
				end
			end
			if standing == 0 then
				self:_openVault(find)
			end
		elseif find.state == "Sealed" and find.prompt and find.kind == "SantasLostVault" then
			-- More elves at the door crack it faster.
			local helpers = math.max(1, #crewNear(run, find.origin.Position, 16))
			find.prompt.HoldDuration = FindConfig.VaultCrackSeconds / helpers
		end
	end
end

function RareFindService.Destroy(self: RareFindService)
	table.clear(self.finds)
	table.clear(self.byId)
end

return RareFindService
