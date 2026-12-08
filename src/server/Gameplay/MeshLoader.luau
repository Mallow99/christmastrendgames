--!strict
-- Swaps uploaded Blender meshes in for the Part-built bodies (AssetIds.Meshes). Models are fetched once with
-- InsertService (assets owned by the experience's creator) in the background at server start and cached; until
-- one has arrived (or if its id is 0, or the load fails) the Part-built body is used unchanged, so a missing or
-- broken upload can never break a run.
--
-- Contract for an uploaded model (tools/blender/*.py): one MeshPart per coloured piece, plus a tiny part named
-- "Pivot" at the design origin (chassis centre for cars). Apply() pivots a clone onto `root`, welds every piece to
-- it (massless, no collision, no queries), and makes the Part body invisible except the parts gameplay needs to
-- see (prompts, seats, gauges, the furnace mouth) — hidden parts keep their sounds and emitters.
--
-- Collision follows what you see (Dec 5: the sleigh kept the steam locomotive's invisible boiler, cab walls and roof,
-- so the crew walked into air and through the sleigh's sides). For a mesh with a PROFILE, the hidden Part body
-- stops colliding (except the chassis floor and the gangways), and plain invisible boxes are built over the mesh's
-- own walls, benches and roof. The mesh is also fitted inside its car's length so neighbours never overlap, and if
-- it lands wrong (floor not on the car floor, not running along the car) it is dropped and the Part body stays.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
local BuildUtil = require(script.Parent.BuildUtil)
local ExpressConfig = require(script.Parent.ExpressConfig)

local MeshLoader = {}

local cache: { [string]: Model? } = {}
local loading: { [string]: boolean } = {}

-- Part-body pieces that stay visible under a mesh (they are interactive or carry readable text).
local KEEP_VISIBLE: { [string]: boolean } = {
	Chassis = true,
	FurnaceMouth = true,
	Furnace = true,
	FurnaceHopper = true,
	ThrottleUp = true,
	ThrottleDown = true,
	HornCord = true,
	HeadlightSwitch = true,
	DashboardConsole = true,
	FuelGauge = true,
	SpeedGauge = true,
	DistanceGauge = true,
	TimeGauge = true,
	DriverSeat = true,
	DriverSeatBack = true,
	DriverSeatPedestal = true,
	Bench = true,
	Lamp = true,
	SteelShutter = true,
}

-- Overall length (studs, nose to tail) each Blender model was authored at. The importer can change units or
-- swap axes, so Apply measures the clone and fits it back to this length; if it can't, it keeps the Parts.
local AUTHORED_LENGTH: { [string]: number } = {
	Locomotive = 36.3,
	SantaSleigh = 41.96, -- sleigh + reindeer team (tools/blender/sleigh.py prints SLEIGH_LENGTH)
	Sleigh_PassengerCar = 30.55,
	Sleigh_Caboose = 22.33,
}

-- Where each model's bounding-box centre sits along the car (local Z, + = front) as authored. The sleigh's
-- reindeer team and the locomotive's cowcatcher make both front-heavy, so a centre on the wrong side means the
-- importer turned the model around: Apply spins it 180 degrees.
local AUTHORED_CENTER_Z: { [string]: number } = {
	Locomotive = 1.0,
	SantaSleigh = 3.4,
}

local function meshIds(): { [string]: number }
	local ids = (AssetIds :: any).Meshes
	return if type(ids) == "table" then ids else {}
end

function MeshLoader.Preload()
	for key, id in meshIds() do
		if type(id) == "number" and id > 0 and not cache[key] and not loading[key] then
			loading[key] = true
			task.spawn(function()
				local ok, result = pcall(function()
					return game:GetService("InsertService"):LoadAsset(id)
				end)
				loading[key] = nil
				if not ok or not result then
					-- print, not warn: a missing mesh is a soft fallback, not an error.
					print(`[MeshLoader] {key} ({id}) not loaded, keeping Parts: {result}`)
					return
				end
				-- LoadAsset wraps the asset in a Model; unwrap a single inner Model if there is one.
				local model = result :: Model
				local inner = model:FindFirstChildOfClass("Model")
				if inner and #model:GetChildren() == 1 then
					model = inner
				end
				cache[key] = model
			end)
		end
	end
end

function MeshLoader.Has(key: string): boolean
	return cache[key] ~= nil
end

-- Tests stand in for InsertService with a model built from tools/blender piece bounds.
function MeshLoader.Prime(key: string, model: Model?)
	cache[key] = model
end

-- Per mesh: the piece that must sit on the car floor, the pieces that get a collider (base names, before Blender's
-- ".001" suffixes), colliders raised to head height (so nobody steps over the sleigh's front into the reindeer),
-- and whether the mesh may run past the car's front (the lead sleigh's reindeer team).
type Profile = {
	floor: string,
	colliders: { string },
	raise: { [string]: number }?,
	aisle: { [string]: number }?,
	lead: boolean?,
}

-- Width (studs) of the walkway kept open through the middle of a full-width piece's collider. Playtest: the
-- sleigh's rear bench back and the caboose's platform rail walled off the cars behind them.
local AISLE_WIDTH = 4.2

local PROFILES: { [string]: Profile } = {
	SantaSleigh = {
		floor = "SleighFloor",
		colliders = { "SleighSide", "SleighFront", "BenchBack", "Bench", "SantaSack", "SackGift" },
		raise = { SleighFront = 7.3 },
		aisle = { BenchBack = AISLE_WIDTH, Bench = AISLE_WIDTH },
		lead = true,
	},
	Sleigh_PassengerCar = {
		floor = "CarriageFloor",
		colliders = { "CarriageSide", "CanopyPost", "Canopy" },
	},
	Sleigh_Caboose = {
		floor = "CarriageFloor",
		colliders = { "CarriageSide", "CanopyPost", "Canopy", "PlatformRail", "PlatformPost" },
		aisle = { PlatformRail = AISLE_WIDTH },
	},
}
MeshLoader.Profiles = PROFILES

-- Part-body pieces that keep colliding under a profiled mesh: the floor everyone stands on and the plates
-- between cars.
local KEEP_COLLIDING: { [string]: boolean } = { Chassis = true, Gangway = true }
-- Part-body pieces that hide under a profiled mesh even though they carry text: the locomotive's nameplates stand
-- just outside its cab walls, through the sleigh's sides.
local HIDE_UNDER_MESH: { [string]: boolean } = { Chassis = true, NamePlate = true, Nameplate = true }

local function baseName(name: string): string
	return (string.gsub(name, "[%.%d]+$", ""))
end

type Swatch = { color: Color3, material: Enum.Material }

local PIECE_SWATCHES: { [string]: Swatch } = {
	SleighRed = { color = Color3.fromRGB(168, 13, 18), material = Enum.Material.SmoothPlastic },
	White = { color = Color3.fromRGB(242, 242, 242), material = Enum.Material.SmoothPlastic },
	DeepRed = { color = Color3.fromRGB(87, 8, 13), material = Enum.Material.SmoothPlastic },
	Gold = { color = Color3.fromRGB(242, 184, 56), material = Enum.Material.Metal },
	Velvet = { color = Color3.fromRGB(26, 82, 41), material = Enum.Material.Fabric },
	Wood = { color = Color3.fromRGB(84, 51, 28), material = Enum.Material.WoodPlanks },
	Fur = { color = Color3.fromRGB(107, 69, 38), material = Enum.Material.SmoothPlastic },
	Belly = { color = Color3.fromRGB(219, 194, 153), material = Enum.Material.SmoothPlastic },
	Antler = { color = Color3.fromRGB(199, 168, 115), material = Enum.Material.Wood },
	NoseGlow = { color = Color3.fromRGB(255, 20, 13), material = Enum.Material.Neon },
	Hoof = { color = Color3.fromRGB(20, 15, 13), material = Enum.Material.SmoothPlastic },
	Black = { color = Color3.fromRGB(13, 13, 15), material = Enum.Material.Metal },
	Iron = { color = Color3.fromRGB(33, 36, 41), material = Enum.Material.Metal },
	Snow = { color = Color3.fromRGB(237, 242, 250), material = Enum.Material.Snow },
	Sack = { color = Color3.fromRGB(140, 97, 51), material = Enum.Material.Fabric },
	Lamp = { color = Color3.fromRGB(255, 199, 102), material = Enum.Material.Neon },
}

local EXACT_PIECE_PALETTE: { [string]: string } = {
	SleighSide = "SleighRed",
	SleighFront = "SleighRed",
	CarriageSide = "SleighRed",
	SackGift0 = "SleighRed",
	Trace = "SleighRed",
	LeadTrace = "SleighRed",
	SackTie = "DeepRed",
	SideTrim = "Gold",
	SideTrimLow = "Gold",
	FrontTrim = "Gold",
	Filigree = "Gold",
	FiligreeStud = "Gold",
	BenchStud = "Gold",
	SackGift2 = "Gold",
	RunnerKnob = "Gold",
	RunnerStrut = "Gold",
	SingleTree = "Gold",
	CanopyPost = "Gold",
	Valance = "Gold",
	PlatformRail = "Gold",
	PlatformPost = "Gold",
	Bench = "Velvet",
	BenchBack = "Velvet",
	SackGift1 = "Velvet",
	SleighFloor = "Wood",
	CarriageFloor = "Wood",
	RudolphNose = "NoseGlow",
	Runner = "Black",
	RunnerCurl = "Black",
	StovePipe = "Iron",
	StoveCap = "Iron",
	CanopySnow = "Snow",
	SantaSack = "Sack",
	Lantern = "Lamp",
}

local SUFFIX_PALETTE: { { suffix: string, key: string } } = {
	{ suffix = "Collar", key = "SleighRed" },
	{ suffix = "Saddle", key = "SleighRed" },
	{ suffix = "Bell", key = "Gold" },
	{ suffix = "Body", key = "Fur" },
	{ suffix = "Leg", key = "Fur" },
	{ suffix = "Neck", key = "Fur" },
	{ suffix = "Head", key = "Fur" },
	{ suffix = "Ear", key = "Fur" },
	{ suffix = "Belly", key = "Belly" },
	{ suffix = "Tail", key = "Belly" },
	{ suffix = "Snout", key = "Belly" },
	{ suffix = "Antler", key = "Antler" },
	{ suffix = "Tine", key = "Antler" },
	{ suffix = "Hoof", key = "Hoof" },
	{ suffix = "Nose", key = "Hoof" },
	{ suffix = "Eye", key = "Black" },
}

local function swatchForPiece(fullName: string): Swatch?
	local base = baseName(fullName)
	local exact = EXACT_PIECE_PALETTE[base]
	if exact then
		return PIECE_SWATCHES[exact]
	end
	if base == "Canopy" then
		local idx = tonumber(string.match(fullName, "%.(%d+)$")) or 0
		return PIECE_SWATCHES[if idx % 2 == 1 then "White" else "SleighRed"]
	end
	if string.match(base, "^Reindeer%d+") or string.match(base, "^Rudolph") then
		for _, entry in SUFFIX_PALETTE do
			if string.sub(base, -#entry.suffix) == entry.suffix then
				return PIECE_SWATCHES[entry.key]
			end
		end
	end
	return nil
end

local function isDefaultGrey(color: any): boolean
	if typeof(color) ~= "Color3" then
		return false
	end
	return math.abs(color.R - 163 / 255) < 0.03
		and math.abs(color.G - 162 / 255) < 0.03
		and math.abs(color.B - 165 / 255) < 0.03
end

local function applyPiecePalette(mesh: Model, pivot: BasePart)
	for _, descendant in mesh:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= pivot then
			local hasAppearance = descendant:FindFirstChildOfClass("SurfaceAppearance") ~= nil
			local hasTexture = descendant:IsA("MeshPart") and descendant.TextureID ~= ""
			if not hasAppearance and not hasTexture and isDefaultGrey(descendant.Color) then
				local swatch = swatchForPiece(descendant.Name)
				if swatch then
					descendant.Color = swatch.color
					descendant.Material = swatch.material
				end
			end
		end
	end
end

local function hasInteraction(part: BasePart): boolean
	return part:FindFirstChildOfClass("ProximityPrompt") ~= nil
		or part:IsA("Seat")
		or part:FindFirstChildOfClass("SurfaceGui") ~= nil
end

-- Axis-aligned bounds of `parts` in `frame`'s space.
local function boundsIn(frame: CFrame, parts: { BasePart }): (Vector3, Vector3)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, part in parts do
		local half = part.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local corner = frame:PointToObjectSpace(
						part.CFrame:PointToWorldSpace(Vector3.new(sx * half.X, sy * half.Y, sz * half.Z))
					)
					lo = lo:Min(corner)
					hi = hi:Max(corner)
				end
			end
		end
	end
	return lo, hi
end

local function meshPieces(mesh: Model, pivot: BasePart): { BasePart }
	local list = {}
	for _, descendant in mesh:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= pivot then
			table.insert(list, descendant)
		end
	end
	return list
end

-- Fits a profiled mesh to its car: the whole mesh inside the car's length plus half the coupling gap at each end
-- (the lead sleigh only at the rear), centred, shrunk if it is still too long. Returns false if it lands wrong.
local function fitToCar(
	mesh: Model,
	pivot: BasePart,
	root: BasePart,
	turn: CFrame,
	profile: Profile,
	key: string
): boolean
	local limit = root.Size.Z / 2 + ExpressConfig.Train.CouplingGap / 2 - 0.05
	local pieces = meshPieces(mesh, pivot)
	local lo, hi = boundsIn(root.CFrame, pieces)
	if hi.Z - lo.Z < hi.X - lo.X then
		print(`[MeshLoader] {key} does not run along the car, keeping Parts`)
		return false
	end
	if profile.lead then
		if lo.Z < -limit then
			mesh:PivotTo(root.CFrame * CFrame.new(0, 0, -limit - lo.Z) * turn)
		end
	else
		local reach = (hi.Z - lo.Z) / 2
		if reach > limit then
			mesh:ScaleTo(mesh:GetScale() * (limit / reach))
			mesh:PivotTo(root.CFrame * turn)
			lo, hi = boundsIn(root.CFrame, pieces)
		end
		mesh:PivotTo(root.CFrame * CFrame.new(0, 0, -(lo.Z + hi.Z) / 2) * turn)
	end
	-- The floor piece must sit on the car floor (the chassis top), or riders would float or sink.
	local floor: BasePart? = nil
	for _, piece in pieces do
		if baseName(piece.Name) == profile.floor then
			floor = piece
		end
	end
	if not floor then
		print(`[MeshLoader] {key} has no {profile.floor} piece, keeping Parts`)
		return false
	end
	local _, floorTop = boundsIn(root.CFrame, { floor })
	local chassisTop = root.Size.Y / 2
	if math.abs(floorTop.Y - chassisTop) > 0.8 then
		print(`[MeshLoader] {key} floor at {floorTop.Y} instead of {chassisTop}, keeping Parts`)
		return false
	end
	return true
end

-- Invisible boxes over the mesh's walls, benches and roof, welded to the car.
local function buildColliders(
	model: Model,
	mesh: Model,
	pivot: BasePart,
	root: BasePart,
	profile: Profile
): number
	local wanted: { [string]: boolean } = {}
	for _, name in profile.colliders do
		wanted[name] = true
	end
	local folder = Instance.new("Folder")
	folder.Name = "MeshColliders"
	local count = 0
	for _, piece in meshPieces(mesh, pivot) do
		local name = baseName(piece.Name)
		if wanted[name] then
			local lo, hi = boundsIn(root.CFrame, { piece })
			local top = profile.raise and profile.raise[name]
			if top and hi.Y < top then
				hi = Vector3.new(hi.X, top, hi.Z)
			end
			-- A piece that spans the car's centre line gets an aisle cut through it: two boxes, one each side.
			local gap = profile.aisle and profile.aisle[name]
			local spans: { { number } } = { { lo.X, hi.X } }
			if gap and lo.X < -gap / 2 and hi.X > gap / 2 then
				spans = { { lo.X, -gap / 2 }, { gap / 2, hi.X } }
			end
			for _, span in spans do
				local boxLo = Vector3.new(span[1], lo.Y, lo.Z)
				local boxHi = Vector3.new(span[2], hi.Y, hi.Z)
				local collider = BuildUtil.Part({
					Name = `Collider_{name}`,
					Size = (boxHi - boxLo):Max(Vector3.new(0.2, 0.2, 0.2)),
					CFrame = root.CFrame * CFrame.new((boxLo + boxHi) / 2),
					Transparency = 1,
					Anchored = false,
					CanCollide = true,
					CanQuery = true,
					CanTouch = false,
					Massless = true,
					CastShadow = false,
					Parent = folder,
				})
				BuildUtil.Weld(root, collider, "MeshColliderWeld")
				count += 1
			end
		end
	end
	folder.Parent = model
	return count
end

-- Dresses `model` (whose PrimaryPart is `root`) in the cached mesh for `key`. Returns true if a mesh was applied.
function MeshLoader.Apply(model: Model, key: string): boolean
	local source = cache[key]
	local root = model.PrimaryPart
	if not source or not root then
		return false
	end
	local mesh = source:Clone()
	mesh.Name = "MeshBody"
	local pivot = mesh:FindFirstChild("Pivot", true)
	if not pivot or not pivot:IsA("BasePart") then
		mesh:Destroy()
		return false -- no origin marker: can't place it safely
	end
	-- Uploaded FBX Pivot parts can carry a Blender 90-degree X rotation while the MeshParts are already upright.
	-- Strip Pivot's rotation so PivotTo() aligns position without pitching the whole model vertically.
	pivot.CFrame = CFrame.new(pivot.Position)
	pcall(function()
		(pivot :: any).PivotOffset = CFrame.new()
	end)
	mesh.PrimaryPart = pivot
	-- How the mesh's own frame turns onto the car's (a quarter if it was imported across the line, half if back to
	-- front).
	local turn = CFrame.new()
	-- Fit: the longest horizontal extent should be the authored length, running along the car (local Z).
	local authored = AUTHORED_LENGTH[key]
	if authored then
		mesh:PivotTo(CFrame.new())
		local size = mesh:GetExtentsSize()
		local long = math.max(size.X, size.Z)
		if long <= 0 then
			mesh:Destroy()
			return false
		end
		local factor = authored / long
		if math.abs(factor - 1) > 0.05 then
			if factor < 0.001 or factor > 100 then
				mesh:Destroy()
				return false
			end
			mesh:ScaleTo(mesh:GetScale() * factor)
		end
		if size.X > size.Z then
			-- Imported lying across the line: turn it a quarter so it runs along local Z.
			turn = CFrame.Angles(0, math.pi / 2, 0)
		end
	end
	mesh:PivotTo(root.CFrame * turn)
	local expectedZ = AUTHORED_CENTER_Z[key]
	if expectedZ then
		local box = mesh:GetBoundingBox()
		local centre = root.CFrame:PointToObjectSpace(box.Position)
		if math.abs(centre.Z) > 0.5 and math.sign(centre.Z) ~= math.sign(expectedZ) then
			turn = turn * CFrame.Angles(0, math.pi, 0)
			mesh:PivotTo(root.CFrame * turn)
		end
	end
	local profile = PROFILES[key]
	if profile and not fitToCar(mesh, pivot, root, turn, profile, key) then
		mesh:Destroy()
		return false
	end
	for _, descendant in mesh:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Massless = true
			if descendant == pivot then
				descendant.Transparency = 1
			end
			BuildUtil.Weld(root, descendant, "MeshWeld")
		end
	end
	for _, part in model:GetDescendants() do
		local hideAnyway = profile ~= nil and HIDE_UNDER_MESH[part.Name] == true
		if part:IsA("BasePart") and (hideAnyway or not hasInteraction(part)) then
			-- Under a profiled mesh the chassis hides too: the mesh has its own floor (the chassis still carries
			-- everyone, invisibly).
			local keep = KEEP_VISIBLE[part.Name] and not hideAnyway
			if not keep then
				part.Transparency = 1
				if profile and not KEEP_COLLIDING[part.Name] then
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
				end
			end
		end
	end
	applyPiecePalette(mesh, pivot)
	mesh.Parent = model
	if profile then
		buildColliders(model, mesh, pivot, root, profile)
	end
	model:SetAttribute("MeshBody", key)
	return true
end

return MeshLoader
