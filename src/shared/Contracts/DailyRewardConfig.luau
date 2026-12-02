--!strict

-- UTC day boundaries for daily quest rotations. Advent uses elapsed time in MonetizationConfig.
local function day(now: number): number
	return math.floor(now / 86400)
end

return table.freeze({ Day = day })
