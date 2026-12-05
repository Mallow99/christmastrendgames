--!strict
-- Contracts for the walkable shop's art (docs/ASSETS.md: Street, Storefront, Props), checked on the built place.
-- World.luau finds things only by these names, so a swapped model that drops one fails here, not in a playtest:
-- the street's plots and spawns; the storefront's markers, shelves (Display grid big enough for a full shelf,
-- Front prompt spot) and wrapping wall (every configured paper and ribbon, with the right kind); props with
-- bottom-centre pivots and WrapRole parts; and a storefront that fits its plot with the spawn outside the door.
--
--   lune run tests/Storefront [place.rbxl]      (build the canonical place first)

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local Decor = require("../src/shared/Config/Decor")
local Materials = require("../src/shared/Config/Materials")
local Shop = require("../src/shared/Config/Shop")
local Store = require("../src/shared/Config/Store")

local Vector3 = roblox.Vector3
local EPS = 1e-3
local CONFIG = Shop.World
local MIN_PLOTS = 6 -- one per player in a 6-player server (BIBLE: shared street)
local FRONT_OVERHANG = 1 -- signs and awnings may reach this far over the sidewalk
local STOREFRONT_MARKERS = {
	"PlayerSpawn",
	"Entrance",
	"Outside",
	"CustomerSpot",
	"CustomerSpot2",
	"ClerkSpot",
	"WrapSpot",
	"WrapSpot2",
	"Register",
	"Queue1",
	"CratePile",
	"Computer",
	"LoadingDock",
	"StockerSpot",
	"WrapperSpot",
}
-- Customers queue at CustomerSpot, then Queue1, Queue2, ... (Config/Shop.Customers.QueueSpots in all).
for index = 1, Shop.Customers.QueueSpots - 1 do
	local name = `Queue{index}`
	if not table.find(STOREFRONT_MARKERS, name) then
		table.insert(STOREFRONT_MARKERS, name)
	end
end
local STREET_MARKERS = { "CustomerSpawnWest", "CustomerSpawnEast" }

local placePath = process.args[1] or [[C:\Users\poyob\Documents\NorthPoleExpress.rbxl]]
assert(fs.isFile(placePath), `place file not found: {placePath} (run rojo build -o "{placePath}" first)`)
local place = roblox.deserializePlace(fs.readFile(placePath))
local assets =
	assert(place:GetService("ReplicatedStorage"):FindFirstChild("Assets"), "ReplicatedStorage.Assets")

local failures: { string } = {}
local function fail(message: string)
	table.insert(failures, message)
end

local function pivotOf(model: any): any
	local primary = model.PrimaryPart
	return primary.CFrame * primary.PivotOffset
end

local function corners(cf: any, size: any): { any }
	local out = {}
	local h = size / 2
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				table.insert(out, cf * Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
			end
		end
	end
	return out
end

-- Bounds of a model's parts in the frame given by frameInv, leaving out anything inside `skip`.
local function bounds(model: any, frameInv: any, skip: any?): (any, any)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and not (skip and part:IsDescendantOf(skip)) then
			for _, c in corners(part.CFrame, part.Size) do
				local p = frameInv * c
				lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
				hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
			end
		end
	end
	return lo, hi
end

-- Every asset: a Model with a PrimaryPart inside it, anchored, script- and joint-free.
local function model(kind: string, key: string, collidable: boolean): any
	local folder = assets:FindFirstChild(kind)
	local found = if folder then folder:FindFirstChild(key) else nil
	if not found or found.ClassName ~= "Model" then
		fail(`{kind}/{key}: missing (assets/{kind}/{key})`)
		return nil
	end
	local primary = found.PrimaryPart
	if not primary or not primary:IsDescendantOf(found) then
		fail(`{kind}/{key}: needs a PrimaryPart inside the model`)
		return nil
	end
	for _, inst in found:GetDescendants() do
		if inst:IsA("BasePart") then
			if not inst.Anchored then
				fail(`{kind}/{key}: {inst.Name} is not anchored`)
			end
			if not collidable and inst.CanCollide then
				fail(`{kind}/{key}: {inst.Name} must not collide`)
			end
		elseif
			inst:IsA("BaseScript")
			or inst:IsA("ModuleScript")
			or inst:IsA("JointInstance")
			or inst:IsA("Constraint")
			or inst:IsA("WeldConstraint")
		then
			fail(`{kind}/{key}: contains {inst.ClassName} {inst.Name}`)
		end
	end
	return found
end

local function part(parent: any, name: string, where: string): any
	local found = if parent then parent:FindFirstChild(name) else nil
	if not found or not found:IsA("BasePart") then
		fail(`{where}: needs a Part named {name}`)
		return nil
	end
	return found
end

local function invisibleMarker(found: any, where: string)
	if found and (found.Transparency < 1 - EPS or found.CanCollide) then
		fail(`{where}: {found.Name} must be invisible and non-colliding`)
	end
end

-- Street -------------------------------------------------------------------------------------------------

local street = model("Street", CONFIG.StreetKey, true)
local plotSize: any = nil
if street then
	local plots = street:FindFirstChild("Plots")
	local count = 0
	local xs: { number } = {}
	if plots then
		for _, plot in plots:GetChildren() do
			local slot = plot:GetAttribute("Slot")
			if plot:IsA("BasePart") and type(slot) == "number" then
				count += 1
				invisibleMarker(plot, "Street plots")
				if plot.Name ~= `Plot{slot}` then
					fail(`Street plots: {plot.Name} has Slot {slot}`)
				end
				plotSize = plotSize or plot.Size
				table.insert(xs, plot.CFrame.Position.X)
			end
		end
	end
	if count < MIN_PLOTS then
		fail(`Street: needs at least {MIN_PLOTS} Plots/Plot<n> markers with a Slot attribute (found {count})`)
	end
	table.sort(xs)
	for i = 2, #xs do
		if plotSize and xs[i] - xs[i - 1] < plotSize.X - EPS then
			fail(`Street: plots at X {xs[i - 1]} and {xs[i]} overlap`)
		end
	end
	local markers = street:FindFirstChild("Markers")
	for _, name in STREET_MARKERS do
		invisibleMarker(part(markers, name, "Street/Markers"), "Street/Markers")
	end
	local ready = model("Street", CONFIG.WarehouseKey, true)
	local sale = model("Street", CONFIG.WarehouseForSaleKey, false)
	if ready then
		invisibleMarker(part(ready:FindFirstChild("Markers"), "OwnerSign", "Warehouse/Markers"), "Warehouse")
	end
	local displayBounds = {}
	for _, display in { ready, sale } do
		if display then
			local pivot = pivotOf(display)
			if pivot.Position.Magnitude > EPS then
				fail(`{display.Name}: pivot must match the centre of a warehouse pad`)
			end
			local lo, hi = bounds(display, pivot:Inverse())
			table.insert(
				displayBounds,
				{ Name = display.Name, X = math.max(-lo.X, hi.X), Z = math.max(-lo.Z, hi.Z) }
			)
		end
	end
	local lots = street:FindFirstChild("Lots")
	local pads = {}
	for slot = 1, count do
		local row = if lots then lots:FindFirstChild(`Plot{slot}`) else nil
		for _, upgrade in Store.Year.Upgrades do
			if upgrade.Kind ~= "Warehouse" then
				continue
			end
			local where = `Street/Lots/Plot{slot}`
			local pad = part(row, upgrade.Key, where)
			invisibleMarker(pad, where)
			if pad then
				table.insert(pads, pad)
				for _, extent in displayBounds do
					if extent.X > pad.Size.X / 2 + EPS or extent.Z > pad.Size.Z / 2 + EPS then
						fail(`{extent.Name}: does not fit {where}/{pad.Name}`)
					end
				end
			end
		end
	end
	for index, a in pads do
		for other = index + 1, #pads do
			local b = pads[other]
			local gap = a.CFrame.Position - b.CFrame.Position
			if
				math.abs(gap.X) < (a.Size.X + b.Size.X) / 2 - EPS
				and math.abs(gap.Z) < (a.Size.Z + b.Size.Z) / 2 - EPS
			then
				fail(`Street: {a.Parent.Name}/{a.Name} overlaps {b.Parent.Name}/{b.Name}`)
			end
		end
	end
end

-- Storefront ---------------------------------------------------------------------------------------------

local storefront = model("Shop", CONFIG.StorefrontKey, true)
if storefront then
	local pivot = pivotOf(storefront)
	local markers = storefront:FindFirstChild("Markers")
	for _, name in STOREFRONT_MARKERS do
		invisibleMarker(part(markers, name, "Storefront/Markers"), "Storefront/Markers")
	end

	local shelves = storefront:FindFirstChild("Shelves")
	for slot = 1, Shop.ShelfSlots do
		local where = `Storefront/Shelves/Shelf{slot}`
		local shelf = if shelves then shelves:FindFirstChild(`Shelf{slot}`) else nil
		if not shelf or shelf.ClassName ~= "Model" then
			fail(`{where}: missing`)
			continue
		end
		local display = part(shelf, "Display", where)
		local front = part(shelf, "Front", where)
		invisibleMarker(display, where)
		invisibleMarker(front, where)
		if display then
			local rows = display:GetAttribute("Rows")
			local columns = display:GetAttribute("Columns")
			if type(rows) ~= "number" or type(columns) ~= "number" then
				fail(`{where}: Display needs Rows and Columns attributes`)
			elseif rows * columns < Store.ShelfCapacity then
				fail(`{where}: a {rows}×{columns} grid can't show a full shelf of {Store.ShelfCapacity}`)
			end
		end
		if display and front then
			local out = front.CFrame.Position - display.CFrame.Position
			if Vector3.new(out.X, 0, out.Z).Magnitude < EPS then
				fail(`{where}: Front must stand in front of Display, not above it`)
			end
		end
	end

	local wall = storefront:FindFirstChild("WrappingWall")
	local onWall: { [string]: string } = {}
	local wallItems: { { Name: string, Pos: any } } = {}
	if wall then
		for _, child in wall:GetChildren() do
			local kind, material = child:GetAttribute("Kind"), child:GetAttribute("Material")
			if type(kind) == "string" and type(material) == "string" then
				local entry = Materials.ByKey[material]
				if not entry then
					fail(`Storefront/WrappingWall: {child.Name} names unknown material {material}`)
				elseif entry.Kind ~= kind then
					fail(`Storefront/WrappingWall: {child.Name} says {kind} but {material} is {entry.Kind}`)
				end
				onWall[material] = kind
				if child:IsA("BasePart") then
					table.insert(
						wallItems,
						{ Name = child.Name, Pos = pivot:Inverse() * child.CFrame.Position }
					)
				end
			end
		end
	end
	for _, key in Shop.Papers do
		if onWall[key] ~= "Paper" then
			fail(`Storefront/WrappingWall: no Paper part for {key} (Config/Shop.Papers)`)
		end
	end
	for _, key in Shop.Ribbons do
		if onWall[key] ~= "Ribbon" then
			fail(`Storefront/WrappingWall: no Ribbon part for {key} (Config/Shop.Ribbons)`)
		end
	end
	-- Prompt separation: wrapping wall rolls and spools must never stack at identical (X, Z) columns.
	local MIN_WALL_GAP = 3.5
	for i = 1, #wallItems do
		for j = i + 1, #wallItems do
			local a, b = wallItems[i], wallItems[j]
			local dx, dz = a.Pos.X - b.Pos.X, a.Pos.Z - b.Pos.Z
			local horiz = math.sqrt(dx * dx + dz * dz)
			if horiz < MIN_WALL_GAP - EPS then
				fail(
					`Storefront/WrappingWall: {a.Name} and {b.Name} are only {string.format("%.2f", horiz)} studs apart in (X, Z) (need >= {MIN_WALL_GAP})`
				)
			end
		end
	end

	-- Behind-counter walkway clearance: enough room (>= 4.0 studs) between WrapCounterTop and backroom partition
	-- so R15 avatars and co-op partners never wedge walking past the counter.
	local counterFolder = storefront:FindFirstChild("Counter")
	local structureFolder = storefront:FindFirstChild("Structure")
	local counterTop = if counterFolder then counterFolder:FindFirstChild("WrapCounterTop") else nil
	local partition = if structureFolder then structureFolder:FindFirstChild("PartitionLeft") else nil
	if counterTop and counterTop:IsA("BasePart") and partition and partition:IsA("BasePart") then
		local counterLocal = pivot:Inverse() * counterTop.CFrame.Position
		local partLocal = pivot:Inverse() * partition.CFrame.Position
		local counterBackZ = counterLocal.Z - counterTop.Size.Z / 2
		local partitionFrontZ = partLocal.Z + partition.Size.Z / 2
		local walkway = counterBackZ - partitionFrontZ
		if walkway < 4.0 - EPS then
			fail(
				`Storefront: behind-counter walkway is only {string.format("%.2f", walkway)} studs (need >= 4.0)`
			)
		end
		-- Customer queue stands in front of the counter in strictly increasing Z toward the entrance.
		local customerSpot = if markers then markers:FindFirstChild("CustomerSpot") else nil
		local queue1 = if markers then markers:FindFirstChild("Queue1") else nil
		local queue2 = if markers then markers:FindFirstChild("Queue2") else nil
		local queue3 = if markers then markers:FindFirstChild("Queue3") else nil
		local entrance = if markers then markers:FindFirstChild("Entrance") else nil
		local counterFrontZ = counterLocal.Z + counterTop.Size.Z / 2
		if customerSpot and queue1 and queue2 and queue3 and entrance then
			local zs = {
				(pivot:Inverse() * customerSpot.CFrame.Position).Z,
				(pivot:Inverse() * queue1.CFrame.Position).Z,
				(pivot:Inverse() * queue2.CFrame.Position).Z,
				(pivot:Inverse() * queue3.CFrame.Position).Z,
				(pivot:Inverse() * entrance.CFrame.Position).Z,
			}
			if zs[1] <= counterFrontZ then
				fail(
					`Storefront: CustomerSpot (Z {zs[1]}) must be in front of WrapCounterTop (Z {counterFrontZ})`
				)
			end
			for k = 2, #zs do
				if zs[k] <= zs[k - 1] then
					fail(
						"Storefront: CustomerSpot -> Queue1..3 -> Entrance must increase in Z toward the front door"
					)
				end
			end
		end
		local wrap1 = if markers then markers:FindFirstChild("WrapSpot") else nil
		local wrap2 = if markers then markers:FindFirstChild("WrapSpot2") else nil
		if wrap1 and wrap1:IsA("BasePart") and wrap2 and wrap2:IsA("BasePart") then
			local p1 = pivot:Inverse() * wrap1.CFrame.Position
			local p2 = pivot:Inverse() * wrap2.CFrame.Position
			local gap = math.sqrt((p1.X - p2.X) ^ 2 + (p1.Z - p2.Z) ^ 2)
			if gap < MIN_WALL_GAP - EPS then
				fail(
					`Storefront: WrapSpot and WrapSpot2 are only {string.format("%.2f", gap)} studs apart (need >= {MIN_WALL_GAP})`
				)
			end
		end
	end

	-- The building (not its markers, some of which stand on the sidewalk) fits its plot with its floor at the
	-- pivot, and the player spawns outside the front wall.
	local lo, hi = bounds(storefront, pivot:Inverse(), markers)
	if math.abs(lo.Y) > 0.5 + EPS and lo.Y < -1 - EPS then
		fail(`Storefront: reaches {lo.Y} below its pivot (the floor's top)`)
	end
	if plotSize then
		local halfX, halfZ = plotSize.X / 2, plotSize.Z / 2
		if
			lo.X < -halfX - EPS
			or hi.X > halfX + EPS
			or lo.Z < -halfZ - EPS
			or hi.Z > halfZ + FRONT_OVERHANG + EPS
		then
			fail(
				`Storefront: spans X {lo.X}..{hi.X}, Z {lo.Z}..{hi.Z}; the plot is {plotSize.X} × {plotSize.Z}`
			)
		end
	end
	local spawn = part(markers, "PlayerSpawn", "Storefront/Markers")
	if spawn then
		local at = pivot:Inverse() * spawn.CFrame.Position
		if at.Z <= hi.Z then
			fail(`Storefront: PlayerSpawn (Z {at.Z}) must be outside the front wall (Z {hi.Z})`)
		end
	end
end

-- Props --------------------------------------------------------------------------------------------------

local function prop(key: string, role: string?)
	local found = model("Props", key, false)
	if not found then
		return
	end
	local pivot = pivotOf(found)
	local lo, hi = bounds(found, pivot:Inverse())
	if math.abs(lo.Y) > EPS then
		fail(`Props/{key}: pivot must be at the bottom (lowest point is {lo.Y} from it)`)
	end
	if math.abs(lo.X + hi.X) > EPS or math.abs(lo.Z + hi.Z) > EPS then
		fail(`Props/{key}: pivot must be centred`)
	end
	if role then
		local tinted, trim = false, false
		for _, inst in found:GetDescendants() do
			if inst:IsA("BasePart") then
				if inst:GetAttribute("WrapRole") == role then
					tinted = true
				end
				if inst:GetAttribute("RollTrim") == true then
					trim = true
					if inst:GetAttribute("WrapRole") ~= nil then
						fail(`Props/{key}: trim must be separate from the customer's wrap colour`)
					end
				end
			end
		end
		if not tinted then
			fail(`Props/{key}: needs a part with WrapRole = "{role}"`)
		end
		if not trim then
			fail(`Props/{key}: needs a part with RollTrim = true`)
		end
	end
end

prop(CONFIG.CrateKey, nil)
for kind, key in CONFIG.RollKeys do
	prop(key, kind)
end

local decorKeys = { Decor.StorefrontHoliday, Decor.HollyLaneHoliday }
for _, upgrade in Shop.Upgrades.Order do
	local asset = (Shop.Upgrades :: any)[upgrade].Asset
	if asset then
		table.insert(decorKeys, asset)
	end
end
for _, key in decorKeys do
	local layer = model("Decor", key, false)
	if layer then
		if pivotOf(layer).Position.Magnitude > EPS then
			fail(`Decor/{key}: must share the storefront or street origin`)
		end
		local visible = 0
		for _, item in layer:GetDescendants() do
			if item:IsA("BasePart") then
				if item.CanQuery then
					fail(`Decor/{key}: {item.Name} blocks interaction raycasts`)
				end
				if item.Transparency < 1 then
					visible += 1
				end
			end
		end
		if visible == 0 then
			fail(`Decor/{key}: has no visible geometry`)
		end
	end
end

if #failures > 0 then
	error("Storefront contracts failed:\n  " .. table.concat(failures, "\n  "))
end
print("Storefront contracts: street, warehouse lots, shop markers, shelves, props and decor")
