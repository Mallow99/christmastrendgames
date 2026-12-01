--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage.Contracts.Types)

local RunBridge = {}
local manager: any = nil
local lastWarning: string? = nil

local function warnOnce(message: string)
	if lastWarning ~= message then
		lastWarning = message
		warn("[North Pole Express] " .. message)
	end
end

local function findManager(): any
	if manager then
		return manager
	end
	local server = ServerScriptService:FindFirstChild("Server")
	local gameplay = server and server:FindFirstChild("Gameplay")
	local module = gameplay and gameplay:FindFirstChild("RunManager")
	if not module or not module:IsA("ModuleScript") then
		warnOnce(
			"Gameplay.RunManager is absent. The lobby is available, and departures open after the gameplay merge."
		)
		return nil
	end
	local ok, result = pcall(require, module)
	if not ok or type(result) ~= "table" then
		warnOnce("Gameplay.RunManager could not load: " .. tostring(result))
		return nil
	end
	manager = result
	return manager
end

local function invoke(method: string, ...: any): (boolean, string?)
	local current = findManager()
	if not current then
		return false, "The rescue train is unavailable in this build."
	end
	local callback = current[method]
	if type(callback) ~= "function" then
		warnOnce("Gameplay.RunManager is missing " .. method)
		return false, "This train action is unavailable."
	end
	local ok, accepted = pcall(callback, ...)
	if not ok then
		warn("[North Pole Express] RunManager." .. method .. " failed: " .. tostring(accepted))
		return false, "The train action failed. Please retry."
	end
	if accepted == false or (method ~= "StartRun" and accepted ~= true) then
		return false, "The train cannot accept this action right now."
	end
	return true
end

function RunBridge.StartRun(players: { Player }, options: Types.RunOptions): (boolean, string?)
	return invoke("StartRun", players, options)
end

function RunBridge.RevivePlayer(player: Player): (boolean, string?)
	return invoke("RevivePlayer", player)
end

function RunBridge.AttachExtraCar(player: Player): (boolean, string?)
	return invoke("AttachExtraCar", player)
end

return table.freeze(RunBridge)
