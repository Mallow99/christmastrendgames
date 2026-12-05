--!strict
-- Every require in the built place points at a module that exists, so a rename or a moved file fails here
-- instead of in the owner's first Studio Play. Checks instance requires rooted at a service variable
-- (`require(ReplicatedStorage.Config.Tuning)`), at `script` (`require(script.Parent.Registry)`), and
-- string requires (`require("../Config/Tuning")`). Wally packages are skipped (not installed locally).
--
--   lune run tests/RequirePaths [place.rbxl]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

local placePath = process.args[1] or [[C:\Users\poyob\Documents\NorthPoleExpress.rbxl]]
assert(fs.isFile(placePath), `place file not found: {placePath} (run rojo build -o "{placePath}" first)`)
local game = roblox.deserializePlace(fs.readFile(placePath))

local SERVICES = { "ReplicatedStorage", "ServerScriptService", "StarterPlayer", "Workspace", "ServerStorage" }
local SKIP = { ServerPackages = true, Packages = true }

local failures: { string } = {}
local checked = 0

local function walk(root: any, names: { string }): (any, string?)
	local current = root
	for _, name in names do
		if name == "Parent" then
			current = current.Parent
		else
			if SKIP[name] then
				return nil, "skip"
			end
			current = current:FindFirstChild(name)
		end
		if current == nil then
			return nil, name
		end
	end
	return current, nil
end

local function split(path: string): { string }
	local names = {}
	for name in string.gmatch(path, "[^%.]+") do
		table.insert(names, name)
	end
	return names
end

-- Roblox string requires: "./X" is a sibling, "../X" goes up one level from the script's parent.
local function resolveString(script: any, path: string): (any, string?)
	local current = script.Parent
	local rest = path
	if string.sub(rest, 1, 2) == "./" then
		rest = string.sub(rest, 3)
	else
		while string.sub(rest, 1, 3) == "../" do
			current = current and current.Parent
			rest = string.sub(rest, 4)
		end
	end
	for name in string.gmatch(rest, "[^/]+") do
		if current == nil then
			return nil, name
		end
		current = current:FindFirstChild(name)
		if current == nil then
			return nil, name
		end
	end
	return current, nil
end

for _, serviceName in SERVICES do
	local service = game:GetService(serviceName)
	for _, script in service:GetDescendants() do
		if script:IsA("LuaSourceContainer") then
			local source: string = script.Source
			local where = script:GetFullName()
			-- service variables declared in this file
			local services: { [string]: any } = {}
			for variable, name in
				string.gmatch(source, 'local%s+([%w_]+)%s*=%s*game:GetService%("([%w_]+)"%)')
			do
				services[variable] = game:GetService(name)
			end
			for target in string.gmatch(source, "require%(%s*([%w_%.]+)%s*%)") do
				local names = split(target)
				local rootName = table.remove(names, 1) :: string
				local root = if rootName == "script" then script else services[rootName]
				if root then
					checked += 1
					local found, missing = walk(root, names)
					if not found and missing ~= "skip" then
						table.insert(failures, `{where}: require({target}) — no {missing}`)
					elseif found and not found:IsA("ModuleScript") then
						table.insert(
							failures,
							`{where}: require({target}) is a {found.ClassName}, not a ModuleScript`
						)
					end
				end
			end
			for target in string.gmatch(source, 'require%(%s*"([^"]+)"%s*%)') do
				if string.sub(target, 1, 1) == "." then
					checked += 1
					local found, missing = resolveString(script, target)
					if not found then
						table.insert(failures, `{where}: require("{target}") — no {missing}`)
					elseif not found:IsA("ModuleScript") then
						table.insert(failures, `{where}: require("{target}") is a {found.ClassName}`)
					end
				end
			end
		end
	end
end

if #failures > 0 then
	for _, message in failures do
		print("FAIL  " .. message)
	end
	process.exit(1)
end
assert(checked > 50, `expected to check many requires, checked {checked}`)
print(`Require paths: all {checked} instance and string requires resolve in the built place`)
