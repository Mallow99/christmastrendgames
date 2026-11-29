--!strict

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")

local source =
	fs.readFile("ServerPackages/_Index/lm-loleris_profilestore@1.0.3/profilestore/ProfileStore.luau")

type Rows = { [string]: { [string]: any } }
type Database = {
	Rows: Rows,
	FailedKeys: { [string]: boolean },
	BeforeUpdate: ((storeName: string, key: string) -> ())?,
}

local Adapter = {}

function Adapter.newDatabase(): Database
	return { Rows = {}, FailedKeys = {} }
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, child in value do
		result[key] = copy(child)
	end
	return result
end

local function emptyConnection()
	return { Disconnect = function() end }
end

-- Run the Wally dependency unchanged. Each handle has an independent server identity and
-- ProfileStore runtime, while stores share a DataStore backend with detached snapshots.
function Adapter.newServer(database: Database, jobId: string, isStudio: boolean?): any
	local guid = 0
	local services = {
		DataStoreService = {
			GetDataStore = function(_, name: string)
				local rows = database.Rows[name]
				if not rows then
					rows = {}
					database.Rows[name] = rows
				end
				return {
					UpdateAsync = function(_, key, transform)
						if database.BeforeUpdate then
							database.BeforeUpdate(name, key)
						end
						if database.FailedKeys[key] then
							error("test backend is unavailable", 0)
						end
						rows[key] = copy(transform(copy(rows[key])))
						return copy(rows[key]), {}
					end,
					SetAsync = function(_, key, value)
						rows[key] = copy(value)
					end,
				}
			end,
		},
		HttpService = {
			GenerateGUID = function()
				guid += 1
				return `{jobId}-{guid}`
			end,
		},
		-- Deliberately drop messaging to exercise session conflict detection through DataStore.
		MessagingService = { PublishAsync = function() end, SubscribeAsync = emptyConnection },
		RunService = {
			IsStudio = function()
				return isStudio == true
			end,
			Heartbeat = { Connect = emptyConnection },
		},
	}
	local module = luau.load(source, {
		debugName = "ProfileStore",
		environment = {
			game = {
				PlaceId = 1,
				JobId = jobId,
				BindToClose = function() end,
				GetService = function(_, name)
					return services[name]
				end,
			},
			Instance = {
				new = function()
					return { SetExperimentalFeatures = function() end }
				end,
			},
			script = { Name = "ProfileStore" },
			task = task,
			warn = function() end,
		},
	})
	local profileStore = module()
	profileStore.SetConstant("FIRST_LOAD_REPEAT", 0.02)
	profileStore.SetConstant("LOAD_REPEAT_PERIOD", 0.02)
	return profileStore
end

return Adapter
