--!strict
-- Runs a reserved run server: one crew, one train. The crew list and run options come only from the manifest the
-- lobby wrote under this server's PrivateServerId. Anyone not on it goes back to the lobby. The run starts once the
-- whole crew is in with saves loaded, or when the wait runs out with whoever made it. A missing or bad manifest sends
-- everyone back to the lobby.

local GameConfig = require(game:GetService("ReplicatedStorage").Contracts.GameConfig)
local RunManifest = require("./RunManifest")

export type Phase = "Reading" | "Waiting" | "Running" | "NoManifest" | "Failed"

type Signal = { Connect: (self: any, (Player) -> ()) -> any }

export type Deps = {
	serverId: string,
	store: RunManifest.Store,
	getPlayers: () -> { Player },
	playerAdded: Signal,
	playerRemoving: Signal,
	isPresent: (Player) -> boolean,
	-- True once the player's save has loaded (or definitely failed), so the run need not wait for them.
	isReady: (Player) -> boolean,
	startRun: ({ Player }, any) -> (boolean, string?),
	addToRun: (Player, string?) -> boolean,
	-- Sends players to a public lobby; `reason` is shown to them first when given.
	sendToLobby: ({ Player }, string?) -> (),
	now: () -> number,
	wait: (number) -> (),
	spawn: (() -> ()) -> (),
}

export type Handle = {
	Phase: (self: Handle) -> Phase,
	Manifest: (self: Handle) -> RunManifest.Manifest?,
	Done: (self: Handle) -> boolean,
}

local NO_MANIFEST = "This train has already left. Heading back to the lodge."
local NOT_ON_CREW = "This train is reserved for another crew. Heading back to the lodge."
local DEPART_FAILED = "The train could not depart. Heading back to the lodge."
local OWN_TRAIN = "All aboard! This train is reserved for your crew."

local RunServer = {}
RunServer.NoManifestMessage = NO_MANIFEST
RunServer.NotOnCrewMessage = NOT_ON_CREW
RunServer.DepartFailedMessage = DEPART_FAILED
RunServer.OwnTrainMessage = OWN_TRAIN

function RunServer.Start(deps: Deps): Handle
	local phase: Phase = "Reading"
	local manifest: RunManifest.Manifest? = nil
	local done = false
	local rejected: { [Player]: boolean } = {}

	local function reject(player: Player, reason: string)
		if rejected[player] or not deps.isPresent(player) then
			return
		end
		rejected[player] = true
		deps.sendToLobby({ player }, reason)
	end

	local function crew(): { Player }
		local current = manifest
		local present: { Player } = {}
		if not current then
			return present
		end
		-- Manifest order keeps the leader first (their livery paints the shared locomotive).
		for _, userId in current.userIds do
			for _, player in deps.getPlayers() do
				if player.UserId == userId and deps.isPresent(player) and not rejected[player] then
					table.insert(present, player)
				end
			end
		end
		return present
	end

	local function admit(player: Player)
		if phase == "Reading" then
			return -- checked once the manifest is in
		end
		local current = manifest
		if phase == "NoManifest" or phase == "Failed" or not current then
			reject(player, NO_MANIFEST)
		elseif not RunManifest.Allows(current, player.UserId) then
			reject(player, NOT_ON_CREW)
		elseif phase == "Running" then
			-- A crew member who arrived late (slow load) or reconnected joins the train already underway.
			if not deps.addToRun(player, current.classes[tostring(player.UserId)]) then
				reject(player, NO_MANIFEST)
			end
		end
	end

	deps.playerAdded:Connect(admit)
	deps.playerRemoving:Connect(function(player: Player)
		rejected[player] = nil
	end)

	deps.spawn(function()
		local found, reason = RunManifest.Read(deps.store, deps.serverId, deps.wait)
		if not found then
			warn(
				"[North Pole Express] Run manifest unavailable ("
					.. tostring(reason)
					.. "); returning players."
			)
			phase = "NoManifest"
			deps.sendToLobby(deps.getPlayers(), NO_MANIFEST)
			done = true
			return
		end
		manifest = found
		phase = "Waiting"
		for _, player in deps.getPlayers() do
			admit(player)
		end

		local deadline = deps.now() + GameConfig.RunServerWaitSec
		while deps.now() < deadline do
			local present = crew()
			local allReady = #present == #found.userIds
			for _, player in present do
				if not deps.isReady(player) then
					allReady = false
					break
				end
			end
			if allReady then
				break
			end
			deps.wait(0.25)
		end

		local present = crew()
		if #present == 0 then
			warn("[North Pole Express] No crew arrived at the reserved run server.")
			phase = "Failed"
			done = true
			return
		end
		local ok, started, problem = pcall(deps.startRun, present, RunManifest.ToRunOptions(found))
		if not ok or started ~= true then
			warn(
				"[North Pole Express] Run server could not start the run: "
					.. tostring(if ok then problem else started)
			)
			phase = "Failed"
			deps.sendToLobby(crew(), DEPART_FAILED)
			done = true
			return
		end
		phase = "Running"
		-- Anyone who finished loading in the last instant joins rather than waiting at the depot.
		for _, player in deps.getPlayers() do
			if
				RunManifest.Allows(found, player.UserId)
				and not table.find(present, player)
				and not rejected[player]
				and deps.isPresent(player)
			then
				admit(player)
			end
		end
		done = true
	end)

	local handle = {} :: Handle
	function handle.Phase(_self: Handle): Phase
		return phase
	end
	function handle.Manifest(_self: Handle): RunManifest.Manifest?
		return manifest
	end
	function handle.Done(_self: Handle): boolean
		return done
	end
	return handle
end

-- Collects players who leave the train (run end or Leave) for a moment, waits for their settlement to save, then
-- sends them back together so a crew lands in one lobby.
export type ReturnDeps = {
	-- Waits until the player's save holds `receiptId` (bounded by the caller's timeout). May yield.
	saveFirst: (Player, string?) -> (),
	reportFor: (Player) -> any?,
	send: ({ Player }, any?) -> (),
	isPresent: (Player) -> boolean,
	wait: (number) -> (),
	spawn: (() -> ()) -> (),
	gatherSeconds: number,
}

function RunServer.NewReturnQueue(deps: ReturnDeps): (Player, string?) -> ()
	local queued: { Player } = {}
	local saving: { [Player]: boolean } = {}
	local flushing = false

	local function flush()
		deps.wait(deps.gatherSeconds)
		-- Every queued save must finish (or time out inside saveFirst) before anyone leaves.
		while next(saving) ~= nil do
			deps.wait(0.2)
		end
		local batch = queued
		queued = {}
		flushing = false
		local players: { Player } = {}
		local reports: { [string]: any } = {}
		local hasReport = false
		for _, player in batch do
			if deps.isPresent(player) then
				table.insert(players, player)
				local report = deps.reportFor(player)
				if report ~= nil then
					reports[tostring(player.UserId)] = report
					hasReport = true
				end
			end
		end
		if #players > 0 then
			deps.send(players, if hasReport then { runReports = reports } else nil)
		end
	end

	return function(player: Player, receiptId: string?)
		if not deps.isPresent(player) or table.find(queued, player) then
			return
		end
		table.insert(queued, player)
		saving[player] = true
		deps.spawn(function()
			local ok, problem = pcall(function()
				deps.saveFirst(player, receiptId)
				return nil
			end)
			if not ok then
				warn("[North Pole Express] Save before lobby return failed: " .. tostring(problem))
			end
			saving[player] = nil
		end)
		if not flushing then
			flushing = true
			deps.spawn(flush)
		end
	end
end

return table.freeze(RunServer)
