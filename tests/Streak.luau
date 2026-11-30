--!strict
-- The daily streak (Shop/Streak, Config/Shop.Streak): the day turns at Central midnight; the first visit of a
-- day pays Legacy; consecutive days climb the reward list and loop; a missed day starts over; it's kept on the
-- run through a bankruptcy; and with the flag off (the default) nothing is paid. Through the production loop
-- with a do-nothing world and a patched config.

local Loop = require("../src/server/Loops/Shop/Loop")
local ProfileSchema = require("../src/server/Data/ProfileSchema")
local Runtime = require("../src/server/Services/LoopService/Runtime")
local Shop = require("../src/shared/Config/Shop")
local Store = require("../src/shared/Config/Store")
local Streak = require("../src/shared/Shop/Streak")

-- Pure rules ------------------------------------------------------------------------------------------------
local DAY = 86400
local central = -6
-- 2026-12-01 00:00 CT is 06:00 UTC
local dec1 = 1796104800
assert(os.date("!%Y-%m-%d %H:%M", dec1) == "2026-12-01 06:00", "fixture is Dec 1 midnight Central")
local d1 = Streak.DayOf(dec1, central)
assert(Streak.DayOf(dec1 - 1, central) == d1 - 1, "11:59 PM Central is still the day before")
assert(Streak.DayOf(dec1 + DAY - 1, central) == d1, "and the day lasts until the next Central midnight")

local rewards = { 1, 2, 5 }
local streak = { Day = 0, Count = 0 }
assert(Streak.Claim(streak, d1, rewards) == 1 and streak.Count == 1, "first visit: day 1")
assert(Streak.Claim(streak, d1, rewards) == 0 and streak.Count == 1, "again the same day: nothing")
assert(Streak.Claim(streak, d1 + 1, rewards) == 2 and streak.Count == 2, "next day: day 2")
assert(Streak.Claim(streak, d1 + 2, rewards) == 5, "day 3")
assert(Streak.Claim(streak, d1 + 3, rewards) == 1 and streak.Count == 4, "the list loops")
assert(Streak.Claim(streak, d1 + 5, rewards) == 1 and streak.Count == 1, "a missed day starts over")
assert(Streak.Claim(streak, d1 + 4, rewards) == 0, "a clock going backwards pays nothing")
assert(Streak.Claim({ Day = 0, Count = 0 }, d1, {}) == 0, "no rewards configured: nothing")

-- Through the loop ------------------------------------------------------------------------------------------
local function run(enabled: boolean)
	local patched = table.clone(Shop) :: any
	patched.Streak = { Enabled = enabled, Rewards = { 1, 2, 5 }, DayOffsetHours = central }
	patched.ChristmasGift = { Enabled = enabled, Legacy = 10, Month = 12, Day = 25 }
	local unix = dec1 + 3600
	local now = 0
	local notices: { string } = {}
	local events: { [string]: number } = {}
	local profiles: { [any]: any } = {}
	local player = { Name = "P", DisplayName = "P", UserId = 7 } :: any
	local noop = function() end
	local world = setmetatable({
		Mount = function()
			return "Plot1"
		end,
		Notify = function(_who, text)
			table.insert(notices, text)
		end,
	}, {
		__index = function()
			return noop
		end,
	}) :: any
	local data: Runtime.DataService = {
		GetProfile = function(_, who)
			return profiles[who]
		end,
		GetData = function(_, who)
			return if profiles[who] then profiles[who].Data else nil
		end,
		AddCoins = function(_, who, amount)
			profiles[who].Data.Coins += amount
			return true, nil
		end,
		TrySpendCoins = function(_, who, amount)
			if profiles[who].Data.Coins < amount then
				return false, "InsufficientCoins"
			end
			profiles[who].Data.Coins -= amount
			return true, nil
		end,
		Update = function(_, who, edit)
			local draft = assert(ProfileSchema.Copy(profiles[who].Data)) :: any
			local ok, reason = edit(draft)
			if ok then
				profiles[who].Data = draft
			end
			return ok, reason
		end,
	}
	local definition = Loop.Create({
		Shared = {
			Floor = require("../src/shared/Shop/Floor"),
			Stock = require("../src/shared/GiftShop/Stock"),
			Store = Store,
			Shop = patched,
			Save = require("../src/shared/Shop/Save"),
			Recipes = require("../src/shared/Config/Recipes"),
			Materials = require("../src/shared/Config/Materials"),
			Customers = require("../src/shared/Shop/Customers"),
			Rating = require("../src/shared/GiftShop/Rating"),
			Orders = require("../src/shared/Shop/Orders"),
			Staff = require("../src/shared/Shop/Staff"),
			Run = require("../src/shared/Shop/Run"),
			Lines = require("../src/shared/Shop/Lines"),
			Year = require("../src/shared/GiftShop/Year"),
			Streak = Streak,
		},
		World = world,
		Analytics = {
			Event = function(_self, _who, name)
				events[name] = (events[name] or 0) + 1
				return true
			end,
			Step = function()
				return true
			end,
		},
		Now = function()
			return now
		end,
		Schedule = function() end,
		Random = function()
			return 0.5
		end,
		IsStudio = function()
			return true
		end,
		Holiday = {
			Now = function()
				return unix
			end,
			IsOpen = function()
				return false
			end,
			EndsAt = 0,
			PreviewDecor = false,
			StudioPreviewSeconds = 600,
		},
	} :: any)
	local snapshots: { [any]: any } = {}
	local runtime = Runtime.new(definition, data, function(who, snap)
		snapshots[who] = snap
	end, function()
		return now
	end)
	runtime:Start({ DataService = data })
	local function join()
		profiles[player] = profiles[player]
			or { Data = { Version = 1, Coins = 0, Charges = {}, Receipts = {}, Loops = {} } }
		runtime:RefreshPlayer(player)
	end
	local function leave()
		runtime:RemovePlayer(player)
	end
	local function legacy(): number
		return profiles[player].Data.Loops.Shop.Run.Legacy
	end
	local function advanceDays(days: number)
		unix += days * DAY
		now += days * 10
	end
	return {
		Join = join,
		Leave = leave,
		Legacy = legacy,
		Days = advanceDays,
		Notices = notices,
		Events = events,
		Snapshot = function()
			return snapshots[player]
		end,
		Request = function(action: string, payload: any?)
			runtime:Receive(player, action, payload)
		end,
	}
end

-- Off (the shipped default): nothing is paid
assert(Shop.Streak.Enabled == false, "the streak ships switched off")
local off = run(false)
off.Join()
assert(off.Legacy() == 0 and (off.Events.StreakClaimed or 0) == 0, "flag off: no Legacy, no event")

-- On
local on = run(true)
on.Join()
assert(on.Legacy() == 1 and on.Notices[#on.Notices]:find("Day 1 streak"), "first visit pays day 1")
on.Request("StartRun", { Mode = "Solo" })
assert(on.Snapshot().Run.Phase == "Season", "a business is open")
assert(on.Snapshot().Run.Streak == 1, "the run view shows the streak")
on.Leave()
on.Join()
assert(on.Legacy() == 1, "rejoining the same day pays nothing more")
on.Leave()
on.Days(1)
on.Join()
assert(on.Legacy() == 3 and on.Snapshot().Run.Streak == 2, "next day: +2")
-- A bankruptcy keeps the streak and the Legacy (they live on the run)
on.Request("Debug", { Command = "PaymentDay" })
assert(on.Snapshot().Run.Phase == "Bankrupt", "bankrupt with no Bucks")
local afterBankrupt = on.Legacy()
on.Request("StartRun", { Mode = "Solo" })
on.Leave()
on.Days(1)
on.Join()
assert(on.Legacy() == afterBankrupt + 5 and on.Snapshot().Run.Streak == 3, "day 3 after a new business: +5")
on.Leave()
on.Days(2)
on.Join()
assert(on.Snapshot().Run.Streak == 1, "a missed day starts over")
assert(on.Events.StreakClaimed == 4, "one event per paid day")

-- The Christmas present: once on Dec 25 (Central), on top of that day's streak
local merry = run(true)
merry.Days(23) -- Dec 24, 1 AM Central
merry.Join()
assert(merry.Legacy() == 1 and (merry.Events.ChristmasGift or 0) == 0, "Christmas Eve: only the streak")
merry.Leave()
merry.Days(1) -- Dec 25
merry.Join()
assert(
	merry.Legacy() == 1 + 2 + 10 and merry.Events.ChristmasGift == 1,
	"Christmas Day: the present and day 2"
)
merry.Leave()
merry.Join()
assert(merry.Legacy() == 13 and merry.Events.ChristmasGift == 1, "only once")
assert(Shop.ChristmasGift.Enabled == false, "the present ships switched off")
local month, day = Streak.DateOf(dec1 + 24 * DAY - 3600, central)
assert(month == 12 and day == 24, "11 PM Central on Dec 24 is still Christmas Eve")

print(
	"Streak: Central days, daily Legacy, loops, resets, survives bankruptcy, Christmas present once; both off"
)
