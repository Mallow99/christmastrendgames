--!strict
-- The only way code reaches art. Templates live in ReplicatedStorage.Assets.<Kind>.<Key>, mapped from
-- assets/<Kind>/<Key>. Code may rely only on each kind's contract in docs/ASSETS.md, never on part names,
-- colours or positions inside the art, so a file can be swapped without touching code.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Kind =
	"Shop"
	| "Street"
	| "Props"
	| "Gifts"
	| "Parcels"
	| "Characters"
	| "Fixtures"
	| "Decor"
	| "Cosmetics"

local ROOT_NAME = "Assets"

local AssetRegistry = {}

local function kindFolder(kind: Kind, waitSeconds: number?): Instance?
	local root = ReplicatedStorage:FindFirstChild(ROOT_NAME)
	if not root and waitSeconds then
		root = ReplicatedStorage:WaitForChild(ROOT_NAME, waitSeconds)
	end
	if not root then
		return nil
	end
	local folder = root:FindFirstChild(kind)
	if not folder and waitSeconds then
		folder = root:WaitForChild(kind, waitSeconds)
	end
	return folder
end

-- Returns the template without copying it. Callers must not modify it.
function AssetRegistry.Find(kind: Kind, key: string, waitSeconds: number?): Model?
	local folder = kindFolder(kind, waitSeconds)
	if not folder then
		return nil
	end
	local template = folder:FindFirstChild(key)
	if not template and waitSeconds then
		template = folder:WaitForChild(key, waitSeconds)
	end
	if template and template:IsA("Model") then
		return template
	end
	return nil
end

-- Returns a fresh copy, or nil with a warning naming the expected path so a missing file is easy to find.
-- Without waitSeconds it never yields (server hooks must stay synchronous); clients pass a wait because
-- templates replicate after join.
function AssetRegistry.Clone(kind: Kind, key: string, waitSeconds: number?): Model?
	local template = AssetRegistry.Find(kind, key, waitSeconds)
	if not template then
		warn(`[AssetRegistry] Missing ReplicatedStorage.{ROOT_NAME}.{kind}.{key} (assets/{kind}/{key})`)
		return nil
	end
	return template:Clone()
end

-- Named Part inside a shop's Markers folder (see the Shop contract).
function AssetRegistry.Marker(shop: Model, name: string): BasePart?
	local markers = shop:FindFirstChild("Markers")
	local marker = if markers then markers:FindFirstChild(name) else nil
	if marker and marker:IsA("BasePart") then
		return marker
	end
	return nil
end

-- Parts a parcel wants recoloured, by WrapRole ("Paper" or "Ribbon").
function AssetRegistry.PartsWithRole(model: Model, role: string): { BasePart }
	local found = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:GetAttribute("WrapRole") == role then
			table.insert(found, descendant)
		end
	end
	return found
end

return table.freeze(AssetRegistry)
