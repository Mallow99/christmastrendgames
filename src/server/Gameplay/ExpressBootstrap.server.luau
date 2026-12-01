--!strict
-- Starts the North Pole Express gameplay layer. RunManager.Start only connects remotes; it never starts a run.
-- If Agent 2's Core (a sibling of this Gameplay folder) is missing (pre-merge branch, or a gameplay-only test place), the
-- standalone lobby starts runs on its own so the game is playable end to end. Set the workspace attribute
-- `ExpressStandalone = false` to suppress the fallback even without Core.

local ServerScriptService = game:GetService("ServerScriptService")

local RunManager = require(script.Parent.RunManager)
local StandaloneLobby = require(script.Parent.StandaloneLobby)

RunManager.Start()

game:BindToClose(function()
	RunManager.Destroy()
end)

task.delay(3, function()
	-- Core sits beside Gameplay (ServerScriptService.Server.Core in the Express project); older layouts put it at
	-- the ServerScriptService root.
	local siblings = script.Parent.Parent
	if (siblings and siblings:FindFirstChild("Core")) or ServerScriptService:FindFirstChild("Core") then
		return
	end
	if workspace:GetAttribute("ExpressStandalone") == false then
		return
	end
	warn("[NorthPoleExpress] ServerScriptService.Core not found — running the standalone dev lobby.")
	StandaloneLobby.Enable()
end)

script:SetAttribute("Ready", true)
