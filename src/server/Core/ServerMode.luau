--!strict
-- Decides what this server is for. One place runs in two modes:
--   "Lobby" — Midnight Dream Town: the lodge, boarding pads and leaderboards. Crews leave by teleport.
--   "Run"   — a reserved server holding exactly one crew's train run, created by the lobby's teleport.
-- Studio is always "Lobby" with in-server lanes, because teleports do not work there and the Lune suites and
-- Studio QA rely on that flow.

export type Mode = "Lobby" | "Run"
export type Facts = {
	isStudio: boolean,
	privateServerId: string,
	privateServerOwnerId: number,
}

local ServerMode = {}

function ServerMode.Detect(facts: Facts): Mode
	if facts.isStudio then
		return "Lobby"
	end
	-- A reserved server has a private id but no owner; a purchased VIP server has an owner and stays a lobby.
	if facts.privateServerId ~= "" and facts.privateServerOwnerId == 0 then
		return "Run"
	end
	return "Lobby"
end

-- Whether departures leave by teleport. Only published lobbies teleport; Studio runs crews on lanes.
function ServerMode.TeleportsDepartures(facts: Facts): boolean
	return not facts.isStudio and ServerMode.Detect(facts) == "Lobby"
end

function ServerMode.Facts(): Facts
	local RunService = game:GetService("RunService")
	return {
		isStudio = RunService:IsStudio(),
		privateServerId = game.PrivateServerId,
		privateServerOwnerId = game.PrivateServerOwnerId,
	}
end

return table.freeze(ServerMode)
