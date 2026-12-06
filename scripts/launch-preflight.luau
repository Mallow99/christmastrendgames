--!strict
-- Run from the repository root with lune run scripts/launch-preflight.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local Roblox = require("@lune/roblox")
local AssetIds = require("../src/shared/Contracts/AssetIds")
local Commerce = require("../src/shared/Contracts/MonetizationConfig")
local Social = require("../src/shared/Contracts/SocialConfig")

-- Load the same server config Studio uses, with Lune providing Roblox data types.
local environment =
	{ Color3 = Roblox.Color3, Enum = Roblox.Enum, Vector2 = Roblox.Vector2, Vector3 = Roblox.Vector3 }
local routePath = "src/server/Gameplay/RouteConfig.luau"
local route = luau.load(fs.readFile(routePath), { debugName = routePath, environment = environment })()
local routeModule = {}
local configPath = "src/server/Gameplay/ExpressConfig.luau"
local express = luau.load(fs.readFile(configPath), {
	debugName = configPath,
	environment = {
		Color3 = Roblox.Color3,
		Enum = Roblox.Enum,
		Vector3 = Roblox.Vector3,
		script = { Parent = { RouteConfig = routeModule } },
		require = function(target: any): any
			assert(target == routeModule, "launch preflight only resolves ExpressConfig's RouteConfig")
			return route
		end,
	},
})()

local issues = 0
local function report(passed: boolean, label: string, detail: string)
	print(string.format("[%s] %s - %s", if passed then "PASS" else "FIX", label, detail))
	if not passed then
		issues += 1
	end
end

local function checkId(label: string, id: number)
	report(id > 0 and id < math.huge and id % 1 == 0, label, tostring(id))
end

local function checkOffers<T>(
	label: string,
	offers: { [string]: T },
	getId: (T) -> number,
	receiptOnly: { [string]: boolean }
)
	local keys: { string } = {}
	for key in offers do
		table.insert(keys, key)
	end
	table.sort(keys)

	for _, key in keys do
		local id = getId(offers[key])
		local name = label .. "." .. key
		if id == 0 and receiptOnly[key] then
			print(string.format("[INFO] %s - 0 is allowed for this legacy receipt", name))
		else
			checkId(name, id)
		end
	end
end

print("North Pole Express launch preflight")
print("\nMonetizationConfig.luau")
checkOffers("Gamepasses", Commerce.Gamepasses, function(pass: Commerce.Pass)
	return pass.Id
end, {})
checkOffers("DevProducts", Commerce.DevProducts, function(product: Commerce.Product)
	return product.Id
end, { StarterPack = true, AdventEarly = true })

print("\nOther launch settings")
checkId("SocialConfig.GroupId", Social.GroupId)
checkId("AssetIds.LobbyMusic", AssetIds.LobbyMusic)
report(
	express.Debug.CreatorCommands == false,
	"ExpressConfig.Debug.CreatorCommands",
	tostring(express.Debug.CreatorCommands)
)

print("\nManual launch checks")
print(
	"- Upload the store icon and thumbnails, and check maturity and private server settings in Creator Hub."
)
print("- Run a two-player co-op and physical phone pass in a private published copy.")
print("- Verify live analytics, favorites, receipts, and uploaded asset permissions in that copy.")

if issues > 0 then
	print(string.format("\nLaunch configuration needs %d fix%s.", issues, if issues == 1 then "" else "es"))
	process.exit(1)
end
print("\nLaunch configuration checks passed. Complete the manual checks before publishing.")
