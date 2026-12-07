--!strict
-- Keeps the "Boarding the North Pole Express..." screen up after a teleport between the lodge and a reserved run
-- server, until the destination is ready: on a run server, until the crew's run starts; in the lodge, until the
-- character spawns. It always clears after a cap so nobody is stuck behind it.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local HOLD_CAP_SECONDS = 30

local ok, arriving = pcall(function()
	return TeleportService:GetArrivingTeleportGui()
end)
if not ok or not arriving then
	return
end
local gui = arriving :: ScreenGui
local player = Players.LocalPlayer
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local deadline = os.clock() + HOLD_CAP_SECONDS
local function ready(): boolean
	local mode = workspace:GetAttribute("ExpressServerMode")
	if mode == "Run" then
		return player:GetAttribute("ExpressRunId") ~= nil and player.Character ~= nil
	end
	return mode ~= nil and player.Character ~= nil
end
while not ready() and os.clock() < deadline and gui.Parent do
	task.wait(0.2)
end
-- One line in the F9 console, so a live test can confirm which kind of server the teleport landed on.
print(`[North Pole Express] Arrived on a {workspace:GetAttribute("ExpressServerMode") or "unknown"} server`)

local fade = TweenInfo.new(0.6)
for _, item in gui:GetDescendants() do
	if item:IsA("TextLabel") then
		TweenService:Create(item, fade, { TextTransparency = 1 }):Play()
	elseif item:IsA("Frame") then
		TweenService:Create(item, fade, { BackgroundTransparency = 1 }):Play()
	end
end
task.wait(0.7)
gui:Destroy()
