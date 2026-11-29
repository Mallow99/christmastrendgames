--!strict

local SUFFIXES = { "K", "M", "B", "T", "Q" }

return function(coins: number): string
	local magnitude = math.abs(coins)
	if not (magnitude < math.huge) then
		return "0"
	end
	if magnitude < 1000 then
		return tostring(math.round(coins))
	end

	local index = 1
	local scaled = coins / 1000
	while math.abs(math.round(scaled * 10)) >= 10000 and index < #SUFFIXES do
		index += 1
		scaled /= 1000
	end
	local short = string.format("%.1f", scaled):gsub("%.0$", "")
	return short .. SUFFIXES[index]
end
