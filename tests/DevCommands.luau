--!nocheck
-- Playtest save commands (DevProfileCommands through DebugCommands): every edit must pass the real save
-- validator, apply to the right player (@name, @all), work in the lodge, and stay refused for ordinary players
-- outside Studio. The dev clock must move the dates the calendar and quests use.
--   lune run tests/DevCommands

local roblox = require("@lune/roblox")
local Engine = require("./support/ExpressEngine")
local ROOT = string.gsub(require("@lune/process").cwd, "/$", "")

local game = Engine.newGame()
Engine.game = game
local SSS = game:GetService("ServerScriptService")
local RS = game:GetService("ReplicatedStorage")
Engine.buildTree(game, ROOT)
local server = SSS

local passed, failed = 0, 0
local function check(ok, label)
	if ok then
		passed += 1
		print("ok  " .. label)
	else
		failed += 1
		print("FAIL  " .. label)
	end
end

-- Saves: the real schema and validator behind a minimal DataService.
local ProfileSchema = Engine.require(server.Core.ProfileSchema)
local profiles = {}
local loadModule = Engine.require
function Engine.require(module)
	if module == server.Core.DataService then
		return {
			Get = function(player)
				return profiles[player]
			end,
			IsWritable = function(player)
				return profiles[player] ~= nil
			end,
			Edit = function(player, update)
				local current = profiles[player]
				if not current then
					return false, "Your save is read-only right now."
				end
				local draft = ProfileSchema.Copy(current)
				local ok, accepted, reason = pcall(update, draft)
				if not ok then
					error(accepted)
				end
				if accepted ~= true then
					return false, reason
				end
				if not ProfileSchema.Validate(draft) then
					return false, "INVALID SAVE"
				end
				profiles[player] = draft
				return true, reason
			end,
		}
	end
	return loadModule(module)
end

local DebugCommands = Engine.require(server.Gameplay.DebugCommands)
local ClassConfig = Engine.require(RS.Contracts.ClassConfig)
local Monetization = Engine.require(RS.Contracts.MonetizationConfig)
local LoreConfig = Engine.require(RS.Contracts.LoreConfig)
local DevClock = Engine.require(RS.Utils.DevClock)

local owner = Engine.newPlayer(game, 701, "Owner")
local friend = Engine.newPlayer(game, 702, "BuddyBoy")
local other = Engine.newPlayer(game, 703, "Kid")
for _, player in { owner, friend, other } do
	profiles[player] = ProfileSchema.New()
end

local function run(player, text)
	return DebugCommands.Execute(player, text) or ""
end
local function valid(player)
	return ProfileSchema.Validate(profiles[player])
end

---------------------------------------------------------------- permissions
check(DebugCommands.Execute(owner, "/ornaments 100") == nil, "save commands are refused outside Studio")
check(profiles[owner].Ornaments == 0, "a refused command changes nothing")
Engine.method("IsStudio", function()
	return true
end, "RunService")

---------------------------------------------------------------- /help
local missing = DebugCommands.MissingHelp()
check(#missing == 0, "every dev command has a help line (missing: " .. table.concat(missing, ", ") .. ")")
local sheet = DebugCommands.Help()
local rows, topics = 0, {}
for _, section in sheet do
	topics[section.title] = true
	rows += #section.rows
	for _, row in section.rows do
		check(string.sub(row[1], 1, 1) == "/" and row[2] ~= "", `help row {row[1]} has usage and text`)
	end
end
check(rows >= 60 and topics.Enemies and topics.Travel, `the help sheet lists every command by topic ({rows})`)
local fxBefore = #(Engine.fired.ExpressFx or {})
check(string.find(run(owner, "/help"), "listed in chat", 1, true) ~= nil, "/help works in the lodge")
local sent = (Engine.fired.ExpressFx or {})[fxBefore + 1]
check(
	sent and sent.payload.kind == "DevHelp" and #sent.payload.sections == #sheet,
	"/help sends the sheet to chat"
)
local one = DebugCommands.Help("spawn")
check(#one == 1 and #one[1].rows == 1 and string.find(one[1].rows[1][1], "/spawn", 1, true), "/help spawn")
check(#DebugCommands.Help("enemies") == 1, "/help <topic or command> narrows it")
check(string.find(run(owner, "/help nothing"), "No command", 1, true) ~= nil, "/help with a typo says so")

---------------------------------------------------------------- currencies
check(string.find(run(owner, "/ornaments 500"), "Owner", 1, true) ~= nil, "/ornaments works in the lodge")
check(profiles[owner].Ornaments == 500, "/ornaments adds")
run(owner, "/ornaments -800")
check(profiles[owner].Ornaments == 0, "/ornaments never goes below zero")
run(owner, "/ornaments set 1234")
check(profiles[owner].Ornaments == 1234, "/ornaments set")
run(owner, "/tokens 3")
run(owner, "/carcredits 2")
run(owner, "/tickets 4")
check(
	profiles[owner].ReviveTokens == 3
		and profiles[owner].ExtraCarCredits == 2
		and profiles[owner].CalendarTickets == 4,
	"/tokens, /carcredits, /tickets"
)
check(string.find(run(owner, "/ornaments"), "Usage", 1, true) ~= nil, "a bad amount shows usage")

---------------------------------------------------------------- targets
run(owner, "/ornaments 50 @budd")
check(
	profiles[friend].Ornaments == 50 and profiles[owner].Ornaments == 1234,
	"@partial-name targets another player"
)
run(owner, "/ornaments 7 @all")
check(
	profiles[friend].Ornaments == 57 and profiles[other].Ornaments == 7 and profiles[owner].Ornaments == 1241,
	"@all targets everyone"
)
check(string.find(run(owner, "/ornaments 1 @nobody"), "Nobody", 1, true) ~= nil, "unknown @name is reported")

---------------------------------------------------------------- classes, liveries, passes
run(owner, "/class all")
local all = true
for _, id in ClassConfig.Order do
	all = all and profiles[owner].OwnedClasses[id] == true
end
check(all and valid(owner), "/class all unlocks every class")
local paid = ClassConfig.Order[#ClassConfig.Order]
profiles[owner].SelectedClass = paid
run(owner, "/class lock all")
check(
	profiles[owner].OwnedClasses.Traveler == true
		and profiles[owner].OwnedClasses[paid] == nil
		and profiles[owner].SelectedClass == ClassConfig.Default
		and valid(owner),
	"/class lock all keeps Traveler and reselects it"
)
run(owner, "/class " .. string.lower(paid) .. " @kid")
check(profiles[other].OwnedClasses[paid] == true, "/class <id> @name")
run(owner, "/livery all")
check(profiles[owner].OwnedTrainLiveries.GoldenPolar == true and valid(owner), "/livery all")
run(owner, "/livery lock all")
check(
	profiles[owner].OwnedTrainLiveries.Classic == true
		and profiles[owner].OwnedTrainLiveries.GoldenPolar == nil,
	"/livery lock all"
)
run(owner, "/pass all")
local passCount = 0
for key in Monetization.Gamepasses do
	passCount += if profiles[owner].Entitlements[key] then 1 else 0
end
check(
	passCount > 0 and profiles[owner].Entitlements.DoubleOrnaments == true and valid(owner),
	"/pass all grants test ownership"
)
run(owner, "/pass revoke all")
check(next(profiles[owner].Entitlements) == nil and valid(owner), "/pass revoke all")

---------------------------------------------------------------- calendar and clock
run(owner, "/calendar open all")
local opened = 0
for _ in profiles[owner].CalendarClaims do
	opened += 1
end
local dates = 0
for _ in Monetization.Calendar.ByDate do
	dates += 1
end
check(opened == dates and valid(owner), `/calendar open all opens every date ({opened}/{dates})`)
check(profiles[owner].Ornaments > 1241, "opening dates pays their rewards")
run(owner, "/calendar reset")
check(next(profiles[owner].CalendarClaims) == nil, "/calendar reset")
run(owner, "/time 2026-12-24")
local day = Monetization.Calendar.ByDate["2026-12-24"]
check(
	DevClock.Epoch() >= day.StartsAt and DevClock.Epoch() < day.EndsAt,
	"/time <date> lands inside that calendar day"
)
run(owner, "/calendar open today")
check(profiles[owner].CalendarClaims["2026-12-24"] == true, "/calendar open today follows the dev clock")
run(owner, "/calendar reset")
run(owner, "/time 2026-12-06")
run(owner, "/calendar open today")
check(
	profiles[owner].CalendarClaims["2026-12-06"] == true and profiles[owner].CalendarStartAt > 0,
	"/calendar open today generates per-player schedule from current dev clock"
)
run(owner, "/time 2026-12-24")
run(owner, "/time +1d")
check(DevClock.Epoch() >= day.EndsAt, "/time +1d moves a day on")
run(owner, "/time reset")
check(DevClock.Offset() == 0, "/time reset")

---------------------------------------------------------------- quests, milestones, lore, flags
run(owner, "/quests complete")
local ready = 0
for _, progress in profiles[owner].Quests do
	ready += if not progress.claimed then 1 else 0
end
check(ready > 0 and valid(owner), "/quests complete readies today's quests")
run(owner, "/quests reset")
check(profiles[owner].QuestDay == -1 and next(profiles[owner].Quests) == nil, "/quests reset")
local before = profiles[owner].Ornaments
run(owner, "/milestones all")
check(
	next(profiles[owner].Milestones) ~= nil and profiles[owner].Ornaments > before and valid(owner),
	"/milestones all pays out"
)
run(owner, "/milestones reset")
check(next(profiles[owner].Milestones) == nil and profiles[owner].Stats.kidsRescued == 0, "/milestones reset")
run(owner, "/lore all")
check(profiles[owner].Stats.notesFound == #LoreConfig.Notes and valid(owner), "/lore all")
run(owner, "/lore reset")
check(next(profiles[owner].DiscoveredNotes) == nil and profiles[owner].Stats.notesFound == 0, "/lore reset")
profiles[owner].RedeemedCodes.NORTHPOLE = true
profiles[owner].OnboardingSeen = true
profiles[owner].StarterPackBought = true
run(owner, "/codes reset")
run(owner, "/onboarding reset")
run(owner, "/starterpack reset")
run(owner, "/runs 3")
run(owner, "/stat farthestkm 42")
check(
	next(profiles[owner].RedeemedCodes) == nil
		and profiles[owner].OnboardingSeen == false
		and profiles[owner].StarterPackBought == false
		and profiles[owner].RunsCompleted == 3
		and profiles[owner].Stats.farthestKm == 42
		and valid(owner),
	"/codes, /onboarding, /starterpack, /runs, /stat"
)

run(owner, "/kit @budd")
check(
	profiles[friend].Ornaments >= 5000
		and profiles[friend].OwnedClasses[paid] == true
		and profiles[friend].OwnedTrainLiveries.GoldenPolar == true
		and profiles[friend].Entitlements.DoubleOrnaments == true
		and valid(friend),
	"/kit @name unlocks everything"
)

---------------------------------------------------------------- reset
profiles[owner].ProcessedReceipts["receipt-1"] = true
check(
	string.find(run(owner, "/reset"), "confirm", 1, true) ~= nil and profiles[owner].RunsCompleted == 3,
	"/reset asks for confirm"
)
run(owner, "/reset confirm")
check(
	profiles[owner].Ornaments == 0
		and profiles[owner].RunsCompleted == 0
		and profiles[owner].ProcessedReceipts["receipt-1"] == true
		and valid(owner),
	"/reset confirm wipes the save but keeps processed receipts"
)
check(string.find(run(owner, "/data @all"), "BuddyBoy", 1, true) ~= nil, "/data @all summarises saves")
local saveRows = DebugCommands.Help("save")
check(
	#saveRows == 1
		and string.find(saveRows[1].rows[2][1] .. saveRows[1].rows[3][1], "/ornaments", 1, true) ~= nil,
	"/help lists the save commands"
)

---------------------------------------------------------------- session permissions
Engine.method("IsStudio", function()
	return false
end, "RunService")
check(DebugCommands.Execute(friend, "/ornaments 5") == nil, "outside Studio a friend can't use commands")
DebugCommands.Execute(friend, "/allow @budd")
check(DebugCommands.Execute(friend, "/ornaments 5") == nil, "and can't allow themselves")
Engine.method("IsStudio", function()
	return true
end, "RunService")
run(owner, "/allow @budd")
Engine.method("IsStudio", function()
	return false
end, "RunService")
check(DebugCommands.Execute(friend, "/ornaments 5") ~= nil, "/allow @name grants commands for the session")
check(DebugCommands.Execute(other, "/ornaments 5") == nil, "others stay refused")

---------------------------------------------------------------- legacy chat fallback
Engine.method("IsStudio", function()
	return true
end, "RunService")
for _, player in { owner, friend, other } do
	player.Chatted = Engine.Signal.new("Chatted")
end
local beforeChatted = profiles[owner].Ornaments
DebugCommands.Start()
owner.Chatted:Fire("/ornaments 25")
check(profiles[owner].Ornaments == beforeChatted + 25, "LegacyChatService Player.Chatted triggers commands")

-- Modern TextChatService registration parents commands directly under TextChatCommands (no wrapper folder).
local TextChatService = Engine.Mock.new("TextChatService", "TextChatService")
game.__services.TextChatService = TextChatService
local commandsFolder = Engine.Mock.new("Folder", "TextChatCommands")
commandsFolder.Parent = TextChatService
TextChatService.ChatVersion = roblox.Enum.ChatVersion.TextChatService
-- Reset module loaded cache locally to verify Start() under TextChatService.
local dcSrc = SSS.Gameplay.DebugCommands
local freshMod = Engine.Mock.new("ModuleScript", "DebugCommandsFresh")
freshMod.__path = dcSrc.__path
freshMod.Parent = dcSrc.Parent
local freshDc = Engine.require(freshMod)
freshDc.Start()
local sampleCmd = commandsFolder:FindFirstChild("Express_station")
check(
	sampleCmd ~= nil
		and sampleCmd.PrimaryAlias == "/station"
		and TextChatService:FindFirstChild("ExpressDebugCommands") == nil,
	"TextChatService registers enabled commands directly under TextChatCommands"
)

-- Late TextChatCommands creation: commands reparent once Roblox creates the TextChatCommands folder.
commandsFolder:Destroy()
local lateMod = Engine.Mock.new("ModuleScript", "DebugCommandsLate")
lateMod.__path = dcSrc.__path
lateMod.Parent = dcSrc.Parent
local lateDc = Engine.require(lateMod)
lateDc.Start()
check(
	TextChatService:FindFirstChild("Express_station") ~= nil,
	"DebugCommands falls back to TextChatService root before TextChatCommands exists"
)
local lateFolder = Engine.Mock.new("Folder", "TextChatCommands")
lateFolder.Parent = TextChatService
check(
	lateFolder:FindFirstChild("Express_station") ~= nil
		and TextChatService:FindFirstChild("Express_station") == nil,
	"TextChatCommands ChildAdded reparents all Express_* commands into TextChatCommands"
)

for _, w in Engine.warnings do
	print("WARN  " .. w)
end
check(#Engine.warnings == 0, "no engine warnings")
print(`Dev commands: {passed} passed, {failed} failed`)
if failed > 0 then
	error("DevCommands failed")
end
