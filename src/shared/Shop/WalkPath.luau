--!strict
-- A customer's walk along a list of points at an even pace, shared by the server (World.luau) and the client
-- (WalkerController, when Config/Shop.World.ClientWalking is on) so both draw exactly the same walk. Pure:
-- works on any Vector3 values (Roblox's, or @lune/roblox's in tests).

local WalkPath = {}

-- The walk's total length in studs.
function WalkPath.Length(points: { Vector3 }): number
	local total = 0
	for index = 2, #points do
		total += (points[index] - points[index - 1]).Magnitude
	end
	return total
end

-- Where the walker is `share` (0 to 1) of the way along, and the direction of the segment they're on.
function WalkPath.Sample(points: { Vector3 }, share: number): (Vector3, Vector3)
	local count = #points
	if count == 1 then
		return points[1], points[1] - points[1]
	end
	local travelled = WalkPath.Length(points) * math.clamp(share, 0, 1)
	for index = 2, count do
		local a, b = points[index - 1], points[index]
		local segment = (b - a).Magnitude
		if travelled <= segment or index == count then
			local t = if segment > 0 then math.clamp(travelled / segment, 0, 1) else 1
			return a:Lerp(b, t), b - a
		end
		travelled -= segment
	end
	return points[count], points[count] - points[count - 1]
end

-- A step's bob (studs up) and sway (radians of roll) `seconds` into a walk, so walkers step rather than glide.
function WalkPath.Stride(
	seconds: number,
	stepsPerSecond: number,
	bob: number,
	swayDegrees: number
): (number, number)
	local phase = seconds * stepsPerSecond * math.pi
	return math.abs(math.sin(phase)) * bob, math.sin(phase) * math.rad(swayDegrees)
end

return table.freeze(WalkPath)
