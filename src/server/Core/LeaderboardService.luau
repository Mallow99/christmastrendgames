--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GameConfig = require(ReplicatedStorage.Contracts.GameConfig)
local Config = require(ReplicatedStorage.Contracts.SocialConfig)
local Types = require(ReplicatedStorage.Contracts.Types)
local DataService = require("./DataService")
local LobbyBuilder = require("./LobbyBuilder")

type Board = {
	sign: TextLabel,
	title: string,
	store: OrderedDataStore?,
	value: (Types.LifetimeStats, number) -> number,
	display: (number) -> string,
	pending: { [number]: number },
	written: { [number]: number },
	onRendered: (({ Row }) -> ())?,
}
type Row = { key: string, value: number }

local LeaderboardService = {}
local storedNames: { [number]: string } = {}
local isStudio = RunService:IsStudio()

local function playerName(userId: number): string
	local user = Players:GetPlayerByUserId(userId)
	if user then
		return user.Name
	end
	if storedNames[userId] then
		return storedNames[userId]
	end
	local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	if ok and type(name) == "string" then
		storedNames[userId] = name
		return name
	end
	return "Player " .. tostring(userId)
end

local function render(board: Board)
	local rows: { Row } = {}
	if board.store then
		if DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.GetSortedAsync) < 1 then
			return
		end
		local ok, result = pcall(function()
			return (board.store :: OrderedDataStore)
				:GetSortedAsync(false, Config.LeaderboardRows, 1)
				:GetCurrentPage()
		end)
		if not ok then
			return
		end
		rows = result :: any
	else
		for userId, value in board.written do
			table.insert(rows, { key = tostring(userId), value = value })
		end
		table.sort(rows, function(a, b)
			if a.value == b.value then
				return a.key < b.key
			end
			return a.value > b.value
		end)
	end
	local lines = { board.title, "" }
	for index, row in rows do
		if index > Config.LeaderboardRows then
			break
		end
		local userId = tonumber(row.key)
		if userId then
			table.insert(
				lines,
				string.format("%d. %s  ·  %s", index, playerName(userId), board.display(row.value))
			)
		end
	end
	if #lines == 2 then
		table.insert(lines, "No scores yet")
	end
	board.sign.Text = table.concat(lines, "\n")
	if board.onRendered then
		board.onRendered(rows)
	end
end

local function flush(board: Board, limit: number)
	local sent = 0
	for userId, value in board.pending do
		local store = board.store
		if store then
			if
				DataStoreService:GetRequestBudgetForRequestType(
						Enum.DataStoreRequestType.SetIncrementSortedAsync
					)
					< 1
				or DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.GetAsync) < 1
			then
				break
			end
			local ok = pcall(function()
				store:UpdateAsync(tostring(userId), function(current)
					return math.max(value, if type(current) == "number" then current else 0)
				end)
			end)
			if not ok then
				break
			end
		end
		board.written[userId] = math.max(value, board.written[userId] or 0)
		if (board.pending[userId] or 0) <= value then
			board.pending[userId] = nil
		end
		sent += 1
		if sent >= limit then
			break
		end
	end
end

local function formatDonationGoals(totalRobux: number): string
	local nextGoal = GameConfig.DonationGoals[#GameConfig.DonationGoals]
	for _, goal in GameConfig.DonationGoals do
		if totalRobux < goal.Target then
			nextGoal = goal
			break
		end
	end
	local lines = {
		"DONATION GOALS",
		string.format("Raised: %d / %d R$", totalRobux, nextGoal.Target),
		string.format("Next: %s", nextGoal.Title),
		"",
	}
	for _, goal in GameConfig.DonationGoals do
		local mark = if totalRobux >= goal.Target then "✓" else "○"
		table.insert(lines, string.format("%s %d R$ · %s", mark, goal.Target, goal.Title))
	end
	return table.concat(lines, "\n")
end

function LeaderboardService.Start(lobby: LobbyBuilder.Lobby)
	local function create(
		key: string,
		title: string,
		x: number,
		value: (Types.LifetimeStats, number) -> number,
		display: ((number) -> string)?,
		onRendered: (({ Row }) -> ())?
	): Board
		return {
			sign = LobbyBuilder.Board(
				lobby.Model,
				key,
				Vector3.new(x, 3.7, 38.2),
				title .. "\n\nNo scores yet"
			),
			title = title,
			store = if isStudio
				then nil
				else DataStoreService:GetOrderedDataStore("Express_" .. key .. "_v1"),
			value = value,
			display = display or function(score: number)
				return tostring(score)
			end,
			pending = {},
			written = {},
			onRendered = onRendered,
		}
	end

	local function updateGoals(rows: { Row })
		local total = 0
		for _, row in rows do
			total += row.value
		end
		lobby.DonationGoalLabel.Text = formatDonationGoals(total)
	end
	lobby.DonationGoalLabel.Text = formatDonationGoals(0)

	local boards = {
		create("RescueLeaders", "Most Kids Rescued", -49, function(stats)
			return stats.kidsRescued
		end),
		create("DistanceLeaders", "Farthest Distance", -39.5, function(stats)
			return math.round(stats.farthestKm * 1000)
		end, function(metres)
			return string.format("%.2f km", metres / 1000)
		end),
		create("SanctuaryLeaders", "Most Sanctuary Wins", -30, function(stats)
			return stats.sanctuaryWins
		end),
		create("TopDonors", "Top Donors", 45.5, function(_stats, donatedRobux)
			return donatedRobux
		end, function(robux)
			return string.format("%d R$", robux)
		end, updateGoals),
	}

	local function queue(userId: number, stats: Types.LifetimeStats, _player: Player?, donatedRobux: number?)
		local donated = donatedRobux or 0
		for _, board in boards do
			local value = board.value(stats, donated)
			if value > math.max(board.pending[userId] or 0, board.written[userId] or 0) then
				board.pending[userId] = value
			end
		end
	end
	DataService.Loaded:Connect(function(player: Player)
		local data = DataService.Get(player)
		if data then
			queue(player.UserId, data.Stats, player, data.DonatedRobux)
		end
	end)
	DataService.Saved:Connect(queue)

	task.spawn(function()
		local nextRefresh = 0
		while true do
			local now = os.clock()
			for _, board in boards do
				flush(board, 3)
				if now >= nextRefresh then
					render(board)
				end
			end
			if now >= nextRefresh then
				nextRefresh = now + (if isStudio then 8 else Config.LeaderboardRefreshSec)
			end
			task.wait(8)
		end
	end)
end

return table.freeze(LeaderboardService)
