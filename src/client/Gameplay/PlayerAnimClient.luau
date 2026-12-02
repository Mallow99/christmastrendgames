--!strict
-- Player character animation on top of Roblox's default Animate script, which already gives every avatar
-- (R6 or R15) its idle, walk, run, jump, fall, climb and swim, and plays the built-in sword slash for melee
-- weapons (WeaponClient adds the "toolanim" cue). This module adds story beats through Animate's own emotes
-- (Roblox-owned animations, so no uploads, any avatar): a cheer when the Express wins, a point when a boss
-- appears, a wave when you board a run. Emotes from our own character replicate to everyone.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ClientRun = require(script.Parent.ClientRun)

local PlayerAnimClient = {}

local started = false
local lastFolder: Instance? = nil
local cheered = false
local pointedAt: string? = nil

-- Plays one of the default Animate emotes ("wave", "point", "cheer", "dance", "laugh"). Returns true if it played.
function PlayerAnimClient.Emote(name: string): boolean
	local character = Players.LocalPlayer.Character
	local animate = character and character:FindFirstChild("Animate")
	local play = animate and animate:FindFirstChild("PlayEmote")
	if not play or not play:IsA("BindableFunction") then
		return false
	end
	local ok, played = pcall(function()
		return play:Invoke(name)
	end)
	return ok and played == true
end

local function step()
	local folder = ClientRun.GetRunFolder()
	if folder ~= lastFolder then
		lastFolder = folder
		cheered = false
		pointedAt = nil
		if folder then
			task.delay(1.5, function()
				PlayerAnimClient.Emote("wave") -- all aboard
			end)
		end
	end
	if not folder or ClientRun.IsDowned() then
		return
	end
	if not cheered and folder:GetAttribute("Victory") == true then
		cheered = true
		PlayerAnimClient.Emote("cheer")
	end
	local boss = folder:GetAttribute("BossName")
	if type(boss) == "string" and boss ~= pointedAt then
		pointedAt = boss
		PlayerAnimClient.Emote("point")
	end
end

function PlayerAnimClient.Start()
	if started then
		return
	end
	started = true
	RunService.Heartbeat:Connect(step)
end

return PlayerAnimClient
