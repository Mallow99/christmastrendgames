--!strict
-- Swaps uploaded Blender meshes in for the Part-built bodies (AssetIds.Meshes). Models are fetched once with
-- InsertService (assets owned by the experience's creator) in the background at server start and cached; until
-- one has arrived (or if its id is 0, or the load fails) the Part-built body is used unchanged, so a missing or
-- broken upload can never break a run.
--
-- Contract for an uploaded model (tools/blender/*.py): one MeshPart per coloured piece, plus a tiny part named
-- "Pivot" at the design origin (chassis centre for cars). Apply() pivots a clone onto `root`, welds every piece to
-- it (massless, no collision, no queries), and makes the Part body invisible except the parts gameplay needs to
-- see (prompts, seats, gauges, the furnace mouth) — hidden parts keep their collision, sounds and emitters.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetIds = require(ReplicatedStorage.Contracts.AssetIds)
local BuildUtil = require(script.Parent.BuildUtil)

local MeshLoader = {}

local cache: { [string]: Model } = {}
local loading: { [string]: boolean } = {}

-- Part-body pieces that stay visible under a mesh (they are interactive or carry readable text).
local KEEP_VISIBLE: { [string]: boolean } = {
	Chassis = true,
	FurnaceMouth = true,
	Furnace = true,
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
	RoofLadder = true,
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

local function hasInteraction(part: BasePart): boolean
	return part:FindFirstChildOfClass("ProximityPrompt") ~= nil
		or part:IsA("Seat")
		or part:FindFirstChildOfClass("SurfaceGui") ~= nil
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
	mesh.PrimaryPart = pivot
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
			if factor < 0.01 or factor > 100 then
				mesh:Destroy()
				return false
			end
			mesh:ScaleTo(mesh:GetScale() * factor)
		end
		if size.X > size.Z then
			-- Imported lying across the line: turn it a quarter so it runs along local Z.
			pivot.PivotOffset = pivot.PivotOffset * CFrame.Angles(0, math.pi / 2, 0)
		end
	end
	mesh:PivotTo(root.CFrame)
	local expectedZ = AUTHORED_CENTER_Z[key]
	if expectedZ then
		local box = mesh:GetBoundingBox()
		local centre = root.CFrame:PointToObjectSpace(box.Position)
		if math.abs(centre.Z) > 0.5 and math.sign(centre.Z) ~= math.sign(expectedZ) then
			pivot.PivotOffset = pivot.PivotOffset * CFrame.Angles(0, math.pi, 0)
			mesh:PivotTo(root.CFrame)
		end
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
		if part:IsA("BasePart") and not KEEP_VISIBLE[part.Name] and not hasInteraction(part) then
			part.Transparency = 1
		end
	end
	mesh.Parent = model
	model:SetAttribute("MeshBody", key)
	return true
end

return MeshLoader
