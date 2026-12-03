--!strict
-- Really rare finds along the route (RouteGenerator "Rare" and "Vault" slots).
--   * Santa's Lost Vault (about one run in nine): a sealed steel vault. Hold the prompt to crack it, which sets
--     off an alarm: hold the area for DefendSeconds while waves of the leg's night roster (Elites in the last
--     wave) come for you. The timer pauses whenever nobody Up is within DefendRadius. Then the door swings open
--     on Golden Gifts, Star Shards and bonus Ornaments.
--   * Derailed Treasure Train: a rich loot place (PoiFactory, Wreck template).
--   * Reindeer Stable: a loot place where Blitzen the Reindeer waits to join the crew (HiredHandService).
--   * Gilded Steam Wreck: a derailed luxury engine full of Starlight Coal (PoiFactory, Wreck template).
--   * Aurora Shrine: pray once to fully repair the train, heal the crew, lift any whiteout, and receive a Golden
--     Gift and Ornaments.
-- Every rare find announces itself once, when it first comes into view.
--
-- Run folder attributes while a vault alarm runs: VaultTimer (seconds left), VaultPaused.

local AuroraReindeer = require(script.Parent.AuroraReindeer)
local BuildUtil = require(script.Parent.Parent.Gameplay.BuildUtil)
local CrewService = require(script.Parent.Parent.Gameplay.CrewService)
local ExpressConfig = require(script.Parent.Parent.Gameplay.ExpressConfig)
local ItemFactory = require(script.Parent.Parent.Gameplay.ItemFactory)
local PoiFactory = require(script.Parent.PoiFactory)
local RouteGenerator = require(script.Parent.RouteGenerator)
local RunUtil = require(script.Parent.Parent.Gameplay.RunUtil)

local Palette = BuildUtil.Palette
local VaultConfig = ExpressConfig.Vault

local RareFindService = {}
RareFindService.__index = RareFindService

type Vault = {
	feature: any,
	position: Vector3,
	state: string, -- "Sealed" | "Alarm" | "Open"
	remaining: number,
	wavesSent: number,
	door: BasePart?,
	prompt: ProximityPrompt?,
}

type Shrine = { id: string, origin: CFrame, used: boolean, prompt: ProximityPrompt? }

type Fields = {
	run: RunUtil.Run,
	vaults: { [string]: Vault },
	shrines: { [string]: Shrine },
	announced: { [string]: boolean },
	opened: number,
	aurora: AuroraReindeer.AuroraReindeer?,
}

export type RareFindService = typeof(setmetatable({} :: Fields, RareFindService))

-- PoiFactory calls this for every place it spawns; rare places get their extras here.
local function onPlaceSpawned(run: RunUtil.Run, feature: any, model: Model, origin: CFrame)
	local service = (run :: any).rareFinds
	if service then
		service:_onPlace(feature, model, origin)
	end
end

function RareFindService.new(run: RunUtil.Run): RareFindService
	local self = setmetatable(
		{ run = run, vaults = {}, shrines = {}, announced = {}, opened = 0, aurora = nil } :: Fields,
		RareFindService
	)
	PoiFactory.OnPlaceSpawned = onPlaceSpawned
	local world = run.world
	local def = ExpressConfig.Places.SantasVault
	for _, placement in RouteGenerator.Filter(run.route, "Vault") do
		local x = placement.side * 70
		local size = def.Footprint
		for attempt = 0, 5 do
			local z = placement.z + attempt * ExpressConfig.Route.SlotShift
			local fp =
				{ xMin = x - size.X / 2, xMax = x + size.X / 2, zMin = z - size.Y / 2, zMax = z + size.Y / 2 }
			if world:IsAreaFree(fp.xMin, fp.xMax, fp.zMin, fp.zMax, 30) then
				world:AddFeature("Vault", z, placement.side, { x = x, leg = placement.leg }, fp)
				break
			end
		end
	end
	world:RegisterHandler("Vault", {
		Spawn = function(feature)
			return self:_spawnVault(feature)
		end,
		Despawn = function(feature)
			self.vaults[feature.id] = nil
		end,
	})
	-- The Aurora Reindeer rolls its own (rare) chance and site, after everything else has planned.
	self.aurora = AuroraReindeer.new(run)
	return self
end

function RareFindService.GetAurora(self: RareFindService): AuroraReindeer.AuroraReindeer?
	return self.aurora
end

function RareFindService._announce(self: RareFindService, id: string, text: string)
	if self.announced[id] then
		return
	end
	self.announced[id] = true
	RunUtil.Toast(self.run, text, "Good")
end

function RareFindService._onPlace(self: RareFindService, feature: any, model: Model, origin: CFrame)
	local kind = feature.data.kind
	local def = ExpressConfig.Places[kind]
	if not def or def.Category ~= "Rare" then
		return
	end
	self:_announce(
		feature.id,
		`★ RARE FIND: a {def.DisplayName} beside the line at {string.format("%.1f", feature.z / 1000)} km!`
	)
	if kind == "AuroraShrine" then
		self:_setupShrine(feature, model, origin)
	end
	local hand = feature.data.hand
	if hand and (self.run :: any).hands then
		(self.run :: any).hands:SpawnStableHand(hand, origin * CFrame.new(0, 0, -6), model)
	end
end

---------------------------------------------------------------- the Aurora Shrine

function RareFindService._setupShrine(self: RareFindService, feature: any, model: Model, origin: CFrame)
	local existing = self.shrines[feature.id]
	if existing and existing.used then
		return -- rebuilt after a despawn: it already answered
	end
	local glow = model:FindFirstChild("ShrineGlow")
	if not glow or not glow:IsA("BasePart") then
		return
	end
	local shrine: Shrine = { id = feature.id, origin = origin, used = false, prompt = nil }
	local prompt = BuildUtil.Prompt(
		glow,
		"Pray",
		"Aurora Shrine: repairs the train, heals the crew and lifts any whiteout. Answers once.",
		2,
		Enum.KeyCode.E,
		12
	)
	prompt.Name = "ShrinePrompt"
	prompt.Triggered:Connect(function(player: Player)
		self:Pray(feature.id, player)
	end)
	shrine.prompt = prompt
	self.shrines[feature.id] = shrine
end

function RareFindService.Pray(self: RareFindService, id: string, player: Player?): boolean
	local run = self.run
	local shrine = self.shrines[id]
	if not shrine or shrine.used or run.ended then
		return false
	end
	if player and (RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player)) then
		return false
	end
	shrine.used = true
	if shrine.prompt then
		shrine.prompt:Destroy()
		shrine.prompt = nil
	end
	run.train:RepairAll(1)
	CrewService.HealAll(run)
	if run.hazards and run.hazards:IsWhiteout() then
		run.hazards:_endWhiteout()
	end
	ItemFactory.Spawn(run, "GoldenGift", shrine.origin * CFrame.new(0, 3, -4))
	local ornaments = RunUtil.Payout(run, VaultConfig.ShrineOrnaments)
	RunUtil.AddOrnaments(run, ornaments)
	RunUtil.Fx(run, { kind = "Heal", position = shrine.origin.Position })
	local who = if player then player.DisplayName else "The crew"
	RunUtil.Toast(
		run,
		`{who} prayed at the Aurora Shrine: the train is mended and the skies clear. +{ornaments} Ornaments.`,
		"Good"
	)
	return true
end

function RareFindService.GetShrines(self: RareFindService): { [string]: Shrine }
	return self.shrines
end

---------------------------------------------------------------- the vault

function RareFindService._spawnVault(self: RareFindService, feature: any): Instance?
	local run = self.run
	local def = ExpressConfig.Places.SantasVault
	local model = BuildUtil.Model("SantasVault", run.world:GetFeatureFolder())
	local position = Vector3.new(run.laneX + feature.data.x, ExpressConfig.Track.GroundY, feature.z)
	local origin = CFrame.lookAt(position, Vector3.new(run.laneX, position.Y, position.Z))
	local steel = def.Main or Palette.Steel
	local gold = def.Accent or Palette.Gold
	local material = def.Material or Enum.Material.DiamondPlate
	BuildUtil.Static(
		model,
		"VaultPlinth",
		Vector3.new(22, 1, 20),
		origin * CFrame.new(0, 0.5, 2),
		Palette.Stone,
		Enum.Material.Concrete
	)
	BuildUtil.Static(
		model,
		"VaultBack",
		Vector3.new(16, 12, 1.5),
		origin * CFrame.new(0, 7, 8),
		steel,
		material
	)
	for _, side in { -1, 1 } do
		BuildUtil.Static(
			model,
			"VaultSide",
			Vector3.new(1.5, 12, 16),
			origin * CFrame.new(side * 8, 7, 0.5),
			steel,
			material
		)
		BuildUtil.Static(
			model,
			"VaultFront",
			Vector3.new(4, 12, 1.5),
			origin * CFrame.new(side * 6, 7, -7),
			steel,
			material
		)
		local beacon = BuildUtil.Static(
			model,
			"AlarmLight",
			Vector3.new(1.4, 1.4, 1.4),
			origin * CFrame.new(side * 8, 14, -7),
			Palette.Flare,
			Enum.Material.Neon,
			{
				CanCollide = false,
			}
		)
		BuildUtil.PointLight(beacon, Palette.Flare, 1, 18)
	end
	BuildUtil.Static(
		model,
		"VaultRoof",
		Vector3.new(18, 1.5, 17),
		origin * CFrame.new(0, 13.75, 0.5),
		def.Roof or Palette.Red,
		Enum.Material.Metal
	)
	local door = BuildUtil.Static(
		model,
		"VaultDoor",
		Vector3.new(8, 11, 1),
		origin * CFrame.new(0, 6.5, -7.2),
		gold,
		Enum.Material.Metal
	)
	local wheel = BuildUtil.Static(
		model,
		"VaultWheel",
		Vector3.new(0.6, 4, 4),
		origin * CFrame.new(0, 6.5, -7.9) * CFrame.Angles(0, math.rad(90), 0),
		steel,
		Enum.Material.Metal,
		{
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
		}
	)
	local label = BuildUtil.Static(
		model,
		"VaultLabel",
		Vector3.new(1, 1, 1),
		origin * CFrame.new(0, 18, 0),
		Palette.White,
		Enum.Material.SmoothPlastic,
		{
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
		}
	)
	BuildUtil.Billboard(label, def.DisplayName, 0, gold, 420)

	local vault: Vault = {
		feature = feature,
		position = position,
		state = "Sealed",
		remaining = VaultConfig.DefendSeconds,
		wavesSent = 0,
		door = door,
		prompt = nil,
	}
	local prompt = BuildUtil.Prompt(
		wheel,
		"Crack the Vault",
		`{def.DisplayName}: cracking it sets off the alarm. Hold the area for {VaultConfig.DefendSeconds}s.`,
		VaultConfig.CrackSeconds,
		Enum.KeyCode.E,
		12
	)
	prompt.Name = "VaultPrompt"
	prompt.Triggered:Connect(function(player: Player)
		self:Crack(feature.id, player)
	end)
	vault.prompt = prompt
	self.vaults[feature.id] = vault
	self:_announce(
		feature.id,
		`★★ SANTA'S LOST VAULT at {string.format("%.1f", feature.z / 1000)} km! This is the big one.`
	)
	return model
end

function RareFindService.Crack(self: RareFindService, id: string, player: Player?): boolean
	local run = self.run
	local vault = self.vaults[id]
	if not vault or vault.state ~= "Sealed" or run.ended then
		return false
	end
	if player and (RunUtil.GetRunForPlayer(player) ~= run or not RunUtil.IsUp(run, player)) then
		return false
	end
	vault.state = "Alarm"
	if vault.prompt then
		vault.prompt.Enabled = false
	end
	RunUtil.Toast(
		run,
		`The vault alarm is ringing! Hold the area for {VaultConfig.DefendSeconds} seconds!`,
		"Danger"
	)
	RunUtil.Fx(run, { kind = "Bell", position = vault.position })
	self:_wave(vault)
	return true
end

function RareFindService._wave(self: RareFindService, vault: Vault)
	local run = self.run
	if not run.enemies then
		return
	end
	vault.wavesSent += 1
	local last = vault.wavesSent >= VaultConfig.Waves
	local roster = RouteGenerator.VariantAt(run.route, vault.position.Z).Enemies.Night
	local count =
		RunUtil.ScaleCount(run, run.rng:NextInteger(VaultConfig.WaveSize[1], VaultConfig.WaveSize[2]))
	for index = 1, count do
		local angle = index / count * math.pi * 2 + run.rng:NextNumber(0, 0.5)
		local at = vault.position + Vector3.new(math.cos(angle) * 34, 0, math.sin(angle) * 34)
		local kind = RunUtil.WeightedPick(run.rng, roster) or "ElfZombie"
		run.enemies:Spawn(
			kind,
			CFrame.new(at),
			{ forced = true, elite = if last and index <= 2 then true else nil }
		)
	end
end

function RareFindService._open(self: RareFindService, vault: Vault)
	local run = self.run
	vault.state = "Open"
	self.opened += 1
	run.folder:SetAttribute("VaultTimer", nil)
	run.folder:SetAttribute("VaultPaused", nil)
	if vault.door then
		vault.door.CanCollide = false
		BuildUtil.FadeAndDestroy(vault.door, 1)
		vault.door = nil
	end
	local inside = CFrame.lookAt(vault.position, Vector3.new(run.laneX, vault.position.Y, vault.position.Z))
	local rng = run.rng
	local slot = 0
	local function drop(itemId: string, count: number)
		for _ = 1, count do
			slot += 1
			ItemFactory.Spawn(
				run,
				itemId,
				inside * CFrame.new((slot % 4 - 1.5) * 2.6, 2, 1 + math.floor(slot / 4) * 2.6)
			)
		end
	end
	drop("GoldenGift", rng:NextInteger(VaultConfig.GoldenGifts[1], VaultConfig.GoldenGifts[2]))
	drop("StarShard", rng:NextInteger(VaultConfig.StarShards[1], VaultConfig.StarShards[2]))
	drop("StarlightCoal", rng:NextInteger(VaultConfig.StarlightCoal[1], VaultConfig.StarlightCoal[2]))
	local ornaments = RunUtil.Payout(run, VaultConfig.Ornaments)
	RunUtil.AddOrnaments(run, ornaments)
	RunUtil.Fx(run, { kind = "Explosion", position = vault.position, radius = 10 })
	RunUtil.Toast(
		run,
		`THE VAULT IS OPEN! Golden Gifts and Star Shards inside! +{ornaments} Ornaments.`,
		"Good"
	)
end

function RareFindService.Step(self: RareFindService, dt: number)
	local run = self.run
	if run.ended then
		return
	end
	local aurora = self.aurora
	if aurora then
		aurora:Step(dt)
	end
	for _, vault in self.vaults do
		if vault.state == "Alarm" then
			local defended = false
			for player in run.players do
				local root = RunUtil.GetRoot(player)
				if
					root
					and RunUtil.IsUp(run, player)
					and (root.Position - vault.position).Magnitude <= VaultConfig.DefendRadius
				then
					defended = true
					break
				end
			end
			if defended then
				vault.remaining -= dt
			end
			run.folder:SetAttribute("VaultTimer", math.max(0, math.ceil(vault.remaining)))
			run.folder:SetAttribute("VaultPaused", if defended then nil else true)
			local elapsed = VaultConfig.DefendSeconds - vault.remaining
			local due = math.floor(elapsed / (VaultConfig.DefendSeconds / VaultConfig.Waves)) + 1
			if vault.wavesSent < math.min(due, VaultConfig.Waves) then
				self:_wave(vault)
			end
			if vault.remaining <= 0 then
				self:_open(vault)
			end
		end
	end
end

function RareFindService.GetVaults(self: RareFindService): { [string]: Vault }
	return self.vaults
end

function RareFindService.Destroy(self: RareFindService)
	local aurora = self.aurora
	if aurora then
		aurora:Destroy()
		self.aurora = nil
	end
	table.clear(self.vaults)
	table.clear(self.shrines)
	table.clear(self.announced)
	self.run.folder:SetAttribute("VaultTimer", nil)
	self.run.folder:SetAttribute("VaultPaused", nil)
end

return RareFindService
