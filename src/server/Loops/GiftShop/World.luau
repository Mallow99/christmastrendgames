--!strict
-- Roblox-side world for the Gift Shop loop: one shop per player on its own plot, the character held at the
-- counter, owned fixtures and decor layers shown, and the HUD's player attributes. Art comes only through
-- AssetRegistry and relies only on the Shop, Fixture and Decor contracts in docs/ASSETS.md.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AssetRegistry = require(ReplicatedStorage.AssetRegistry)
local Decor = require(ReplicatedStorage.Config.Decor)
local Fixtures = require(ReplicatedStorage.Config.Fixtures)
local Tuning = require(ReplicatedStorage.Config.Tuning)

local PLOTS_FOLDER = "Plots"
local SHOP_KEY = "GiftShop"
local FIXTURES_FOLDER = "Fixtures"
local DECOR_FOLDER = "Decor"
local PLOT_ATTRIBUTE = "GiftShopPlot"
local DECOR_KEYS: { [string]: string } = Decor :: any -- layer name -> asset key

type Mounted = {
	Shop: Model,
	Slot: number,
	Connections: { RBXScriptConnection },
}

local slots: { [number]: Player } = {}
local mounted: { [Player]: Mounted } = {}

local World = {}

local function plotsFolder(): Folder
	local existing = Workspace:FindFirstChild(PLOTS_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = PLOTS_FOLDER
	folder.Parent = Workspace
	return folder
end

local function freeSlot(): number
	local slot = 1
	while slots[slot] do
		slot += 1
	end
	return slot
end

-- Plots line up along +Z, behind each other. Each shop's fixed camera looks toward -Z and its window faces
-- -X, so no player ever sees a neighbouring shop: not past the counter, and not through the window (which
-- would look straight at the next shop's side wall if plots ran along X).
local function plotPivot(slot: number): CFrame
	return CFrame.new(0, 0, (slot - 1) * Tuning.World.PlotSpacing)
end

-- Puts the character on PlayerSpot (feet on the spot's bottom face, facing its LookVector) and pins it there.
local function holdCharacter(player: Player, entry: Mounted, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local spot = AssetRegistry.Marker(entry.Shop, "PlayerSpot")
	if
		not humanoid
		or not humanoid:IsA("Humanoid")
		or not root
		or not root:IsA("BasePart")
		or not spot
		or mounted[player] ~= entry
		or character.Parent == nil
	then
		return
	end
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0
	humanoid.AutoRotate = false
	local lift = humanoid.HipHeight + root.Size.Y / 2
	character:PivotTo(spot.CFrame * CFrame.new(0, -spot.Size.Y / 2 + lift, 0))
	root.Anchored = true

	table.insert(
		entry.Connections,
		humanoid.Died:Connect(function()
			task.delay(Tuning.World.RespawnSeconds, function()
				if mounted[player] == entry and player.Parent == Players then
					player:LoadCharacterAsync()
				end
			end)
		end)
	)
end

function World.Mount(player: Player): string
	World.Unmount(player)
	local template = AssetRegistry.Find("Shop", SHOP_KEY)
	assert(template, `Missing shop template ReplicatedStorage.Assets.Shop.{SHOP_KEY}`)
	local shop = template:Clone()
	local slot = freeSlot()
	slots[slot] = player
	shop.Name = `Shop{player.UserId}`
	shop.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	shop:SetAttribute("OwnerUserId", player.UserId)
	shop:PivotTo(plotPivot(slot))
	local fixtures = Instance.new("Folder")
	fixtures.Name = FIXTURES_FOLDER
	fixtures.Parent = shop
	local decor = Instance.new("Folder")
	decor.Name = DECOR_FOLDER
	decor.Parent = shop
	shop.Parent = plotsFolder()

	local entry: Mounted = { Shop = shop, Slot = slot, Connections = {} }
	mounted[player] = entry
	player:SetAttribute(PLOT_ATTRIBUTE, shop.Name)

	table.insert(
		entry.Connections,
		player.CharacterAdded:Connect(function(character)
			holdCharacter(player, entry, character)
		end)
	)
	local character = player.Character
	if character then
		task.spawn(holdCharacter, player, entry, character)
	else
		task.spawn(function()
			if mounted[player] == entry and player.Parent == Players then
				player:LoadCharacterAsync()
			end
		end)
	end
	return shop.Name
end

function World.Unmount(player: Player)
	local entry = mounted[player]
	if not entry then
		return
	end
	mounted[player] = nil
	slots[entry.Slot] = nil
	for _, connection in entry.Connections do
		connection:Disconnect()
	end
	entry.Shop:Destroy()
	if player.Parent == Players then
		player:SetAttribute(PLOT_ATTRIBUTE, nil)
	end
end

function World.ShowFixture(player: Player, fixtureKey: string)
	local entry = mounted[player]
	local fixture = Fixtures.ByKey[fixtureKey]
	if not entry or not fixture then
		return
	end
	local folder = entry.Shop:FindFirstChild(FIXTURES_FOLDER)
	if not folder or folder:FindFirstChild(fixture.Asset) then
		return
	end
	-- Fixture art is authored in shop-local coordinates, so it lands in its reserved zone at the shop pivot.
	local model = AssetRegistry.Clone("Fixtures", fixture.Asset)
	if not model then
		return
	end
	model.Name = fixture.Asset
	model:PivotTo(entry.Shop:GetPivot())
	model.Parent = folder
end

function World.ClearFixtures(player: Player)
	local entry = mounted[player]
	local folder = if entry then entry.Shop:FindFirstChild(FIXTURES_FOLDER) else nil
	if folder then
		folder:ClearAllChildren()
	end
end

-- Adds or removes a decor layer (a key of Config/Decor). Layers are authored in shop-local coordinates.
function World.SetDecor(player: Player, layer: string, shown: boolean)
	local entry = mounted[player]
	local key = DECOR_KEYS[layer]
	local folder = if entry then entry.Shop:FindFirstChild(DECOR_FOLDER) else nil
	if not entry or not key or not folder then
		return
	end
	local existing = folder:FindFirstChild(key)
	if not shown then
		if existing then
			existing:Destroy()
		end
		return
	end
	if existing then
		return
	end
	local model = AssetRegistry.Clone("Decor", key)
	if not model then
		return
	end
	model.Name = key
	model:PivotTo(entry.Shop:GetPivot())
	model.Parent = folder
end

function World.SetStatus(player: Player, status: { [string]: any })
	if player.Parent ~= Players then
		return
	end
	for key, value in status do
		player:SetAttribute(key, value)
	end
end

return table.freeze(World)
