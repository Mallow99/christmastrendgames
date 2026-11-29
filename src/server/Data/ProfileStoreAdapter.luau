--!strict

local ProfileSchema = require("./ProfileSchema")

export type Connection = { Disconnect: (self: any) -> () }

export type Profile = {
	Key: string,
	ProfileStore: { Name: string },
	Data: ProfileSchema.Data,
	LastSavedData: { [string]: any },
	AddUserId: (self: Profile, userId: number) -> (),
	EndSession: (self: Profile) -> (),
	IsActive: (self: Profile) -> boolean,
	Save: (self: Profile) -> (),
	OnAfterSave: {
		Connect: (self: any, listener: (lastSavedData: { [string]: any }) -> ()) -> Connection,
	},
	OnSessionEnd: { Connect: (self: any, listener: () -> ()) -> Connection },
}

type Cancel = () -> boolean

type Store = {
	StartSessionAsync: (self: any, key: string, params: { Cancel: Cancel }) -> Profile?,
}

export type ProfileStoreModule = {
	DataStoreState: string,
	New: (name: string, template: ProfileSchema.Data) -> Store,
	OnOverwrite: { Connect: (self: any, listener: (storeName: string, key: string) -> ()) -> Connection },
}

export type Backend = {
	StartSession: (key: string, cancel: Cancel) -> Profile?,
	Destroy: () -> (),
}

local ProfileStoreAdapter = {}

function ProfileStoreAdapter.new(profileStore: ProfileStoreModule, isStudio: boolean): Backend
	local storeName = if isStudio then "PlayerData_Studio" else "PlayerData"
	local store = profileStore.New(storeName, ProfileSchema.New())
	local overwritten: { [string]: boolean } = {}
	local overwriteConnection = profileStore.OnOverwrite:Connect(function(name, key)
		if name == storeName then
			overwritten[key] = true
		end
	end)

	return {
		StartSession = function(key, cancel)
			if not isStudio and profileStore.DataStoreState ~= "Access" then
				return nil
			end

			local profile = store:StartSessionAsync(key, { Cancel = cancel })
			if profile and overwritten[key] then
				overwritten[key] = nil
				-- ProfileStore reconstructs malformed envelopes before this event. Keep that replacement
				-- blocked on rejoin until the saved version is recovered.
				profile.Data.Version = -1
				profile:EndSession()
				return nil
			end
			return profile
		end,
		Destroy = function()
			overwriteConnection:Disconnect()
		end,
	}
end

return table.freeze(ProfileStoreAdapter)
