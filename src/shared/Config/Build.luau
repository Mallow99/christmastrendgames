--!strict

local sourceTag = "dev"

local Build = {}

function Build.GetVersion(placeVersion: number, isStudio: boolean): string
	if isStudio then
		return `studio:{sourceTag}`
	end
	if placeVersion > 0 then
		return `place:{placeVersion}`
	end
	return `unpublished:{sourceTag}`
end

return table.freeze(Build)
