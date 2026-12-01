--!strict
-- Development fallback used only when Agent 2's `ServerScriptService.Core` is absent (for example on this
-- branch before the merge). Groups every waiting player into one run after a short countdown, lets late joiners
-- hop aboard the live run, and starts a fresh run after one ends. Core replaces all of this with the real lobby.

local Players = game:GetService("Players")

local RunManager = require(script.Parent.RunManager)
local RunUtil = require(script.Parent.RunUtil)

local StandaloneLobby = {}

local COUNTDOWN = 5
local enabled = false

function StandaloneLobby.Enable()
	if enabled then
		return
	end
	enabled = true
	local currentRun: string? = nil
	local countdownStarted: number? = nil

	RunManager.OnRunEnded(function(runId: string)
		if runId == currentRun then
			currentRun = nil
		end
	end)

	task.spawn(function()
		while enabled do
			task.wait(1)
			local waiting = {}
			for _, player in Players:GetPlayers() do
				if RunUtil.GetRunForPlayer(player) == nil then
					table.insert(waiting, player)
				end
			end
			local live = currentRun and RunUtil.GetRun(currentRun)
			if live and not live.ended then
				for _, player in waiting do
					RunManager.AddPlayerToRun(
						live.id,
						player,
						player:GetAttribute("ExpressClassChoice") :: string?
					)
				end
				countdownStarted = nil
			elseif #waiting > 0 and (live == nil or live.ended) then
				local now = os.clock()
				if not countdownStarted then
					countdownStarted = now
				elseif now - (countdownStarted :: number) >= COUNTDOWN then
					countdownStarted = nil
					local difficulty = workspace:GetAttribute("ExpressDifficulty")
					local classMap = {}
					for _, player in waiting do
						local choice = player:GetAttribute("ExpressClassChoice")
						if type(choice) == "string" then
							classMap[player] = choice
						end
					end
					local runId = RunManager.StartRun(waiting, {
						difficulty = if type(difficulty) == "string" then difficulty else "Normal",
						extraCars = 0,
						classMap = classMap,
					})
					currentRun = if runId ~= "" then runId else nil
				end
			else
				countdownStarted = nil
			end
		end
	end)
end

function StandaloneLobby.Disable()
	enabled = false
end

return StandaloneLobby
