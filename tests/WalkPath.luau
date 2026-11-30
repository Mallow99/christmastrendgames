--!strict
-- Shop/WalkPath: an even pace along a multi-point walk (the same math on the server and, with
-- Config/Shop.World.ClientWalking, on every client), with the step bob and sway.

local roblox = require("@lune/roblox") :: any
local Vector3 = roblox.Vector3
local WalkPath = require("../src/shared/Shop/WalkPath")

local function near(a: any, b: any): boolean
	return (a - b).Magnitude < 1e-6
end

-- An L-shaped walk: 3 studs along X, then 4 along Z (7 in all)
local points = { Vector3.new(0, 0, 0), Vector3.new(3, 0, 0), Vector3.new(3, 0, 4) }
assert(math.abs(WalkPath.Length(points) - 7) < 1e-9, "length")
local at, dir = WalkPath.Sample(points, 0)
assert(near(at, points[1]) and near(dir, Vector3.new(3, 0, 0)), "starts at the first point, facing along")
at = WalkPath.Sample(points, 3 / 7)
assert(near(at, Vector3.new(3, 0, 0)), "turns the corner at 3/7 of the time")
at, dir = WalkPath.Sample(points, 5 / 7)
assert(near(at, Vector3.new(3, 0, 2)) and near(dir, Vector3.new(0, 0, 4)), "even pace on the second leg")
at = WalkPath.Sample(points, 1)
assert(near(at, points[3]), "ends at the last point")
assert(
	near(WalkPath.Sample(points, 1.5), points[3]) and near(WalkPath.Sample(points, -1), points[1]),
	"clamped"
)

-- Zero-length segments and one-point walks don't divide by zero
local still = { Vector3.new(1, 2, 3), Vector3.new(1, 2, 3) }
assert(near(WalkPath.Sample(still, 0.5), still[1]), "a zero-length walk stays put")
local single = WalkPath.Sample({ Vector3.new(5, 0, 5) }, 0.5)
assert(near(single, Vector3.new(5, 0, 5)), "a one-point walk stays put")

-- Stride: no lift at the start of a step, the full bob mid-step, sway within the configured degrees
local lift, roll = WalkPath.Stride(0, 2, 0.25, 4)
assert(lift == 0 and roll == 0, "feet down at the start")
lift = WalkPath.Stride(0.25, 2, 0.25, 4)
assert(math.abs(lift - 0.25) < 1e-9, "full bob mid-step")
for step = 0, 40 do
	local up, lean = WalkPath.Stride(step * 0.037, 2, 0.25, 4)
	assert(up >= 0 and up <= 0.25 and math.abs(lean) <= math.rad(4) + 1e-9, "bob and sway stay in range")
end

print("WalkPath: even pace around corners, clamped ends, zero-length safe, stride bob and sway in range")
