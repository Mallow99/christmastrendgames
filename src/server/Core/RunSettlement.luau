--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Contracts.Remotes)
local Types = require(ReplicatedStorage.Contracts.Types)
local DataService = require("./DataService")
local QuestService = require("./QuestService")
local GroupBonusService = require("./GroupBonusService")

local RunSettlement = {}
-- A reserved run server carries each player's report across the teleport so the lodge can reopen it.
local reportObserver: ((Player, any) -> ())? = nil
local lastNights: { [Player]: { runId: string, number: number } } = {}

type Checkpoint = { receiptId: string, promptFavorite: boolean }
local checkpoints: { [Player]: Checkpoint } = {}

local function containsCheckpoint(snapshot: Types.Profile, checkpoint: Checkpoint): boolean
	return snapshot.ProcessedRuns[checkpoint.receiptId] == true
		and (not checkpoint.promptFavorite or snapshot.HasPromptedFavorite)
end

local function completeCheckpoint(player: Player, checkpoint: Checkpoint)
	if checkpoints[player] ~= checkpoint then
		return
	end
	checkpoints[player] = nil
	if checkpoint.promptFavorite and player.Parent == Players then
		player:SetAttribute("ExpressPromptFavorite", true)
	end
end

local function saveCheckpoint(player: Player, checkpoint: Checkpoint)
	local saved = DataService.SaveUntil(player, function(snapshot)
		return containsCheckpoint(snapshot, checkpoint)
	end)
	if saved then
		completeCheckpoint(player, checkpoint)
	end
end

DataService.Saved:Connect(function(_userId: number, _stats: Types.LifetimeStats, player: Player)
	-- An autosave can satisfy a settlement after the immediate checkpoint attempt times out.
	local checkpoint = checkpoints[player]
	if
		checkpoint
		and DataService.HasSaved(player, function(snapshot)
			return containsCheckpoint(snapshot, checkpoint)
		end)
	then
		completeCheckpoint(player, checkpoint)
	end
end)

DataService.BecameWritable:Connect(function(player: Player)
	local checkpoint = checkpoints[player]
	if checkpoint then
		task.spawn(saveCheckpoint, player, checkpoint)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastNights[player] = nil
	checkpoints[player] = nil
end)

local function finite(value: number): boolean
	return type(value) == "number" and value >= 0 and value < math.huge
end

function RunSettlement.RecordNight(player: Player, runId: string, nightNumber: number): boolean
	if
		player.Parent ~= Players
		or player:GetAttribute("ExpressRunId") ~= runId
		or not finite(nightNumber)
		or nightNumber < 1
		or nightNumber % 1 ~= 0
	then
		return false
	end
	local previous = lastNights[player]
	if previous and previous.runId == runId and nightNumber <= previous.number then
		return false
	end
	local recorded = DataService.EditEarned(player, function(data)
		data.Stats.nightsSurvived += 1
		QuestService.Record(data, "nightsSurvived", 1)
		return true
	end)
	if recorded then
		lastNights[player] = { runId = runId, number = nightNumber }
	end
	return recorded
end

function RunSettlement.Finish(
	player: Player,
	runId: string,
	receiptId: string,
	result: Types.RunEnded
): boolean
	if player.Parent ~= Players or player:GetAttribute("ExpressRunId") ~= runId then
		return false
	end
	if
		type(result) ~= "table"
		or not finite(result.distanceKm)
		or not finite(result.kidsRescued)
		or not finite(result.ornamentsEarned)
		or type(result.victory) ~= "boolean"
	then
		return false
	end
	local profile = DataService.Get(player)
	if profile and profile.ProcessedRuns[receiptId] then
		return true
	end
	local distance = result.distanceKm
	local kids = math.floor(result.kidsRescued)
	local payout = 0
	local starterOffer = false
	local promptFavorite = false
	local accepted = DataService.EditEarned(player, function(data)
		payout = math.floor(
			result.ornamentsEarned
					* (if data.Entitlements.DoubleOrnaments then 2 else 1)
					* GroupBonusService.Multiplier(player)
				+ 1e-9
		)
		data.ProcessedRuns[receiptId] = true
		data.RunsCompleted += 1
		starterOffer = data.RunsCompleted == 1 and not data.StarterPackBought
		data.Ornaments += payout
		if payout > 0 and not data.HasPromptedFavorite then
			data.HasPromptedFavorite = true
			promptFavorite = true
		end
		data.Stats.kidsRescued += kids
		data.Stats.farthestKm = math.max(distance, data.Stats.farthestKm)
		if result.mimicsExposed and finite(result.mimicsExposed) then
			data.Stats.mimicsExposed += math.floor(result.mimicsExposed)
		end
		if result.vaultsOpened and finite(result.vaultsOpened) then
			data.Stats.vaultsOpened += math.floor(result.vaultsOpened)
		end
		if result.nutcrackerDefeated then
			data.Stats.nutcrackerWins += 1
		end
		if result.victory and result.difficulty == "Nightmare" and distance >= 60 then
			data.Stats.nightmare60Wins += 1
		end
		if result.victory then
			data.Stats.sanctuaryWins += 1
		end
		QuestService.Record(data, "kidsRescued", kids)
		QuestService.Record(data, "farthestKm", distance)
		return true
	end)
	lastNights[player] = nil
	if accepted then
		DataService.RecordOnboarding(player, "FirstRunSettled")
		-- A newer checkpoint saves earlier receipts too. Preserve the pending prompt during an outage.
		local previous = checkpoints[player]
		local checkpoint: Checkpoint = {
			receiptId = receiptId,
			promptFavorite = promptFavorite or (previous ~= nil and previous.promptFavorite),
		}
		checkpoints[player] = checkpoint
		task.spawn(saveCheckpoint, player, checkpoint)
	end
	local report = {
		kind = "RunResult",
		rewardRecorded = accepted,
		starterOffer = accepted and starterOffer,
		result = {
			durationSec = result.durationSec,
			routeSeed = result.routeSeed,
			routeVisited = result.routeVisited,
			bossesDefeated = result.bossesDefeated,
			presentsDelivered = result.presentsDelivered,
			enemiesKilled = result.enemiesKilled,
			candyBonds = result.candyBonds,
			bountiesCollected = result.bountiesCollected,
			revives = result.revives,
			vaultsOpened = result.vaultsOpened,
			wrecksSalvaged = result.wrecksSalvaged,
			townsVisited = result.townsVisited,
			bucksEarned = result.bucksEarned,
			auroraCaught = result.auroraCaught == true,
			classId = result.classId,
			difficulty = result.difficulty,
			victory = result.victory,
			distanceKm = distance,
			kidsRescued = kids,
			ornamentsEarned = if accepted then payout else 0,
		},
	}
	Remotes.Get().ShopAction:FireClient(player, report)
	local observer = reportObserver
	if observer then
		local ok, problem = pcall(function()
			observer(player, report)
			return nil
		end)
		if not ok then
			warn("[North Pole Express] Run report observer failed: " .. tostring(problem))
		end
	end
	return accepted
end

function RunSettlement.ObserveReports(observer: ((Player, any) -> ())?)
	reportObserver = observer
end

return table.freeze(RunSettlement)
