--!strict
-- Asset contracts from docs/ASSETS.md, checked on the built place so swapped-in art fails loudly:
-- every key the config names exists, every model pivots correctly, fits its envelope, is anchored and
-- script-free, parcels expose Paper and Ribbon parts, and fixtures and decor stay out of the shop's marker
-- volumes and camera sight lines.
--
--   lune run tests/Assets [place.rbxl] [--report]      (--report lists remaining placeholders)

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local Fixtures = require("../src/shared/Config/Fixtures")
local Recipes = require("../src/shared/Config/Recipes")
local Decor = require("../src/shared/Config/Decor")
local Tuning = require("../src/shared/Config/Tuning")
local Commerce = require("../src/shared/Contracts/MonetizationConfig")

local Vector3 = roblox.Vector3
local EPS = 1e-3
local PLOT_HALF = 7
local OUTDOOR_DEPTH = 7.5 -- how far decor may reach outside the window wall
local OUTDOOR_SINK = 2.5 -- how far below ground outdoor decor may reach
local CHARACTER_ENVELOPE = { X = 2, Y = 6, Z = 1 } -- half width, height, half depth

local placePath = [[C:\Users\poyob\Documents\NorthPoleExpress.rbxl]]
local report = false
for _, arg in process.args do
	if arg == "--report" then
		report = true
	else
		placePath = arg
	end
end
assert(fs.isFile(placePath), `place file not found: {placePath} (run rojo build -o "{placePath}" first)`)
local place = roblox.deserializePlace(fs.readFile(placePath))
local assets =
	assert(place:GetService("ReplicatedStorage"):FindFirstChild("Assets"), "ReplicatedStorage.Assets")

local failures: { string } = {}
local placeholders: { string } = {}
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

-- Bounds of every part of a model in the frame given by frameInv.
local function bounds(model: any, frameInv: any): (any, any)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			for _, c in corners(part.CFrame, part.Size) do
				local p = frameInv * c
				lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
				hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
			end
		end
	end
	return lo, hi
end

-- Contract shared by every kind. Returns the model if it is usable.
local function common(kind: string, key: string, collidable: boolean): any
	local folder = assets:FindFirstChild(kind)
	local model = if folder then folder:FindFirstChild(key) else nil
	if not model or model.ClassName ~= "Model" then
		fail(`{kind}/{key}: missing (assets/{kind}/{key})`)
		return nil
	end
	local primary = model.PrimaryPart
	if not primary or not primary:IsDescendantOf(model) then
		fail(`{kind}/{key}: needs a PrimaryPart inside the model`)
		return nil
	end
	for _, inst in model:GetDescendants() do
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
	if model:GetAttribute("Placeholder") == true then
		table.insert(placeholders, `{kind}/{key}`)
	end
	return model
end

-- The shop's markers define the gift envelope and the volumes fixtures must leave clear.
local shop = assets:FindFirstChild("Shop") and assets.Shop:FindFirstChild("GiftShop")
assert(shop and shop.PrimaryPart, "Shop/GiftShop with a PrimaryPart (tests/ShopKit checks it in detail)")
local shopPivotInv = pivotOf(shop):Inverse()
local giftZone = shop.Markers.GiftZone
local giftHalf = giftZone.Size / 2

local function fitsGiftZone(kind: string, key: string, model: any)
	local lo, hi = bounds(model, pivotOf(model):Inverse())
	if
		lo.X < -giftHalf.X - EPS
		or hi.X > giftHalf.X + EPS
		or lo.Z < -giftHalf.Z - EPS
		or hi.Z > giftHalf.Z + EPS
		or lo.Y < -EPS
		or hi.Y > giftZone.Size.Y + EPS
	then
		fail(
			string.format(
				"%s/%s: (%.2f, %.2f, %.2f)..(%.2f, %.2f, %.2f) exceeds GiftZone %s with the pivot at the bottom centre",
				kind,
				key,
				lo.X,
				lo.Y,
				lo.Z,
				hi.X,
				hi.Y,
				hi.Z,
				tostring(giftZone.Size)
			)
		)
	end
end

-- Gifts and parcels named by every recipe
local seenGift: { [string]: boolean } = {}
local seenParcel: { [string]: boolean } = {}
for _, recipe in Recipes.List do
	if not seenGift[recipe.Gift] then
		seenGift[recipe.Gift] = true
		local gift = common("Gifts", recipe.Gift, false)
		if gift then
			fitsGiftZone("Gifts", recipe.Gift, gift)
		end
	end
	if not seenParcel[recipe.Parcel] then
		seenParcel[recipe.Parcel] = true
		local parcel = common("Parcels", recipe.Parcel, false)
		if parcel then
			fitsGiftZone("Parcels", recipe.Parcel, parcel)
			local roles: { [string]: number } = {}
			for _, part in parcel:GetDescendants() do
				local role = part:GetAttribute("WrapRole")
				if role ~= nil then
					if role ~= "Paper" and role ~= "Ribbon" then
						fail(`Parcels/{recipe.Parcel}: {part.Name} has WrapRole {tostring(role)}`)
					end
					roles[role] = (roles[role] or 0) + 1
				end
			end
			if not roles.Paper or not roles.Ribbon then
				fail(`Parcels/{recipe.Parcel}: needs at least one WrapRole Paper and one Ribbon part`)
			end
		end
	end
end

-- The customer
local customer = common("Characters", "Customer", false)
if customer then
	local lo, hi = bounds(customer, pivotOf(customer):Inverse())
	local e = CHARACTER_ENVELOPE
	if lo.X < -e.X or hi.X > e.X or lo.Z < -e.Z or hi.Z > e.Z or lo.Y < -EPS or hi.Y > e.Y then
		fail("Characters/Customer: outside the 4 x 6 x 2 envelope with the pivot between the feet")
	end
end

-- Fixtures: authored in shop-local coordinates, inside the plot, out of the marker volumes and sight lines
local function overlapsBox(model: any, boxPart: any): boolean
	local inv = boxPart.CFrame:Inverse()
	local h = boxPart.Size / 2 - Vector3.new(0.02, 0.02, 0.02)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local lo = Vector3.new(math.huge, math.huge, math.huge)
			local hi = Vector3.new(-math.huge, -math.huge, -math.huge)
			for _, c in corners(part.CFrame, part.Size) do
				local p = inv * c
				lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
				hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
			end
			if lo.X < h.X and hi.X > -h.X and lo.Y < h.Y and hi.Y > -h.Y and lo.Z < h.Z and hi.Z > -h.Z then
				return true
			end
		end
	end
	return false
end
local function blocksSight(model: any, from: any, to: any): boolean
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local inv = part.CFrame:Inverse()
			local p0, p1 = inv * from, inv * to
			local d = p1 - p0
			local h = part.Size / 2
			local tMin, tMax = 0, 1
			local hit = true
			for _, axis in { "X", "Y", "Z" } do
				local o, dir, half = (p0 :: any)[axis], (d :: any)[axis], (h :: any)[axis]
				if math.abs(dir) < 1e-9 then
					if o < -half or o > half then
						hit = false
						break
					end
				else
					local t1, t2 = (-half - o) / dir, (half - o) / dir
					if t1 > t2 then
						t1, t2 = t2, t1
					end
					tMin, tMax = math.max(tMin, t1), math.min(tMax, t2)
					if tMin > tMax then
						hit = false
						break
					end
				end
			end
			if hit then
				return true
			end
		end
	end
	return false
end

local camera = shop.Markers.CameraAnchor.CFrame.Position
local sightTargets = {
	giftZone.CFrame * Vector3.new(0, -giftHalf.Y + 1.2, 0),
	shop.Markers.CustomerSpot.CFrame * Vector3.new(0, 2, 0),
}
-- Fixtures and decor layers are both authored in shop-local coordinates and share these rules.
type Box = { MinX: number, MaxX: number, MinY: number, MinZ: number, MaxZ: number }
local PLOT_BOX: Box = { MinX = -PLOT_HALF, MaxX = PLOT_HALF, MinY = -1, MinZ = -PLOT_HALF, MaxZ = PLOT_HALF }
-- Decor may also dress the outdoor strip seen through the window (the -X side), within this plot's own band
-- of the row (plots line up along Z, Tuning.World.PlotSpacing apart), so neighbouring layers never overlap.
local DECOR_BOX: Box = {
	MinX = -PLOT_HALF - OUTDOOR_DEPTH,
	MaxX = PLOT_HALF,
	MinY = -OUTDOOR_SINK, -- snow banks may sink into the outdoor ground
	MinZ = -Tuning.World.PlotSpacing / 2,
	MaxZ = Tuning.World.PlotSpacing / 2,
}
local function checkShopLayer(kind: string, key: string, collidable: boolean, box: Box)
	local model = common(kind, key, collidable)
	if not model then
		return
	end
	local name = `{kind}/{key}`
	local offset = shopPivotInv * pivotOf(model)
	if offset.Position.Magnitude > EPS then
		fail(`{name}: pivot must sit at the shop pivot (author it in shop coordinates)`)
	end
	local lo, hi = bounds(model, shopPivotInv)
	if lo.X < box.MinX or hi.X > box.MaxX or lo.Z < box.MinZ or hi.Z > box.MaxZ or lo.Y < box.MinY then
		fail(`{name}: leaves its allowed area (X {box.MinX}..{box.MaxX}, Z {box.MinZ}..{box.MaxZ})`)
	end
	for _, marker in { "GiftZone", "CustomerSpot", "PlayerSpot" } do
		if overlapsBox(model, shop.Markers[marker]) then
			fail(`{name}: intrudes into {marker}`)
		end
	end
	for _, target in sightTargets do
		if blocksSight(model, camera, target) then
			fail(`{name}: blocks the camera's view of the gift or customer`)
		end
	end
end
for _, fixture in Fixtures.Ladder do
	checkShopLayer("Fixtures", fixture.Asset, true, PLOT_BOX)
end
checkShopLayer("Decor", Decor.Holiday, false, DECOR_BOX)

local aurora = Commerce.TrainLiveries[Commerce.AuroraLineId]
local locomotive =
	common("Cosmetics", assert(aurora.PreviewModel, "Aurora requires a locomotive preview"), false)
local lantern = common("Cosmetics", assert(aurora.LanternModel, "Aurora requires a lantern model"), false)
if locomotive then
	local lo, hi = bounds(locomotive, pivotOf(locomotive):Inverse())
	local size = hi - lo
	if size.X > 12 or size.Y > 16 or size.Z > 32 then
		fail("Aurora locomotive exceeds the preview envelope")
	end
end
if lantern then
	local pivot = pivotOf(lantern)
	local lo, hi = bounds(lantern, pivot:Inverse())
	local size = hi - lo
	if pivot.Position.Magnitude > EPS or size.X > 1.25 or size.Y > 2 or size.Z > 1.25 then
		fail("Aurora lantern exceeds the grip pivot or envelope")
	end
	for _, part in lantern:GetDescendants() do
		if part:IsA("BasePart") and (part.CanTouch or part.CanQuery) then
			fail(`Aurora lantern {part.Name} must not touch or query`)
		end
	end
end

if report then
	print(`Placeholders still to replace ({#placeholders}):`)
	table.sort(placeholders)
	for _, name in placeholders do
		print("  " .. name)
	end
end
if #failures > 0 then
	for _, message in failures do
		print("FAIL  " .. message)
	end
	process.exit(1)
end
print(
	`Asset contracts passed for configured gifts, parcels, customers, fixtures, decor and cosmetics ({#placeholders} placeholders)`
)
