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
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AssetRegistry = require(ReplicatedStorage.AssetRegistry)
local Decor = require(ReplicatedStorage.Config.Decor)
local Materials = require(ReplicatedStorage.Config.Materials)
local Recipes = require(ReplicatedStorage.Config.Recipes)
local Shop = require(ReplicatedStorage.Config.Shop)
local Store = require(ReplicatedStorage.Config.Store)
local Theme = require(ReplicatedStorage.Config.Theme)
local WalkPath = require(ReplicatedStorage.Shop.WalkPath)

type Crate = { Line: string, Units: number }
type Roll = { Kind: string, Material: string, Uses: number }
type Handler = (action: string, payload: any, actor: Player) -> ()
type CustomerView = {
	Id: number,
	Stage: string,
	Seconds: number,
	Wants: string,
	Slot: number,
	Spot: number?,
	Paper: string,
	Ribbon: string,
	PaperOn: boolean,
	RibbonOn: boolean,
	Carry: string?,
	Bubble: boolean,
	Outcome: string?,
	Golden: boolean,
	Holiday: boolean,
	Type: string?,
	Stations: number?,
}
type CounterView = { Line: string, Paper: string, Ribbon: string, PaperOn: boolean, RibbonOn: boolean }

-- A customer on screen: where they are, the walk they're on, and their bubble.
type Walker = {
	Model: Model,
	Position: Vector3,
	Points: { Vector3 }?, -- the walk in progress (world positions), nil when standing
	Started: number,
	Duration: number,
	Facing: Vector3?, -- direction to face once there
	Key: string?, -- the last destination, so a redraw doesn't restart the walk
	Side: number, -- -1 came from (and leaves to) the west, 1 the east
	Carry: string?, -- what's drawn in their hands
	CarryModel: Model?,
	Bubble: BillboardGui,
	PaperChip: TextLabel,
	RibbonChip: TextLabel,
	Patience: Frame,
	PatienceFill: Frame,
}

-- Someone working in a shop: the owner, or a co-op partner. Each has their own crate and tools.
type Member = {
	Player: Player,
	Carry: Crate?,
	CarryModel: Model?,
	Rolls: { [number]: Roll },
	Tools: { [number]: Tool },
	Connections: { RBXScriptConnection },
}

type Mounted = {
	Shop: Model,
	Slot: number,
	Owner: Player,
	Handler: Handler?,
	Connections: { RBXScriptConnection },
	Members: { [Player]: Member },
	DoorPrompt: ProximityPrompt?, -- "Help out", for friends, while a Partner run has room
	LeavePrompt: ProximityPrompt?, -- "Back to my shop", for the partner
	ShelfPrompts: { ProximityPrompt },
	CratePrompts: { ProximityPrompt },
	DockPrompts: { ProximityPrompt },
	ReturnPrompt: ProximityPrompt?,
	Customers: { [number]: Walker },
	CounterModels: { [number]: Model },
	CounterKeys: { [number]: string? }, -- "<line>:<paper on>" last drawn per station, to spot the teddy reveal
	Reveals: { [number]: { Instance } }, -- reveal props (the unwrapped gift, the paper sheet) per station
	WrapPrompts: { [number]: ProximityPrompt },
	RatingLabel: TextLabel?,
	GoldRolls: boolean,
}

local CONFIG = Shop.World
local SHOPS_FOLDER = "Shops"
local SHELF_ITEMS = "Items"
local BACKROOM_CRATES = "BackroomCrates"
local DOCK_CRATES = "DockCrates"
local CARRIED_NAME = "CarriedCrate"
local ROLL_ATTRIBUTE = "ShopRollId"
local WAREHOUSE_DISPLAY = "WarehouseDisplay"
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

local function setDecorLayer(parent: Model, key: string, shown: boolean)
	local existing = parent:FindFirstChild(key)
	if shown and not existing then
		local layer = AssetRegistry.Clone("Decor", key)
		if layer then
			layer:PivotTo(parent:GetPivot())
			layer.Parent = parent
		end
	elseif existing and not shown then
		existing:Destroy()
	end
end

function World.ShowHoliday(player: Player, shown: boolean)
	local entry = mounted[player]
	if entry then
		setDecorLayer(entry.Shop, Decor.StorefrontHoliday, shown)
		setDecorLayer(street(), Decor.HollyLaneHoliday, shown)
	end
end

function World.ShowHolidayReward(player: Player, earned: boolean)
	local entry = mounted[player]
	if entry then
		setDecorLayer(entry.Shop, Decor.SleighReward, earned)
	end
end

local function warehouseLots(entry: Mounted): Instance?
	local lane = Workspace:FindFirstChild(CONFIG.StreetKey)
	local lots = if lane then lane:FindFirstChild("Lots") else nil
	return if lots then lots:FindFirstChild(`Plot{entry.Slot}`) else nil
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

-- A walk-up prompt only the people working in the shop can use: the owner and a co-op partner (ShopController
-- hides it on everyone else's screen). The connection dies with the prompt, so redrawn crates and a destroyed
-- shop leave nothing behind.
local function ownerPrompt(
	_player: Player,
	entry: Mounted,
	parent: Instance,
	action: string,
	object: string,
	onTrigger: (who: Player) -> ()
): ProximityPrompt
	local proximity = Instance.new("ProximityPrompt")
	proximity.ActionText = action
	proximity.ObjectText = object
	proximity.HoldDuration = 0
	proximity.MaxActivationDistance = CONFIG.PromptDistance
	proximity.RequiresLineOfSight = false
	proximity.Triggered:Connect(function(who)
		if mounted[entry.Owner] == entry and entry.Members[who] then
			onTrigger(who)
		end
	end)
	proximity.Parent = parent
	return proximity
end

local function raise(entry: Mounted, who: Player, action: string, payload: any?)
	local handler = entry.Handler
	if handler then
		handler(action, payload, who)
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

function World.ShowWarehouses(player: Player, owned: { [string]: boolean })
	local entry = mounted[player]
	local lots = if entry then warehouseLots(entry) else nil
	if not lots then
		return
	end
	for _, upgrade in Store.Year.Upgrades do
		if upgrade.Kind ~= "Warehouse" then
			continue
		end
		local lot = lots:FindFirstChild(upgrade.Key)
		if not lot or not lot:IsA("BasePart") then
			continue
		end
		local purchased = owned[upgrade.Key] == true
		local asset = if purchased then CONFIG.WarehouseKey else CONFIG.WarehouseForSaleKey
		local previous = lot:FindFirstChild(WAREHOUSE_DISPLAY)
		if previous and previous:GetAttribute("AssetKey") == asset then
			continue
		end
		local display = AssetRegistry.Clone("Street", asset)
		if display then
			display.Name = WAREHOUSE_DISPLAY
			display:SetAttribute("AssetKey", asset)
			display:PivotTo(lot.CFrame)
			if purchased then
				display:SetAttribute("OwnerUserId", player.UserId)
				local ownerSign = marker(display, "OwnerSign")
				if ownerSign then
					label(ownerSign, player.DisplayName)
				end
			end
			if previous then
				previous:Destroy()
			end
			display.Parent = lot
		end
	end
end

local function wrapSpotName(spot: number): string
	return if spot == 2 then "WrapSpot2" else "WrapSpot"
end

local function customerSpotName(spot: number): string
	return if spot == 2 then "CustomerSpot2" else "CustomerSpot"
end

local function nearCounter(player: Player, entry: Mounted): number?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local bestSpot: number? = nil
	local bestOccupied = false
	local bestDist = math.huge
	for spot = 1, 2 do
		local spotPart = marker(entry.Shop, wrapSpotName(spot))
		if spotPart then
			local dist = (root.Position - spotPart.Position).Magnitude
			if dist <= CONFIG.PromptDistance then
				local occupied = (entry.CounterModels[spot] :: Model?) ~= nil
				if (occupied and not bestOccupied) or (occupied == bestOccupied and dist < bestDist) then
					bestSpot = spot
					bestOccupied = occupied
					bestDist = dist
				end
			end
		end
	end
	return bestSpot
end

-- The roll the player has equipped, if it's one of theirs.
local function equippedRoll(player: Player): number?
	local character = player.Character
	local tool = if character then character:FindFirstChildOfClass("Tool") else nil
	local id = if tool then tool:GetAttribute(ROLL_ATTRIBUTE) else nil
	return if type(id) == "number" then id else nil
end

-- Characters ---------------------------------------------------------------------------------------------

local function attachCarry(member: Member)
	if member.CarryModel then
		member.CarryModel:Destroy()
		member.CarryModel = nil
	end
	local crate = member.Carry
	local character = member.Player.Character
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
	member.CarryModel = model
end

local function goldTrim(root: Instance)
	for _, piece in root:GetDescendants() do
		if piece:IsA("BasePart") and piece:GetAttribute("RollTrim") == true then
			piece.Material = Enum.Material.Metal
			piece.Color = Theme.Roles.Coin
		end
	end
end

local function makeTool(member: Member, entry: Mounted, id: number, roll: Roll): Tool?
	local key: string? = (CONFIG.RollKeys :: any)[roll.Kind]
	local model = if key then AssetRegistry.Clone("Props", key) else nil
	local handle = if model then loosen(model) else nil
	if not model or not handle then
		return nil
	end
	recolour(model, roll.Kind, roll.Material)
	if entry.GoldRolls then
		goldTrim(model)
	end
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
	-- Equip the roll and click (or tap) near the wrap counter to use it on the gift there.
	tool.Activated:Connect(function()
		local player = member.Player
		if mounted[entry.Owner] == entry and entry.Members[player] == member then
			local spot = nearCounter(player, entry)
			if spot then
				raise(entry, player, "Wrap", { RollId = id, Spot = spot })
			end
		end
	end)
	return tool
end

local function nameTool(tool: Tool, roll: Roll)
	local word = materialWord(roll.Material)
	tool.Name = if roll.Kind == "Paper" then `{word} paper` else `{word} ribbon`
	tool.ToolTip = `{roll.Uses} wraps left`
	tool:SetAttribute("Uses", roll.Uses)
end

local function giveTool(member: Member, entry: Mounted, id: number)
	local roll = member.Rolls[id]
	local backpack = member.Player:FindFirstChildOfClass("Backpack")
	if not roll or not backpack then
		return
	end
	local existing = member.Tools[id]
	if existing and existing.Parent then
		return
	end
	local tool = makeTool(member, entry, id, roll)
	if not tool then
		return
	end
	nameTool(tool, roll)
	tool.Parent = backpack
	member.Tools[id] = tool
end

local function placeCharacter(member: Member, entry: Mounted, character: Model)
	local player = member.Player
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local spawn = marker(entry.Shop, "PlayerSpawn")
	if not root or not root:IsA("BasePart") or not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local function stillHere(): boolean
		return mounted[entry.Owner] == entry and entry.Members[player] == member
	end
	-- CharacterAdded can fire just before the character is parented: give it a moment.
	local waited = 0
	while character.Parent == nil and waited < CONFIG.SpawnWaitSeconds do
		waited += task.wait()
	end
	if not stillHere() or character.Parent == nil then
		return
	end
	if spawn then
		-- Feet on the spawn marker, facing the shop's front door, so the first thing in view is the shop.
		local lift = humanoid.HipHeight + root.Size.Y / 2
		local at = (spawn.CFrame * CFrame.new(0, -spawn.Size.Y / 2 + lift, 0)).Position
		local door = marker(entry.Shop, "Entrance")
		local toward = if door
			then Vector3.new(door.Position.X, at.Y, door.Position.Z)
			else at + spawn.CFrame.LookVector
		character:PivotTo(
			if (toward - at).Magnitude > 1e-3 then CFrame.lookAt(at, toward) else CFrame.new(at)
		)
	end
	-- The backpack is new after a respawn: hand back the rolls and the crate.
	table.clear(member.Tools)
	for id in member.Rolls do
		giveTool(member, entry, id)
	end
	attachCarry(member)
	humanoid.Died:Connect(function()
		task.delay(CONFIG.RespawnSeconds, function()
			if stillHere() and player.Parent == Players then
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

-- Stock and put-back prompts show while anyone carries a crate; crate pickups while anyone's hands are free.
local function refreshPrompts(entry: Mounted)
	local anyCarrying, allCarrying = false, true
	for _, member in entry.Members do
		if member.Carry then
			anyCarrying = true
		else
			allCarrying = false
		end
	end
	setEnabled(entry.ShelfPrompts, anyCarrying)
	setEnabled(entry.CratePrompts, not allCarrying)
	setEnabled(entry.DockPrompts, not allCarrying)
	if entry.ReturnPrompt then
		entry.ReturnPrompt.Enabled = anyCarrying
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
				ownerPrompt(player, entry, front, "Stock shelf", `Shelf {slot}`, function(who)
					raise(entry, who, "StockShelf", slot)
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
				ownerPrompt(player, entry, child, "Grab", object, function(who)
					raise(entry, who, "GrabRoll", { Kind = kind, Material = material })
				end)
			end
		end
	end

	local computer = marker(shop, "Computer")
	if computer then
		ownerPrompt(player, entry, computer, "Order stock", "Computer", function(who)
			raise(entry, who, "Computer")
		end)
	end
	for spot = 1, 2 do
		local wrapSpot = marker(shop, wrapSpotName(spot))
		if wrapSpot then
			local station = spot
			local wrapPrompt = ownerPrompt(
				player,
				entry,
				wrapSpot,
				"Wrap",
				"Use the roll in your hand",
				function(who)
					raise(entry, who, "Wrap", { RollId = equippedRoll(who), Spot = station, Prompt = true })
				end
			)
			wrapPrompt.Enabled = false
			entry.WrapPrompts[station] = wrapPrompt
		end
	end
	local pile = marker(shop, "CratePile")
	if pile then
		entry.ReturnPrompt = ownerPrompt(player, entry, pile, "Put crate back", "Backroom", function(who)
			raise(entry, who, "ReturnCrate")
		end)
	end
	refreshPrompts(entry)
end

local function newMember(player: Player): Member
	return { Player = player, Carry = nil, CarryModel = nil, Rolls = {}, Tools = {}, Connections = {} }
end

-- Takes a member's tools and crate away and stops following their character.
local function dropMember(member: Member)
	for _, connection in member.Connections do
		connection:Disconnect()
	end
	for _, tool in member.Tools do
		tool:Destroy()
	end
	table.clear(member.Tools)
	if member.CarryModel then
		member.CarryModel:Destroy()
		member.CarryModel = nil
	end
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

	local owner = newMember(player)
	local entry: Mounted = {
		Shop = shop,
		Slot = slot,
		Owner = player,
		Handler = nil,
		Connections = {},
		Members = { [player] = owner },
		DoorPrompt = nil,
		LeavePrompt = nil,
		ShelfPrompts = {},
		CratePrompts = {},
		DockPrompts = {},
		ReturnPrompt = nil,
		Customers = {},
		CounterModels = {},
		CounterKeys = {},
		Reveals = {},
		WrapPrompts = {},
		RatingLabel = nil,
		GoldRolls = false,
	}
	mounted[player] = entry
	buildPrompts(player, entry)

	table.insert(
		owner.Connections,
		player.CharacterAdded:Connect(function(character)
			placeCharacter(owner, entry, character)
		end)
	)
	local character = player.Character
	if character then
		task.spawn(placeCharacter, owner, entry, character)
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
	local lots = warehouseLots(entry)
	if lots then
		for _, lot in lots:GetChildren() do
			local display = lot:FindFirstChild(WAREHOUSE_DISPLAY)
			if display then
				display:Destroy()
			end
		end
	end
	mounted[player] = nil
	slots[entry.Slot] = nil
	for _, connection in entry.Connections do
		connection:Disconnect()
	end
	for _, member in entry.Members do
		dropMember(member)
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
				ownerPrompt(player, entry, primary, "Carry", `{nameOf(line)} ×{crate.Units}`, function(who)
					raise(entry, who, "TakeCrate", line)
				end)
			)
			model.Parent = holder
		end
	end
	refreshPrompts(entry)
end

-- The crate in a member's hands (actor: who holds it; the owner if left out).
function World.ShowCarry(player: Player, crate: Crate?, actor: Player?)
	local entry = mounted[player]
	local member = if entry then entry.Members[actor or player] else nil
	if not entry or not member then
		return
	end
	member.Carry = if crate then { Line = crate.Line, Units = crate.Units } else nil
	attachCarry(member)
	refreshPrompts(entry)
end

function World.GiveRoll(player: Player, id: number, roll: Roll, actor: Player?)
	local entry = mounted[player]
	local member = if entry then entry.Members[actor or player] else nil
	if not entry or not member then
		return
	end
	member.Rolls[id] = { Kind = roll.Kind, Material = roll.Material, Uses = roll.Uses }
	giveTool(member, entry, id)
end

function World.UpdateRoll(player: Player, id: number, uses: number, actor: Player?)
	local entry = mounted[player]
	local member = if entry then entry.Members[actor or player] else nil
	local roll = if member then member.Rolls[id] else nil
	if not entry or not member or not roll then
		return
	end
	local tool = member.Tools[id]
	if uses < 1 then
		member.Rolls[id] = nil
		member.Tools[id] = nil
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
-- Works for a partner too, whose own shop is put away while they help.
function World.Notify(player: Player, text: string)
	if player.Parent ~= Players then
		return
	end
	local count = (tonumber(player:GetAttribute("ShopNoticeCount")) or 0) + 1
	player:SetAttribute("ShopNotice", text)
	player:SetAttribute("ShopNoticeCount", count)
end

-- Customers ----------------------------------------------------------------------------------------------

local CUSTOMERS_FOLDER = "Customers"
local typeNames: { [string]: string } = {}
for _, kind in Shop.Customers.Types do
	typeNames[kind.Key] = kind.Name
end
local COUNTER_MODEL = "OnCounter"
local BUBBLE_SIZE = UDim2.fromOffset(210, 84) -- the wish bubble (pixels)
local PAID_SIZE = UDim2.fromOffset(200, 40)
local RATING_SIZE = UDim2.fromOffset(150, 44)
local RATING_LIFT = 7 -- studs above the Outside marker's feet
local HAND_HEIGHT = 3 -- studs above a customer's feet where they hold a gift, and how far in front
local HAND_REACH = 1.3
local STARS = "★★★★★"
local NO_STARS = "☆☆☆☆☆"

-- Where a marker's volume meets the floor.
local function feet(part: BasePart): Vector3
	return (part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0)).Position
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function markerFeet(entry: Mounted, name: string): Vector3?
	local found = marker(entry.Shop, name)
	return if found then feet(found) else nil
end

local function streetPoint(entry: Mounted, side: number): Vector3?
	local outside = markerFeet(entry, "Outside")
	if not outside then
		return nil
	end
	return outside + entry.Shop:GetPivot().RightVector * side * CONFIG.SidewalkApproach
end

local function spotPoint(entry: Mounted, spot: number, stations: number?): Vector3?
	local count = math.max(1, stations or 1)
	if spot <= 1 then
		return markerFeet(entry, "CustomerSpot")
	end
	if spot == 2 and count >= 2 then
		return markerFeet(entry, "CustomerSpot2") or markerFeet(entry, "Queue1")
	end
	local queueIndex = math.clamp(spot - count, 1, 3)
	return markerFeet(entry, `Queue{queueIndex}`)
end

-- Walks inside the shop go along the centre aisle (the line through the door), so customers never cut through
-- the middle shelves or the counter.
local function route(entry: Mounted, from: Vector3, to: Vector3): { Vector3 }
	local pivot = entry.Shop:GetPivot()
	local door = markerFeet(entry, "Entrance")
	local aisle = if door then pivot:PointToObjectSpace(door).X else 0
	local a, b = pivot:PointToObjectSpace(from), pivot:PointToObjectSpace(to)
	local points = { from }
	if math.abs(a.X - aisle) > 0.5 then
		table.insert(points, pivot:PointToWorldSpace(Vector3.new(aisle, a.Y, a.Z)))
	end
	if math.abs(b.X - aisle) > 0.5 then
		table.insert(points, pivot:PointToWorldSpace(Vector3.new(aisle, b.Y, b.Z)))
	end
	table.insert(points, to)
	return points
end

-- Stands a customer at `position` facing `direction`. `stride` (seconds into a walk) adds a step's bob and sway
-- so they walk rather than glide; the bob is drawn only, never stored in Position.
local function place(walker: Walker, position: Vector3, direction: Vector3, stride: number?)
	walker.Position = position
	local look = flat(direction)
	local base = if look.Magnitude < 1e-3
		then CFrame.new(position) * walker.Model:GetPivot().Rotation
		else CFrame.lookAt(position, position + look.Unit)
	if stride then
		local bob, sway = WalkPath.Stride(stride, CONFIG.WalkStepsPerSecond, CONFIG.WalkBob, CONFIG.WalkSway)
		base = base * CFrame.new(0, bob, 0) * CFrame.Angles(0, 0, sway)
	end
	walker.Model:PivotTo(base)
end

-- With Config/Shop.World.ClientWalking, each walk is published on the customer's model for WalkerController
-- to animate on every client (WalkP1..WalkP<WalkCount>, WalkStart in server time, WalkSeconds; WalkSeq last,
-- as the signal). The server then moves the model only once, to the walk's end, so nothing streams per frame.
-- WalkSeconds 0 cancels a walk in progress.
local function publishWalk(walker: Walker, points: { Vector3 }?, seconds: number)
	local model = walker.Model
	if points then
		model:SetAttribute("WalkCount", #points)
		for index, point in points do
			model:SetAttribute(`WalkP{index}`, point)
		end
	end
	model:SetAttribute("WalkStart", Workspace:GetServerTimeNow())
	model:SetAttribute("WalkSeconds", seconds)
	local seq = model:GetAttribute("WalkSeq")
	model:SetAttribute("WalkSeq", (if type(seq) == "number" then seq else 0) + 1)
end

local function walk(walker: Walker, points: { Vector3 }, seconds: number, facing: Vector3?)
	walker.Facing = facing
	local length = 0
	for index = 2, #points do
		length += (points[index] - points[index - 1]).Magnitude
	end
	if seconds <= 0 or length < 0.1 then
		walker.Points = nil
		if CONFIG.ClientWalking then
			publishWalk(walker, nil, 0)
		end
		place(walker, points[#points], facing or Vector3.zero)
		return
	end
	walker.Points = points
	walker.Started = os.clock()
	walker.Duration = seconds
	if CONFIG.ClientWalking then
		publishWalk(walker, points, seconds)
	end
end

-- Moves every walking customer along their path at an even pace, facing where they're going.
local function advance(walker: Walker, clock: number)
	local points = walker.Points
	if not points then
		return
	end
	local share = math.clamp((clock - walker.Started) / walker.Duration, 0, 1)
	if not CONFIG.ClientWalking then
		local at, direction = WalkPath.Sample(points, share)
		place(walker, at, direction, clock - walker.Started)
	end
	if share >= 1 then
		walker.Points = nil
		place(walker, points[#points], walker.Facing or (points[#points] - points[#points - 1]))
	end
end

local heartbeat: RBXScriptConnection? = nil
local function ensureHeartbeat()
	if heartbeat then
		return
	end
	local interval = 1 / CONFIG.WalkerUpdateHz
	local lastUpdate = 0
	heartbeat = RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock - lastUpdate < interval then
			return
		end
		lastUpdate = clock
		for _, entry in mounted do
			for _, walker in entry.Customers do
				advance(walker, clock)
			end
		end
	end)
end

local function chip(parent: Instance, order: number): TextLabel
	local text = Instance.new("TextLabel")
	text.LayoutOrder = order
	text.Size = UDim2.fromScale(0.5, 1)
	text.BackgroundColor3 = Theme.Roles.Card
	text.TextColor3 = Theme.Roles.Text
	text.FontFace = Theme.Fonts.Bold
	text.TextScaled = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Shape.CornerRadius)
	corner.Parent = text
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = Theme.Roles.Outline
	outline.Thickness = Theme.Shape.OutlineThickness
	outline.Parent = text
	text.Parent = parent
	return text
end

local function makeBubble(model: Model): (BillboardGui, TextLabel, TextLabel, Frame, Frame)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Wish"
	gui.Size = BUBBLE_SIZE
	gui.MaxDistance = CONFIG.PromptDistance * LABEL_RANGE * 2
	gui.LightInfluence = 0
	gui.Enabled = false
	local primary = model.PrimaryPart
	local lift = if primary then CONFIG.BubbleLift - (primary.Position.Y - model:GetPivot().Position.Y) else 0
	gui.StudsOffsetWorldSpace = Vector3.new(0, lift, 0)

	-- Who they are (a Config/Shop.Customers.Types name) over what they want.
	local who = Instance.new("TextLabel")
	who.Name = "Who"
	who.Size = UDim2.fromScale(1, 0.24)
	who.BackgroundTransparency = 1
	who.FontFace = Theme.Fonts.Bold
	who.TextScaled = true
	who.TextColor3 = Theme.Roles.ConfirmText
	who.TextStrokeColor3 = Theme.Roles.Outline
	who.TextStrokeTransparency = 0.3
	who.Text = ""
	who.Parent = gui

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromScale(0, 0.26)
	row.Size = UDim2.fromScale(1, 0.56)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = row
	row.Parent = gui
	local paper = chip(row, 1)
	local ribbon = chip(row, 2)

	local bar = Instance.new("Frame")
	bar.Name = "Patience"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.fromScale(0.5, 1)
	bar.Size = UDim2.fromScale(0.8, 0.12)
	bar.BackgroundColor3 = Theme.Roles.Outline
	bar.Visible = false
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Theme.Roles.Confirm
	fill.BorderSizePixel = 0
	fill.Parent = bar
	bar.Parent = gui
	if primary then
		gui.Adornee = primary
		gui.Parent = primary
	else
		gui.Parent = model
	end
	return gui, paper, ribbon, bar, fill
end

local function paintChip(target: TextLabel, key: string, kind: string, done: boolean)
	local material = Materials.ByKey[key]
	if not material then
		return
	end
	target.BackgroundColor3 = Color3.fromHex(material.Color)
	target.TextColor3 = Color3.fromHex(material.TextColor)
	local word = if kind == "Paper" then `{material.Word} paper` else `{material.Word} ribbon`
	target.Text = if done then `✓ {word}` else `{material.Symbol} {word}`
end

-- Scales a model to fit a box and stands it on `at` (feet), facing `look`.
local function fit(model: Model, box: Vector3, at: Vector3, look: Vector3)
	local extents = model:GetExtentsSize()
	local scale = math.min(box.X / extents.X, box.Y / extents.Y, box.Z / extents.Z)
	model:ScaleTo(model:GetScale() * scale)
	local direction = flat(look)
	model:PivotTo(
		if direction.Magnitude > 1e-3 then CFrame.lookAt(at, at + direction.Unit) else CFrame.new(at)
	)
end

-- The gift, or the parcel once the paper is on (ribbon parts show the paper until the ribbon goes on).
local function giftModel(line: string, wrapped: boolean, paper: string?, ribbon: string?): Model?
	local recipe = Recipes.ByKey[line]
	if not recipe then
		return nil
	end
	if not wrapped then
		return AssetRegistry.Clone("Gifts", recipe.Gift)
	end
	local parcel = AssetRegistry.Clone("Parcels", recipe.Parcel)
	if parcel and paper then
		recolour(parcel, "Paper", paper)
		recolour(parcel, "Ribbon", ribbon or paper) -- until the ribbon's on, its parts show the paper
	end
	return parcel
end

local function setCarry(walker: Walker, view: CustomerView)
	local key = if view.Carry then `{view.Carry}:{view.Wants}` else nil
	if key == walker.Carry then
		return
	end
	walker.Carry = key
	if walker.CarryModel then
		walker.CarryModel:Destroy()
		walker.CarryModel = nil
	end
	if not view.Carry then
		return
	end
	local wrapped = view.Carry == "Parcel"
	local model = giftModel(view.Wants, wrapped, if wrapped then view.Paper else nil, view.Ribbon)
	if not model then
		return
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	local pivot = walker.Model:GetPivot()
	local at = (pivot * CFrame.new(0, HAND_HEIGHT, -HAND_REACH)).Position
	local size = CONFIG.HeldGiftSize
	fit(model, Vector3.new(size, size, size), at, pivot.LookVector)
	model.Name = "Holding"
	model.Parent = walker.Model
	walker.CarryModel = model
end

local function newWalker(entry: Mounted, view: CustomerView): Walker?
	local model = AssetRegistry.Clone("Characters", CONFIG.CustomerKey)
	if not model then
		return nil
	end
	local side = if view.Id % 2 == 0 then 1 else -1
	local start = if view.Stage == "Arriving" then streetPoint(entry, side) else markerFeet(entry, "Entrance")
	model.Name = `Customer{view.Id}`
	local bubble, paper, ribbon, bar, fill = makeBubble(model)
	model.Parent = folderIn(entry.Shop, CUSTOMERS_FOLDER)
	local walker: Walker = {
		Model = model,
		Position = start or entry.Shop:GetPivot().Position,
		Points = nil,
		Started = 0,
		Duration = 0,
		Facing = nil,
		Key = nil,
		Side = side,
		Carry = nil,
		CarryModel = nil,
		Bubble = bubble,
		PaperChip = paper,
		RibbonChip = ribbon,
		Patience = bar,
		PatienceFill = fill,
	}
	place(walker, walker.Position, -entry.Shop:GetPivot().LookVector)
	return walker
end

local function shelfPoints(entry: Mounted, slot: number): (Vector3?, Vector3?)
	local shelf = shelfModel(entry.Shop, slot)
	local front = if shelf then shelfPart(shelf, "Front") else nil
	local display = if shelf then shelfPart(shelf, "Display") else nil
	return if front then feet(front) else nil,
		if front and display then display.Position - front.Position else nil
end

-- Where this stage sends the customer, and which way they face when they get there.
local function destination(entry: Mounted, walker: Walker, view: CustomerView): ({ Vector3 }?, Vector3?)
	local here = walker.Position
	local stage = view.Stage
	if stage == "Arriving" then
		local outside, door = markerFeet(entry, "Outside"), markerFeet(entry, "Entrance")
		if not outside or not door then
			return nil, nil
		end
		return { here, outside, door }, nil
	elseif stage == "ToShelf" or stage == "Browsing" then
		local front, face = shelfPoints(entry, view.Slot)
		return if front then route(entry, here, front) else nil, face
	elseif (stage == "ToQueue" or stage == "Waiting") and view.Spot then
		local count = view.Stations or 1
		local spot = spotPoint(entry, view.Spot, count)
		local targetWrap = if view.Spot <= count then wrapSpotName(view.Spot) else "WrapSpot"
		local counter = marker(entry.Shop, targetWrap) or marker(entry.Shop, "WrapSpot")
		local face = if spot and counter then counter.Position - spot else nil
		return if spot then route(entry, here, spot) else nil, face
	elseif stage == "Leaving" then
		local door, outside = markerFeet(entry, "Entrance"), markerFeet(entry, "Outside")
		local away = streetPoint(entry, walker.Side)
		if not door or not outside or not away then
			return nil, nil
		end
		local points = route(entry, here, door)
		table.insert(points, outside)
		table.insert(points, away)
		return points, nil
	end
	return nil, nil
end

function World.ShowCustomer(player: Player, view: CustomerView)
	local entry = mounted[player]
	if not entry then
		return
	end
	ensureHeartbeat()
	local walker = entry.Customers[view.Id]
	if not walker then
		local created = newWalker(entry, view)
		if not created then
			return
		end
		entry.Customers[view.Id] = created
		walker = created
	end
	local key = `{view.Stage}:{view.Spot or 0}:{view.Stations or 1}`
	if key ~= walker.Key then
		walker.Key = key
		local inProgress = walker.Points
		if CONFIG.ClientWalking and inProgress then
			-- The server hasn't been moving them: start the next walk from where the clients show them now.
			local share = math.clamp((os.clock() - walker.Started) / walker.Duration, 0, 1)
			walker.Position = WalkPath.Sample(inProgress, share)
		end
		local points, face = destination(entry, walker, view)
		if points then
			walk(walker, points, view.Seconds, face)
		end
	end
	setCarry(walker, view)
	if view.Golden and not walker.Model:FindFirstChild("GoldenGlow") then
		local glow = Instance.new("Highlight")
		glow.Name = "GoldenGlow"
		glow.FillColor = Theme.Roles.Coin
		glow.OutlineColor = Theme.Roles.Coin
		glow.FillTransparency = CONFIG.GoldenGlowFill
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = walker.Model
	end
	walker.Bubble.Enabled = view.Bubble
	local who = walker.Bubble:FindFirstChild("Who")
	if who and who:IsA("TextLabel") then
		local name = typeNames[view.Type or ""] or ""
		who.Text = if view.Holiday then nameOf(view.Wants) elseif view.Golden then `★ {name} ★` else name
	end
	paintChip(walker.PaperChip, view.Paper, "Paper", view.PaperOn)
	paintChip(walker.RibbonChip, view.Ribbon, "Ribbon", view.RibbonOn)
	walker.Patience.Visible = view.Bubble and (view.Stage == "ToQueue" or view.Stage == "Waiting")
end

function World.RemoveCustomer(player: Player, id: number)
	local entry = mounted[player]
	local walker = if entry then entry.Customers[id] else nil
	if entry and walker then
		entry.Customers[id] = nil
		walker.Model:Destroy()
	end
end

function World.SetPatience(player: Player, id: number, share: number)
	local entry = mounted[player]
	local walker = if entry then entry.Customers[id] else nil
	if not walker then
		return
	end
	walker.PatienceFill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
	walker.PatienceFill.BackgroundColor3 = if share < CONFIG.LowPatience
		then Theme.Roles.Wrong
		else Theme.Roles.Confirm
end

-- The big-gift reveal (docs/TASKS.md W5, placeholder until the art style): when a gift that takes more than one
-- wrap of paper (Config/Shop.Customers.PaperUses, the Oversized Teddy) gets its paper, the unwrapped gift stays
-- on the counter while a sheet of that paper rises over it, holds, then the parcel pops in. Presentation only:
-- the parcel is already the station's counter model, so any redraw mid-reveal simply replaces it.
local REVEAL_SHEET_SECONDS = 0.6
local REVEAL_HOLD_SECONDS = 0.35
local REVEAL_POP_SECONDS = 0.2
local REVEAL_POP_SCALE = 1.15
local REPLAY_SHOW_SECONDS = 2.5

local function bigGift(line: string): boolean
	return ((Shop.Customers.PaperUses :: { [string]: number })[line] or 1) > 1
end

local function clearReveal(entry: Mounted, station: number)
	local props = entry.Reveals[station]
	if props then
		for _, instance in props do
			instance:Destroy()
		end
		entry.Reveals[station] = nil
	end
end

-- Plays the reveal at a station's WrapSpot; `parcel` is parented when the sheet is done, if `stillShown` says
-- it's still wanted then.
local function playReveal(
	entry: Mounted,
	station: number,
	line: string,
	paper: string,
	parcel: Model,
	spot: BasePart,
	look: Vector3,
	stillShown: () -> boolean,
	onShown: (() -> ())?
)
	clearReveal(entry, station)
	local gift = giftModel(line, false)
	if not gift then
		parcel.Parent = entry.Shop
		return
	end
	fit(gift, spot.Size * CONFIG.CounterFill, feet(spot), look)
	gift.Name = `Reveal{station}`
	for _, part in gift:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
		end
	end
	gift.Parent = entry.Shop
	local box, size = gift:GetBoundingBox()
	local full = size + Vector3.new(0.2, 0.2, 0.2)
	local sheet = Instance.new("Part")
	sheet.Name = `RevealSheet{station}`
	sheet:SetAttribute("Placeholder", true)
	sheet.Anchored = true
	sheet.CanCollide = false
	sheet.CanQuery = false
	sheet.CanTouch = false
	sheet.Material = Enum.Material.SmoothPlastic
	local material = Materials.ByKey[paper]
	if material then
		sheet.Color = Color3.fromHex(material.Color)
	end
	sheet.Size = Vector3.new(full.X, 0.05, full.Z)
	sheet.CFrame = box * CFrame.new(0, -size.Y / 2, 0)
	sheet.Transparency = 0.5
	sheet.Parent = entry.Shop
	local props: { Instance } = { gift, sheet }
	entry.Reveals[station] = props
	TweenService:Create(
		sheet,
		TweenInfo.new(REVEAL_SHEET_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = full, CFrame = box, Transparency = 0 }
	):Play()
	task.delay(REVEAL_SHEET_SECONDS + REVEAL_HOLD_SECONDS, function()
		if entry.Reveals[station] ~= props then
			return -- a redraw already cleared this reveal (and replaced the parcel)
		end
		clearReveal(entry, station)
		if not stillShown() then
			return
		end
		parcel.Parent = entry.Shop
		if onShown then
			onShown()
		end
		local scale = parcel:GetScale()
		parcel:ScaleTo(scale * REVEAL_POP_SCALE)
		task.delay(REVEAL_POP_SECONDS, function()
			if parcel.Parent then
				parcel:ScaleTo(scale)
			end
		end)
	end)
end

function World.ShowCounter(player: Player, view: CounterView?, spotIndex: number?)
	local entry = mounted[player]
	if not entry then
		return
	end
	local station = spotIndex or 1
	clearReveal(entry, station)
	local existing = entry.CounterModels[station]
	if existing then
		existing:Destroy()
		entry.CounterModels[station] = nil
	end
	local previousKey = entry.CounterKeys[station]
	entry.CounterKeys[station] = if view then `{view.Line}:{view.PaperOn}` else nil
	local prompt = entry.WrapPrompts[station]
	if prompt then
		prompt.Enabled = view ~= nil
		prompt.ObjectText = if view
			then `{if view.PaperOn then "Ribbon" else "Paper"} for {nameOf(view.Line)}`
			else ""
	end
	local spot = marker(entry.Shop, wrapSpotName(station))
	local customerSpot = markerFeet(entry, customerSpotName(station))
	if not view or not spot then
		return
	end
	local model = giftModel(
		view.Line,
		view.PaperOn,
		if view.PaperOn then view.Paper else nil,
		if view.RibbonOn then view.Ribbon else nil
	)
	if not model then
		return
	end
	local fill = CONFIG.CounterFill
	local look = if customerSpot then customerSpot - spot.Position else -spot.CFrame.LookVector
	fit(model, spot.Size * fill, feet(spot), look)
	model.Name = if station == 1 then COUNTER_MODEL else `{COUNTER_MODEL}{station}`
	entry.CounterModels[station] = model
	local justPapered = view.PaperOn and not view.RibbonOn and previousKey == `{view.Line}:false`
	if justPapered and bigGift(view.Line) then
		local parcel = model
		playReveal(entry, station, view.Line, view.Paper, parcel, spot, look, function()
			return mounted[player] == entry and entry.CounterModels[station] == parcel
		end)
	else
		model.Parent = entry.Shop
	end
end

-- Studio only (the Debug "ReplayReveal" command, for recording docs/CLIPS.md clip 9): plays the big-gift reveal
-- on an empty first wrap station with the first big gift and paper in config, then clears it. The replayed
-- parcel counts as reveal props, so a real customer reaching the counter clears it at once. Returns whether it
-- started.
function World.ReplayReveal(player: Player): boolean
	local entry = mounted[player]
	local spot = if entry then marker(entry.Shop, wrapSpotName(1)) else nil
	if not entry or not spot then
		return false
	end
	if entry.CounterModels[1] then
		World.Notify(player, "Serve the customer at the counter first, then replay")
		return false
	end
	local line: string? = nil
	for key, uses in Shop.Customers.PaperUses :: { [string]: number } do
		if uses > 1 and Recipes.ByKey[key] then
			line = key
			break
		end
	end
	local paper, ribbon = "Cranberry", "GoldStar"
	local parcel = if line then giftModel(line, true, paper, ribbon) else nil
	if not line or not parcel then
		return false
	end
	local customerSpot = markerFeet(entry, customerSpotName(1))
	local look = if customerSpot then customerSpot - spot.Position else -spot.CFrame.LookVector
	fit(parcel, spot.Size * CONFIG.CounterFill, feet(spot), look)
	parcel.Name = "RevealReplay"
	local shown: { Instance } = { parcel }
	playReveal(entry, 1, line, paper, parcel, spot, look, function()
		return mounted[player] == entry and not entry.CounterModels[1]
	end, function()
		entry.Reveals[1] = shown
	end)
	task.delay(REVEAL_SHEET_SECONDS + REVEAL_HOLD_SECONDS + REPLAY_SHOW_SECONDS, function()
		if entry.Reveals[1] == shown then
			entry.Reveals[1] = nil
		end
		parcel:Destroy()
	end)
	return true
end

function World.Wrong(player: Player, id: number)
	local entry = mounted[player]
	local walker = if entry then entry.Customers[id] else nil
	if not walker then
		return
	end
	local bubble = walker.Bubble
	local before = bubble.StudsOffsetWorldSpace
	bubble.StudsOffsetWorldSpace = before + Vector3.new(0, 0.4, 0)
	walker.PaperChip.Rotation = -6
	walker.RibbonChip.Rotation = 6
	task.delay(CONFIG.WrongFlashSeconds, function()
		if bubble.Parent then
			bubble.StudsOffsetWorldSpace = before
			walker.PaperChip.Rotation = 0
			walker.RibbonChip.Rotation = 0
		end
	end)
end

function World.Paid(player: Player, id: number, amount: number, stars: number)
	local entry = mounted[player]
	local walker = if entry then entry.Customers[id] else nil
	local primary = if walker then walker.Model.PrimaryPart else nil
	if not walker or not primary then
		return
	end
	walker.Bubble.Enabled = false
	local gui = Instance.new("BillboardGui")
	gui.Name = "Paid"
	gui.Size = PAID_SIZE
	gui.StudsOffsetWorldSpace = walker.Bubble.StudsOffsetWorldSpace
	gui.LightInfluence = 0
	gui.Adornee = primary
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.FontFace = Theme.Fonts.Bold
	text.TextScaled = true
	text.TextColor3 = Theme.Roles.Coin
	text.TextStrokeColor3 = Theme.Roles.Outline
	text.TextStrokeTransparency = 0.2
	local whole = math.clamp(math.floor(stars), 0, 5)
	text.Text = `+{amount}  {string.sub(STARS, 1, whole * 3)}{string.sub(NO_STARS, 1, (5 - whole) * 3)}`
	text.Parent = gui
	gui.Parent = primary
	task.delay(CONFIG.PaidSeconds, function()
		gui:Destroy()
	end)
	-- The big-gift finish (W5 placeholder "giant bow snap"): the parcel in their hands pops and sparkles.
	local carried = walker.CarryModel
	local line = if walker.Carry then string.match(walker.Carry, "^Parcel:(.+)$") else nil
	if carried and line and bigGift(line) then
		local scale = carried:GetScale()
		carried:ScaleTo(scale * REVEAL_POP_SCALE)
		task.delay(REVEAL_POP_SECONDS, function()
			if carried.Parent then
				carried:ScaleTo(scale)
			end
		end)
		local anchor = carried.PrimaryPart or carried:FindFirstChildWhichIsA("BasePart", true)
		if anchor then
			local sparkle = Instance.new("ParticleEmitter")
			sparkle.Name = "BowSnap"
			sparkle:SetAttribute("Placeholder", true)
			sparkle.Enabled = false
			sparkle.Color = ColorSequence.new(Theme.Roles.Coin)
			sparkle.LightEmission = 1
			sparkle.Lifetime = NumberRange.new(0.4, 0.7)
			sparkle.Speed = NumberRange.new(6, 10)
			sparkle.SpreadAngle = Vector2.new(180, 180)
			sparkle.Size = NumberSequence.new(0.25, 0)
			sparkle.Parent = anchor
			sparkle:Emit(24)
			task.delay(1, function()
				sparkle:Destroy()
			end)
		end
	end
end

function World.ShowRating(player: Player, average: number)
	local entry = mounted[player]
	if not entry or player.Parent ~= Players then
		return
	end
	player:SetAttribute("ShopRating", average)
	local shown = entry.RatingLabel
	if not shown then
		local outside = marker(entry.Shop, "Outside")
		if not outside then
			return
		end
		local gui = Instance.new("BillboardGui")
		gui.Name = "Rating"
		gui.Size = RATING_SIZE
		gui.StudsOffsetWorldSpace = Vector3.new(0, RATING_LIFT - outside.Size.Y / 2, 0)
		gui.LightInfluence = 0
		gui.MaxDistance = CONFIG.SidewalkApproach * 3
		gui.Adornee = outside
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundColor3 = Theme.Roles.Panel
		text.TextColor3 = Theme.Roles.Text
		text.FontFace = Theme.Fonts.Bold
		text.TextScaled = true
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, Theme.Shape.CornerRadius)
		corner.Parent = text
		text.Parent = gui
		gui.Parent = outside
		entry.RatingLabel = text
		shown = text
	end
	if shown then
		shown.Text = string.format("★ %.1f", average)
	end
end

-- Delivered crates in a row inside the LoadingDock marker, each with a Carry prompt.
function World.ShowDock(player: Player, crates: { Crate })
	local entry = mounted[player]
	local dock = if entry then marker(entry.Shop, "LoadingDock") else nil
	if not entry or not dock then
		return
	end
	local old = entry.Shop:FindFirstChild(DOCK_CRATES)
	if old then
		old:Destroy()
	end
	table.clear(entry.DockPrompts)
	local holder = Instance.new("Folder")
	holder.Name = DOCK_CRATES
	holder.Parent = entry.Shop
	local spacing = CONFIG.CrateSpacing
	local start = -(#crates - 1) * spacing / 2
	for index, crate in crates do
		local model = AssetRegistry.Clone("Props", CONFIG.CrateKey)
		local primary = if model then model.PrimaryPart else nil
		if model and primary then
			model.Name = `Dock{index}`
			model:PivotTo(dock.CFrame * CFrame.new(start + (index - 1) * spacing, -dock.Size.Y / 2, 0))
			label(primary, `{nameOf(crate.Line)} ×{crate.Units}`)
			table.insert(
				entry.DockPrompts,
				ownerPrompt(player, entry, primary, "Carry", `Delivery: {nameOf(crate.Line)}`, function(who)
					raise(entry, who, "TakeDock", index)
				end)
			)
			model.Parent = holder
		end
	end
	refreshPrompts(entry)
end

-- Co-op ------------------------------------------------------------------------------------------------

-- A prompt for exactly one player (ShopController shows it only to them) or for everyone outside the shop.
local function doorPrompt(
	entry: Mounted,
	action: string,
	object: string,
	attribute: string,
	value: any
): ProximityPrompt?
	local door = marker(entry.Shop, "Entrance")
	if not door then
		return nil
	end
	local proximity = Instance.new("ProximityPrompt")
	proximity.ActionText = action
	proximity.ObjectText = object
	proximity.HoldDuration = 0
	proximity.MaxActivationDistance = CONFIG.PromptDistance
	proximity.RequiresLineOfSight = false
	proximity:SetAttribute(attribute, value)
	proximity.Parent = door
	return proximity
end

local function canJoin(who: Player, owner: Player): boolean
	if not Shop.Coop.FriendsOnly or RunService:IsStudio() then
		return true
	end
	-- IsFriendsWithAsync replaces the deprecated IsFriendsWith; the old name is the fallback if the new one
	-- isn't available, so friends can always join a live game.
	local ok, friends = pcall(function()
		return (who :: any):IsFriendsWithAsync(owner.UserId)
	end)
	if not ok then
		ok, friends = pcall(function()
			return (who :: any):IsFriendsWith(owner.UserId)
		end)
	end
	return ok and friends == true
end

-- Opens or closes the front door's "Help out" prompt (everyone outside the shop sees it).
function World.SetPartnerDoor(player: Player, open: boolean)
	local entry = mounted[player]
	if not entry then
		return
	end
	if open and not entry.DoorPrompt then
		local prompt = doorPrompt(entry, "Help out", `{player.DisplayName}'s shop`, "Public", true)
		if prompt then
			prompt.Triggered:Connect(function(who)
				if mounted[player] ~= entry or entry.Members[who] then
					return
				end
				task.spawn(function()
					if canJoin(who, player) then
						raise(entry, who, "JoinAsPartner")
					else
						World.Notify(who, `Only {player.DisplayName}'s friends can help in this shop`)
					end
				end)
			end)
			entry.DoorPrompt = prompt
		end
	end
	if entry.DoorPrompt then
		entry.DoorPrompt.Enabled = open
	end
end

-- A partner starts working in this shop: their own crate and tools, prompts that answer to them, and a way back.
function World.AddPartner(player: Player, partner: Player)
	local entry = mounted[player]
	if not entry or entry.Members[partner] then
		return
	end
	local member = newMember(partner)
	entry.Members[partner] = member
	table.insert(
		member.Connections,
		partner.CharacterAdded:Connect(function(character)
			placeCharacter(member, entry, character)
		end)
	)
	entry.Shop:SetAttribute("PartnerUserId", partner.UserId)
	local back = doorPrompt(entry, "Back to my shop", "Stop helping", "ForUserId", partner.UserId)
	if back then
		back.Triggered:Connect(function(who)
			if who == partner and mounted[player] == entry then
				raise(entry, partner, "LeavePartner")
			end
		end)
		entry.LeavePrompt = back
	end
	refreshPrompts(entry)
end

function World.RemovePartner(player: Player, partner: Player)
	local entry = mounted[player]
	local member = if entry then entry.Members[partner] else nil
	if not entry or not member or partner == player then
		return
	end
	dropMember(member)
	entry.Members[partner] = nil
	entry.Shop:SetAttribute("PartnerUserId", nil)
	if entry.LeavePrompt then
		entry.LeavePrompt:Destroy()
		entry.LeavePrompt = nil
	end
	refreshPrompts(entry)
end

-- Staff ---------------------------------------------------------------------------------------------------

local STAFF_FOLDER = "Staff"
local STAFF_SPOTS: { [string]: string } = { Stocker = "StockerSpot", Wrapper = "WrapperSpot" }

-- Hired staff stand at their spots (StockerSpot, WrapperSpot) with a name tag, facing the shop floor.
function World.ShowStaff(player: Player, hired: { [string]: boolean })
	local entry = mounted[player]
	if not entry then
		return
	end
	local folder = folderIn(entry.Shop, STAFF_FOLDER)
	for role, spotName in STAFF_SPOTS do
		local existing = folder:FindFirstChild(role)
		if not hired[role] then
			if existing then
				existing:Destroy()
			end
		elseif not existing then
			local spot = marker(entry.Shop, spotName)
			local model = if spot then AssetRegistry.Clone("Characters", CONFIG.CustomerKey) else nil
			if spot and model then
				local at = feet(spot)
				local door = markerFeet(entry, "Entrance")
				local look = if door then flat(door - at) else Vector3.zero
				model.Name = role
				model:PivotTo(
					if look.Magnitude > 1e-3 then CFrame.lookAt(at, at + look.Unit) else CFrame.new(at)
				)
				local primary = model.PrimaryPart
				if primary then
					label(primary, (Shop.Staff :: any)[role].Name)
				end
				model.Parent = folder
			end
		end
	end
end

local UPGRADES_FOLDER = "Upgrades"

-- Physical shop upgrades (for example the cutting mat for the second wrap station on the counter).
function World.ShowUpgrades(player: Player, upgrades: { [string]: boolean })
	local entry = mounted[player]
	if not entry then
		return
	end
	for _, key in Shop.Upgrades.Order do
		local upgrade = (Shop.Upgrades :: any)[key]
		if upgrade.Asset then
			setDecorLayer(entry.Shop, upgrade.Asset, upgrades[key] == true)
		end
	end
	local hadGoldRolls = entry.GoldRolls
	entry.GoldRolls = upgrades.GoldRolls == true
	if entry.GoldRolls and not hadGoldRolls then
		for _, member in entry.Members do
			for _, tool in member.Tools do
				goldTrim(tool)
			end
		end
	end
	local folder = folderIn(entry.Shop, UPGRADES_FOLDER)
	local existing = folder:FindFirstChild("SecondWrapStation")
	if not upgrades.SecondWrapStation then
		if existing then
			existing:Destroy()
		end
		return
	end
	if existing then
		return
	end
	local spot = marker(entry.Shop, "WrapSpot2")
	if not spot then
		return
	end
	local model = Instance.new("Model")
	model.Name = "SecondWrapStation"
	model:SetAttribute("Placeholder", true)
	local mat = Instance.new("Part")
	mat.Name = "CuttingMat"
	mat.Anchored = true
	mat.CanCollide = false
	mat.CanQuery = false
	mat.CanTouch = false
	mat.Material = Enum.Material.SmoothPlastic
	mat.Color = Theme.Roles.Confirm
	mat.Size = Vector3.new(math.max(2.6, spot.Size.X * 1.15), 0.08, math.max(1.8, spot.Size.Z * 0.9))
	local base = feet(spot)
	mat.CFrame = CFrame.new(base + Vector3.new(0, mat.Size.Y / 2, 0)) * spot.CFrame.Rotation
	mat.Parent = model
	model.PrimaryPart = mat
	model.Parent = folder
end

-- Player attributes the HUD reads.
function World.SetStatus(player: Player, status: { [string]: any })
	if player.Parent ~= Players then
		return
	end
	for key, value in status do
		player:SetAttribute(key, value)
	end
end

-- ShopController opens the computer screen when ShopComputer changes.
function World.OpenComputer(player: Player)
	if player.Parent == Players then
		player:SetAttribute("ShopComputer", (tonumber(player:GetAttribute("ShopComputer")) or 0) + 1)
	end
end

-- ShopController shows it as a banner at the top of the screen.
function World.Hint(player: Player, text: string?)
	if mounted[player] and player.Parent == Players then
		player:SetAttribute("ShopHint", text)
	end
end

return table.freeze(World)
