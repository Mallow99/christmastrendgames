--!strict
-- Playtest commands that edit saves: currencies, classes, liveries, passes, the Advent calendar, quests,
-- milestones, lore, codes and full resets, plus a server-wide clock offset for dated content. DebugCommands
-- registers these and gates them (Studio, ExpressConfig.Debug.AllowedUserIds, the experience owner while
-- Debug.CreatorCommands is on, and anyone /allow-ed this session). They work in the lodge and on a run.
-- Every change goes through DataService.Edit, so a change the save validator would reject never lands.
-- End any command with @name (part of a name or display name works) or @all to apply it to other players.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClassConfig = require(ReplicatedStorage.Contracts.ClassConfig)
local DailyRewardConfig = require(ReplicatedStorage.Contracts.DailyRewardConfig)
local DevClock = require(ReplicatedStorage.Utils.DevClock)
local LoreConfig = require(ReplicatedStorage.Contracts.LoreConfig)
local MonetizationConfig = require(ReplicatedStorage.Contracts.MonetizationConfig)
local QuestConfig = require(ReplicatedStorage.Contracts.QuestConfig)
local Types = require(ReplicatedStorage.Contracts.Types)
local AdventProgress = require("./AdventProgress")
local DataService = require("./DataService")
local PassEntitlement = require("./PassEntitlement")
local ProfileSchema = require("./ProfileSchema")
local QuestService = require("./QuestService")

type Handler = (player: Player, args: { string }) -> string?
type Update = (Types.Profile) -> (boolean, string?)

local DevProfileCommands = {}

local DAY = 86400

-- Splits a trailing @target off `args`. Returns the players to act on (or an error message).
function DevProfileCommands.Targets(player: Player, args: { string }): ({ Player }?, string?)
	local last = args[#args]
	if not last or string.sub(last, 1, 1) ~= "@" then
		return { player }, nil
	end
	table.remove(args)
	local wanted = string.lower(string.sub(last, 2))
	if wanted == "all" then
		return Players:GetPlayers(), nil
	end
	if wanted == "" or wanted == "me" then
		return { player }, nil
	end
	local found = {}
	for _, other in Players:GetPlayers() do
		if
			string.find(string.lower(other.Name), wanted, 1, true)
			or string.find(string.lower(other.DisplayName), wanted, 1, true)
		then
			table.insert(found, other)
		end
	end
	if #found == 0 then
		return nil, `Nobody here matches @{wanted}.`
	elseif #found > 1 then
		local names = {}
		for _, other in found do
			table.insert(names, other.Name)
		end
		return nil, `@{wanted} matches {table.concat(names, ", ")}; be more specific.`
	end
	return found, nil
end

-- Runs `update` on each target's save and reports per player.
local function apply(player: Player, args: { string }, label: string, update: Update): string
	local targets, problem = DevProfileCommands.Targets(player, args)
	if not targets then
		return problem or "No target."
	end
	local done, failed = {}, {}
	for _, target in targets do
		if not DataService.Get(target) then
			table.insert(failed, `{target.Name} (save not loaded)`)
		else
			local ok, reason = DataService.Edit(target, update)
			if ok then
				table.insert(done, target.Name)
			else
				table.insert(failed, `{target.Name} ({reason or "no change"})`)
			end
		end
	end
	local parts = {}
	if #done > 0 then
		table.insert(parts, `{label}: {table.concat(done, ", ")}`)
	end
	if #failed > 0 then
		table.insert(parts, `not changed: {table.concat(failed, "; ")}`)
	end
	return table.concat(parts, " · ")
end

local function number(text: string?): number?
	local value = tonumber(text or "")
	if value and value == value and math.abs(value) < 1e9 then
		return math.floor(value)
	end
	return nil
end

-- "/ornaments 500" adds; "/ornaments set 500" sets; negatives subtract (never below zero).
local function currency(command: string, field: string, label: string): Handler
	return function(player, args)
		local set = string.lower(args[1] or "") == "set"
		if set then
			table.remove(args, 1)
		end
		local amount = number(args[1])
		if not amount then
			return `Usage: /{command} <amount> | set <amount> [@name|@all]`
		end
		table.remove(args, 1)
		return apply(
			player,
			args,
			if set then `{label} set to {amount}` else `{label} {amount >= 0 and "+" or ""}{amount}`,
			function(data)
				local current = (data :: any)[field] :: number
				(data :: any)[field] = math.max(0, if set then amount else current + amount)
				return true
			end
		)
	end
end

local function lookup(order: { string }, wanted: string): string?
	local lower = string.lower(wanted)
	for _, id in order do
		if string.lower(id) == lower then
			return id
		end
	end
	for _, id in order do
		if string.find(string.lower(id), lower, 1, true) then
			return id
		end
	end
	return nil
end

local function passKeys(): { string }
	local keys = {}
	for key in MonetizationConfig.Gamepasses do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local function calendarIds(schedule: MonetizationConfig.CalendarSchedule): { string }
	local ids = {}
	for id in schedule.ByDate do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

local function describe(target: Player): string
	local data = DataService.Get(target)
	if not data then
		return `{target.Name}: save not loaded`
	end
	local classes, liveries, passes, claims, notes, milestones = 0, 0, 0, 0, 0, 0
	for _ in data.OwnedClasses do
		classes += 1
	end
	for _ in data.OwnedTrainLiveries do
		liveries += 1
	end
	for _, on in data.Entitlements do
		passes += if on then 1 else 0
	end
	for _ in data.CalendarClaims do
		claims += 1
	end
	for _ in data.DiscoveredNotes do
		notes += 1
	end
	for _ in data.Milestones do
		milestones += 1
	end
	return string.format(
		"%s: %d Ornaments · %d revive tokens · %d car credits · %d tickets · classes %d/%d (%s selected) · liveries %d/%d · passes %d · calendar %d opened · runs %d · notes %d · milestones %d%s",
		target.Name,
		data.Ornaments,
		data.ReviveTokens,
		data.ExtraCarCredits,
		data.CalendarTickets,
		classes,
		#ClassConfig.Order,
		data.SelectedClass,
		liveries,
		#MonetizationConfig.TrainLiveryOrder,
		passes,
		claims,
		data.RunsCompleted,
		notes,
		milestones,
		if DataService.IsWritable(target) then "" else " · READ-ONLY"
	)
end

-- Unix time of 12:00 UTC on a calendar date (days-from-civil; no dependence on the server's time zone).
local function utcNoon(year: number, month: number, day: number): number
	local y = if month <= 2 then year - 1 else year
	local era = (if y >= 0 then y else y - 399) // 400
	local yoe = y - era * 400
	local mp = (month + 9) % 12
	local doy = (153 * mp + 2) // 5 + day - 1
	local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
	local days = era * 146097 + doe - 719468
	return days * DAY + 12 * 3600
end

local function clockText(): string
	local offset = DevClock.Offset()
	local shown = os.date("!%a %b %d %Y %H:%M UTC", DevClock.Epoch())
	if offset == 0 then
		return `Clock is real: {shown}.`
	end
	return string.format("Clock shifted %+.1f days: %s. /time reset to undo.", offset / DAY, shown)
end

function DevProfileCommands.Install(register: (name: string, handler: Handler, help: string) -> ())
	register("data", function(player, args)
		local targets, problem = DevProfileCommands.Targets(player, args)
		if not targets then
			return problem
		end
		local lines = {}
		for _, target in targets do
			local line = describe(target)
			print("[DebugCommands] " .. line)
			table.insert(lines, line)
		end
		return table.concat(lines, "\n")
	end, "show a save summary")

	register("kit", function(player, args)
		return apply(
			player,
			args,
			"Full kit (5,000 Ornaments, 10 tokens, 10 car credits, 5 tickets, every class, livery and pass)",
			function(data)
				data.Ornaments += 5000
				data.ReviveTokens += 10
				data.ExtraCarCredits += 10
				data.CalendarTickets += 5
				for _, id in ClassConfig.Order do
					data.OwnedClasses[id] = true
				end
				for _, id in MonetizationConfig.TrainLiveryOrder do
					data.OwnedTrainLiveries[id] = true
				end
				for key, pass in MonetizationConfig.Gamepasses do
					PassEntitlement.Grant(data, key, pass)
				end
				return true
			end
		)
	end, "everything unlocked plus a stack of currency")

	register("ornaments", currency("ornaments", "Ornaments", "Ornaments"), "add/set Ornaments")
	register("tokens", currency("tokens", "ReviveTokens", "Revive tokens"), "add/set revive tokens")
	register(
		"carcredits",
		currency("carcredits", "ExtraCarCredits", "Car credits"),
		"add/set extra-car credits"
	)
	register(
		"tickets",
		currency("tickets", "CalendarTickets", "Missed Day Tickets"),
		"add/set Missed Day Tickets"
	)

	register("class", function(player, args)
		local lock = string.lower(args[1] or "") == "lock"
		if lock then
			table.remove(args, 1)
		end
		local wanted = args[1]
		if not wanted then
			return `Usage: /class [lock] <{table.concat(ClassConfig.Order, "|")}|all> [@name|@all]`
		end
		table.remove(args, 1)
		local ids = if string.lower(wanted) == "all"
			then ClassConfig.Order
			else { lookup(ClassConfig.Order, wanted) }
		if #ids == 0 then
			return `Unknown class. Try: {table.concat(ClassConfig.Order, ", ")}`
		end
		return apply(
			player,
			args,
			`{if lock then "Locked" else "Unlocked"} {table.concat(ids :: { string }, ", ")}`,
			function(data)
				for _, id in ids :: { string } do
					if lock then
						if id ~= ClassConfig.Default then
							data.OwnedClasses[id] = nil
						end
					else
						data.OwnedClasses[id] = true
					end
				end
				if not data.OwnedClasses[data.SelectedClass] then
					data.SelectedClass = ClassConfig.Default
				end
				return true
			end
		)
	end, "unlock or lock classes")

	register("livery", function(player, args)
		local lock = string.lower(args[1] or "") == "lock"
		if lock then
			table.remove(args, 1)
		end
		local order = MonetizationConfig.TrainLiveryOrder
		local wanted = args[1]
		if not wanted then
			return `Usage: /livery [lock] <{table.concat(order, "|")}|all> [@name|@all]`
		end
		table.remove(args, 1)
		local ids = if string.lower(wanted) == "all" then order else { lookup(order, wanted) }
		if #ids == 0 then
			return `Unknown livery. Try: {table.concat(order, ", ")}`
		end
		return apply(player, args, `{if lock then "Locked" else "Unlocked"} liveries`, function(data)
			for _, id in ids :: { string } do
				if lock then
					if id ~= "Classic" then
						data.OwnedTrainLiveries[id] = nil
					end
				else
					data.OwnedTrainLiveries[id] = true
				end
			end
			if not data.OwnedTrainLiveries[data.SelectedTrainLivery] then
				data.SelectedTrainLivery = "Classic"
			end
			return true
		end)
	end, "unlock or lock train liveries")

	register("pass", function(player, args)
		local revoke = string.lower(args[1] or "") == "revoke"
		if revoke then
			table.remove(args, 1)
		end
		local keys = passKeys()
		local wanted = args[1]
		if not wanted then
			return `Usage: /pass [revoke] <{table.concat(keys, "|")}|all> [@name|@all]  (test ownership only, no Robux)`
		end
		table.remove(args, 1)
		local chosen = if string.lower(wanted) == "all" then keys else { lookup(keys, wanted) }
		if #chosen == 0 then
			return `Unknown pass. Try: {table.concat(keys, ", ")}`
		end
		return apply(
			player,
			args,
			`{if revoke then "Revoked" else "Granted"} {table.concat(chosen :: { string }, ", ")}`,
			function(data)
				for _, key in chosen :: { string } do
					local pass = MonetizationConfig.Gamepasses[key]
					if revoke then
						data.Entitlements[key] = nil
						if pass.ClassId and pass.ClassId ~= ClassConfig.Default then
							data.OwnedClasses[pass.ClassId] = nil
						end
					else
						PassEntitlement.Grant(data, key, pass)
					end
				end
				if not data.OwnedClasses[data.SelectedClass] then
					data.SelectedClass = ClassConfig.Default
				end
				return true
			end
		)
	end, "grant or revoke game-pass ownership for testing")

	register("calendar", function(player, args)
		local action = string.lower(args[1] or "")
		if action == "reset" then
			table.remove(args, 1)
			return apply(player, args, "Calendar reset", function(data)
				data.CalendarClaims = {}
				data.CalendarStartAt = 0
				return true
			end)
		elseif action == "open" then
			table.remove(args, 1)
			local wanted = args[1]
			if not wanted then
				return "Usage: /calendar open <2026-12-06|all|today> [@name|@all]"
			end
			table.remove(args, 1)
			local now = DevClock.Epoch()
			return apply(player, args, "Opened calendar dates", function(data)
				if data.CalendarStartAt == 0 then
					data.CalendarStartAt = MonetizationConfig.Calendar.DayStart(now)
				end
				local schedule = MonetizationConfig.Calendar.ForStart(data.CalendarStartAt)
				local ids = calendarIds(schedule)
				local chosen: { string } = {}
				if string.lower(wanted) == "all" then
					chosen = ids
				elseif string.lower(wanted) == "today" then
					for _, id in ids do
						local day = schedule.ByDate[id]
						if now >= day.StartsAt and now < day.EndsAt then
							table.insert(chosen, id)
						end
					end
				else
					local id = lookup(ids, wanted)
					if id then
						table.insert(chosen, id)
					end
				end
				if #chosen == 0 then
					return false, `dates run {ids[1]} to {ids[#ids]}`
				end
				local opened = 0
				for _, id in chosen do
					-- Claim as if it were that day, so the real reward code runs.
					local day = schedule.ByDate[id]
					if AdventProgress.Claim(data, day.StartsAt + 1, id, false) then
						opened += 1
					end
				end
				return opened > 0, if opened > 0 then nil else "already opened"
			end)
		end
		return "Usage: /calendar open <date|all|today> | reset  (use /time to make a date the current day)"
	end, "open calendar dates or reset them")

	register("time", function(_player, args)
		local action = string.lower(args[1] or "")
		if action == "" then
			return clockText()
		elseif action == "reset" or action == "now" then
			DevClock.SetOffset(0)
			return clockText()
		end
		-- "+3d", "-1d", "+6h", or a calendar date "2026-12-24" (jumps to 12:00 UTC that day).
		local sign, amount, unit = string.match(action, "^([%+%-]?)(%d+%.?%d*)([dh])$")
		if amount then
			local seconds = tonumber(amount) :: number * (if unit == "d" then DAY else 3600)
			DevClock.SetOffset(DevClock.Offset() + (if sign == "-" then -seconds else seconds))
			return clockText()
		end
		local year, month, day = string.match(action, "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
		if year then
			local target =
				utcNoon(tonumber(year) :: number, tonumber(month) :: number, tonumber(day) :: number)
			DevClock.SetOffset(target - os.time())
			return clockText()
		end
		return "Usage: /time [+3d | -1d | +6h | 2026-12-24 | reset]  (shifts the whole server and its clients)"
	end, "shift the server date for calendar/quests/codes")

	register("quests", function(player, args)
		local action = string.lower(args[1] or "")
		table.remove(args, 1)
		if action == "complete" then
			local today = DailyRewardConfig.Day(DevClock.Epoch())
			return apply(player, args, "Today's quests ready to claim", function(data)
				data.QuestDay = today
				for _, quest in QuestConfig.ForDay(today) do
					local progress = data.Quests[quest.id]
					if not progress or not progress.claimed then
						data.Quests[quest.id] = { value = quest.target, claimed = false }
					end
				end
				return true
			end)
		elseif action == "reset" then
			return apply(player, args, "Quests reset", function(data)
				data.QuestDay = -1
				data.Quests = {}
				return true
			end)
		end
		return "Usage: /quests complete | reset [@name|@all]"
	end, "complete or reset today's quests")

	register("milestones", function(player, args)
		local action = string.lower(args[1] or "")
		table.remove(args, 1)
		if action == "all" then
			return apply(player, args, "Milestones reached (stats raised to each target)", function(data)
				for _, milestone in QuestConfig.Milestones do
					local stats = data.Stats :: any
					stats[milestone.metric] = math.max(stats[milestone.metric], milestone.target)
				end
				QuestService.Record(data, "kidsRescued", 0) -- awards Ornaments, titles and milestone classes
				return true
			end)
		elseif action == "reset" then
			return apply(player, args, "Milestones and stats reset", function(data)
				data.Milestones = {}
				data.Title = ""
				data.Stats = ProfileSchema.New().Stats
				return true
			end)
		end
		return "Usage: /milestones all | reset [@name|@all]"
	end, "reach every milestone or reset stats")

	register("lore", function(player, args)
		local action = string.lower(args[1] or "")
		table.remove(args, 1)
		if action == "all" then
			return apply(player, args, "Every lore note found", function(data)
				for _, note in LoreConfig.Notes do
					if not data.DiscoveredNotes[note.Id] then
						data.DiscoveredNotes[note.Id] = true
						data.Stats.notesFound += 1
					end
				end
				QuestService.Record(data, "notesFound", 0)
				return true
			end)
		elseif action == "reset" then
			return apply(player, args, "Lore notes reset", function(data)
				data.DiscoveredNotes = {}
				data.Stats.notesFound = 0
				return true
			end)
		end
		return "Usage: /lore all | reset [@name|@all]"
	end, "find every lore note or forget them")

	register("codes", function(player, args)
		if string.lower(args[1] or "") ~= "reset" then
			return "Usage: /codes reset [@name|@all]  (lets codes be redeemed again)"
		end
		table.remove(args, 1)
		return apply(player, args, "Redeemed codes cleared", function(data)
			data.RedeemedCodes = {}
			return true
		end)
	end, "clear redeemed codes")

	register("onboarding", function(player, args)
		if string.lower(args[1] or "") ~= "reset" then
			return "Usage: /onboarding reset [@name|@all]  (shows the welcome card again)"
		end
		table.remove(args, 1)
		return apply(player, args, "Welcome card will show again", function(data)
			data.OnboardingSeen = false
			return true
		end)
	end, "replay the first-time welcome")

	register("starterpack", function(player, args)
		if string.lower(args[1] or "") ~= "reset" then
			return "Usage: /starterpack reset [@name|@all]  (offer shows again once you've finished a run)"
		end
		table.remove(args, 1)
		return apply(player, args, "Starter Pack offer reset", function(data)
			data.StarterPackBought = false
			return true
		end)
	end, "make the Starter Pack offer show again")

	register("runs", function(player, args)
		local amount = number(args[1])
		if not amount then
			return "Usage: /runs <count> [@name|@all]  (sets runs completed)"
		end
		table.remove(args, 1)
		return apply(player, args, `Runs completed set to {math.max(0, amount)}`, function(data)
			data.RunsCompleted = math.max(0, amount)
			return true
		end)
	end, "set runs completed")

	register("stat", function(player, args)
		local defaults = ProfileSchema.New().Stats :: any
		local names = {}
		for name in defaults do
			table.insert(names, name)
		end
		table.sort(names)
		local name = args[1] and lookup(names, args[1])
		local amount = number(args[2])
		if not name or not amount then
			return `Usage: /stat <{table.concat(names, "|")}> <value> [@name|@all]`
		end
		table.remove(args, 1)
		table.remove(args, 1)
		return apply(player, args, `{name} set to {math.max(0, amount)}`, function(data)
			(data.Stats :: any)[name] = math.max(0, amount)
			QuestService.Record(data, name :: any, 0)
			return true
		end)
	end, "set a lifetime stat (drives milestones)")

	register("reset", function(player, args)
		local confirmed = false
		for i = #args, 1, -1 do
			if string.lower(args[i]) == "confirm" then
				table.remove(args, i)
				confirmed = true
			end
		end
		if not confirmed then
			return "This wipes the save back to a brand-new player. Type /reset confirm [@name|@all]."
		end
		return apply(player, args, "Save reset to a new player", function(data)
			local fresh = ProfileSchema.New() :: any
			local keep = {
				ProcessedReceipts = data.ProcessedReceipts, -- real purchases must never replay
				ProcessedRuns = data.ProcessedRuns,
			}
			for key in data :: any do
				(data :: any)[key] = nil
			end
			for key, value in fresh do
				(data :: any)[key] = value
			end
			data.ProcessedReceipts = keep.ProcessedReceipts
			data.ProcessedRuns = keep.ProcessedRuns
			data.CalendarStartAt = MonetizationConfig.Calendar.DayStart(DevClock.Epoch())
			return true
		end)
	end, "wipe a save to brand new")
end

return DevProfileCommands
