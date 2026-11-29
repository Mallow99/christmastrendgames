--!strict
-- Save compatibility for "zero lost saves" (docs/PLAN.md): a save from an older build loads with its
-- progress intact and every newer field filled; damaged values fall back without breaking the rest; fields
-- this build doesn't know survive (a rollback after a newer build keeps that build's data); and a full
-- session round-trips through leave and rejoin.

local Harness = require("./support/GiftShopHarness")

local function profile(giftShop: { [string]: any }, coins: number): any
	return { Version = 1, Coins = coins, Charges = {}, Receipts = {}, Loops = { GiftShop = giftShop } }
end

-- 1. An early-beta save: only the fields the first build wrote
local beta = Harness.new()
beta.Join(profile({
	Version = 1,
	Orders = 4,
	Tutorial = 2,
	Fixtures = { StockRack = true },
	Seen = { BoxedToy = true, CookieTin = true, OversizedTeddy = true },
	Funnel = { ["1"] = true, ["2"] = true, ["5"] = true, ["7"] = true },
	Visits = 2,
}, 73))
local save = beta.Save()
assert(beta.Coins() == 73, "Coins kept")
assert(save.Orders == 4 and save.Tutorial == 2 and save.Fixtures.StockRack == true, "progress kept")
assert(beta.View().Order.Id == 5, "the next ticket continues the count")
assert(save.Visits == 3, "the visit counts")
for _, field in { "Mastery", "Rush", "Cosmetics", "Equipped", "Showcase" } do
	assert(type(save[field]) == "table", `{field} filled in`)
end
assert(save.NewSeason == false and save.BaseSinceApprentice == 0, "newer scalars filled in")
assert(beta.Steps[2] == nil and beta.Steps[11] == 1, "old funnel steps don't log again; the rejoin does")
beta.WrapCurrent()
assert(beta.Coins() > 73 and beta.Save().Orders == 5, "and it plays on")

-- 2. Damaged values: each falls back on its own, the good ones stay
local damaged = Harness.new()
damaged.Join(profile({
	Orders = "lots",
	Tutorial = -1,
	Fixtures = { StockRack = true, WrappingBench = "yes", [5] = true },
	Seen = 7,
	Mastery = { BoxedToy = 2, CookieTin = -4, SledKit = 1.5, [3] = 1 },
	Rush = { Best = { Holiday1 = { Correct = "six" } }, FirstClear = true },
	Cosmetics = { FounderPlaque = true, Starlight = 1 },
	Equipped = { Counter = 5, Ribbon = "GoldScissors" },
	Showcase = { BoxedToy = "red", CookieTin = { Paper = "Cranberry", Ribbon = "GoldStar" } },
	RotationTier = false,
}, 10))
local fixed = damaged.Save()
assert(fixed.Orders == 0 and fixed.Tutorial == 0, "bad counts reset to 0")
assert(fixed.Fixtures.StockRack == true and fixed.Fixtures.WrappingBench == nil, "only real flags kept")
assert(next(fixed.Seen) == nil, "a non-table Seen reads as empty")
assert(fixed.Mastery.BoxedToy == 2 and fixed.Mastery.CookieTin == 0 and fixed.Mastery.SledKit == 0, "mastery")
assert(fixed.Rush.FirstClear == true and next(fixed.Rush.Best) == nil, "Rush keeps the valid part")
assert(fixed.Cosmetics.FounderPlaque == true and fixed.Cosmetics.Starlight == nil, "cosmetics")
assert(fixed.Equipped.Ribbon == "GoldScissors" and fixed.Equipped.Counter == nil, "equipped")
assert(fixed.Showcase.CookieTin.Paper == "Cranberry" and fixed.Showcase.BoxedToy == nil, "showcase")
assert(fixed.RotationTier == "Start", "rotation tier falls back")
assert(damaged.Coins() == 10 and damaged.View().Order ~= nil, "the shop still opens with a ticket")

-- 3. Fields from a newer build survive this one (a rollback must not wipe them)
local newer = Harness.new()
newer.Join(profile({
	Orders = 2,
	Tutorial = 2,
	Fixtures = { StockRack = true },
	Stamps = { Count = 12, Street = { "A", "B" } },
	DeedTier = "Workshop",
}, 0))
newer.WrapCurrent()
local kept = newer.Leave()
local giftShop = kept.Loops.GiftShop
assert(giftShop.Stamps.Count == 12 and giftShop.Stamps.Street[2] == "B", "unknown tables kept")
assert(giftShop.DeedTier == "Workshop", "unknown values kept")

-- 4. A full session round-trips through leave and rejoin
local round = Harness.new({ Flags = { Rush = true } })
round.Join()
round.PlayFirstSession()
for _ = 1, 6 do
	round.WrapCurrent()
end
round.Send("Equip", { Slot = "Ribbon", Key = "Starter" })
local before = Harness.DeepCopy(round.Save())
local coins = round.Coins()
local order = round.View().Order.Id
local left = round.Leave()
round.Join(left)
local after = round.Save()
assert(round.Coins() == coins and round.View().Order.Id == order, "Coins and the ticket come back")
for key, value in before do
	if key ~= "Visits" and type(value) ~= "table" then
		assert(after[key] == value, `{key} survives a rejoin`)
	end
end
for key in before.Fixtures do
	assert(after.Fixtures[key] == true, `fixture {key} survives`)
end
for key, value in before.Mastery do
	assert(after.Mastery[key] == value, `mastery {key} survives`)
end
assert(after.Visits == before.Visits + 1, "only the visit count moves")

print("Saves: early-beta save upgrades, damaged values fall back, newer fields survive, rejoin round-trips")
