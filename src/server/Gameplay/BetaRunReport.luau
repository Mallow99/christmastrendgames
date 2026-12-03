--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage.Contracts.Types)
local Config = require(script.Parent.ExpressConfig)
local RunUtil = require(script.Parent.RunUtil)

local visits = setmetatable({} :: { [RunUtil.Run]: { [number]: Types.RouteVisit } }, { __mode = "k" })
local BetaRunReport = {}

function BetaRunReport.RecordVisit(run: RunUtil.Run)
	local index = run.folder:GetAttribute("RouteLeg")
	local name = run.folder:GetAttribute("RouteLegName")
	if type(index) ~= "number" or type(name) ~= "string" then
		return
	end
	local routeVisits: { [number]: Types.RouteVisit } = visits[run] or {}
	visits[run] = routeVisits
	local variant = run.folder:GetAttribute("RouteVariant")
	routeVisits[index] = { name = name, variant = if type(variant) == "string" then variant else nil }
end

function BetaRunReport.VaultsOpened(run: RunUtil.Run): number
	local total = run.folder:GetAttribute("VaultsOpened")
	if type(total) == "number" then
		return math.max(0, math.floor(total))
	end
	return if run.folder:GetAttribute("VaultOpened") == true then 1 else 0
end

function BetaRunReport.Build(run: RunUtil.Run): { [string]: any }
	BetaRunReport.RecordVisit(run)
	local routeVisited: { Types.RouteVisit } = {}
	local recorded = visits[run] or {}
	for index, leg in run.route.legs do
		if recorded[index] then
			table.insert(routeVisited, recorded[index])
		elseif index <= math.max(1, run.legIndex) then
			table.insert(routeVisited, { name = leg.Name })
		end
	end
	local bosses: { string } = {}
	for id, defeated in run.bossesDefeated do
		if defeated then
			table.insert(bosses, id)
		end
	end
	table.sort(bosses, function(a, b)
		local first = Config.Bosses[a]
		local second = Config.Bosses[b]
		local firstZ = if first then first.GateZ else math.huge
		local secondZ = if second then second.GateZ else math.huge
		return if firstZ == secondZ then a < b else firstZ < secondZ
	end)
	local names = {}
	local nutcrackerDefeated = false
	for _, id in bosses do
		local boss = Config.Bosses[id]
		local enemyId = if boss then boss.Enemy else id
		local enemy = Config.Enemies[enemyId]
		nutcrackerDefeated = nutcrackerDefeated or enemyId == "NutcrackerKing"
		table.insert(names, if enemy then enemy.DisplayName else id)
	end
	return {
		durationSec = math.max(0, math.floor(os.clock() - run.startedAt)),
		routeSeed = run.seed,
		routeVisited = routeVisited,
		bossesDefeated = names,
		nutcrackerDefeated = nutcrackerDefeated,
		mimicsExposed = run.mimicsExposed,
		vaultsOpened = BetaRunReport.VaultsOpened(run),
		difficulty = run.difficulty,
		wrecksSalvaged = BetaRunReport.Count(run, "WrecksSalvaged"),
		townsVisited = BetaRunReport.Count(run, "TownsVisited"),
		bucksEarned = BetaRunReport.Count(run, "BucksEarned"),
		auroraCaught = run.folder:GetAttribute("AuroraCaughtBy") ~= nil,
	}
end

-- A whole, non-negative counter from a run folder attribute (0 when unset).
function BetaRunReport.Count(run: RunUtil.Run, attribute: string): number
	local value = run.folder:GetAttribute(attribute)
	return if type(value) == "number" and value == value then math.max(0, math.floor(value)) else 0
end

return table.freeze(BetaRunReport)
