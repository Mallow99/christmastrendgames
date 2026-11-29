--!strict
-- New Season (W9) through the real loop: the gate counts base Coins after the Apprentice only (2x Cash
-- doesn't speed it), the preview matches the result, a stale preview is refused and refreshed, the reset
-- and keep lists, the +10% manual bonus, the two rewards, and one New Season only.

local Harness = require("./support/GiftShopHarness")
local Tuning = require("../src/shared/Config/Tuning")

local required = Tuning.NewSeason.BaseCoinsRequired

-- Off while its flag is off
local off = Harness.new({ Flags = { Apprentice = true } })
off.Join()
off.PlayFirstSession()
off.Send("PreviewNewSeason")
assert(off.View().SeasonPreview == nil and off.View().NewSeason.Enabled == false, "flag off: no New Season")

local h = Harness.new({ Flags = { Apprentice = true, NewSeason = true } })
h.Join()
h.PlayFirstSession()
assert(h.View().NewSeason.ShowProgress == false, "no bar before the Apprentice")

-- Buy the rest of the ladder (Coins granted directly to skip ahead)
h.Profiles[h.Player].Data.Coins = 2000
for _, key in { "WrappingBench", "ExpressCounter", "Apprentice" } do
	h.Send("BuyFixture", key)
end
assert(h.Save().Fixtures.Apprentice == true and h.View().NextFixture == nil, "the whole ladder is owned")
local season = h.View().NewSeason
assert(season.ShowProgress and season.Earned == 0 and season.Required == required, "the bar starts at 0")

-- Not eligible yet: the preview says so and a confirm does nothing
h.Send("PreviewNewSeason")
assert(h.View().SeasonPreview.Eligible == false, "not eligible before the target")
local coinsBefore = h.Coins()
h.Send("ConfirmNewSeason", { Revision = h.View().SeasonPreview.Revision })
assert(h.Coins() == coinsBefore and h.Save().NewSeason == false, "an ineligible confirm changes nothing")
h.Send("CancelNewSeason", { Revision = h.View().SeasonPreview.Revision })
assert(h.View().SeasonPreview == nil, "cancel closes the preview")

-- 2x Cash doubles the payout but not the bar: the bar counts base Coins only
h.Passes.DoubleCash = true
local order = h.View().Order
local base = Tuning.RecipeValues[order.Recipe]
h.WrapCurrent()
assert(h.Save().BaseSinceApprentice == base, `the bar grows by base only ({base})`)
h.Passes.DoubleCash = false

-- Reach the target
h.Save().BaseSinceApprentice = required - 5
h.WrapCurrent()
assert(h.View().NewSeason.Earned == required, "the bar caps at the target")
h.Profiles[h.Player].Data.Charges.ExtraTips = 4
local masteryBefore = Harness.DeepCopy(h.Save().Mastery)
h.Save().Rush.Best[Tuning.Rush.SetId] = { Correct = 5, Seconds = 48 }

-- The preview shows the exact result
h.Send("PreviewNewSeason")
local preview = h.View().SeasonPreview
assert(preview.Eligible and preview.CoinsBefore == h.Coins(), "the preview shows the Coins that reset")
assert(
	table.concat(preview.FixturesLost, ",") == "Apprentice,ExpressCounter,StockRack,WrappingBench",
	"the preview lists every fixture that resets"
)
assert(preview.TipCharges == 4 and #preview.Rewards == 3, "kept charges and the rewards show")

-- A preview that no longer matches is refused and refreshed
h.WrapCurrent() -- earns Coins and uses a Tips charge after the preview
local changedCoins = h.Coins()
h.Send("ConfirmNewSeason", { Revision = h.View().SeasonPreview.Revision })
assert(h.Save().NewSeason == false and h.Coins() == changedCoins, "a stale preview can't confirm")
local fresh = h.View().SeasonPreview
assert(
	fresh.CoinsBefore == changedCoins and fresh.TipCharges == 3,
	"the refreshed preview shows the new numbers"
)

-- Confirm: reset Coins and fixtures; keep charges, mastery, Rush bests; grant the bonus and two rewards
h.Send("ConfirmNewSeason", { Revision = h.View().SeasonPreview.Revision })
local save = h.Save()
assert(
	h.Coins() == 0 and next(save.Fixtures) == nil and save.BaseSinceApprentice == 0,
	"Coins and fixtures reset"
)
assert(
	save.NewSeason == true and h.View().NewSeason.Done == true and h.View().SeasonPreview == nil,
	"completed"
)
assert(
	save.Cosmetics.FounderPlaque == true and save.Cosmetics.Starlight == true,
	"Founder Plaque and Starlight"
)
assert(h.Profiles[h.Player].Data.Charges.ExtraTips == 3, "unused Extra Tips charges are kept")
assert(save.Rush.Best[Tuning.Rush.SetId].Correct == 5, "Rush bests are kept")
for recipe, count in masteryBefore do
	assert((save.Mastery[recipe] or 0) >= count, `mastery for {recipe} is kept`)
end
assert(h.FixturesCleared == 1 and h.Events.NewSeasonTaken == 1, "fixture models cleared, event logged")
assert(h.Status.StoreUnlocked == true, "the store stays open after the reset")

-- The starter shop with the tutorial skipped: no Rack gate, a starter order
local next = h.View().Order
assert(
	next and next.Kind == "Rotation" and (next.Recipe == "BoxedToy" or next.Recipe == "CookieTin"),
	"starter"
)

-- +10% of base on manual orders (no passes, no charges)
h.Profiles[h.Player].Data.Charges.ExtraTips = 0
local value = Tuning.RecipeValues[next.Recipe]
local before = h.Coins()
h.WrapCurrent()
local expected = value + math.floor(value * Tuning.NewSeason.ManualBonus)
assert(h.Coins() - before == expected, `New Season bonus: expected {expected}, got {h.Coins() - before}`)

-- One New Season only, and it survives a rejoin
h.Send("PreviewNewSeason")
assert(h.View().SeasonPreview.Eligible == false and h.View().SeasonPreview.Completed == true, "already taken")
h.Send("ConfirmNewSeason", { Revision = h.View().SeasonPreview.Revision })
assert(h.Events.NewSeasonTaken == 1, "it can't be taken twice")
local saved = h.Leave()
h.Join(saved)
assert(h.View().NewSeason.Done == true and h.Save().Cosmetics.Starlight == true, "kept after rejoin")

print("New Season: gate, base-only bar, exact preview, stale refusal, reset and keep, +10%, one time passed")
