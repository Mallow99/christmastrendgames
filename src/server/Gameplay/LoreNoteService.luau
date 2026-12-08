--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lore = require(ReplicatedStorage.Contracts.LoreConfig)
local BuildUtil = require(script.Parent.BuildUtil)
local Config = require(script.Parent.ExpressConfig)
local WorldStreamer = require(script.Parent.Parent.World.WorldStreamer)
local RunUtil = require(script.Parent.RunUtil)

type Discover = (Player, string, string) -> boolean

local STUMP_HEIGHT = 1.6
local CRATE_SIZE = 1.8

-- The first solid surface under `from` (a platform, a floor, the snow), ignoring loot, enemies, NPCs, the train,
-- players and anything that does not collide. Falls back to the ground height.
local function surfaceBelow(run: RunUtil.Run, from: Vector3): (number, BasePart?)
	local exclude: { Instance } = { run.itemsFolder, run.enemiesFolder, run.npcFolder }
	if run.train then
		table.insert(exclude, run.train.model)
	end
	for player in run.players do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _ = 1, 8 do
		params.FilterDescendantsInstances = exclude
		local result = workspace:Raycast(from, Vector3.new(0, -120, 0), params)
		if not result then
			break
		end
		local part = result.Instance
		if part:IsA("BasePart") and part.CanCollide and part.Transparency < 1 then
			return result.Position.Y, part
		end
		table.insert(exclude, part)
	end
	return Config.Track.GroundY, nil
end

local function attach(run: RunUtil.Run, discover: Discover?)
	local collected: { [Player]: { [string]: boolean } } = {}
	local world = run.world
	world:RegisterHandler("FieldNote", {
		Spawn = function(feature)
			local note: Lore.Note = feature.data.note
			-- Playtest 1: notes were glowing slabs hanging at a fixed height. Now each one lies on a stump (out in
			-- the snow) or a crate (on a platform or inside a place), sat on the real surface under its spot.
			local spot = Vector3.new(
				run.laneX + feature.data.x,
				Config.Track.GroundY + feature.data.height + 1.5,
				feature.z
			)
			local surfaceY, hit = surfaceBelow(run, spot)
			local onGround = hit == nil or surfaceY <= Config.Track.GroundY + 0.75
			local featureZ: number = feature.z or 0
			local yaw = CFrame.Angles(0, (featureZ % 7) * 0.5, 0)
			local base = CFrame.new(spot.X, surfaceY, spot.Z) * yaw
			local propHeight = if onGround then STUMP_HEIGHT else CRATE_SIZE
			local prop = BuildUtil.Part({
				Name = if onGround then "NoteStump" else "NoteCrate",
				Size = if onGround
					then Vector3.new(STUMP_HEIGHT, 1.7, 1.7)
					else Vector3.new(CRATE_SIZE, CRATE_SIZE, CRATE_SIZE),
				CFrame = base * CFrame.new(0, propHeight / 2, 0) * (if onGround
					then CFrame.Angles(0, 0, math.pi / 2)
					else CFrame.identity),
				Shape = if onGround then Enum.PartType.Cylinder else nil,
				Color = if onGround then BuildUtil.Palette.DarkWood else BuildUtil.Palette.Wood,
				Material = if onGround then Enum.Material.Wood else Enum.Material.WoodPlanks,
				Anchored = true,
				CanCollide = true,
			})
			prop:SetAttribute("Placeholder", true)
			local page = BuildUtil.Part({
				Name = note.Id,
				Size = Vector3.new(1.4, 0.06, 1),
				CFrame = base * CFrame.new(0, propHeight + 0.03, 0) * CFrame.Angles(0, 0.2, 0),
				Color = Color3.fromRGB(244, 232, 204),
				Material = Enum.Material.SmoothPlastic,
				Anchored = true,
				CanCollide = false,
			})
			page:SetAttribute("Placeholder", true)
			page:SetAttribute("LoreNote", note.Id)
			BuildUtil.Billboard(page, "Field Note", 1.3, BuildUtil.Palette.Gold, 26)
			-- The page is the feature's root (named after the note, as the journal and tests look it up); the stump
			-- or crate hangs under it.
			prop.Parent = page
			page.Parent = world:GetFeatureFolder()
			local pageGui = Instance.new("SurfaceGui")
			pageGui.Name = "PageText"
			pageGui.Face = Enum.NormalId.Top
			pageGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			pageGui.PixelsPerStud = 60
			local pageLabel = Instance.new("TextLabel")
			pageLabel.Size = UDim2.fromScale(1, 1)
			pageLabel.BackgroundColor3 = Color3.fromRGB(244, 232, 204)
			pageLabel.TextColor3 = Color3.fromRGB(48, 34, 24)
			pageLabel.Font = Enum.Font.GothamMedium
			pageLabel.TextScaled = true
			pageLabel.TextWrapped = true
			pageLabel.Text = `{note.Title}\n{note.Text}`
			pageLabel.Parent = pageGui
			pageGui.Parent = page
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Read field note"
			prompt.ObjectText = note.Title
			prompt.MaxActivationDistance = 10
			prompt.Parent = page
			prompt.Triggered:Connect(function(player)
				local root = RunUtil.GetRoot(player)
				if
					run.ended
					or not RunUtil.IsUp(run, player)
					or not root
					or (root.Position - page.Position).Magnitude > prompt.MaxActivationDistance
				then
					return
				end
				local notes = collected[player]
				if notes and notes[note.Id] then
					RunUtil.FxTo(player, { kind = "FieldNote", title = note.Title, text = note.Text })
					return
				end
				if discover and not discover(player, run.id, note.Id) then
					RunUtil.ToastTo(player, "The journal could not be saved. Try again.", "Warning")
					return
				end
				local found: { [string]: boolean } = notes or {}
				found[note.Id] = true
				collected[player] = found
				RunUtil.FxTo(player, { kind = "FieldNote", title = note.Title, text = note.Text })
			end)
			return page
		end,
	})

	local features: { WorldStreamer.Feature } = table.clone(world:GetFeatures())
	local used: { [string]: boolean } = {}
	for _, note in Lore.Notes do
		local targetZ = Config.Track.FinishZ * note.Fraction
		local best: WorldStreamer.Feature? = nil
		local bestDistance = math.huge
		local fallback = if note.Site == "SantasLostVault" then "FrozenDepot" else nil
		for _, feature in features do
			local kind = feature.data.kind or feature.kind
			local matches = kind == note.Site or kind == fallback
			if matches and not used[feature.id] then
				local distance = math.abs(feature.z - targetZ)
				if kind == fallback then
					distance += Config.Track.FinishZ
				end
				if distance < bestDistance then
					best, bestDistance = feature, distance
				end
			end
		end
		local x, z, height = 14, math.max(12, targetZ), 2
		if best then
			used[best.id] = true
			local footprint = best.footprint
			local side = if best.side == -1 then -1 else 1
			x = if side > 0 then math.max(13, footprint.xMin - 5) else math.min(-13, footprint.xMax + 5)
			z = footprint.zMin - 8
			if best.kind == "Poi" and type(best.data.offsetX) == "number" then
				-- Place just inside the track-facing entrance of the known supply POIs.
				x = best.data.offsetX - side * 5
				z = best.z
			elseif best.kind == "SafeZone" then
				x, z, height = 17, best.z - 32, 4.5
			end
		end
		world:AddFeature(
			"FieldNote",
			z,
			if x < 0 then -1 else 1,
			{ note = note, x = x, height = height },
			nil,
			true
		)
	end
end

local function spawnVaultClue(run: RunUtil.Run, position: Vector3, code: string, bankName: string?): BasePart
	local title = if bankName and bankName ~= "" then `{bankName} Vault Code` else "Bank Vault Code"
	local notePart = BuildUtil.Part({
		Name = "VaultClueNote",
		Size = Vector3.new(1.5, 0.18, 1.1),
		CFrame = CFrame.new(position),
		Color = Color3.fromRGB(255, 224, 148),
		Material = Enum.Material.Neon,
		Anchored = true,
		CanCollide = false,
		Parent = if run.world then run.world:GetFeatureFolder() else run.folder,
	})
	notePart:SetAttribute("Placeholder", true)
	notePart:SetAttribute("VaultCode", code)
	BuildUtil.PointLight(notePart, Color3.fromRGB(255, 209, 118), 1.1, 10)
	BuildUtil.Billboard(notePart, "Vault Code", 1.3, BuildUtil.Palette.Gold, 28)
	local pageGui = Instance.new("SurfaceGui")
	pageGui.Name = "PageText"
	pageGui.Face = Enum.NormalId.Top
	pageGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	pageGui.PixelsPerStud = 60
	local pageLabel = Instance.new("TextLabel")
	pageLabel.Size = UDim2.fromScale(1, 1)
	pageLabel.BackgroundColor3 = Color3.fromRGB(244, 232, 204)
	pageLabel.TextColor3 = Color3.fromRGB(48, 34, 24)
	pageLabel.Font = Enum.Font.GothamMedium
	pageLabel.TextScaled = true
	pageLabel.TextWrapped = true
	pageLabel.Text = `{title}\nCODE: {code}`
	pageLabel.Parent = pageGui
	pageGui.Parent = notePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Read vault code"
	prompt.ObjectText = title
	prompt.MaxActivationDistance = 10
	prompt.Parent = notePart
	prompt.Triggered:Connect(function(player)
		local root = RunUtil.GetRoot(player)
		if
			run.ended
			or not RunUtil.IsUp(run, player)
			or not root
			or (root.Position - notePart.Position).Magnitude > prompt.MaxActivationDistance
		then
			return
		end
		RunUtil.FxTo(player, {
			kind = "FieldNote",
			title = title,
			text = `Combination: {code} — dial this into the bank vault door.`,
		})
	end)
	return notePart
end

return table.freeze({ Attach = attach, SpawnVaultClue = spawnVaultClue })
