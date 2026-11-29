--!strict
-- B9 shop kit inspection (Lune): checks Workspace.GiftShop built from assets/shop/ShopKit.model.json.
--
--   lune run tests/ShopKit [place.rbxl] [--report]
--
-- With no place argument it reads build/game.rbxl (what scripts/check.sh builds). If that place has no
-- Workspace.GiftShop yet, it builds a throwaway overlay in build/shopkit/ that maps the asset to
-- Workspace.GiftShop the same way default.project.json will. --report prints every marker's position
-- and facing relative to the shop pivot.
--
-- Everything is measured relative to the pivot (Floor.CFrame * Floor.PivotOffset), so the checks
-- still hold after the shop is moved with PivotTo.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

local PLOT_HALF = 7 -- the plot is 14 x 14 studs
local FLOOR_BOTTOM = -1
local ROOF_TOP = 10.5
local EPS = 1e-3
local FRAME_MIN_ASPECT = 16 / 9 -- narrowest landscape phone the framing must fit
local VIEW_CONE_DEGREES = 25 -- gift and customer must sit this close to the camera's centre line
local MAX_LIGHTS = 4 -- phone budget for the everyday shell
local CONTROL_BAND = 0.3 -- bottom share of the screen kept for the paper, ribbon and Wrap controls

local COMPONENTS = { "Wall", "Door", "Window", "Counter", "Lamp", "Sign", "Shelf", "Crate" }
local MARKERS = { "GiftZone", "CustomerSpot", "DisplayArea", "CameraAnchor", "PlayerSpot" }

-- docs/DESIGN.md art palette (0-255)
local PALETTE: { [string]: { number } } = {
	ivory = { 244, 231, 212 },
	ink = { 48, 39, 33 },
	walnut = { 107, 67, 56 },
	pine = { 40, 83, 76 },
	cranberry = { 172, 59, 71 },
	amber = { 232, 173, 84 },
}

local ASSET = "assets/shop/ShopKit.model.json"
local INTEGRATED_PLACE = "build/game.rbxl"
local OVERLAY_DIR = "build/shopkit"

local placePath: string? = nil
local report = false
for _, arg in process.args do
	if arg == "--report" then
		report = true
	else
		placePath = arg
	end
end

local failures = 0
local passes = 0

local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passes += 1
		print(string.format("PASS  %s", name))
	else
		failures += 1
		print(string.format("FAIL  %s%s", name, if detail then ": " .. detail else ""))
	end
end

local function fmt(v: any): string
	return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z)
end

local function loadShop(path: string): any
	local place = roblox.deserializePlace(fs.readFile(path))
	return place:GetService("Workspace"):FindFirstChild("GiftShop")
end

local shop: any = nil
if placePath then
	assert(fs.isFile(placePath), "place file not found: " .. placePath)
	shop = loadShop(placePath)
	print("Reading " .. placePath)
elseif fs.isFile(INTEGRATED_PLACE) and loadShop(INTEGRATED_PLACE) ~= nil then
	shop = loadShop(INTEGRATED_PLACE)
	print("Reading the integrated build " .. INTEGRATED_PLACE)
else
	-- Not mapped into default.project.json yet: build the same Workspace.GiftShop mapping on its own.
	fs.writeDir(OVERLAY_DIR)
	local project = OVERLAY_DIR .. "/overlay.project.json"
	local placeOut = OVERLAY_DIR .. "/overlay.rbxl"
	fs.writeFile(project, [[{
  "name": "ShopKitOverlay",
  "tree": {
    "$className": "DataModel",
    "Workspace": { "$className": "Workspace", "GiftShop": { "$path": "../../]] .. ASSET .. [[" } }
  }
}
]])
	local result = process.exec("rojo", { "build", project, "--output", placeOut })
	assert(result.ok, "rojo build of the overlay failed: " .. result.stderr .. result.stdout)
	shop = loadShop(placeOut)
	print("No GiftShop in " .. INTEGRATED_PLACE .. " yet; reading the overlay build " .. placeOut)
end

check("Workspace.GiftShop exists and is a Model", shop ~= nil and shop.ClassName == "Model")
if shop == nil or shop.ClassName ~= "Model" then
	process.exit(1)
end

-- Pivot -------------------------------------------------------------------
local primary = shop.PrimaryPart
check("GiftShop.PrimaryPart is GiftShop.Floor", primary ~= nil and primary == shop:FindFirstChild("Floor"))
local pivot = if primary then primary.CFrame * primary.PivotOffset else CFrame.new()
local pivotInv = pivot:Inverse()
check(
	"pivot sits on the floor's top centre and is upright",
	primary ~= nil
		and math.abs(pivot.UpVector.Y - 1) < EPS
		and (pivotInv * (primary.CFrame * Vector3.new(0, primary.Size.Y / 2, 0))).Magnitude < EPS,
	if primary then "pivot " .. fmt(pivot.Position) else "no PrimaryPart"
)

local function toLocal(cf: any): any
	return pivotInv * cf
end

-- Parts ---------------------------------------------------------------------
local markersFolder = shop:FindFirstChild("Markers")
local parts: { any } = {}
local geometry: { any } = {} -- visible parts (not markers, not invisible rig parts)
for _, inst in shop:GetDescendants() do
	if inst:IsA("BasePart") then
		table.insert(parts, inst)
		local isMarker = markersFolder ~= nil and inst:IsDescendantOf(markersFolder)
		if not isMarker and inst.Transparency < 1 then
			table.insert(geometry, inst)
		end
	end
end

-- Corners of a part's box in shop-local space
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

-- Axis-aligned bounds of a part, measured in some other box's frame
local function boundsIn(frameInv: any, part: any): (any, any)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, c in corners(part.CFrame, part.Size) do
		local p = frameInv * c
		lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
		hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
	end
	return lo, hi
end

check("shop has geometry", #geometry >= 40, string.format("%d visible parts", #geometry))

local unanchored = {}
for _, p in parts do
	if not p.Anchored then
		table.insert(unanchored, p:GetFullName())
	end
end
check("every BasePart is anchored", #unanchored == 0, table.concat(unanchored, ", "))

local outside = {}
for _, p in parts do
	local lo, hi = boundsIn(pivotInv, p)
	if
		lo.X < -PLOT_HALF - EPS
		or hi.X > PLOT_HALF + EPS
		or lo.Z < -PLOT_HALF - EPS
		or hi.Z > PLOT_HALF + EPS
		or lo.Y < FLOOR_BOTTOM - EPS
		or hi.Y > ROOF_TOP + EPS
	then
		table.insert(outside, string.format("%s %s..%s", p.Name, fmt(lo), fmt(hi)))
	end
end
check("everything fits the 14 x 14 plot (Y -1 to 10.5)", #outside == 0, table.concat(outside, "; "))

-- Movable as one unit: no joints, constraints or scripts that would fight PivotTo
local loose = {}
for _, inst in shop:GetDescendants() do
	if
		inst:IsA("JointInstance")
		or inst:IsA("Constraint")
		or inst:IsA("WeldConstraint")
		or inst:IsA("BaseScript")
		or inst:IsA("ModuleScript")
	then
		table.insert(loose, inst:GetFullName())
	end
end
check("no joints, constraints or scripts inside the asset", #loose == 0, table.concat(loose, ", "))

-- One shop per player: a clone must point at its own parts, not the template's
local copy = shop:Clone()
local copyOk = copy.PrimaryPart ~= nil and copy.PrimaryPart:IsDescendantOf(copy)
for _, child in copy:GetChildren() do
	if child.ClassName == "Model" and not (child.PrimaryPart and child.PrimaryPart:IsDescendantOf(child)) then
		copyOk = false
	end
end
check("a clone keeps PrimaryPart links inside itself", copyOk)
copy:Destroy()

-- Components ----------------------------------------------------------------
for _, name in COMPONENTS do
	local c = shop:FindFirstChild(name)
	local ok = c ~= nil
		and c.ClassName == "Model"
		and c.PrimaryPart ~= nil
		and c.PrimaryPart:IsDescendantOf(c)
	check(string.format("component %s is a Model with its own PrimaryPart", name), ok)
end

-- Markers -------------------------------------------------------------------
check("Markers folder exists", markersFolder ~= nil and markersFolder.ClassName == "Folder")
local m: { [string]: any } = {}
for _, name in MARKERS do
	local p = markersFolder and markersFolder:FindFirstChild(name)
	local ok = p ~= nil
		and p.ClassName == "Part"
		and p.Transparency == 1
		and p.CanCollide == false
		and p.CanTouch == false
		and p.CanQuery == false
		and p.CastShadow == false
		and p.Anchored == true
	check(string.format("marker %s is an invisible, non-colliding, non-query Part", name), ok)
	if p then
		m[name] = p
	end
end
if #MARKERS ~= (function()
	local n = 0
	for _ in m do
		n += 1
	end
	return n
end)() then
	print(string.format("\n%d passed, %d failed", passes, failures))
	process.exit(1)
end

-- Palette -------------------------------------------------------------------
local offPalette = {}
for _, p in geometry do
	local r, g, b = math.round(p.Color.R * 255), math.round(p.Color.G * 255), math.round(p.Color.B * 255)
	local found = false
	for _, c in PALETTE do
		if c[1] == r and c[2] == g and c[3] == b then
			found = true
			break
		end
	end
	if not found then
		table.insert(offPalette, string.format("%s (%d,%d,%d)", p:GetFullName(), r, g, b))
	end
end
check("every visible part uses a DESIGN.md palette colour", #offPalette == 0, table.concat(offPalette, "; "))

-- Light rig -----------------------------------------------------------------
local lights = {}
local shadowCaster = false
local cold = {}
for _, inst in shop:GetDescendants() do
	if inst:IsA("Light") then
		table.insert(lights, inst)
		if inst.Shadows then
			shadowCaster = true
		end
		local c = inst.Color
		if not (c.R >= c.G and c.G >= c.B and c.R - c.B >= 0.1) then
			table.insert(cold, inst:GetFullName())
		end
	end
end
check(
	string.format("light rig has 2 to %d lights", MAX_LIGHTS),
	#lights >= 2 and #lights <= MAX_LIGHTS,
	string.format("%d lights", #lights)
)
check("every light is warm (red >= green >= blue)", #cold == 0, table.concat(cold, ", "))
check("at least one light casts shadows", shadowCaster)

-- Camera framing ------------------------------------------------------------
local cam = m.CameraAnchor.CFrame
local fov = m.CameraAnchor:GetAttribute("FieldOfView") or 70
local halfV = math.rad(fov / 2)
local halfH = math.atan(math.tan(halfV) * FRAME_MIN_ASPECT)

local gift = m.GiftZone
local giftRest = gift.CFrame * Vector3.new(0, -gift.Size.Y / 2 + 1.2, 0) -- centre of a normal ~2.4-stud gift
local customer = m.CustomerSpot
local customerChest = customer.CFrame * Vector3.new(0, 0.5, 0)
local customerHead = customer.CFrame * Vector3.new(0, customer.Size.Y / 2 - 0.5, 0)
local player = m.PlayerSpot
local playerHead = player.CFrame * Vector3.new(0, player.Size.Y / 2 - 0.5, 0)

local function angleFromLook(point: any): number
	local dir = (point - cam.Position).Unit
	return math.deg(math.acos(math.clamp(dir:Dot(cam.LookVector), -1, 1)))
end

local function inFrame(point: any): (boolean, string)
	local rel = cam:PointToObjectSpace(point)
	local depth = -rel.Z
	if depth <= 0 then
		return false, "behind the camera"
	end
	local v = math.atan(math.abs(rel.Y) / depth)
	local h = math.atan(math.abs(rel.X) / depth)
	return v <= halfV and h <= halfH, string.format("h %.1f deg, v %.1f deg", math.deg(h), math.deg(v))
end

local giftAngle = angleFromLook(giftRest)
local customerAngle = angleFromLook(customerChest)
check(
	string.format("CameraAnchor looks toward the gift (within %d deg)", VIEW_CONE_DEGREES),
	giftAngle <= VIEW_CONE_DEGREES,
	string.format("%.1f deg", giftAngle)
)
check(
	string.format("CameraAnchor looks toward the customer (within %d deg)", VIEW_CONE_DEGREES),
	customerAngle <= VIEW_CONE_DEGREES,
	string.format("%.1f deg", customerAngle)
)
check("CameraAnchor is level (no roll)", math.abs(cam.RightVector.Y) < EPS)

local framePoints: { { name: string, point: any } } = {
	{ name = "gift", point = giftRest },
	{ name = "customer head", point = customerHead },
	{ name = "player head", point = playerHead },
}
for _, c in corners(gift.CFrame, gift.Size) do
	local rel = gift.CFrame:PointToObjectSpace(c)
	if rel.Y > 0 then
		table.insert(framePoints, { name = "teddy space top corner", point = c })
	end
end
local cropped = {}
for _, fp in framePoints do
	local ok, why = inFrame(fp.point)
	if not ok then
		table.insert(cropped, fp.name .. " (" .. why .. ")")
	end
end
check(
	string.format("gift, teddy space, customer and player fit a %d deg, 16:9 frame", fov),
	#cropped == 0,
	table.concat(cropped, "; ")
)

-- The gift and the customer's face must sit above the bottom control band
local function screenY(point: any): number
	local rel = cam:PointToObjectSpace(point)
	return (rel.Y / -rel.Z) / math.tan(halfV) -- -1 bottom edge, +1 top edge
end
local bandTop = -1 + 2 * CONTROL_BAND
local underBand = {}
for _, fp in { { "gift", giftRest }, { "customer head", customerHead } } do
	local y = screenY(fp[2])
	if y < bandTop then
		table.insert(underBand, string.format("%s at %.2f", fp[1], y))
	end
end
check(
	string.format("gift and customer head sit above the bottom %d%% control band", CONTROL_BAND * 100),
	#underBand == 0,
	table.concat(underBand, "; ")
)

-- Line of sight: segment vs oriented box (slab test in the box's frame)
local function segmentHitsBox(a: any, b: any, part: any): boolean
	local inv = part.CFrame:Inverse()
	local p0 = inv * a
	local p1 = inv * b
	local d = p1 - p0
	local h = part.Size / 2
	local tMin, tMax = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local o = (p0 :: any)[axis]
		local dir = (d :: any)[axis]
		local half = (h :: any)[axis]
		if math.abs(dir) < 1e-9 then
			if o < -half or o > half then
				return false
			end
		else
			local t1 = (-half - o) / dir
			local t2 = (half - o) / dir
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tMin = math.max(tMin, t1)
			tMax = math.min(tMax, t2)
			if tMin > tMax then
				return false
			end
		end
	end
	return true
end

local sightTargets: { { name: string, point: any } } = {
	{ name = "gift", point = giftRest },
	{ name = "customer chest", point = customerChest },
	{ name = "customer head", point = customerHead },
	{ name = "player head", point = playerHead },
}
-- the four upper corners of the gift volume, pulled in slightly
for _, c in corners(gift.CFrame, gift.Size * 0.9) do
	if gift.CFrame:PointToObjectSpace(c).Y > 0 then
		table.insert(sightTargets, { name = "teddy space top", point = c })
	end
end
local blocked = {}
for _, t in sightTargets do
	for _, p in geometry do
		if segmentHitsBox(cam.Position, t.point, p) then
			table.insert(blocked, t.name .. " by " .. p:GetFullName())
		end
	end
end
check(
	"the view from CameraAnchor to the gift, customer and player is clear",
	#blocked == 0,
	table.concat(blocked, "; ")
)

-- Clear volumes: nothing visible intrudes into the gift/teddy space or where people stand
local function intrusions(zone: any, shrink: number): { string }
	local hits = {}
	local inv = zone.CFrame:Inverse()
	local h = zone.Size / 2 - Vector3.new(shrink, shrink, shrink)
	for _, p in geometry do
		local lo, hi = boundsIn(inv, p)
		if lo.X < h.X and hi.X > -h.X and lo.Y < h.Y and hi.Y > -h.Y and lo.Z < h.Z and hi.Z > -h.Z then
			table.insert(hits, p:GetFullName())
		end
	end
	return hits
end
for _, name in { "GiftZone", "CustomerSpot", "PlayerSpot" } do
	local hits = intrusions(m[name], 0.02)
	check(string.format("%s volume is clear of geometry", name), #hits == 0, table.concat(hits, ", "))
end

-- The gift rests on the counter top
local counterTop = shop:FindFirstChild("Counter") and shop.Counter:FindFirstChild("Top")
if counterTop then
	local topY = (counterTop.CFrame * Vector3.new(0, counterTop.Size.Y / 2, 0)).Y
	local giftBottom = (gift.CFrame * Vector3.new(0, -gift.Size.Y / 2, 0)).Y
	local restLocal = counterTop.CFrame:PointToObjectSpace(gift.CFrame * Vector3.new(0, -gift.Size.Y / 2, 0))
	local onTop = math.abs(restLocal.X) <= counterTop.Size.X / 2
		and math.abs(restLocal.Z) <= counterTop.Size.Z / 2
	check(
		"GiftZone's bottom face rests on Counter.Top",
		math.abs(topY - giftBottom) < EPS and onTop,
		string.format("top %.2f, zone bottom %.2f", topY, giftBottom)
	)
	check(
		"GiftZone leaves room for an oversized teddy (at least 4 wide, 5.5 tall)",
		gift.Size.Y >= 5.5
			and math.min(gift.Size.X, gift.Size.Z) >= 3
			and math.max(gift.Size.X, gift.Size.Z) >= 4,
		fmt(gift.Size)
	)
else
	check("Counter.Top exists", false)
end

-- Spots stand on the floor and face sensibly
for _, name in { "CustomerSpot", "PlayerSpot" } do
	local p = m[name]
	local feet = toLocal(p.CFrame * CFrame.new(0, -p.Size.Y / 2, 0))
	check(
		string.format("%s stands on the floor, upright", name),
		math.abs(feet.Position.Y) < EPS and math.abs(p.CFrame.UpVector.Y - 1) < EPS,
		"feet " .. fmt(feet.Position)
	)
end
local towardGift = (giftRest - customer.CFrame.Position) * Vector3.new(1, 0, 1)
check("CustomerSpot faces the gift", customer.CFrame.LookVector:Dot(towardGift.Unit) > 0.7)
local playerToGift = (giftRest - player.CFrame.Position) * Vector3.new(1, 0, 1)
check("PlayerSpot faces the counter", player.CFrame.LookVector:Dot(playerToGift.Unit) > 0.7)

-- Report --------------------------------------------------------------------
if report then
	print("\nMarkers relative to the shop pivot (studs; facing = LookVector):")
	for _, name in MARKERS do
		local p = m[name]
		local l = toLocal(p.CFrame)
		print(
			string.format(
				"  %-13s pos %s  size %s  facing %s",
				name,
				fmt(l.Position),
				fmt(p.Size),
				fmt(l.LookVector)
			)
		)
	end
	print(string.format("  camera FieldOfView attribute: %s", tostring(fov)))
	print(
		string.format(
			"  gift %.1f deg and customer %.1f deg off the camera centre line",
			giftAngle,
			customerAngle
		)
	)
end

print(string.format("\n%d passed, %d failed", passes, failures))
if failures > 0 then
	process.exit(1)
end
