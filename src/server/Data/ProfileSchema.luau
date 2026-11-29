--!strict

export type Data = {
	Version: number,
	Coins: number,
	Charges: { [string]: number },
	Receipts: { [string]: boolean },
	Loops: { [string]: any },
	[string]: any,
}

local CURRENT_VERSION = 1
local MAX_COINS = 2 ^ 53 - 1

local ProfileSchema = {}

function ProfileSchema.New(): Data
	return {
		Version = CURRENT_VERSION,
		Coins = 0,
		Charges = { ExtraTips = 0 },
		Receipts = {},
		Loops = {},
	}
end

function ProfileSchema.IsCount(value: any): boolean
	return type(value) == "number" and value >= 0 and value <= MAX_COINS and value % 1 == 0
end

local function validMap(value: any, isEntryValid: (any) -> boolean): boolean
	if type(value) ~= "table" then
		return false
	end
	for key, entry in value do
		if type(key) ~= "string" or not isEntryValid(entry) then
			return false
		end
	end
	return true
end

-- Copy only values usable by ProfileStore. Every nested table must be a dictionary or dense array.
local function copyValue(value: any, ancestors: { [any]: boolean }): any
	local kind = typeof(value)
	if kind == "boolean" or (kind == "number" and math.abs(value) < math.huge) then
		return value
	elseif kind == "string" and utf8.len(value) ~= nil then
		return value
	elseif kind == "buffer" then
		local copy = buffer.create(buffer.len(value))
		buffer.copy(copy, 0, value)
		return copy
	elseif kind ~= "table" or getmetatable(value) ~= nil or ancestors[value] then
		return nil
	end

	local copy = {}
	local hasStringKey = false
	local arrayLength = 0
	local arrayEntries = 0
	ancestors[value] = true
	for key, entry in value do
		if type(key) == "string" and utf8.len(key) ~= nil then
			hasStringKey = true
		elseif type(key) == "number" and ProfileSchema.IsCount(key) and key > 0 then
			arrayLength = math.max(arrayLength, key)
			arrayEntries += 1
		else
			return nil
		end

		local copied = copyValue(entry, ancestors)
		if copied == nil then
			return nil
		end
		copy[key] = copied
	end
	ancestors[value] = nil

	if arrayLength ~= arrayEntries or (hasStringKey and arrayEntries > 0) then
		return nil
	end
	return copy
end

function ProfileSchema.Copy(data: any): Data?
	if
		type(data) ~= "table"
		or data.Version ~= CURRENT_VERSION
		or not ProfileSchema.IsCount(data.Coins)
		or not validMap(data.Charges, ProfileSchema.IsCount)
		or not validMap(data.Receipts, function(entry)
			return type(entry) == "boolean"
		end)
		or not validMap(data.Loops, function()
			return true
		end)
	then
		return nil
	end

	return copyValue(data, {})
end

function ProfileSchema.Load(data: any): (Data?, string?)
	if type(data) ~= "table" then
		return nil, "InvalidData"
	end
	if data.Version == nil or data.Version == 0 then
		-- The unversioned format required Coins and allowed the later map fields to be absent.
		local legacy = table.clone(data)
		legacy.Version = CURRENT_VERSION
		for _, key in { "Charges", "Receipts", "Loops" } do
			if legacy[key] == nil then
				legacy[key] = {}
			end
		end
		data = legacy
	elseif data.Version ~= CURRENT_VERSION then
		return nil, "UnsupportedVersion"
	end

	local copy = ProfileSchema.Copy(data)
	if copy == nil then
		return nil, "InvalidData"
	end
	return copy, nil
end

return table.freeze(ProfileSchema)
