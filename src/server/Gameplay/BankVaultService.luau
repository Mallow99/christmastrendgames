--!strict
-- Dead Rails-style physical 5-digit combo dial Toy Bank Vaults along the track & via `/vault`.
-- Each bank vault features 5 interactive digit dials (`E` to cycle 0-9), an unlock handle (`F`),
-- a nearby hidden `VaultClueNote` with the 5-digit combination, a wrong-combo guard alarm, and a rich
-- loot hoard (`GoldIngot`, `CandyBond`, `FrostChestplate`, `AmmoBox`).

local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local LoreNoteService = require(script.Parent.LoreNoteService)
local RunUtil = require(script.Parent.RunUtil)

local Palette = BuildUtil.Palette

local DEFAULT_SITES: { { z: number, name: string } } = {
	{ z = 12400, name = "Frostbite Toy Bank" },
	{ z = 33800, name = "North Star Mint" },
}

export type Vault = {
	model: Model,
	door: BasePart,
	handle: BasePart,
	dials: { BasePart },
	digits: { number },
	code: string,
	bankName: string,
	opened: boolean,
	alarmTripped: boolean,
	hoardOrigin: Vector3,
	clue: BasePart?,
	prompts: { ProximityPrompt },
}

type PlannedSite = {
	z: number,
	name: string,
	spawned: boolean,
}

type Fields = {
	run: RunUtil.Run,
	folder: Folder,
	sites: { PlannedSite },
	vaults: { [Model]: Vault },
}

local BankVaultService = {}
BankVaultService.__index = BankVaultService
-- How far off the lane a vault stands (x, studs). The Toy Bank in TownService is built around it, so the town
-- reads this instead of its own copy: 54 into the town, plus the town's 48-stud setback from the line
-- (TownService.Setback; tests/ExpressTowns checks the vault still sits inside the bank).
BankVaultService.SiteX = 102

export type BankVaultService = typeof(setmetatable({} :: Fields, BankVaultService))

local function randomCode(rng: Random): string
	local parts: { string } = {}
	for _ = 1, 5 do
		table.insert(parts, tostring(rng:NextInteger(0, 9)))
	end
	return table.concat(parts)
end

local function updateDialVisual(vault: Vault, index: number, value: number)
	local digit = value % 10
	vault.digits[index] = digit
	local dial = vault.dials[index]
	if not dial then
		return
	end
	dial:SetAttribute("Digit", digit)
	local sign = dial:FindFirstChild("Sign")
	local label = if sign then sign:FindFirstChildOfClass("TextLabel") else nil
	if label then
		label.Text = tostring(digit)
	end
end

function BankVaultService.new(run: RunUtil.Run): BankVaultService
	local folder = Instance.new("Folder")
	folder.Name = "BankVaults"
	folder.Parent = run.folder
	local sites: { PlannedSite } = {}
	for _, entry in DEFAULT_SITES do
		table.insert(sites, { z = entry.z, name = entry.name, spawned = false })
	end
	return setmetatable(
		{
			run = run,
			folder = folder,
			sites = sites,
			vaults = {},
		} :: Fields,
		BankVaultService
	)
end

function BankVaultService.GetPlannedSites(self: BankVaultService): { PlannedSite }
	return self.sites
end

function BankVaultService.SetDigit(
	self: BankVaultService,
	model: Model,
	index: number,
	digit: number
): boolean
	local vault = self.vaults[model]
	if not vault or vault.opened or index < 1 or index > #vault.dials then
		return false
	end
	updateDialVisual(vault, index, math.max(0, math.floor(digit)))
	return true
end

function BankVaultService.TryUnlock(self: BankVaultService, model: Model, player: Player): boolean
	local run = self.run
	local vault = self.vaults[model]
	if not vault or vault.opened or run.ended or not RunUtil.IsUp(run, player) then
		return false
	end
	local chars: { string } = {}
	for _, digit in vault.digits do
		table.insert(chars, tostring(digit))
	end
	local entered = table.concat(chars)
	if entered ~= vault.code then
		RunUtil.ToastTo(
			player,
			`Wrong combo ({entered})! Search nearby for the hidden Vault Code note.`,
			"Warning"
		)
		if not vault.alarmTripped then
			vault.alarmTripped = true
			RunUtil.Toast(run, `{vault.bankName} alarm tripped! Guards incoming!`, "Danger")
			if run.enemies then
				for idx = 1, 2 do
					local offset = Vector3.new(if idx == 1 then -12 else 12, 0, -14)
					run.enemies:Spawn("ElfZombie", CFrame.new(vault.hoardOrigin + offset), { forced = true })
				end
			end
		end
		return false
	end

	vault.opened = true
	model:SetAttribute("Opened", true)
	for _, prompt in vault.prompts do
		prompt.Enabled = false
	end
	local anyRun: any = run
	anyRun.vaultsOpened = (anyRun.vaultsOpened or 0) + 1
	run.folder:SetAttribute("VaultsOpened", ((run.folder:GetAttribute("VaultsOpened") :: number?) or 0) + 1)

	vault.door.CanCollide = false
	BuildUtil.FadeAndDestroy(vault.door, 0.8)
	RunUtil.Fx(run, { kind = "Explosion", position = vault.door.Position, radius = 12 })
	RunUtil.Fx(run, { kind = "CarCoupled", position = vault.hoardOrigin })
	RunUtil.Toast(run, `{player.DisplayName} cracked the {vault.bankName} Vault!`, "Good")

	local hoard = { "GoldIngot", "GoldIngot", "CandyBond", "CandyBond", "FrostChestplate", "AmmoBox" }
	for idx, itemId in hoard do
		local angle = idx * math.pi * 2 / #hoard
		local offset = Vector3.new(math.cos(angle) * 2.8, 1.5, math.sin(angle) * 2.8)
		local drop = ItemFactory.Spawn(run, itemId, CFrame.new(vault.hoardOrigin + offset))
		if drop then
			drop.Anchored = false
			drop.AssemblyLinearVelocity = Vector3.new(math.cos(angle) * 4, 8, math.sin(angle) * 4)
		end
	end
	return true
end

function BankVaultService.SpawnAt(
	self: BankVaultService,
	position: Vector3,
	bankName: string?,
	explicitCode: string?
): Model
	local run = self.run
	local name = if bankName and bankName ~= "" then bankName else "Toy Bank"
	local code = if explicitCode and #explicitCode == 5 then explicitCode else randomCode(run.rng)
	local baseY = ExpressConfig.Track.GroundY
	local center = Vector3.new(position.X, baseY, position.Z)

	local model = BuildUtil.Model("ToyBankVault", self.folder)
	model:SetAttribute("BankName", name)
	model:SetAttribute("VaultCode", code)
	model:SetAttribute("Opened", false)

	local floor = BuildUtil.Static(
		model,
		"VaultFloor",
		Vector3.new(18, 1, 18),
		CFrame.new(center + Vector3.new(0, 0.5, 0)),
		Palette.DarkWood,
		Enum.Material.Slate
	)
	BuildUtil.Static(
		model,
		"VaultBack",
		Vector3.new(18, 10, 1.5),
		CFrame.new(center + Vector3.new(0, 5.5, 8.25)),
		Palette.Steel,
		Enum.Material.Metal
	)
	BuildUtil.Static(
		model,
		"VaultLeft",
		Vector3.new(1.5, 10, 18),
		CFrame.new(center + Vector3.new(-8.25, 5.5, 0)),
		Palette.Steel,
		Enum.Material.Metal
	)
	BuildUtil.Static(
		model,
		"VaultRight",
		Vector3.new(1.5, 10, 18),
		CFrame.new(center + Vector3.new(8.25, 5.5, 0)),
		Palette.Steel,
		Enum.Material.Metal
	)
	local roof = BuildUtil.Static(
		model,
		"VaultRoof",
		Vector3.new(19, 1.5, 19),
		CFrame.new(center + Vector3.new(0, 11.25, 0)),
		Palette.DeepRed,
		Enum.Material.Slate
	)
	BuildUtil.Billboard(roof, `{name} · 5-DIGIT VAULT`, 2.5, Palette.Gold, 150)

	local door = BuildUtil.Static(
		model,
		"VaultDoor",
		Vector3.new(15, 9, 1.4),
		CFrame.new(center + Vector3.new(0, 5.5, -8.3)),
		Palette.Steel,
		Enum.Material.DiamondPlate
	)
	local handle = BuildUtil.Static(
		model,
		"VaultHandle",
		Vector3.new(1.8, 1.8, 0.8),
		CFrame.new(center + Vector3.new(5.5, 4.8, -9.2)),
		Palette.Gold,
		Enum.Material.Metal
	)

	local prompts: { ProximityPrompt } = {}
	local dials: { BasePart } = {}
	local digits = { 0, 0, 0, 0, 0 }
	local hoardOrigin = center + Vector3.new(0, 1, 1)

	local clueStand = BuildUtil.Static(
		model,
		"TellerCrate",
		Vector3.new(2.4, 2.2, 2.4),
		CFrame.new(center + Vector3.new(14, 1.1, -12)),
		Palette.Wood,
		Enum.Material.WoodPlanks
	)
	local clue = LoreNoteService.SpawnVaultClue(run, clueStand.Position + Vector3.new(0, 1.3, 0), code, name)

	local vault: Vault = {
		model = model,
		door = door,
		handle = handle,
		dials = dials,
		digits = digits,
		code = code,
		bankName = name,
		opened = false,
		alarmTripped = false,
		hoardOrigin = hoardOrigin,
		clue = clue,
		prompts = prompts,
	}

	for index = 1, 5 do
		local xOffset = (index - 3) * 2.1
		local dial = BuildUtil.Static(
			model,
			`Dial{index}`,
			Vector3.new(1.6, 2.1, 0.6),
			CFrame.new(center + Vector3.new(xOffset, 5.8, -9.2)),
			Palette.Black,
			Enum.Material.SmoothPlastic
		)
		dial:SetAttribute("Digit", 0)
		BuildUtil.Sign(dial, "0", Enum.NormalId.Front, Palette.Gold, Palette.Black)
		local cyclePrompt = BuildUtil.Prompt(dial, "Dial +1", `Digit {index}`, 0, Enum.KeyCode.E, 10)
		cyclePrompt.Name = "CyclePrompt"
		cyclePrompt.Triggered:Connect(function(player)
			if run.ended or vault.opened or not RunUtil.IsUp(run, player) then
				return
			end
			updateDialVisual(vault, index, vault.digits[index] + 1)
			RunUtil.Fx(run, { kind = "Weld", position = dial.Position })
		end)
		table.insert(dials, dial)
		table.insert(prompts, cyclePrompt)
	end

	local unlockPrompt = BuildUtil.Prompt(handle, "Open Vault", "5-Digit Lock", 0.5, Enum.KeyCode.F, 10)
	unlockPrompt.Name = "UnlockPrompt"
	unlockPrompt.Triggered:Connect(function(player)
		self:TryUnlock(model, player)
	end)
	table.insert(prompts, unlockPrompt)

	model.PrimaryPart = floor
	self.vaults[model] = vault
	return model
end

function BankVaultService.Step(self: BankVaultService)
	local run = self.run
	if run.ended or not run.train then
		return
	end
	local frontZ = run.train:FrontZ()
	for _, site in self.sites do
		if not site.spawned and frontZ + 500 >= site.z then
			site.spawned = true
			self:SpawnAt(
				Vector3.new(run.laneX + BankVaultService.SiteX, ExpressConfig.Track.GroundY, site.z),
				site.name
			)
		end
	end
	local rearCutoff = run.train:RearZ() - 750
	for model, vault in self.vaults do
		if not model.Parent or (model.PrimaryPart and model.PrimaryPart.Position.Z < rearCutoff) then
			if vault.clue and vault.clue.Parent then
				vault.clue:Destroy()
			end
			if model.Parent then
				model:Destroy()
			end
			self.vaults[model] = nil
		end
	end
end

function BankVaultService.Destroy(self: BankVaultService)
	for _, vault in self.vaults do
		if vault.clue and vault.clue.Parent then
			vault.clue:Destroy()
		end
	end
	table.clear(self.vaults)
	if self.folder.Parent then
		self.folder:Destroy()
	end
end

return BankVaultService
