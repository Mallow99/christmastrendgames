--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local DataService = require("./DataService")
local Cars = require(ReplicatedStorage.Contracts.CarUpgradeConfig)
local Types = require(ReplicatedStorage.Contracts.Types)
local LoreJournal = require("./LoreJournal")
local LanternSkinVisuals = require("./LanternSkinVisuals")
local TrainLiveryVisuals = require("./TrainLiveryVisuals")
local RunSettlement = require("./RunSettlement")

type Run = {
	id: string,
	ended: boolean?,
	players: { [Player]: { state: string, reviveDeadline: number } },
	train: {
		AddFuel: (self: any, amount: number) -> number,
		GetLocomotive: (self: any) -> Model,
	},
}
type GameplayOptions = {
	difficulty: Types.Difficulty,
	classes: { [number]: string },
	startingPassengerCars: number,
	armoredCaboose: boolean,
	discoverNote: (Player, string, string) -> boolean,
	recordNight: (Player, number) -> boolean,
	recordOnboarding: typeof(DataService.RecordOnboarding),
}
type EndDetail = Types.RunEnded & {
	players: { Player },
	stats: { [number]: { className: string, kills: number?, revives: number? } }?,
}
type Manager = {
	Start: () -> (),
	Destroy: () -> (),
	StartRun: ({ Player }, GameplayOptions) -> string,
	GetRun: (string) -> Run?,
	GetRunForPlayer: (Player) -> Run?,
	RemovePlayer: (Player) -> (),
	OnRunEnded: ((string, EndDetail) -> ()) -> () -> (),
	RevivePlayer: (Player) -> boolean,
	AddPlayerToRun: (string, Player, string?) -> boolean,
	AttachExtraCar: (string, string) -> boolean,
}
-- The second argument is the settlement receipt, so a run server can wait for it to save before teleporting.
type LobbyReturn = (Player, string?) -> ()

local RunBridge = {}
local registered: { [string]: string } = {}
local manager: Manager? = nil
local returnToLobby: LobbyReturn? = nil
local lastWarning: string? = nil
local loadInProgress = false

local function warnOnce(message: string)
	if lastWarning ~= message then
		lastWarning = message
		warn("[North Pole Express] " .. message)
	end
end

-- Gameplay captures its station offers during require. Apply the shared price before loading RunManager.
local function applyPricing(gameplay: Instance)
	local module = gameplay:FindFirstChild("ExpressConfig")
	assert(module and module:IsA("ModuleScript"), "Gameplay.ExpressConfig is missing")
	local ok, config = pcall(require, module)
	assert(ok, tostring(config))
	local cars = table.clone(config.Cars)
	local passenger = table.clone(cars.PassengerCar)
	passenger.Cost = Cars.PassengerCar.JingleBucks
	cars.PassengerCar = table.freeze(passenger)
	config.Cars = table.freeze(cars)
	local shop = table.clone(config.Shop)
	shop.PassengerCar = Cars.PassengerCar.JingleBucks
	config.Shop = table.freeze(shop)
end

local function retireRun(current: Manager, runId: string, detail: EndDetail, lobbyReturn: LobbyReturn)
	local receiptId = registered[runId]
	if not receiptId then
		return
	end
	registered[runId] = nil
	-- RunManager publishes its shared summary and marks the world ended in its own callback. The crew stays on the
	-- train for a moment so the VICTORY / RUN OVER banner lands before the lodge takes them back.
	task.delay(GameConfig.RunEndSettleSeconds, function()
		for _, player in detail.players do
			if player.Parent == Players and player:GetAttribute("ExpressRunId") == runId then
				local result = table.clone(detail) :: Types.RunEnded
				local stats = detail.stats and detail.stats[player.UserId]
				if stats then
					result.classId = stats.className
					if result.enemiesKilled == nil and stats.kills ~= nil then
						result.enemiesKilled = stats.kills
					end
					if result.revives == nil and stats.revives ~= nil then
						result.revives = stats.revives
					end
				end
				RunSettlement.Finish(player, runId, receiptId, result)
				current.RemovePlayer(player)
				lobbyReturn(player, receiptId)
			end
		end
	end)
end

local function findManager(): Manager?
	if manager then
		return manager
	end
	local lobbyReturn = returnToLobby
	if loadInProgress or not lobbyReturn then
		return nil
	end
	local server = ServerScriptService:FindFirstChild("Server")
	local gameplay = server and server:FindFirstChild("Gameplay")
	local module = gameplay and gameplay:FindFirstChild("RunManager")
	if not gameplay or not module or not module:IsA("ModuleScript") then
		warnOnce(
			"Gameplay.RunManager is absent. The lodge is available, and departures open when gameplay is installed."
		)
		return nil
	end
	loadInProgress = true
	local ok, result = pcall(function(): Manager
		applyPricing(gameplay)
		local current = require(module) :: Manager
		current.Start()
		current.OnRunEnded(function(runId, detail)
			retireRun(current, runId, detail, lobbyReturn)
		end)
		return current
	end)
	loadInProgress = false
	if not ok then
		warnOnce("Gameplay.RunManager could not start: " .. tostring(result))
		return nil
	end
	manager = result
	return result
end

function RunBridge.Start(lobbyReturn: LobbyReturn)
	returnToLobby = lobbyReturn
	findManager()
	game:BindToClose(function()
		local current = manager
		if current then
			current.Destroy()
		end
	end)
end

function RunBridge.StartRun(players: { Player }, options: Types.RunOptions): (boolean, string?)
	local current = findManager()
	if not current then
		return false, "The rescue train is unavailable in this build."
	end
	local activeRunId: string? = nil
	local gameplayOptions: GameplayOptions = {
		difficulty = options.difficulty,
		classes = options.classes,
		startingPassengerCars = options.startingPassengerCars,
		armoredCaboose = options.armoredCaboose,
		discoverNote = LoreJournal.Discover,
		recordOnboarding = DataService.RecordOnboarding,
		recordNight = function(player, nightNumber)
			local id = activeRunId
			local run = current.GetRunForPlayer(player)
			local state = run and run.players[player]
			if id and state and (state.state == "Up" or state.state == "Downed") then
				return RunSettlement.RecordNight(player, id, nightNumber)
			end
			return false
		end,
	}
	local ok, id = pcall(current.StartRun, players, gameplayOptions)
	if not ok or type(id) ~= "string" or id == "" then
		if not ok then
			warn("[North Pole Express] RunManager.StartRun failed: " .. tostring(id))
		end
		return false, "The train could not depart. Please retry."
	end
	local run = current.GetRun(id)
	if not run then
		warn("[North Pole Express] RunManager returned an unregistered run: " .. id)
		return false, "The train could not depart. Please retry."
	end
	activeRunId = id
	registered[id] = HttpService:GenerateGUID(false)
	local starterFuelAdded = false
	for index, player in players do
		local profile = DataService.Get(player)
		if not run.players[player] or not profile then
			continue
		end
		if profile.StarterPackBought and not starterFuelAdded then
			run.train:AddFuel(Config.WelcomeStartingFuel)
			starterFuelAdded = true
		end
		local selected = profile.SelectedTrainLivery
		local livery = Config.TrainLiveries[selected]
		if livery and profile.OwnedTrainLiveries and profile.OwnedTrainLiveries[selected] then
			-- Only the leader's paint is used for the shared locomotive. Lantern skins are personal.
			if index == 1 then
				TrainLiveryVisuals.Apply(run.train:GetLocomotive(), selected)
			end
			if livery.LanternModel then
				LanternSkinVisuals.Watch(player, id, livery.LanternModel)
			end
		end
	end
	return true
end

-- A player chooses to leave their train and go back to the lodge. Like leaving the game, they forfeit the run's
-- rewards (only the crew still aboard at the end is settled); the rest of the crew carries on.
function RunBridge.LeaveRun(player: Player): (boolean, string?)
	local current = manager
	local lobbyReturn = returnToLobby
	local tagged = player:GetAttribute("ExpressRunId")
	local finished: Run? = if current and type(tagged) == "string" then current.GetRun(tagged) else nil
	if finished and finished.ended then
		return false, "This run is over. The lodge is bringing everyone back."
	end
	local run = current and current.GetRunForPlayer(player)
	if not current or not lobbyReturn or not run or not run.players[player] then
		return false, "You are not on a train."
	end
	local ok, problem = pcall(function()
		current.RemovePlayer(player)
		return nil
	end)
	if not ok then
		warn("[North Pole Express] LeaveRun failed: " .. tostring(problem))
		return false, "The train could not let you off. Try again."
	end
	lobbyReturn(player)
	return true, nil
end

-- A crew member who reaches a reserved run server after the train left the depot (slow load or reconnect) joins
-- the crew's run. Only the run server calls this, and only for players on its manifest.
function RunBridge.AddCrewMember(player: Player, classId: string?): boolean
	local current = findManager()
	if not current or current.GetRunForPlayer(player) then
		return false
	end
	for runId in registered do
		local run = current.GetRun(runId)
		if run and not run.ended then
			local ok, added = pcall(current.AddPlayerToRun, runId, player, classId)
			if not ok then
				warn("[North Pole Express] AddPlayerToRun failed: " .. tostring(added))
			end
			return ok and added == true
		end
	end
	return false
end

function RunBridge.RevivePlayer(player: Player): (boolean, string?)
	local current = findManager()
	local run = current and current.GetRunForPlayer(player)
	local state = run and run.players[player]
	if not current or not state or state.state ~= "Downed" or state.reviveDeadline <= os.clock() then
		return false, "The revive window has closed."
	end
	local ok, accepted = pcall(current.RevivePlayer, player)
	if ok and accepted == true then
		return true
	end
	return false, "The train could not revive you."
end

function RunBridge.AttachExtraCar(player: Player): (boolean, string?)
	local current = findManager()
	local run = current and current.GetRunForPlayer(player)
	if not current or not run then
		return false, "You need to be aboard an active run."
	end
	local ok, accepted = pcall(current.AttachExtraCar, run.id, "PassengerCar")
	if ok and accepted == true then
		return true
	end
	return false, "The train cannot attach another passenger car right now."
end

return table.freeze(RunBridge)
