--!strict

local function canOpenStore(
	dataReady: unknown,
	unlocked: unknown,
	allowed: unknown,
	rushActive: unknown
): boolean
	return dataReady == true and unlocked == true and allowed == true and rushActive ~= true
end

return canOpenStore
