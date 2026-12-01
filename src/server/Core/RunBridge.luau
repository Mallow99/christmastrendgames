--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Contracts.MonetizationConfig)
local DataService = require("./DataService")
local Cars = require(ReplicatedStorage.Contracts.CarUpgradeConfig)
local Types = require(ReplicatedStorage.Contracts.Types)
local LoreJournal = require("./LoreJournal")
local RunSettlement = require("./RunSettlement")

type Run = {
	id: string,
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
}
type EndDetail = Types.RunEnded & {
	players: { Player },
	stats: { [number]: { className: string } }?,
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
	AttachExtraCar: (string, string) -> boolean,
}

local RunBridge = {}
local registered: { [string]: string } = {}
local manager: Manager? = nil
local returnToLobby: ((Player) -> ())? = nil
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

local function retireRun(current: Manager, runId: string, detail: EndDetail, lobbyReturn: (Player) -> ())
	local receiptId = registered[runId]
	if not receiptId then
		return
	end
	registered[runId] = nil
	-- RunManager publishes its shared summary and marks the world ended in its own callback.
	task.defer(function()
		for _, player in detail.players do
			if player.Parent == Players and player:GetAttribute("ExpressRunId") == runId then
				local result = table.clone(detail) :: Types.RunEnded
				local stats = detail.stats and detail.stats[player.UserId]
				if stats then
					result.classId = stats.className
				end
				RunSettlement.Finish(player, runId, receiptId, result)
				current.RemovePlayer(player)
				lobbyReturn(player)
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

function RunBridge.Start(lobbyReturn: (Player) -> ())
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
	for _, player in players do
		local profile = DataService.Get(player)
		if run.players[player] and profile and profile.StarterPackBought then
			run.train:AddFuel(Config.WelcomeStartingFuel)
			break
		end
	end
	-- The leader's saved livery supplies the crew locomotive. Pass ownership never changes with paint.
	local leader = players[1]
	local profile = leader and run.players[leader] and DataService.Get(leader)
	if profile and profile.SelectedTrainLivery ~= "Classic" then
		local livery = Config.TrainLiveries[profile.SelectedTrainLivery]
		if livery and profile.OwnedTrainLiveries[profile.SelectedTrainLivery] then
			local engine = run.train:GetLocomotive()
			local body, trim = Color3.fromHex(livery.Body), Color3.fromHex(livery.Trim)
			for _, part in engine:GetChildren() do
				if part:IsA("BasePart") then
					if part.Name == "Boiler" or part.Name == "SmokeBox" then
						part.Color = body
					elseif part.Name == "BoilerBand" or part.Name == "SteamDome" then
						part.Color = trim
					end
				end
			end
			engine:SetAttribute("TrainLivery", profile.SelectedTrainLivery)
		end
	end
	return true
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
