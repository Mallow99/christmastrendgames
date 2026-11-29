--!strict
-- Showcase and earned cosmetics (W7) through the real loop: mastery from manual deliveries only (the teddy
-- auto-mastered, Rush never counts), every earned item unlocking once from its real trigger, equip and
-- display checks on the server, and persistence across a rejoin.

local Harness = require("./support/GiftShopHarness")
local CosmeticsConfig = require("../src/shared/Config/Cosmetics")
local Tuning = require("../src/shared/Config/Tuning")

local h = Harness.new({ Flags = { Rush = true, ShowcasePicker = true }, Holiday = true })
h.Join()
local start = h.View()
for slot, key in start.Equipped do
	assert(CosmeticsConfig.Starters[slot] == key, `{slot} starts with its starter`)
end
assert(#start.Owned == #CosmeticsConfig.Slots and #start.Mastered == 0, "only starters, nothing mastered")

local function has(list: { string }, key: string): boolean
	return table.find(list, key) ~= nil
end
local function earned(key: string): boolean
	return h.Save().Cosmetics[key] == true
end

-- The Rack earns the Plaid trim; the teddy is mastered at once
h.WrapCurrent()
h.WrapCurrent()
h.Send("BuyFixture", "StockRack")
assert(earned("PlaidTrim") and has(h.View().Unlocked.Keys, "PlaidTrim"), "Plaid trim with the Rack")
h.WrapCurrent()
assert(has(h.View().Mastered, "OversizedTeddy"), "the first teddy is mastered automatically")

-- Five deliveries earn the Mint Handle; the holiday Sleigh Parcel earns the Holiday Bell
assert(not earned("MintHandle"), "not before five deliveries")
local sawSleigh = false
while h.Save().Orders < Tuning.Showcase.MintHandleDeliveries do
	if h.View().Order.Recipe == "SleighParcel" then
		sawSleigh = true
	end
	h.WrapCurrent()
end
assert(earned("MintHandle"), "Mint Handle after five deliveries")
assert(sawSleigh and earned("HolidayBell"), "delivering the Sleigh Parcel earns the Holiday Bell")

-- Mastery counts manual deliveries only: a Rush full of Boxed Toys adds nothing
local boxedBefore = h.Save().Mastery.BoxedToy or 0
h.Send("StartRush")
for _ = 1, #Tuning.Rush.Tickets do
	h.RushWrap()
end
assert((h.Save().Mastery.BoxedToy or 0) == boxedBefore, "Rush deliveries never count toward mastery")
assert(earned("BronzeShears") and earned("SilverBow"), "Bronze Shears (first clear) and Silver Bow (6 of 6)")

-- Five masteries earn the Cream apron on the next delivery
local save = h.Save()
for _, recipe in { "BoxedToy", "CookieTin", "SledKit", "ScarfBox" } do
	save.Mastery[recipe] = Tuning.Showcase.MasteryDeliveries
end
assert(not earned("CreamApron"), "not yet synced")
h.WrapCurrent()
assert(earned("CreamApron") and #h.View().Mastered >= Tuning.Showcase.CreamApronMasteries, "Cream apron")

-- Each earned item unlocks once: nothing is reported twice
local seq = h.View().Unlocked.Seq
h.WrapCurrent()
assert(h.View().Unlocked.Seq == seq, "no repeat unlocks")

-- Equip: starters and earned items work; unearned, mismatched or unpaid items don't
h.Send("Equip", { Slot = "Scissors", Key = "MintHandle" })
assert(h.View().Equipped.Scissors == "MintHandle", "equip an earned item")
h.Send("Equip", { Slot = "CounterProp", Key = "FounderPlaque" })
assert(h.View().Equipped.CounterProp == "EmptyStand", "can't equip an unearned item")
h.Send("Equip", { Slot = "Apron", Key = "MintHandle" })
assert(h.View().Equipped.Apron == "ForestApron", "an item only fits its own slot")
h.Send("Equip", { Slot = "Scissors", Key = "GoldScissors" })
assert(h.View().Equipped.Scissors == "MintHandle", "Gold Scissors need the pass")
h.Passes.GoldScissors = true
h.Send("Equip", { Slot = "Scissors", Key = "GoldScissors" })
assert(h.View().Equipped.Scissors == "GoldScissors" and has(h.View().Owned, "GoldScissors"), "with the pass")
h.Send("Equip", { Slot = "Apron", Key = "CreamApron" })

-- Showcase display: mastered recipes only, real paper and ribbon
h.Send("SetDisplay", { Recipe = "OversizedTeddy", Paper = "Cranberry", Ribbon = "WhiteLoop" })
assert(h.View().Showcase.OversizedTeddy.Ribbon == "WhiteLoop", "restyle a mastered piece")
h.Send("SetDisplay", { Recipe = "RibbonTower", Paper = "Cranberry", Ribbon = "RedBow" })
assert(h.View().Showcase.RibbonTower == nil, "only mastered pieces")
h.Send("SetDisplay", { Recipe = "BoxedToy", Paper = "GoldStar", Ribbon = "RedBow" })
assert(h.View().Showcase.BoxedToy == nil, "paper must be a paper")

-- Everything persists
local saved = h.Leave()
h.Join(saved)
local after = h.View()
assert(after.Equipped.Apron == "CreamApron" and after.Equipped.Scissors == "GoldScissors", "equipped kept")
assert(after.Showcase.OversizedTeddy.Paper == "Cranberry" and earned("SilverBow"), "display and earned kept")

print("Showcase: mastery rules, every earned cosmetic once, equip and display checks, persistence passed")
