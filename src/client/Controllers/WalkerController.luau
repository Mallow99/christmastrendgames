--!strict
-- Animates customers' walks on this screen when Config/Shop.World.ClientWalking is on (World.luau publishes each
-- walk on the customer's model: WalkP1..WalkP<WalkCount>, WalkStart in server time, WalkSeconds, then WalkSeq).
-- The server places only each walk's end, so walking costs no network per frame. Local CFrame changes only; the
-- server's next placement overrides them. Off by default: with the flag off this controller does nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local config = ReplicatedStorage:WaitForChild("Config")
config:WaitForChild("Shop")
ReplicatedStorage:WaitForChild("Shop"):WaitForChild("WalkPath")

local Lifecycle = require(ReplicatedStorage.Lifecycle)
local Shop = require(ReplicatedStorage.Config.Shop)
local WalkPath = require(ReplicatedStorage.Shop.WalkPath)

local CONFIG = Shop.World
local SHOPS_FOLDER = "Shops"
local CUSTOMERS_FOLDER = "Customers"
local BIND_NAME = "GiftWrapRushCustomerWalks"

type Walk = { Points: { Vector3 }, Start: number, Seconds: number }

local active: { [Model]: Walk } = {}
local watched: { [Model]: { RBXScriptConnection } } = {}
local connections: { RBXScriptConnection } = {}
local bound = false
local destroyed = false

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function read(model: Model)
	local count = model:GetAttribute("WalkCount")
	local start = model:GetAttribute("WalkStart")
	local seconds = model:GetAttribute("WalkSeconds")
	if type(count) ~= "number" or type(start) ~= "number" or type(seconds) ~= "number" or seconds <= 0 then
		active[model] = nil
		return
	end
	local points: { Vector3 } = {}
	for index = 1, count do
		local point = model:GetAttribute(`WalkP{index}`)
		if typeof(point) ~= "Vector3" then
			active[model] = nil
			return
		end
		table.insert(points, point :: Vector3)
	end
	if #points < 2 or Workspace:GetServerTimeNow() >= start + seconds then
		active[model] = nil
		return
	end
	active[model] = { Points = points, Start = start, Seconds = seconds }
end

local function unwatch(model: Model)
	active[model] = nil
	local conns = watched[model]
	if conns then
		for _, conn in conns do
			conn:Disconnect()
		end
	end
	watched[model] = nil
end

local function watch(instance: Instance)
	if not instance:IsA("Model") or watched[instance] then
		return
	end
	local parent = instance.Parent
	if not parent or parent.Name ~= CUSTOMERS_FOLDER then
		return
	end
	local model = instance :: Model
	watched[model] = {
		model:GetAttributeChangedSignal("WalkSeq"):Connect(function()
			read(model)
		end),
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				unwatch(model)
			end
		end),
	}
	if model:GetAttribute("WalkSeq") ~= nil then
		read(model) -- joined mid-walk
	end
end

local function step()
	local now = Workspace:GetServerTimeNow()
	for model, walk in active do
		local elapsed = now - walk.Start
		local share = elapsed / walk.Seconds
		if share >= 1 or not model.Parent then
			active[model] = nil -- the server places the end
			continue
		end
		local at, direction = WalkPath.Sample(walk.Points, share)
		local look = flat(direction)
		local base = if look.Magnitude < 1e-3
			then CFrame.new(at) * model:GetPivot().Rotation
			else CFrame.lookAt(at, at + look.Unit)
		local bob, sway = WalkPath.Stride(elapsed, CONFIG.WalkStepsPerSecond, CONFIG.WalkBob, CONFIG.WalkSway)
		model:PivotTo(base * CFrame.new(0, bob, 0) * CFrame.Angles(0, 0, sway))
	end
end

local function watchShops(shops: Instance)
	for _, descendant in shops:GetDescendants() do
		watch(descendant)
	end
	table.insert(connections, shops.DescendantAdded:Connect(watch))
end

local function start(_self: any)
	if not CONFIG.ClientWalking or not Players.LocalPlayer then
		return
	end
	local shops = Workspace:FindFirstChild(SHOPS_FOLDER)
	if shops then
		watchShops(shops)
	else
		table.insert(
			connections,
			Workspace.ChildAdded:Connect(function(child)
				if child.Name == SHOPS_FOLDER and not destroyed then
					watchShops(child)
				end
			end)
		)
	end
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value, step)
	bound = true
end

local function destroy(_self: any)
	destroyed = true
	if bound then
		RunService:UnbindFromRenderStep(BIND_NAME)
		bound = false
	end
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	for model in watched do
		unwatch(model)
	end
end

local WalkerController: Lifecycle.System = {
	Name = "WalkerController",
	Start = start,
	Destroy = destroy,
}

return WalkerController
