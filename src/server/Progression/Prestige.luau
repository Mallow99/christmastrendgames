--!strict

export type Path = { string }
export type Assignment = { Path: Path, Value: unknown? }
export type Progress = { [string]: number | boolean | string }
export type Gate = {
	Eligible: boolean,
	Progress: Progress?,
}

-- Paths name saved fields. Each parent table must exist, and an assignment with
-- no Value clears the field. Gate must use only the supplied snapshot and
-- must not yield. Keep preserves existing values and permits grants of new keys.
-- All values use ProfileStore's plain data types.
export type Config<Data> = {
	CompletionPath: Path,
	Gate: (Data) -> Gate,
	Reset: { Assignment },
	Keep: { Path },
	Rewards: { Assignment },
}

export type FieldPreview = { Path: Path, Before: unknown, After: unknown }
export type Preview = {
	Eligible: boolean,
	Completed: boolean,
	Progress: Progress?,
	Completion: FieldPreview,
	Reset: { FieldPreview },
	Keep: { FieldPreview },
	Rewards: { FieldPreview },
}

type Fields = { [string | number]: unknown }

local Prestige = {}

local function copy(value: unknown, freeze: boolean): unknown
	if type(value) == "buffer" then
		return buffer.fromstring(buffer.tostring(value))
	end
	if type(value) ~= "table" then
		local kind = type(value)
		assert(
			value == nil or kind == "boolean" or kind == "number" or kind == "string",
			"Invalid prestige data value"
		)
		return value
	end

	assert(getmetatable(value :: any) == nil, "Prestige data tables must be plain")
	local result: Fields = {}
	for key, child in value :: Fields do
		assert(type(key) == "string" or type(key) == "number", "Invalid prestige data key")
		result[key] = copy(child, freeze)
	end
	if freeze then
		table.freeze(result)
	end
	return result
end

local function matches(expected: unknown, actual: unknown, allowAdditions: boolean): boolean
	if type(expected) == "buffer" and type(actual) == "buffer" then
		return buffer.tostring(expected) == buffer.tostring(actual)
	end
	if type(expected) ~= "table" or type(actual) ~= "table" then
		return expected == actual
	end

	local expectedFields = expected :: Fields
	local actualFields = actual :: Fields
	for key, value in expectedFields do
		if not matches(value, actualFields[key], allowAdditions) then
			return false
		end
	end
	if not allowAdditions then
		for key in actualFields do
			if expectedFields[key] == nil then
				return false
			end
		end
	end
	return true
end

local function locate(data: Fields, path: Path): (Fields, string)
	local key = assert(path[#path], "A prestige path must name a field")
	local parent = data
	for index = 1, #path - 1 do
		local child = parent[path[index]]
		assert(type(child) == "table", "A prestige path's parent table is missing")
		parent = child :: Fields
	end
	return parent, key
end

local function apply(data: Fields, assignments: { Assignment })
	for _, assignment in assignments do
		local parent, key = locate(data, assignment.Path)
		parent[key] = copy(assignment.Value, false)
	end
end

local function describe(before: Fields, after: Fields, path: Path): FieldPreview
	local previousParent, key = locate(before, path)
	local nextParent = locate(after, path)
	return { Path = path, Before = previousParent[key], After = nextParent[key] }
end

local function plan<Data>(data: Data, config: Config<Data>): (Preview, Fields)
	local before = (data :: unknown) :: Fields
	local completion, completionKey = locate(before, config.CompletionPath)
	local wasCompleted = completion[completionKey]
	assert(
		wasCompleted == nil or type(wasCompleted) == "boolean",
		"The prestige completion field must be boolean"
	)
	local completed = wasCompleted == true
	local after = if completed then before else copy(before, false) :: Fields
	local preview: Preview = {
		Eligible = false,
		Completed = completed,
		Completion = describe(before, after, config.CompletionPath),
		Reset = {},
		Keep = {},
		Rewards = {},
	}

	if not completed then
		local gate = config.Gate(copy(data, true) :: Data)
		preview.Eligible = gate.Eligible
		preview.Progress = gate.Progress
		apply(after, config.Reset)
		apply(after, config.Rewards)
		local completionParent, key = locate(after, config.CompletionPath)
		completionParent[key] = true
		preview.Completion.After = true

		for _, assignment in config.Reset do
			table.insert(preview.Reset, describe(before, after, assignment.Path))
		end
		for _, path in config.Keep do
			local field = describe(before, after, path)
			assert(
				field.Before == nil or matches(field.Before, field.After, true),
				"Prestige would change kept data"
			)
			table.insert(preview.Keep, field)
		end
		for _, assignment in config.Rewards do
			table.insert(preview.Rewards, describe(before, after, assignment.Path))
		end
	end

	return copy(preview, true) :: Preview, after
end

-- The preview contains raw saved fields. Keep it on the server and send only
-- display values to the player.
function Prestige.Preview<Data>(data: Data, config: Config<Data>): Preview
	local preview = plan(data, config)
	return preview
end

-- Pass the server-held preview from the player's confirmation prompt. Call
-- inside a data transaction, passing its mutable draft. Rejected confirms
-- leave the draft intact.
function Prestige.Confirm<Data>(draft: Data, config: Config<Data>, expected: Preview?): (boolean, string?)
	local current, after = plan(draft, config)
	if current.Completed then
		return false, "AlreadyCompleted"
	end
	if not current.Eligible then
		return false, "Ineligible"
	end
	if not matches(current, expected, false) then
		return false, "PreviewChanged"
	end

	local fields = (draft :: unknown) :: Fields
	table.clear(fields)
	for key, value in after do
		fields[key] = value
	end
	return true, nil
end

return table.freeze(Prestige)
