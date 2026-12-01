--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cars = require(ReplicatedStorage.Contracts.CarUpgradeConfig)
local Types = require(ReplicatedStorage.Contracts.Types)
local RunSettlement = require("./RunSettlement")

type Train = {
	GetCars: (Train) -> { Model },
	OnCarsChanged: (() -> ())?,
}
type Cycle = {
	cycle: number,
	OnPhaseChanged: (Cycle, (boolean) -> ()) -> () -> (),
}
type Run = {
	id: string,
	ended: boolean,
	players: { [Player]: { state: string, reviveDeadline: number } },
	train: Train,
	dayNight: Cycle?,
}
type GameplayOptions = { difficulty: Types.Difficulty, extraCars: number, classMap: { [Player]: string } }
type EndDetail = {
	players: { Player },
	victory: boolean,
	distanceKm: number,
	kidsRescued: number,
	ornamentsEarned: number,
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
type Registration = { receiptId: string, stopNights: (() -> ())? }

local gameplayClasses = table.freeze({
	Traveler = "Conductor",
	Conductor = "Engineer",
	SantasGuard = "Gunner",
	ElfMedic = "Medic",
	KrampusHunter = "Brawler",
	RichKid = "Scavenger",
}) :: { [string]: string }

local RunBridge = {}
local registered: { [string]: Registration } = {}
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
	local entry = registered[runId]
	if not entry then
		return
	end
	registered[runId] = nil
	if entry.stopNights then
		entry.stopNights()
	end
	-- RunManager publishes its shared summary and marks the world ended in its own callback.
	task.defer(function()
		for _, player in detail.players do
			if player.Parent == Players and player:GetAttribute("ExpressRunId") == runId then
				RunSettlement.Finish(player, runId, entry.receiptId, detail)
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

local function addArmoredCaboose(current: Manager, run: Run)
	if not current.AttachExtraCar(run.id, "ArmoredFlatbed") then
		warn("[North Pole Express] Starting armored caboose could not be coupled.")
		return
	end
	local cars = run.train:GetCars()
	local caboose = cars[#cars]
	local chassis = caboose and caboose.PrimaryPart
	if not chassis or caboose:GetAttribute("CarType") ~= "ArmoredFlatbed" then
		warn("[North Pole Express] Starting armored caboose has no chassis for passenger seats.")
		return
	end
	for index = 1, Cars.ArmoredCaboose.AdditionalSeats do
		local seat = Instance.new("Attachment")
		seat.Name = `PassengerSeat{index}`
		local side = if index % 2 == 1 then -1 else 1
		seat.CFrame = CFrame.new(side * 2.6, 0.5, -5) * CFrame.Angles(0, side * math.pi / 2, 0)
		seat.Parent = chassis
	end
	caboose:SetAttribute("Seats", Cars.ArmoredCaboose.AdditionalSeats)
	if run.train.OnCarsChanged then
		run.train.OnCarsChanged()
	end
end

function RunBridge.StartRun(players: { Player }, options: Types.RunOptions): (boolean, string?)
	local current = findManager()
	if not current then
		return false, "The rescue train is unavailable in this build."
	end
	local classMap: { [Player]: string } = {}
	for _, player in players do
		classMap[player] = gameplayClasses[options.classes[player.UserId]] or gameplayClasses.Traveler
	end
	local ok, id = pcall(current.StartRun, players, {
		difficulty = options.difficulty,
		extraCars = options.startingPassengerCars,
		classMap = classMap,
	})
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

	local entry: Registration = { receiptId = HttpService:GenerateGUID(false) }
	registered[id] = entry
	local cycle = run.dayNight
	if cycle then
		entry.stopNights = cycle:OnPhaseChanged(function(isNight)
			if isNight or run.ended then
				return
			end
			for player, state in run.players do
				if state.state == "Up" or state.state == "Downed" then
					RunSettlement.RecordNight(player, id, cycle.cycle - 1)
				end
			end
		end)
	end
	if options.armoredCaboose then
		local attached, reason = pcall(function()
			addArmoredCaboose(current, run)
			return nil
		end)
		if not attached then
			warn("[North Pole Express] Starting armored caboose could not be fitted: " .. tostring(reason))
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
