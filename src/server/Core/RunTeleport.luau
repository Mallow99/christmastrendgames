--!strict
-- Teleports between the lobby and reserved run servers (published game only).
--
-- Departure (lobby): write the crew's manifest, then TeleportAsync the crew to a fresh reserved server id from
-- HttpService:GenerateGUID(false). A failed call is retried once; if it still fails the party goes back to the pads.
-- A player whose teleport fails later (TeleportInitFailed) is retried once with the same destination, then released
-- back to the lodge with the boarding message. Nobody is left marked as boarding.
--
-- Return (run server): send the crew back to a public lobby with no routing fields. A group teleport without a
-- destination server lands the whole group in one public server (matchmade on the first player), so the crew
-- arrives together. A player who still cannot leave is kicked with a note that their run is saved, rather than being
-- stranded on an ended train.

local GameConfig = require(game:GetService("ReplicatedStorage").Contracts.GameConfig)
local RunManifest = require("./RunManifest")
local Types = require(game:GetService("ReplicatedStorage").Contracts.Types)

export type Deps = {
	placeId: number,
	store: RunManifest.Store?,
	-- Wraps TeleportService:TeleportAsync; errors are caught here.
	teleport: (placeId: number, players: { Player }, options: any) -> any,
	-- Builds a TeleportOptions. `reservedServerId` nil means a public server.
	newOptions: (reservedServerId: string?, teleportData: any?) -> any,
	generateId: () -> string,
	now: () -> number,
	wait: (number) -> (),
	delay: (number, () -> ()) -> (),
	notify: (Player, string) -> (),
	kick: ((Player, string) -> ())?,
	isPresent: (Player) -> boolean,
}

type Pending = { id: string?, options: any, retried: boolean }

local BOARDING_FAILED = "The station could not finish boarding. Try again."
local RETURN_FAILED = "Your run is saved. Rejoin North Pole Express to head back to the lodge."
local BOARDING_ATTRIBUTE = "ExpressBoarding"

local RunTeleport = {}
RunTeleport.BoardingAttribute = BOARDING_ATTRIBUTE
RunTeleport.BoardingFailedMessage = BOARDING_FAILED
RunTeleport.ReturnFailedMessage = RETURN_FAILED

local function resultName(result: any): string
	if typeof(result) == "EnumItem" then
		return result.Name
	end
	return tostring(result)
end

local function retryable(result: any): boolean
	local name = resultName(result)
	return name == "Failure" or name == "Flooded" or name == "IsTeleporting"
end

local function attempt(deps: Deps, players: { Player }, options: any): (boolean, string?)
	local ok, problem = pcall(deps.teleport, deps.placeId, players, options)
	if ok then
		return true, nil
	end
	return false, tostring(problem)
end

-- Tries the teleport twice. Returns whether a call was accepted.
local function attemptTwice(deps: Deps, players: { Player }, options: any): (boolean, string?)
	local ok, problem = attempt(deps, players, options)
	if ok then
		return true, nil
	end
	warn("[North Pole Express] Teleport failed, retrying: " .. tostring(problem))
	deps.wait(GameConfig.TeleportRetryDelaySec)
	local present: { Player } = {}
	for _, player in players do
		if deps.isPresent(player) then
			table.insert(present, player)
		end
	end
	if #present == 0 then
		return false, "nobody left to teleport"
	end
	return attempt(deps, present, options)
end

export type Departure = {
	Launch: (
		self: Departure,
		players: { Player },
		options: Types.RunOptions,
		partyId: number
	) -> (boolean, string?),
	OnInitFailed: (self: Departure, player: Player, result: any, message: string?) -> (),
	Forget: (self: Departure, player: Player) -> (),
	IsBoarding: (self: Departure, player: Player) -> boolean,
}

function RunTeleport.NewDeparture(deps: Deps): Departure
	local pending: { [Player]: Pending } = {}

	local function release(player: Player, id: string?)
		local entry = pending[player]
		if not entry or (id ~= nil and entry.id ~= id) then
			return
		end
		pending[player] = nil
		if deps.isPresent(player) then
			player:SetAttribute(BOARDING_ATTRIBUTE, nil)
			deps.notify(player, BOARDING_FAILED)
		end
	end

	local departure = {} :: Departure

	function departure.IsBoarding(_self: Departure, player: Player): boolean
		return pending[player] ~= nil
	end

	function departure.Forget(_self: Departure, player: Player)
		pending[player] = nil
	end

	function departure.Launch(
		_self: Departure,
		players: { Player },
		options: Types.RunOptions,
		partyId: number
	): (boolean, string?)
		local store = deps.store
		if not store or #players == 0 then
			return false, nil
		end
		local id = deps.generateId()
		local userIds: { number } = {}
		for _, player in players do
			table.insert(userIds, player.UserId)
		end
		local manifest = RunManifest.FromCrew(id, partyId, userIds, options, deps.now())
		local written, writeProblem = RunManifest.Write(store, manifest, deps.wait)
		if not written then
			warn("[North Pole Express] Run manifest write failed: " .. tostring(writeProblem))
			return false, nil
		end
		local teleportOptions = deps.newOptions(id, nil)
		for _, player in players do
			player:SetAttribute(BOARDING_ATTRIBUTE, id)
			pending[player] = { id = id, options = teleportOptions, retried = false }
		end
		local sent, problem = attemptTwice(deps, players, teleportOptions)
		if not sent then
			warn("[North Pole Express] Crew teleport failed: " .. tostring(problem))
			for _, player in players do
				if pending[player] and pending[player].id == id then
					pending[player] = nil
				end
				if deps.isPresent(player) then
					player:SetAttribute(BOARDING_ATTRIBUTE, nil)
				end
			end
			pcall(function()
				store:RemoveAsync(id)
			end)
			return false, nil
		end
		-- Anyone still here well after the teleport began is let back onto the pads.
		deps.delay(GameConfig.BoardingTeleportTimeoutSec, function()
			for _, player in players do
				release(player, id)
			end
		end)
		return true, nil
	end

	function departure.OnInitFailed(_self: Departure, player: Player, result: any, message: string?)
		local entry = pending[player]
		if not entry then
			return
		end
		warn(
			string.format(
				"[North Pole Express] Boarding teleport failed for %d (%s): %s",
				player.UserId,
				resultName(result),
				tostring(message)
			)
		)
		if entry.retried or not retryable(result) then
			release(player, entry.id)
			return
		end
		entry.retried = true
		deps.wait(if resultName(result) == "Flooded" then 15 else GameConfig.TeleportRetryDelaySec)
		if pending[player] ~= entry or not deps.isPresent(player) then
			return
		end
		local ok, problem = attempt(deps, { player }, entry.options)
		if not ok then
			warn("[North Pole Express] Boarding retry failed: " .. tostring(problem))
			release(player, entry.id)
		end
	end

	return departure
end

export type Return = {
	Send: (self: Return, players: { Player }, teleportData: any?) -> boolean,
	OnInitFailed: (self: Return, player: Player, result: any, message: string?) -> (),
	Forget: (self: Return, player: Player) -> (),
}

function RunTeleport.NewReturn(deps: Deps): Return
	local pending: { [Player]: Pending } = {}

	local function giveUp(player: Player)
		pending[player] = nil
		if deps.isPresent(player) and deps.kick then
			deps.kick(player, RETURN_FAILED)
		end
	end

	local back = {} :: Return

	function back.Forget(_self: Return, player: Player)
		pending[player] = nil
	end

	function back.Send(_self: Return, players: { Player }, teleportData: any?): boolean
		local present: { Player } = {}
		for _, player in players do
			if deps.isPresent(player) then
				table.insert(present, player)
			end
		end
		if #present == 0 then
			return true
		end
		local teleportOptions = deps.newOptions(nil, teleportData)
		for _, player in present do
			pending[player] = { id = nil, options = teleportOptions, retried = false }
		end
		local sent, problem = attemptTwice(deps, present, teleportOptions)
		if sent then
			return true
		end
		warn("[North Pole Express] Return teleport failed: " .. tostring(problem))
		for _, player in present do
			giveUp(player)
		end
		return false
	end

	function back.OnInitFailed(_self: Return, player: Player, result: any, message: string?)
		local entry = pending[player]
		if not entry then
			return
		end
		warn(
			string.format(
				"[North Pole Express] Lobby return failed for %d (%s): %s",
				player.UserId,
				resultName(result),
				tostring(message)
			)
		)
		if entry.retried then
			giveUp(player)
			return
		end
		entry.retried = true
		deps.wait(if resultName(result) == "Flooded" then 15 else GameConfig.TeleportRetryDelaySec)
		if pending[player] ~= entry or not deps.isPresent(player) then
			return
		end
		local ok = attempt(deps, { player }, entry.options)
		if not ok then
			giveUp(player)
		end
	end

	return back
end

return table.freeze(RunTeleport)
