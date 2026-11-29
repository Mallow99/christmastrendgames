--!strict
-- Roblox side of the walkable shop (docs/BIBLE.md): the shared street, one storefront per player on a street
-- plot, normal walking, walk-up prompts, shelves filled with gifts, backroom crates, a carried crate and paper
-- and ribbon tools. Art comes only through AssetRegistry and is found only by the names in docs/ASSETS.md
-- (Street, Storefront and Prop contracts), so every model can be swapped without touching this file.
--
-- Prompts live on the server: the engine checks distance and Triggered names the player, and this file checks
-- that the player owns the shop, so interactions reach the loop as trusted calls. ShopController hides other
-- players' prompts on their screens.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AssetRegistry = require(ReplicatedStorage.AssetRegistry)
local Materials = require(ReplicatedStorage.Config.Materials)
local Recipes = require(ReplicatedStorage.Config.Recipes)
local Shop = require(ReplicatedStorage.Config.Shop)
local Theme = require(ReplicatedStorage.Config.Theme)

type Crate = { Line: string, Units: number }
type Roll = { Kind: string, Material: string, Uses: number }
type Handler = (action: string, payload: any) -> ()

type Mounted = {
	Shop: Model,
	Slot: number,
	Handler: Handler?,
	Connections: { RBXScriptConnection },
	Carry: Crate?,
	CarryModel: Model?,
	Rolls: { [number]: Roll },
	Tools: { [number]: Tool },
	ShelfPrompts: { ProximityPrompt },
	CratePrompts: { ProximityPrompt },
	ReturnPrompt: ProximityPrompt?,
	NoticeCount: number,
}

local CONFIG = Shop.World
local SHOPS_FOLDER = "Shops"
local SHELF_ITEMS = "Items"
local BACKROOM_CRATES = "BackroomCrates"
local CARRIED_NAME = "CarriedCrate"
local ROLL_ATTRIBUTE = "ShopRollId"
local LABEL_SIZE = UDim2.fromOffset(160, 36) -- crate labels (pixels)
local LABEL_LIFT = 2.2 -- studs above the crate
local LABEL_RANGE = 4 -- labels show out to this many prompt distances

local mounted: { [Player]: Mounted } = {}
local slots: { [number]: Player } = {}

local World = {}

local function folderIn(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function street(): Model
	local existing = Workspace:FindFirstChild(CONFIG.StreetKey)
	if existing and existing:IsA("Model") then
		return existing
	end
	local model = AssetRegistry.Clone("Street", CONFIG.StreetKey)
	assert(model, `Missing street ReplicatedStorage.Assets.Street.{CONFIG.StreetKey}`)
	model.Name = CONFIG.StreetKey
	model.Parent = Workspace -- authored in world coordinates: the street stays where it was built
	return model
end

-- Street plots in Slot order (Plots/Plot<n>).
local function plotMarkers(): { BasePart }
	local plots = street():FindFirstChild("Plots")
	local found: { BasePart } = {}
	if plots then
		for _, child in plots:GetChildren() do
			if child:IsA("BasePart") and type(child:GetAttribute("Slot")) == "number" then
				table.insert(found, child)
			end
		end
	end
	table.sort(found, function(a, b)
		return (a:GetAttribute("Slot") :: number) < (b:GetAttribute("Slot") :: number)
	end)
	return found
end

local function freeSlot(): number
	local slot = 1
	while slots[slot] do
		slot += 1
	end
	return slot
end

-- A slot past the street's plots reuses a plot's spot in a row further back, so a full server still works.
local function plotPivot(slot: number): CFrame
	local plots = plotMarkers()
	assert(#plots > 0, "The street has no Plots/Plot<n> markers")
	local index = (slot - 1) % #plots + 1
	local row = (slot - 1) // #plots
	if row > 0 then
		warn(`[Shop] More players than street plots: shop {slot} goes in back row {row}`)
	end
	return plots[index].CFrame * CFrame.new(0, 0, -row * CONFIG.OverflowRowSpacing)
end

local function marker(shop: Model, name: string): BasePart?
	return AssetRegistry.Marker(shop, name)
end

-- A walk-up prompt only the shop's owner can use (ShopController hides it on everyone else's screen). The
-- connection dies with the prompt, so redrawn crates and a destroyed shop leave nothing behind.
local function ownerPrompt(
	player: Player,
	entry: Mounted,
	parent: Instance,
	action: string,
	object: string,
	onTrigger: () -> ()
): ProximityPrompt
	local proximity = Instance.new("ProximityPrompt")
	proximity.ActionText = action
	proximity.ObjectText = object
	proximity.HoldDuration = 0
	proximity.MaxActivationDistance = CONFIG.PromptDistance
	proximity.RequiresLineOfSight = false
	proximity.Triggered:Connect(function(who)
		if who == player and mounted[player] == entry then
			onTrigger()
		end
	end)
	proximity.Parent = parent
	return proximity
end

local function raise(entry: Mounted, action: string, payload: any?)
	local handler = entry.Handler
	if handler then
		handler(action, payload)
	end
end

local function nameOf(line: string): string
	local recipe = Recipes.ByKey[line]
	return if recipe then recipe.Name else line
end

local function materialWord(key: string): string
	local material = Materials.ByKey[key]
	return if material then material.Word else key
end

local function recolour(model: Instance, role: string, key: string)
	local material = Materials.ByKey[key]
	if not material then
		return
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:GetAttribute("WrapRole") == role then
			descendant.Color = Color3.fromHex(material.Color)
		end
	end
end

-- Unanchors a prop's parts and welds them to its PrimaryPart so it can ride on a character.
local function loosen(model: Model): BasePart?
	local primary = model.PrimaryPart
	if not primary then
		return nil
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Massless = true
			if descendant ~= primary then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = primary
				weld.Part1 = descendant
				weld.Parent = descendant
			end
		end
	end
	return primary
end

local function label(parent: Instance, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = LABEL_SIZE
	gui.StudsOffset = Vector3.new(0, LABEL_LIFT, 0)
	gui.MaxDistance = CONFIG.PromptDistance * LABEL_RANGE
	gui.LightInfluence = 0
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 1
	textLabel.FontFace = Theme.Fonts.Bold
	textLabel.TextScaled = true
	textLabel.TextColor3 = Theme.Roles.ConfirmText
	textLabel.TextStrokeColor3 = Theme.Roles.Outline
	textLabel.TextStrokeTransparency = 0.3
	textLabel.Text = text
	textLabel.Parent = gui
	gui.Parent = parent
end

-- Characters ---------------------------------------------------------------------------------------------

local function attachCarry(player: Player, entry: Mounted)
	if entry.CarryModel then
		entry.CarryModel:Destroy()
		entry.CarryModel = nil
	end
	local crate = entry.Carry
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not crate or not character or not root or not root:IsA("BasePart") then
		return
	end
	local model = AssetRegistry.Clone("Props", CONFIG.CrateKey)
	local primary = if model then loosen(model) else nil
	if not model or not primary then
		return
	end
	model.Name = CARRIED_NAME
	local offset = CONFIG.CarryOffset
	model:PivotTo(root.CFrame * CFrame.new(offset[1], offset[2], offset[3]))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = primary
	weld.Parent = primary
	label(primary, `{nameOf(crate.Line)} ×{crate.Units}`)
	model.Parent = character
	entry.CarryModel = model
end

local function makeTool(id: number, roll: Roll): Tool?
	local key: string? = (CONFIG.RollKeys :: any)[roll.Kind]
	local model = if key then AssetRegistry.Clone("Props", key) else nil
	local handle = if model then loosen(model) else nil
	if not model or not handle then
		return nil
	end
	recolour(model, roll.Kind, roll.Material)
	local tool = Instance.new("Tool")
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute(ROLL_ATTRIBUTE, id)
	tool:SetAttribute("Kind", roll.Kind)
	tool:SetAttribute("Material", roll.Material)
	for _, child in model:GetChildren() do
		child.Parent = tool
	end
	handle.Name = "Handle"
	model:Destroy()
	return tool
end

local function nameTool(tool: Tool, roll: Roll)
	local word = materialWord(roll.Material)
	tool.Name = if roll.Kind == "Paper" then `{word} paper` else `{word} ribbon`
	tool.ToolTip = `{roll.Uses} wraps left`
	tool:SetAttribute("Uses", roll.Uses)
end

local function giveTool(player: Player, entry: Mounted, id: number)
	local roll = entry.Rolls[id]
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not roll or not backpack then
		return
	end
	local existing = entry.Tools[id]
	if existing and existing.Parent then
		return
	end
	local tool = makeTool(id, roll)
	if not tool then
		return
	end
	nameTool(tool, roll)
	tool.Parent = backpack
	entry.Tools[id] = tool
end

local function placeCharacter(player: Player, entry: Mounted, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local spawn = marker(entry.Shop, "PlayerSpawn")
	if not root or not root:IsA("BasePart") or not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	if mounted[player] ~= entry or character.Parent == nil then
		return
	end
	if spawn then
		local lift = humanoid.HipHeight + root.Size.Y / 2
		character:PivotTo(spawn.CFrame * CFrame.new(0, -spawn.Size.Y / 2 + lift, 0))
	end
	-- The backpack is new after a respawn: hand back the rolls and the crate.
	table.clear(entry.Tools)
	for id in entry.Rolls do
		giveTool(player, entry, id)
	end
	attachCarry(player, entry)
	humanoid.Died:Connect(function()
		task.delay(CONFIG.RespawnSeconds, function()
			if mounted[player] == entry and player.Parent == Players then
				player:LoadCharacterAsync()
			end
		end)
	end)
end

-- Prompts ------------------------------------------------------------------------------------------------

local function setEnabled(prompts: { ProximityPrompt }, enabled: boolean)
	for _, proximity in prompts do
		proximity.Enabled = enabled
	end
end

local function refreshPrompts(entry: Mounted)
	local carrying = entry.Carry ~= nil
	setEnabled(entry.ShelfPrompts, carrying)
	setEnabled(entry.CratePrompts, not carrying)
	if entry.ReturnPrompt then
		entry.ReturnPrompt.Enabled = carrying
	end
end

local function shelfModel(shop: Model, slot: number): Model?
	local shelves = shop:FindFirstChild("Shelves")
	local shelf = if shelves then shelves:FindFirstChild(`Shelf{slot}`) else nil
	return if shelf and shelf:IsA("Model") then shelf else nil
end

local function shelfPart(shelf: Model, name: string): BasePart?
	local found = shelf:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found else nil
end

local function buildPrompts(player: Player, entry: Mounted)
	local shop = entry.Shop
	for slot = 1, Shop.ShelfSlots do
		local shelf = shelfModel(shop, slot)
		local front = if shelf then shelfPart(shelf, "Front") else nil
		if front then
			table.insert(
				entry.ShelfPrompts,
				ownerPrompt(player, entry, front, "Stock shelf", `Shelf {slot}`, function()
					raise(entry, "StockShelf", slot)
				end)
			)
		end
	end

	local wall = shop:FindFirstChild("WrappingWall")
	if wall then
		for _, child in wall:GetChildren() do
			local kind, material = child:GetAttribute("Kind"), child:GetAttribute("Material")
			if child:IsA("BasePart") and type(kind) == "string" and type(material) == "string" then
				local object = if kind == "Paper"
					then `{materialWord(material)} paper`
					else `{materialWord(material)} ribbon`
				ownerPrompt(player, entry, child, "Grab", object, function()
					raise(entry, "GrabRoll", { Kind = kind, Material = material })
				end)
			end
		end
	end

	local computer = marker(shop, "Computer")
	if computer then
		ownerPrompt(player, entry, computer, "Order stock", "Computer", function()
			raise(entry, "Computer")
		end)
	end
	local pile = marker(shop, "CratePile")
	if pile then
		entry.ReturnPrompt = ownerPrompt(player, entry, pile, "Put crate back", "Backroom", function()
			raise(entry, "ReturnCrate")
		end)
	end
	refreshPrompts(entry)
end

-- Mount --------------------------------------------------------------------------------------------------

function World.Mount(player: Player): string
	World.Unmount(player)
	local template = AssetRegistry.Find("Shop", CONFIG.StorefrontKey)
	assert(template, `Missing storefront ReplicatedStorage.Assets.Shop.{CONFIG.StorefrontKey}`)
	local slot = freeSlot()
	local pivot = plotPivot(slot)
	slots[slot] = player
	local shop = template:Clone()
	shop.Name = `Shop{player.UserId}`
	shop:SetAttribute("OwnerUserId", player.UserId)
	shop:SetAttribute("Slot", slot)
	shop:PivotTo(pivot)
	shop.Parent = folderIn(Workspace, SHOPS_FOLDER)

	local entry: Mounted = {
		Shop = shop,
		Slot = slot,
		Handler = nil,
		Connections = {},
		Carry = nil,
		CarryModel = nil,
		Rolls = {},
		Tools = {},
		ShelfPrompts = {},
		CratePrompts = {},
		ReturnPrompt = nil,
		NoticeCount = 0,
	}
	mounted[player] = entry
	buildPrompts(player, entry)

	table.insert(
		entry.Connections,
		player.CharacterAdded:Connect(function(character)
			placeCharacter(player, entry, character)
		end)
	)
	local character = player.Character
	if character then
		task.spawn(placeCharacter, player, entry, character)
	else
		task.spawn(function()
			if mounted[player] == entry and player.Parent == Players then
				player:LoadCharacterAsync()
			end
		end)
	end
	return `Plot{slot}`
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
	for _, tool in entry.Tools do
		tool:Destroy()
	end
	if entry.CarryModel then
		entry.CarryModel:Destroy()
	end
	entry.Shop:Destroy()
end

function World.Bind(player: Player, handler: Handler)
	local entry = mounted[player]
	if entry then
		entry.Handler = handler
	end
end

-- Shelves: gifts fill the shelf's Display grid (Rows × Columns attributes), bottom row first, facing Front.
function World.ShowShelf(player: Player, slot: number, line: string?, units: number)
	local entry = mounted[player]
	local shelf = if entry then shelfModel(entry.Shop, slot) else nil
	local display = if shelf then shelfPart(shelf, "Display") else nil
	local front = if shelf then shelfPart(shelf, "Front") else nil
	if not shelf or not display or not front then
		return
	end
	local items = shelf:FindFirstChild(SHELF_ITEMS)
	if items then
		items:Destroy()
	end
	local holder = Instance.new("Model")
	holder.Name = SHELF_ITEMS
	holder.Parent = shelf

	local recipe = if line then Recipes.ByKey[line] else nil
	local template = if recipe then AssetRegistry.Find("Gifts", recipe.Gift) else nil
	if not template or units < 1 then
		return
	end
	local rows = tonumber(display:GetAttribute("Rows")) or 1
	local columns = tonumber(display:GetAttribute("Columns")) or 1
	local cell = Vector3.new(display.Size.X / columns, display.Size.Y / rows, display.Size.Z)
	local extents = template:GetExtentsSize()
	local fill = CONFIG.ShelfItemFill
	local scale = math.min(cell.X * fill / extents.X, cell.Y * fill / extents.Y, cell.Z * fill / extents.Z)
	local facing = (front.Position - display.Position) * Vector3.new(1, 0, 1)
	local look = if facing.Magnitude > 1e-3 then facing.Unit else display.CFrame.LookVector
	for index = 0, math.min(units, rows * columns) - 1 do
		local row, column = index // columns, index % columns
		local localPos =
			Vector3.new(-display.Size.X / 2 + cell.X * (column + 0.5), -display.Size.Y / 2 + cell.Y * row, 0)
		local at = display.CFrame:PointToWorldSpace(localPos)
		local gift = template:Clone()
		gift:ScaleTo(scale)
		gift:PivotTo(CFrame.lookAt(at, at + look))
		gift.Parent = holder
	end
end

-- Backroom: one crate per line with stock in back, in a row inside CratePile, each with a Carry prompt.
function World.ShowBackroom(player: Player, crates: { Crate })
	local entry = mounted[player]
	local pile = if entry then marker(entry.Shop, "CratePile") else nil
	if not entry or not pile then
		return
	end
	local old = entry.Shop:FindFirstChild(BACKROOM_CRATES)
	if old then
		old:Destroy()
	end
	table.clear(entry.CratePrompts)
	local holder = Instance.new("Folder")
	holder.Name = BACKROOM_CRATES
	holder.Parent = entry.Shop
	local spacing = CONFIG.CrateSpacing
	local start = -(#crates - 1) * spacing / 2
	for index, crate in crates do
		local model = AssetRegistry.Clone("Props", CONFIG.CrateKey)
		local primary = if model then model.PrimaryPart else nil
		if model and primary then
			local at = pile.CFrame * CFrame.new(start + (index - 1) * spacing, -pile.Size.Y / 2, 0)
			model.Name = crate.Line
			model:PivotTo(at)
			label(primary, `{nameOf(crate.Line)} ×{crate.Units}`)
			local line = crate.Line
			table.insert(
				entry.CratePrompts,
				ownerPrompt(player, entry, primary, "Carry", `{nameOf(line)} ×{crate.Units}`, function()
					raise(entry, "TakeCrate", line)
				end)
			)
			model.Parent = holder
		end
	end
	refreshPrompts(entry)
end

function World.ShowCarry(player: Player, crate: Crate?)
	local entry = mounted[player]
	if not entry then
		return
	end
	entry.Carry = if crate then { Line = crate.Line, Units = crate.Units } else nil
	attachCarry(player, entry)
	refreshPrompts(entry)
end

function World.GiveRoll(player: Player, id: number, roll: Roll)
	local entry = mounted[player]
	if not entry then
		return
	end
	entry.Rolls[id] = { Kind = roll.Kind, Material = roll.Material, Uses = roll.Uses }
	giveTool(player, entry, id)
end

function World.UpdateRoll(player: Player, id: number, uses: number)
	local entry = mounted[player]
	local roll = if entry then entry.Rolls[id] else nil
	if not entry or not roll then
		return
	end
	local tool = entry.Tools[id]
	if uses < 1 then
		entry.Rolls[id] = nil
		entry.Tools[id] = nil
		if tool then
			tool:Destroy()
		end
		return
	end
	roll.Uses = uses
	if tool then
		nameTool(tool, roll)
	end
end

-- ShopController shows the latest notice as a toast (ShopNotice changes with ShopNoticeCount).
function World.Notify(player: Player, text: string)
	local entry = mounted[player]
	if not entry or player.Parent ~= Players then
		return
	end
	entry.NoticeCount += 1
	player:SetAttribute("ShopNotice", text)
	player:SetAttribute("ShopNoticeCount", entry.NoticeCount)
end

return table.freeze(World)
