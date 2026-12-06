--!strict
-- The lobby writes one manifest per departing crew to MemoryStore, keyed by the reserved server id it teleports the
-- crew to. The run server reads it back to learn who may enter and how to set up the run. Clients never supply any
-- of it, and every field is validated again on read.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local Types = require(ReplicatedStorage.Contracts.Types)

export type Manifest = {
	version: number,
	id: string,
	partyId: number,
	leaderUserId: number,
	userIds: { number },
	difficulty: Types.Difficulty,
	-- MemoryStore values are JSON, so the class map is keyed by the user id as a string.
	classes: { [string]: string },
	startingPassengerCars: number,
	armoredCaboose: boolean,
	createdAt: number,
}

-- The slice of MemoryStoreHashMap this module uses, so tests can pass a plain table.
export type Store = {
	SetAsync: (self: any, key: string, value: any, expiration: number) -> any,
	GetAsync: (self: any, key: string) -> any,
	RemoveAsync: (self: any, key: string) -> any,
}

local VERSION = 1
local MAX_CLASS_ID_LENGTH = 64
local MAX_STARTING_CARS = 2
local READ_ATTEMPTS = 3
local WRITE_ATTEMPTS = 2

local RunManifest = {}
RunManifest.Version = VERSION

local function isUserId(value: unknown): boolean
	return type(value) == "number" and value > 0 and value % 1 == 0 and value < 2 ^ 53
end

local function maxCrew(): number
	local largest = 0
	for _, size in GameConfig.PartySizes do
		largest = math.max(largest, size)
	end
	return largest
end

function RunManifest.FromCrew(
	id: string,
	partyId: number,
	userIds: { number },
	options: Types.RunOptions,
	now: number
): Manifest
	local classes: { [string]: string } = {}
	for _, userId in userIds do
		local classId = options.classes[userId]
		if type(classId) == "string" then
			classes[tostring(userId)] = classId
		end
	end
	return {
		version = VERSION,
		id = id,
		partyId = partyId,
		leaderUserId = userIds[1],
		userIds = table.clone(userIds),
		difficulty = options.difficulty,
		classes = classes,
		startingPassengerCars = options.startingPassengerCars,
		armoredCaboose = options.armoredCaboose,
		createdAt = now,
	}
end

-- Returns a clean copy of `raw` when it is a well-formed manifest for `expectedId`, or nil with the reason.
function RunManifest.Validate(raw: unknown, expectedId: string): (Manifest?, string?)
	if type(raw) ~= "table" then
		return nil, "missing"
	end
	local data = raw :: { [string]: any }
	if data.version ~= VERSION then
		return nil, "version"
	end
	if type(data.id) ~= "string" or data.id == "" or data.id ~= expectedId then
		return nil, "id"
	end
	if type(data.partyId) ~= "number" or data.partyId % 1 ~= 0 then
		return nil, "partyId"
	end
	if type(data.userIds) ~= "table" then
		return nil, "userIds"
	end
	local userIds: { number } = {}
	local seen: { [number]: boolean } = {}
	for index, userId in data.userIds do
		if type(index) ~= "number" or index ~= #userIds + 1 or not isUserId(userId) or seen[userId] then
			return nil, "userIds"
		end
		seen[userId] = true
		table.insert(userIds, userId)
	end
	if #userIds == 0 or #userIds > maxCrew() then
		return nil, "userIds"
	end
	if data.leaderUserId ~= userIds[1] then
		return nil, "leader"
	end
	if type(data.difficulty) ~= "string" or not table.find(GameConfig.Difficulties, data.difficulty) then
		return nil, "difficulty"
	end
	if type(data.classes) ~= "table" then
		return nil, "classes"
	end
	local classes: { [string]: string } = {}
	for key, classId in data.classes do
		local userId = if type(key) == "string" then tonumber(key) else nil
		if
			not userId
			or not seen[userId]
			or type(classId) ~= "string"
			or classId == ""
			or #classId > MAX_CLASS_ID_LENGTH
		then
			return nil, "classes"
		end
		classes[key] = classId
	end
	local cars = data.startingPassengerCars
	if type(cars) ~= "number" or cars % 1 ~= 0 or cars < 0 or cars > MAX_STARTING_CARS then
		return nil, "startingPassengerCars"
	end
	if type(data.armoredCaboose) ~= "boolean" then
		return nil, "armoredCaboose"
	end
	return {
		version = VERSION,
		id = data.id,
		partyId = data.partyId,
		leaderUserId = userIds[1],
		userIds = userIds,
		difficulty = data.difficulty :: Types.Difficulty,
		classes = classes,
		startingPassengerCars = cars,
		armoredCaboose = data.armoredCaboose,
		createdAt = if type(data.createdAt) == "number" then data.createdAt else 0,
	},
		nil
end

function RunManifest.Allows(manifest: Manifest, userId: number): boolean
	return table.find(manifest.userIds, userId) ~= nil
end

function RunManifest.ToRunOptions(manifest: Manifest): Types.RunOptions
	local classes: { [number]: string } = {}
	for key, classId in manifest.classes do
		local userId = tonumber(key)
		if userId then
			classes[userId] = classId
		end
	end
	return {
		difficulty = manifest.difficulty,
		classes = classes,
		startingPassengerCars = manifest.startingPassengerCars,
		armoredCaboose = manifest.armoredCaboose,
	}
end

function RunManifest.Write(store: Store, manifest: Manifest, wait: ((number) -> ())?): (boolean, string?)
	local problem: string? = nil
	for attempt = 1, WRITE_ATTEMPTS do
		local ok, result = pcall(function()
			return store:SetAsync(manifest.id, manifest, GameConfig.RunManifestTtlSec)
		end)
		if ok and result ~= false then
			return true, nil
		end
		problem = if ok then "rejected" else tostring(result)
		if attempt < WRITE_ATTEMPTS and wait then
			wait(1)
		end
	end
	return false, problem
end

-- Reads and validates the manifest for `id`. Retries briefly, since the first player can arrive moments after the
-- lobby's write.
function RunManifest.Read(store: Store, id: string, wait: ((number) -> ())?): (Manifest?, string?)
	local reason: string? = "missing"
	for attempt = 1, READ_ATTEMPTS do
		local ok, raw = pcall(function()
			return store:GetAsync(id)
		end)
		if ok then
			local manifest, problem = RunManifest.Validate(raw, id)
			if manifest then
				return manifest, nil
			end
			reason = problem
			if problem ~= "missing" then
				return nil, problem -- a malformed manifest will not fix itself
			end
		else
			reason = tostring(raw)
		end
		if attempt < READ_ATTEMPTS and wait then
			wait(1)
		end
	end
	return nil, reason
end

return table.freeze(RunManifest)
