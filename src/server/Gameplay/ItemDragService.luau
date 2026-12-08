--!strict
-- Physical loot handling for every run: grab, carry, drop, weld to the train, and burn in the furnace.
--
-- Grab: the server validates range and ownership, unwelds the item, gives the player network ownership and adds
-- an AlignPosition/AlignOrientation pair. The client (DragClient) moves the constraint target locally; because
-- the player simulates the item, the motion replicates smoothly. Drop/Weld/Fuel hand ownership back to the
-- server. Items held too far away are dropped automatically.

local okPhysics, physicsSvc = pcall(function()
	return game:GetService("PhysicsService")
end)
local PhysicsService = if okPhysics then physicsSvc else nil
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BuildUtil = require(script.Parent.BuildUtil)
local CombatService = require(script.Parent.CombatService)
local ContractFallback = require(script.Parent._ContractFallback)
local CrewService = require(script.Parent.CrewService)
local ExpressConfig = require(script.Parent.ExpressConfig)
local ItemFactory = require(script.Parent.ItemFactory)
local PresentService = require(script.Parent.PresentService)
local RunUtil = require(script.Parent.RunUtil)
local SackPile = require(script.Parent.SackPile)
local StarterGuide = require(script.Parent.StarterGuide)

local DragConfig = ExpressConfig.Drag

local ItemDragService = {}

type Hold = {
	run: RunUtil.Run,
	item: BasePart,
	attachment: Attachment,
	align: AlignPosition,
	orient: AlignOrientation,
}

local holds: { [Player]: Hold } = {}
type SackEntry = { itemId: string, coverHealth: number? }
local sacks: { [Player]: { SackEntry } } = {}
local actionBuckets: { [Player]: { tokens: number, at: number, lastNotice: number } } = {}
local started = false
local connections: { RBXScriptConnection } = {}
local furnaceClock = 0
local sweepClock = 0
local collisionReady = false

local SACK_CAPACITY = 10

local function ensureCollisionGroups(): boolean
	if collisionReady then
		return true
	end
	if not PhysicsService then
		return false
	end
	local ps = PhysicsService :: PhysicsService
	local ok = pcall(function()
		ps:RegisterCollisionGroup("HeldItem")
		ps:RegisterCollisionGroup("ExpressPlayer")
		ps:CollisionGroupSetCollidable("HeldItem", "ExpressPlayer", false)
		ps:CollisionGroupSetCollidable("HeldItem", "Default", true)
	end)
	if ok then
		collisionReady = true
	end
	return ok
end

local function setCharacterGroup(player: Player)
	if not ensureCollisionGroups() then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			pcall(function()
				descendant.CollisionGroup = "ExpressPlayer"
			end)
		end
	end
end

local function findSackTool(player: Player): Tool?
	local containers: { Instance? } = { player.Character, player:FindFirstChildOfClass("Backpack") }
	for _, container in containers do
		if container then
			for _, child in container:GetChildren() do
				if child:IsA("Tool") and child:GetAttribute("WeaponId") == "Sack" then
					return child
				end
			end
		end
	end
	return nil
end

local function syncWeight(player: Player)
	local weight = 0
	local cargo: { SackEntry } = sacks[player] or {}
	for _, entry in cargo do
		weight += ExpressConfig.CargoWeight[entry.itemId] or 1
	end
	local hold = holds[player]
	if hold then
		weight += ExpressConfig.CargoWeight[hold.item:GetAttribute("ItemId") :: string] or 1
	end
	local factor =
		math.max(ExpressConfig.Trail.MinimumWalkFactor, 1 - weight * ExpressConfig.Trail.WeightPenalty)
	player:SetAttribute("CargoWeight", weight)
	player:SetAttribute("CarrySpeedFactor", factor)
	local run = RunUtil.GetRunForPlayer(player)
	if run then
		CrewService.SyncWalkSpeed(run, player)
	end
end

local function syncSackTool(player: Player)
	local sack = sacks[player]
	local count = if sack then #sack else 0
	local counts: { [string]: number } = {}
	local labels: { string } = {}
	local contents: { SackEntry } = sack or {}
	for _, entry in contents do
		local id = entry.itemId
		counts[id] = (counts[id] or 0) + 1
	end
	for id, quantity in counts do
		local label = ExpressConfig.Items[id].DisplayName
		table.insert(labels, if quantity > 1 then `{label} ×{quantity}` else label)
	end
	table.sort(labels)
	player:SetAttribute("SackContents", table.concat(labels, "\n"))
	-- Machine-readable contents for the Sack panel (SackUiClient): "ItemId|Display Name|count;...".
	local ids: { string } = {}
	for id, quantity in counts do
		table.insert(ids, `{id}|{ExpressConfig.Items[id].DisplayName}|{quantity}`)
	end
	table.sort(ids)
	player:SetAttribute("SackItems", table.concat(ids, ";"))
	player:SetAttribute("SackCount", count)
	syncWeight(player)
	local tool = findSackTool(player)
	if tool then
		tool:SetAttribute("SackCount", count)
		tool.Name = if count > 0 then `Sack ({count}/{SACK_CAPACITY})` else "Sack"
	end
end

local function allow(player: Player): boolean
	local now = os.clock()
	local bucket = actionBuckets[player]
	if not bucket then
		bucket = { tokens = DragConfig.ActionsPerSecond, at = now, lastNotice = -math.huge }
		actionBuckets[player] = bucket
	end
	bucket.tokens =
		math.min(DragConfig.ActionsPerSecond, bucket.tokens + (now - bucket.at) * DragConfig.ActionsPerSecond)
	bucket.at = now
	if bucket.tokens < 1 then
		if now - bucket.lastNotice >= 2 then
			bucket.lastNotice = now
			RunUtil.ToastTo(player, "Cargo requests are coming in too fast. Please slow down.", "Warning")
		end
		return false
	end
	bucket.tokens -= 1
	return true
end

local function isRunItem(run: RunUtil.Run, item: any): boolean
	return typeof(item) == "Instance"
		and item:IsA("BasePart")
		and item.Parent == run.itemsFolder
		and item:GetAttribute("Draggable") == true
end

-- Clients (e.g. Core's mobile buttons) may send whatever decoration part their raycast hit; walk up to the item.
local function resolveItem(run: RunUtil.Run, target: any): any
	if typeof(target) ~= "Instance" then
		return target
	end
	local current: Instance? = target
	while current and current.Parent ~= run.itemsFolder and current ~= workspace do
		current = current.Parent
	end
	return if current and current.Parent == run.itemsFolder then current else target
end

local function itemName(item: BasePart): string
	local def = ExpressConfig.Items[(item:GetAttribute("ItemId") :: string?) or ""]
	return if def then def.DisplayName else item.Name
end

local function release(player: Player): BasePart?
	local hold = holds[player]
	if not hold then
		return nil
	end
	holds[player] = nil
	syncWeight(player)
	local item = hold.item
	hold.align:Destroy()
	hold.orient:Destroy()
	hold.attachment:Destroy()
	if item.Parent then
		item.CanCollide = true
		pcall(function()
			item.CollisionGroup = "Default"
		end)
		item:SetAttribute("HeldBy", 0)
		if not item.Anchored and not item:FindFirstChild("ItemWeld") then
			pcall(function()
				item:SetNetworkOwner(nil)
			end)
		end
	end
	return item
end
ItemDragService.Release = release

function ItemDragService.GetHeld(player: Player): BasePart?
	local hold = holds[player]
	return if hold then hold.item else nil
end

local function unweld(item: BasePart)
	local weld = item:FindFirstChild("ItemWeld")
	if weld then
		weld:Destroy()
	end
	item:SetAttribute("Welded", nil)
end

function ItemDragService.Grab(player: Player, item: any): boolean
	local run = RunUtil.GetRunForPlayer(player)
	if not run or not RunUtil.IsUp(run, player) or not isRunItem(run, item) then
		return false
	end
	local part = item :: BasePart
	local heldBy = part:GetAttribute("HeldBy")
	if heldBy ~= 0 and heldBy ~= player.UserId then
		return false
	end
	local root = RunUtil.GetRoot(player)
	if not root or (root.Position - part.Position).Magnitude > DragConfig.GrabRange then
		return false
	end
	release(player)
	local barricades = (run :: any).barricades
	if barricades then
		barricades:Unregister(part)
	end
	unweld(part)
	part.Anchored = false
	if ensureCollisionGroups() then
		setCharacterGroup(player)
		local ok = pcall(function()
			part.CollisionGroup = "HeldItem"
		end)
		part.CanCollide = ok
	else
		part.CanCollide = false
	end
	part:SetAttribute("LastHeldBy", player.UserId)
	local attachment = Instance.new("Attachment")
	attachment.Name = "DragAttachment"
	attachment.Parent = part
	local align = Instance.new("AlignPosition")
	align.Name = "DragAlign"
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.Position = part.Position
	align.MaxForce = 60000
	align.MaxVelocity = DragConfig.MaxVelocity
	align.Responsiveness = DragConfig.Responsiveness
	align.ApplyAtCenterOfMass = true
	align.Parent = part
	local orient = Instance.new("AlignOrientation")
	orient.Name = "DragOrient"
	orient.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orient.Attachment0 = attachment
	orient.CFrame = CFrame.Angles(0, select(2, part.CFrame:ToOrientation()), 0)
	orient.MaxTorque = 20000
	orient.Responsiveness = 20
	orient.Parent = part
	part:SetAttribute("HeldBy", player.UserId)
	pcall(function()
		part:SetNetworkOwner(player)
	end)
	holds[player] = { run = run, item = part, attachment = attachment, align = align, orient = orient }
	syncWeight(player)
	StarterGuide.RecordPickup(run, part:GetAttribute("ItemId"))
	if part:GetAttribute("DeliverValue") ~= nil then
		RunUtil.RecordOnboarding(run, player, "FirstGiftOrCoal")
	end
	return true
end

local function burnFuel(run: RunUtil.Run, fuel: number, position: Vector3, player: Player?)
	local pct = run.train:AddFuel(fuel)
	StarterGuide.RecordBurn(run)
	if player then
		RunUtil.RecordOnboarding(run, player, "FirstGiftOrCoal")
	end
	RunUtil.Fx(run, { kind = "Burn", position = position })
	RunUtil.Toast(run, `+{fuel}% fuel (furnace at {math.floor(pct + 0.5)}%)`, "Good")
end

function ItemDragService.Burn(run: RunUtil.Run, item: BasePart, player: Player?): boolean
	local fuel = item:GetAttribute("FuelValue")
	if type(fuel) ~= "number" or fuel <= 0 then
		if player then
			RunUtil.ToastTo(
				player,
				`A {itemName(item)} won't burn — sell it at a Safe Zone instead.`,
				"Warning"
			)
		end
		return false
	end
	if player and holds[player] and holds[player].item == item then
		release(player)
	end
	local position = item.Position
	item:Destroy()
	burnFuel(run, fuel, position, player)
	return true
end

local function nearFurnace(run: RunUtil.Run, position: Vector3, extra: number): boolean
	local mouth = run.train:GetFurnaceMouth()
	return mouth ~= nil and (mouth.Position - position).Magnitude <= ExpressConfig.Fuel.FurnaceReach + extra
end

local function snapToCarSurface(run: RunUtil.Run, car: Model, item: BasePart, player: Player?): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { item }
	if player and player.Character then
		table.insert(ignore, player.Character)
	end
	params.FilterDescendantsInstances = ignore
	local ok, result = pcall(function()
		return workspace:Raycast(item.Position + Vector3.new(0, 0.5, 0), Vector3.new(0, -8.5, 0), params)
	end)
	if
		ok
		and result
		and (result.Instance:IsDescendantOf(car) or result.Instance:IsDescendantOf(run.itemsFolder))
	then
		item.CFrame = CFrame.new(
			item.Position.X,
			result.Position.Y + item.Size.Y * 0.5 + 0.02,
			item.Position.Z
		) * item.CFrame.Rotation
		return true
	end
	return false
end

-- Cars accept a present held within WeldSearchPadding of their (already padded) hull, which includes the air
-- beside the walls and above the roof. A present is cargo, so before it is welded it is pulled inside the hull,
-- clear of the walls and under the roof, and settled onto the deck or the cargo below. (Playtest: presents were
-- welded floating beside the caboose and on its roof while the HUD counted them aboard.) Barricade items such as
-- barbed wire and crates keep their placement: outside the walls is where players want them.
local HULL_WALL_CLEARANCE = 1.1 -- the hull box's 0.5 padding plus the wall
local HULL_ROOF_CLEARANCE = 1.8 -- clears the 1.2-stud roof (TrainBuilder ROOF_THICKNESS) with room to spare

local function seatPresentInCar(run: RunUtil.Run, car: Model, item: BasePart, player: Player?)
	local hull, size = run.train:GetHull(car)
	if not hull or not size then
		return
	end
	local offset = hull:PointToObjectSpace(item.Position)
	local half = size / 2 - item.Size / 2
	local halfX = math.max(0, half.X - HULL_WALL_CLEARANCE)
	local halfZ = math.max(0, half.Z - HULL_WALL_CLEARANCE)
	local inside = Vector3.new(
		math.clamp(offset.X, -halfX, halfX),
		math.clamp(offset.Y, -half.Y, math.max(-half.Y, half.Y - HULL_ROOF_CLEARANCE)),
		math.clamp(offset.Z, -halfZ, halfZ)
	)
	if inside ~= offset then
		item.CFrame = CFrame.new(hull:PointToWorldSpace(inside)) * item.CFrame.Rotation
	end
	snapToCarSurface(run, car, item, player)
end

-- Without conveyor velocity a thrown item that lands on a moving car would slide off the back: the first time it
-- touches a car while nobody holds it, it settles onto that car's deck and welds there.
local LANDING_WINDOW = 4 -- seconds after the throw during which a landing on a car still welds

local function weldOnLanding(run: RunUtil.Run, item: BasePart)
	local connection: RBXScriptConnection? = nil
	local function finish()
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end
	connection = item.Touched:Connect(function(other: BasePart)
		local loco = run.train:GetLocomotive()
		local train = loco and loco.Parent
		if not train or not other:IsDescendantOf(train) then
			return
		end
		finish()
		task.defer(function()
			if
				not item.Parent
				or item.Anchored
				or item:FindFirstChild("ItemWeld")
				or (item:GetAttribute("HeldBy") or 0) ~= 0
			then
				return
			end
			local car = run.train:GetCarAtPosition(item.Position, DragConfig.WeldSearchPadding)
			if not car or not car.PrimaryPart then
				return
			end
			if item:GetAttribute("DeliverValue") ~= nil or not snapToCarSurface(run, car, item, nil) then
				seatPresentInCar(run, car, item, nil)
			end
			item.AssemblyLinearVelocity = Vector3.zero
			BuildUtil.Weld(car.PrimaryPart :: BasePart, item, "ItemWeld")
			item:SetAttribute("Welded", true)
		end)
	end)
	task.delay(LANDING_WINDOW, finish)
end

-- A flick: the client reports how fast it was swinging the item; the server clamps it and adds an arc.
local function throwVelocity(throw: any): Vector3?
	if typeof(throw) ~= "Vector3" then
		return nil
	end
	local v = throw :: Vector3
	local speed = v.Magnitude
	if speed ~= speed or speed == math.huge or speed < ExpressConfig.Presents.ThrowMinSpeed then
		return nil
	end
	if speed > ExpressConfig.Presents.ThrowMaxSpeed then
		v = v.Unit * ExpressConfig.Presents.ThrowMaxSpeed
	end
	return v + Vector3.new(0, ExpressConfig.Presents.ThrowLift, 0)
end

function ItemDragService.Drop(player: Player, throw: any?): boolean
	local hold = holds[player]
	if not hold then
		return false
	end
	local run = hold.run
	local item = release(player)
	local velocity = throwVelocity(throw)
	local fuel = if item and item.Parent then item:GetAttribute("FuelValue") else nil
	if
		item
		and item.Parent
		and type(fuel) == "number"
		and fuel > 0
		and nearFurnace(run, item.Position, 0)
	then
		ItemDragService.Burn(run, item, player)
	elseif item and item.Parent and velocity then
		item.Anchored = false
		item.AssemblyLinearVelocity = velocity
		RunUtil.Fx(run, { kind = "Throw", position = item.Position })
		if ExpressConfig.Train.CarryMode == "ClientDelta" then
			weldOnLanding(run, item)
		end
	elseif item and item.Parent and ExpressConfig.Train.CarryMode == "ClientDelta" then
		-- Without conveyor velocity, loose loot would slide off a moving car: drop it welded cleanly onto the deck.
		local car = run.train:GetCarAtPosition(item.Position, DragConfig.WeldSearchPadding)
		if car and car.PrimaryPart then
			unweld(item)
			-- Presents always go inside the car. Other loot keeps where it was put if it lands on a surface (barricades
			-- outside the walls), and otherwise is pulled aboard. Playtest: loot dropped beside a car welded floating in
			-- the air and was dragged along.
			local isPresent = item:GetAttribute("DeliverValue") ~= nil
			if isPresent or not snapToCarSurface(run, car, item, player) then
				seatPresentInCar(run, car, item, player)
			end
			item.Anchored = false
			BuildUtil.Weld(car.PrimaryPart :: BasePart, item, "ItemWeld")
			item:SetAttribute("Welded", true)
			if item:GetAttribute("DeliverValue") ~= nil then
				StarterGuide.RecordLoaded(run)
				local aboard = if run.presents then run.presents:CountAboard() else 1
				RunUtil.Fx(run, { kind = "Weld", position = item.Position })
				RunUtil.ToastTo(
					player,
					`Loaded {itemName(item)} onto {ExpressConfig.Vehicle.Nouns.Lead}! ({aboard} aboard)`,
					"Good"
				)
			end
		end
	end
	return true
end

-- Burns the held item (or `target`) if it is at the furnace.
function ItemDragService.Fuel(player: Player, target: any?): boolean
	local run = RunUtil.GetRunForPlayer(player)
	if not run or not RunUtil.IsUp(run, player) then
		return false
	end
	local hold = holds[player]
	local item: BasePart? = if hold then hold.item else nil
	if not item and isRunItem(run, target) then
		item = target :: BasePart
	end
	local root = RunUtil.GetRoot(player)
	local mouth = run.train:GetFurnaceMouth()
	local playerAtFurnace = root ~= nil and nearFurnace(run, root.Position, 4)
	if not item then
		local sack = sacks[player]
		if playerAtFurnace and mouth and sack then
			for index = #sack, 1, -1 do
				local def = ExpressConfig.Items[sack[index].itemId]
				if def and def.Fuel > 0 and not def.Deliver then
					table.remove(sack, index)
					syncSackTool(player)
					burnFuel(run, def.Fuel, mouth.Position, player)
					return true
				end
			end
		end
		RunUtil.ToastTo(player, "Carry coal or firewood to the furnace first.", "Info")
		return false
	end
	if not nearFurnace(run, item.Position, 4) and not playerAtFurnace then
		RunUtil.ToastTo(player, "Bring it to the Coal Furnace in the locomotive cab!", "Warning")
		return false
	end
	if item:GetAttribute("HeldBy") ~= 0 and item:GetAttribute("HeldBy") ~= player.UserId then
		return false
	end
	return ItemDragService.Burn(run, item, player)
end

local function fortifySurface(
	run: RunUtil.Run,
	car: Model,
	item: BasePart,
	steel: boolean,
	allowDeck: boolean
): boolean
	local chassis = car.PrimaryPart
	local barricades = (run :: any).barricades
	if not chassis or not barricades then
		return false
	end
	local count = 0
	for _, child in car:GetChildren() do
		if child.Name == "Fortification" then
			count += 1
		end
	end
	if count >= ExpressConfig.Trail.FortifyLimit then
		return false
	end
	local nearest = 2.25
	local mount: CFrame? = nil
	for _, surface in car:GetDescendants() do
		if not surface:IsA("BasePart") then
			continue
		end
		local name = surface.Name
		local wall = surface:GetAttribute("Fortifiable") == true
			or string.find(name, "Wall") ~= nil
			or name == "Pillar"
			or name == "Railing"
			or name == "DoorHeader"
			or name == "QuarantinePanel"
		local deck = allowDeck
			and (
				name == "Roof"
				or name == "RoofSnow"
				or name == "RoofWalk"
				or name == "Floor"
				or name == "Deck"
				or surface == chassis
			)
		if not wall and not deck then
			continue
		end
		local point = surface.CFrame:PointToObjectSpace(item.Position)
		local half = surface.Size / 2
		local sideFace = half.X < half.Z
		local normal: Vector3
		if deck then
			normal = Vector3.yAxis * (if point.Y < 0 then -1 else 1)
		elseif sideFace then
			normal = Vector3.xAxis * (if point.X < 0 then -1 else 1)
		else
			normal = Vector3.zAxis * (if point.Z < 0 then -1 else 1)
		end
		local face = Vector3.new(
			if normal.X == 0 then math.clamp(point.X, -half.X, half.X) else normal.X * half.X,
			if normal.Y == 0 then math.clamp(point.Y, -half.Y, half.Y) else normal.Y * half.Y,
			if normal.Z == 0 then math.clamp(point.Z, -half.Z, half.Z) else normal.Z * half.Z
		)
		local distance = (face - point).Magnitude
		if distance < nearest then
			nearest = distance
			local up = if deck then Vector3.zAxis else Vector3.yAxis
			mount = surface.CFrame * CFrame.lookAt(face + normal * 0.14, face + normal, up)
		end
	end
	if not mount then
		return false
	end
	local patch = BuildUtil.Child(
		chassis,
		car,
		"Fortification",
		Vector3.new(3.2, if steel then 2 else 0.9, 0.25),
		chassis.CFrame:ToObjectSpace(mount),
		if steel then BuildUtil.Palette.Steel else BuildUtil.Palette.Wood,
		if steel then Enum.Material.DiamondPlate else Enum.Material.Wood,
		{ CanCollide = false }
	)
	if not barricades:Register(patch, car, if steel then "SheetMetal" else "Plank") then
		patch:Destroy()
		return false
	end
	item:Destroy()
	RunUtil.Fx(run, { kind = "Weld", position = patch.Position })
	RunUtil.Toast(run, `Fortification welded · {patch:GetAttribute("BarricadeHP")} cover HP`, "Good")
	return true
end

-- Welds the held item (or a nearby `target`) to whichever train car it is inside.
function ItemDragService.Weld(player: Player, target: any?): boolean
	local run = RunUtil.GetRunForPlayer(player)
	if not run or not RunUtil.IsUp(run, player) then
		return false
	end
	local hold = holds[player]
	local item: BasePart? = if hold then hold.item else nil
	local root = RunUtil.GetRoot(player)
	if not item and isRunItem(run, target) and root then
		local candidate = target :: BasePart
		if
			(candidate.Position - root.Position).Magnitude <= DragConfig.GrabRange
			and candidate:GetAttribute("HeldBy") == 0
		then
			item = candidate
		end
	end
	if not item then
		return false
	end
	local part = item :: BasePart
	if not root or (root.Position - part.Position).Magnitude > DragConfig.HoldBreakRange then
		return false
	end
	local car, distance = run.train:GetNearestCar(part.Position)
	if not car or distance > DragConfig.WeldSearchPadding or not car.PrimaryPart then
		RunUtil.ToastTo(player, "Carry it aboard the train to weld it down.", "Warning")
		return false
	end
	if hold then
		release(player)
	end
	local itemId = part:GetAttribute("ItemId")
	local def = ExpressConfig.Items[if type(itemId) == "string" then itemId else ""]
	if def and def.Repair then
		if fortifySurface(run, car, part, false, false) then
			return true
		end
		local health = (car:GetAttribute("Health") :: number?) or 0
		local maxHealth = (car:GetAttribute("MaxHealth") :: number?) or 0
		if health < maxHealth then
			return ItemDragService._repairCar(run, player, part, car, def.Repair :: number)
		end
		if fortifySurface(run, car, part, false, true) then
			return true
		end
		RunUtil.ToastTo(player, "Hold the planks against a wall, roof, or deck to fortify it.", "Info")
		return false
	elseif def and def.Shutter then
		return ItemDragService._fitShutter(run, player, part, car)
	end
	unweld(part)
	if part:GetAttribute("DeliverValue") ~= nil then
		seatPresentInCar(run, car, part, player)
	end
	part.CanCollide = true
	part.Anchored = false
	BuildUtil.Weld(car.PrimaryPart :: BasePart, part, "ItemWeld")
	part:SetAttribute("Welded", true)
	local barricades = (run :: any).barricades
	if barricades and type(itemId) == "string" then
		local barricadeKind = if itemId == "BarbedWire"
			then "BarbedWire"
			elseif itemId == "GiftCrate" then "Crate"
			else nil
		if barricadeKind then
			barricades:Register(part, car, barricadeKind)
		end
	end
	if part:GetAttribute("DeliverValue") ~= nil then
		StarterGuide.RecordLoaded(run)
		local aboard = if run.presents then run.presents:CountAboard() else 1
		RunUtil.ToastTo(
			player,
			`Loaded {itemName(part)} onto {ExpressConfig.Vehicle.Nouns.Lead}! ({aboard} aboard)`,
			"Good"
		)
	else
		RunUtil.ToastTo(player, `Welded the {itemName(part)} to the train.`, "Good")
	end
	RunUtil.Fx(run, { kind = "Weld", position = part.Position })
	return true
end

-- Barricade repair: Repair Planks nailed onto a car restore its health.
function ItemDragService._repairCar(
	run: RunUtil.Run,
	player: Player,
	item: BasePart,
	car: Model,
	amount: number
): boolean
	local maxHealth = (car:GetAttribute("MaxHealth") :: number?) or 0
	local health = (car:GetAttribute("Health") :: number?) or 0
	if health >= maxHealth then
		RunUtil.ToastTo(player, "That car is already fully repaired.", "Info")
		return false
	end
	run.train:HealCar(car, amount)
	local position = item.Position
	item:Destroy()
	local carType = car:GetAttribute("CarType")
	local carDef = ExpressConfig.Cars[if type(carType) == "string" then carType else ""]
	RunUtil.Toast(
		run,
		`{player.DisplayName} barricaded the {if carDef then carDef.DisplayName else "car"} (+{amount} HP)`,
		"Good"
	)
	RunUtil.Fx(run, { kind = "Weld", position = position })
	return true
end

-- Reinforced Steel Shutters snap over the nearest open window of the car, adding max health and armour.
function ItemDragService._fitShutter(run: RunUtil.Run, player: Player, item: BasePart, car: Model): boolean
	local chassis = car.PrimaryPart :: BasePart
	local best: BasePart? = nil
	local bestDistance = ExpressConfig.Defenses.ShutterSnapRange
	for _, descendant in car:GetDescendants() do
		if
			descendant:IsA("BasePart")
			and descendant:GetAttribute("Window")
			and not descendant:GetAttribute("Shuttered")
		then
			local distance = (descendant.Position - item.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = descendant, distance
			end
		end
	end
	if (not best or bestDistance > 2.25) and fortifySurface(run, car, item, true, true) then
		return true
	end
	if not best then
		RunUtil.ToastTo(player, "Hold the sheet against a wall, roof, deck, or open window.", "Warning")
		return false
	end
	local window = best :: BasePart
	local localCF = chassis.CFrame:ToObjectSpace(window.CFrame)
	local outward = if localCF.Position.X >= 0 then 1 else -1
	local plate = BuildUtil.Child(
		chassis,
		car,
		"SteelShutter",
		window.Size + Vector3.new(0.2, 0.3, 0.3),
		localCF * CFrame.new(outward * 0.25, 0, 0),
		BuildUtil.Palette.Steel,
		Enum.Material.DiamondPlate
	)
	plate:SetAttribute("Placeholder", true)
	window:SetAttribute("Shuttered", true)
	local bonus = ExpressConfig.Defenses.ShutterHealth
	car:SetAttribute("Shutters", ((car:GetAttribute("Shutters") :: number?) or 0) + 1)
	car:SetAttribute("MaxHealth", ((car:GetAttribute("MaxHealth") :: number?) or 0) + bonus)
	run.train:HealCar(car, bonus)
	item:Destroy()
	RunUtil.Toast(
		run,
		`{player.DisplayName} bolted a Reinforced Steel Shutter onto the train! (+{bonus} max HP)`,
		"Good"
	)
	RunUtil.Fx(run, { kind = "Weld", position = plate.Position })
	return true
end

function ItemDragService.Store(player: Player, target: any?): boolean
	local run = RunUtil.GetRunForPlayer(player)
	if not run or not RunUtil.IsUp(run, player) then
		return false
	end
	local hold = holds[player]
	local item: BasePart? = if hold then hold.item else nil
	local root = RunUtil.GetRoot(player)
	if not item and isRunItem(run, target) and root then
		local candidate = target :: BasePart
		if
			(candidate.Position - root.Position).Magnitude <= DragConfig.GrabRange
			and candidate:GetAttribute("HeldBy") == 0
		then
			item = candidate
		end
	end
	if not item then
		return false
	end
	local part = item :: BasePart
	local itemId = part:GetAttribute("ItemId")
	if type(itemId) ~= "string" or not ExpressConfig.Items[itemId] then
		return false
	end
	local sack = sacks[player]
	if not sack then
		sack = {}
		sacks[player] = sack
	end
	if #sack >= SACK_CAPACITY then
		RunUtil.ToastTo(player, `Your Sack is full ({SACK_CAPACITY}/{SACK_CAPACITY})!`, "Warning")
		return false
	end
	if hold then
		release(player)
	end
	local label = itemName(part)
	local hp = part:GetAttribute("BarricadeHP")
	table.insert(sack, { itemId = itemId, coverHealth = if type(hp) == "number" then hp else nil })
	part:Destroy()
	syncSackTool(player)
	StarterGuide.RecordPickup(run, itemId)
	RunUtil.ToastTo(player, `Stored {label} ({#sack}/{SACK_CAPACITY})`, "Info")
	return true
end

local function spawnSackItem(run: RunUtil.Run, entry: SackEntry, cf: CFrame): BasePart?
	local item = ItemFactory.Spawn(run, entry.itemId, cf)
	if item and entry.coverHealth then
		item:SetAttribute("BarricadeHP", entry.coverHealth)
	end
	return item
end

-- Takes an item out of the Sack: the most recently stored one, or the most recent of `itemId` when given
-- (the Sack panel picks what comes out).
function ItemDragService.Unstore(player: Player, itemId: string?): boolean
	local run = RunUtil.GetRunForPlayer(player)
	local root = RunUtil.GetRoot(player)
	if not run or not RunUtil.IsUp(run, player) or not root then
		return false
	end
	local sack = sacks[player]
	if not sack or #sack == 0 then
		RunUtil.ToastTo(player, "Your Sack is empty.", "Info")
		return false
	end
	local index = #sack
	if type(itemId) == "string" then
		index = 0
		for position = #sack, 1, -1 do
			if sack[position].itemId == itemId then
				index = position
				break
			end
		end
		if index == 0 then
			return false
		end
	end
	local entry = sack[index]
	local dropCF = root.CFrame * CFrame.new(0, 0.5, -4)
	local car = run.train and run.train:GetCarAtPosition(dropCF.Position, DragConfig.WeldSearchPadding)
	local spawned = spawnSackItem(run, entry, dropCF)
	if spawned then
		table.remove(sack, index)
		local fuel = spawned:GetAttribute("FuelValue")
		if
			type(fuel) == "number"
			and fuel > 0
			and (nearFurnace(run, root.Position, 4) or nearFurnace(run, dropCF.Position, 2))
		then
			ItemDragService.Burn(run, spawned, player)
		else
			spawned.Anchored = false
			spawned:SetAttribute("LastHeldBy", player.UserId)
			if car and car.PrimaryPart and ExpressConfig.Train.CarryMode == "ClientDelta" then
				BuildUtil.Weld(car.PrimaryPart :: BasePart, spawned, "ItemWeld")
				spawned:SetAttribute("Welded", true)
			end
		end
	end
	syncSackTool(player)
	return spawned ~= nil
end

local function onDragAction(player: Player, payload: any)
	if type(payload) ~= "table" or type(payload.action) ~= "string" then
		return
	end
	local action = payload.action
	local run = RunUtil.GetRunForPlayer(player)
	if not run or not ContractFallback.DragActions[action] then
		return
	end
	-- Releasing an active hold is one-shot and must remain possible even after a burst of input.
	if action == "Drop" then
		ItemDragService.Drop(player, payload.throw)
		return
	end
	if not allow(player) then
		return
	end
	local target = resolveItem(run, payload.target)
	if action == "Grab" then
		ItemDragService.Grab(player, target)
	elseif action == "Weld" then
		ItemDragService.Weld(player, target)
	elseif action == "Fuel" then
		ItemDragService.Fuel(player, target)
	elseif action == "Store" then
		ItemDragService.Store(player, target)
	elseif action == "Unstore" then
		ItemDragService.Unstore(
			player,
			if type(payload.itemId) == "string" and ExpressConfig.Items[payload.itemId]
				then payload.itemId
				else nil
		)
	end
end

-- Adds use prompts to consumables when they spawn.
local function onItemSpawned(run: RunUtil.Run, item: BasePart)
	local itemId = item:GetAttribute("ItemId")
	local def = ExpressConfig.Items[if type(itemId) == "string" then itemId else ""]
	if not def then
		return
	end
	if type(itemId) ~= "string" then
		return
	end
	item:SetAttribute("DisplayName", def.DisplayName)
	local weight = ExpressConfig.CargoWeight[itemId]
	if type(weight) == "number" and weight > 0 then
		item:SetAttribute("Weight", weight)
	end
	local armor = ExpressConfig.Armor[itemId]
	local isBandage = itemId == "Bandage"
	local isCocoa = itemId == "HotCocoa"
	if def.Heal or armor or itemId == "CandyBond" or itemId == "BanditRifle" or itemId == "OutlawBadge" then
		local action = if armor
			then "Wear"
			elseif itemId == "CandyBond" then "Redeem"
			elseif itemId == "OutlawBadge" then "Claim Bounty"
			elseif itemId == "BanditRifle" then "Equip"
			elseif isCocoa then "Drink"
			elseif isBandage then "Heal / Revive"
			else "Use"
		local holdDuration = if isBandage then 1.6 else 0.5
		local prompt = BuildUtil.Prompt(item, action, def.DisplayName, holdDuration, Enum.KeyCode.F, 8)
		prompt.Name = "UsePrompt"
		prompt.Triggered:Connect(function(player: Player)
			local root = RunUtil.GetRoot(player)
			if
				run.ended
				or not isRunItem(run, item)
				or not root
				or (root.Position - item.Position).Magnitude > 10
				or not RunUtil.IsUp(run, player)
				or item:GetAttribute("HeldBy") ~= 0
			then
				return
			end
			if armor then
				if player:GetAttribute(itemId) then
					RunUtil.ToastTo(player, "You're already wearing one.", "Info")
					return
				end
				player:SetAttribute(itemId, true)
				CrewService.AttachArmorVisual(player, itemId)
				RunUtil.ToastTo(
					player,
					string.format("%s equipped · %d%% protection", def.DisplayName, math.round(100 * armor)),
					"Good"
				)
			elseif itemId == "CandyBond" then
				local bonds = ((run.folder:GetAttribute("CandyBonds") :: number?) or 0) + 1
				run.folder:SetAttribute("CandyBonds", bonds);
				(run :: any).candyBonds = math.max((run :: any).candyBonds or 0, bonds)
				RunUtil.AddOrnaments(run, ExpressConfig.Trail.BondOrnaments)
				RunUtil.Toast(
					run,
					`Candy Bond redeemed · +{ExpressConfig.Trail.BondOrnaments} Ornaments`,
					"Good"
				)
			elseif itemId == "OutlawBadge" then
				local payout = RunUtil.Payout(run, def.Sell)
				RunUtil.AddBucks(run, payout)
				RunUtil.Fx(run, { kind = "Sold", position = item.Position, amount = payout })
				RunUtil.Toast(run, `Bounty claimed! +{payout} JB`, "Good")
			elseif itemId == "BanditRifle" then
				if not CombatService.GiveTool(run, player, "CandyCaneRifle") then
					return
				end
			else
				local revived = false
				if itemId == "Bandage" then
					local closestDowned: Player? = nil
					local closestRoot: BasePart? = nil
					local closestDist = 10
					for other, otherState in run.players do
						if other ~= player and otherState.state == "Downed" then
							local otherRoot = RunUtil.GetRoot(other)
							if otherRoot then
								local dist = (otherRoot.Position - root.Position).Magnitude
								if dist <= closestDist then
									closestDist = dist
									closestDowned = other
									closestRoot = otherRoot
								end
							end
						end
					end
					if closestDowned and CrewService.Revive(run, closestDowned, player) then
						local fxPos = if closestRoot then closestRoot.Position else item.Position
						RunUtil.Fx(
							run,
							{ kind = "Heal", position = fxPos, itemId = itemId, userId = player.UserId }
						)
						revived = true
					end
				end
				if not revived then
					local wasFrosted = itemId == "HotCocoa" and player:GetAttribute("Frosted") == true
					if wasFrosted then
						player:SetAttribute("Frosted", nil)
					end
					local healed = CrewService.Heal(run, player, def.Heal :: number)
					if healed or wasFrosted then
						if wasFrosted then
							RunUtil.ToastTo(
								player,
								"Hot Cocoa warmed you up! (+35 HP, frost cleared)",
								"Good"
							)
						end
						RunUtil.Fx(run, {
							kind = "Heal",
							position = item.Position,
							itemId = itemId,
							userId = player.UserId,
						})
					else
						RunUtil.ToastTo(player, "You're already at full health.", "Info")
						return
					end
				end
			end
			item:Destroy()
		end)
	elseif def.Deliver then
		-- Any present can be unwrapped for a random prize, giving up its delivery money (PresentService.Unwrap).
		local unwrap = ExpressConfig.Presents.Unwrap
		local prompt = BuildUtil.Prompt(
			item,
			"Unwrap (lose delivery $)",
			def.DisplayName,
			unwrap.HoldSeconds,
			Enum.KeyCode.R,
			8
		)
		prompt.Name = "UnwrapPrompt"
		prompt.Triggered:Connect(function(player: Player)
			PresentService.Unwrap(run, player, item)
		end)
	elseif def.Ammo then
		local prompt = BuildUtil.Prompt(item, "Take Ammo", def.DisplayName, 0.4, Enum.KeyCode.F, 8)
		prompt.Name = "UsePrompt"
		prompt.Triggered:Connect(function(player: Player)
			if
				RunUtil.GetRunForPlayer(player) == run
				and RunUtil.IsUp(run, player)
				and item:GetAttribute("HeldBy") == 0
			then
				if CombatService.AddAmmo(player, def.Ammo :: number) then
					RunUtil.ToastTo(player, `+{def.Ammo} ammo`, "Good")
					item:Destroy()
				end
			end
		end)
	end
end

local function step(dt: number)
	local toBurn: { { run: RunUtil.Run, item: BasePart, player: Player } } = {}
	for player, hold in holds do
		local item = hold.item
		local root = RunUtil.GetRoot(player)
		if
			not item.Parent
			or player.Parent ~= Players
			or hold.run.ended
			or not RunUtil.IsUp(hold.run, player)
			or not root
			or (root.Position - item.Position).Magnitude > DragConfig.HoldBreakRange
		then
			release(player)
		else
			local fuel = item:GetAttribute("FuelValue")
			if type(fuel) == "number" and fuel > 0 and hold.run.train then
				local mouth = hold.run.train:GetFurnaceMouth()
				if
					mouth
					and (item.Position - mouth.Position).Magnitude
						<= ExpressConfig.Fuel.FurnaceDropInRadius
				then
					table.insert(toBurn, { run = hold.run, item = item, player = player })
				end
			end
		end
	end
	for _, entry in toBurn do
		ItemDragService.Burn(entry.run, entry.item, entry.player)
	end
	-- Loose or thrown fuel items that physically enter the Magic Stove mouth burn automatically.
	furnaceClock += dt
	if furnaceClock >= 0.1 then
		furnaceClock = 0
		for _, run in RunUtil.AllRuns() do
			if not run.ended and run.train then
				local mouth = run.train:GetFurnaceMouth()
				if mouth then
					local burnRadius = ExpressConfig.Fuel.FurnaceDropInRadius + 0.4
					for _, child in run.itemsFolder:GetChildren() do
						if
							child:IsA("BasePart")
							and child:GetAttribute("HeldBy") == 0
							and not child:GetAttribute("Welded")
						then
							local fuel = child:GetAttribute("FuelValue")
							if
								type(fuel) == "number"
								and fuel > 0
								and (child.Position - mouth.Position).Magnitude <= burnRadius
							then
								local lastHeld = child:GetAttribute("LastHeldBy")
								local burner: Player? = nil
								if type(lastHeld) == "number" then
									for candidate in run.players do
										if candidate.UserId == lastHeld then
											burner = candidate
											break
										end
									end
								end
								ItemDragService.Burn(run, child, burner)
							end
						end
					end
				end
			end
		end
	end
	-- Every few seconds, clear loose loot that has fallen far behind every run's train and crew.
	sweepClock += dt
	if sweepClock < 5 then
		return
	end
	sweepClock = 0
	for _, run in RunUtil.AllRuns() do
		if not run.ended and run.train then
			local behind = run.train:RearZ()
			for player in run.players do
				local root = RunUtil.GetRoot(player)
				if root then
					behind = math.min(behind, root.Position.Z)
				end
			end
			for _, child in run.itemsFolder:GetChildren() do
				if child:IsA("BasePart") then
					local fellOut = child.Position.Y < -40
					local leftBehind = child.Position.Z < behind - 900
						and child:GetAttribute("HeldBy") == 0
						and not child:GetAttribute("Welded")
					if fellOut or leftBehind then
						child:Destroy()
					end
				end
			end
		end
	end
end

function ItemDragService.Start()
	if started then
		return
	end
	started = true
	CrewService.Hooks.EmptySack = function(run, player)
		local cargo = sacks[player]
		sacks[player] = nil
		syncSackTool(player)
		if not cargo or run.ended then
			return
		end
		-- One marked, recoverable heap where they fell (riding the car if they fell aboard): SackPile.
		SackPile.Drop(run, player, cargo, function(entry, cf)
			return spawnSackItem(run, entry, cf)
		end)
	end
	ItemFactory.OnSpawned = onItemSpawned
	CrewService.Hooks.ReleaseHeld = function(player: Player)
		release(player)
	end
	table.insert(connections, ContractFallback.GetRemote("DragAction").OnServerEvent:Connect(onDragAction))
	table.insert(connections, RunService.Heartbeat:Connect(step))
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player: Player)
			release(player)
			-- CrewService owns sack teardown so disconnects can leave a recoverable pile.
			actionBuckets[player] = nil
		end)
	)
end

function ItemDragService.Stop()
	for player in holds do
		release(player)
	end
	CrewService.Hooks.EmptySack = nil
	table.clear(sacks)
	table.clear(actionBuckets)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	started = false
end

return ItemDragService
