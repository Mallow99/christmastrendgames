# OFFERS PROPOSAL: the walkable shop's passes and products

**For the owner's decision by Dec 10** (`docs/LAUNCH.md` §4). Nothing here is built or created yet. Checkout stays off and all IDs stay `0` until the owner approves a lineup, creates the passes in Creator Hub and pastes the IDs into `src/shared/Config/Offers.luau` (`AGENTS.md`: agents never create passes).

Written Nov 30, 2026 by Claude. Fixed-price only: no paid random items, no Bucks packs, and loans are never sold (`docs/BIBLE.md` §5).

## 1. The one real decision: does 2x Bucks fit a roguelite?

`2x Bucks` is the genre's standard best seller (Barber Empire sells 2x Cash at 99 Robux, `docs/RESEARCH.md`). But this game's tension is going bankrupt, and doubling sales pushes that far out. I ran the pacing simulator (`prototypes/shop/Sim.luau`, 5 seeds per profile, 8-year cap) with the pass owned and with weaker multipliers. **Year of the first bankruptcy:**

| Player profile | No pass | 1.25x | 1.5x | **2x (current)** |
|---|---|---|---|---|
| quick | 3–5 | 5–6 | 6–7 | **never (8+)** |
| average | 2–3 | 3–4 | 4–5 | **6–7** |
| slow | 2 | 2–3 | 2–3 | 3–4 |
| quick + big buys | 3–4 | 5 | 5–6 | 6–7 |
| average + big buys | 2–3 | 2–3 | 3–5 | 4–6 |

So with 2x, an average payer runs **about 2.5 times longer** before the bankruptcy → Legacy → stronger restart loop, and a skilled payer may never see it. Any multiplier does this; there's no "safe" number.

**Options:**

- **A. Keep 2x Bucks at 99 (recommended).** It's what players look for in the store, and passes are ~55% of genre revenue (`RESEARCH.md`). Only buyers are affected (1–5% of players), and for them a longer run means more of the game (warehouses 2 and 3, bigger loans). The cost: buyers see Legacy and unlocks much later, so the pass should never be advertised as "skip the hard part". The real risk is that years 6+ get boring. Watch payers' session length after Dec 19.
- **B. Replace it with 2x Legacy at 99.** It doubles the Legacy earned at bankruptcy, so runs keep their tension and restarts get faster. This fits the pillar better, but it's unproven: nobody searches a store for "2x Legacy", and it's worth nothing until a player's first bankruptcy.
- **C. Sell both** (2x Bucks 99, 2x Legacy 79). This is the most revenue. Its weakness is that a player owning both clears the game too easily.

My pick is A, with 2x Legacy kept as a January add-on if the payer data shows short sessions. That's an opinion: the money goal outweighs the pillar for a game with a two-month window.

## 2. Proposed lineup

The prices follow the genre ladder (`RESEARCH.md`: 25–75 / 100–300; Barber Empire runs 39–399). Roblox's Managed Pricing sets regional prices from the default price automatically ([Creator Hub: Managed pricing](https://create.roblox.com/docs/production/monetization/managed-pricing), [Regional pricing](https://create.roblox.com/docs/production/monetization/regional-pricing)).

| # | Offer | Kind | Robux | What it does | Gameplay effect | Build cost |
|---|---|---|---|---|---|---|
| 1 | **2x Bucks** | Pass | 99 | Doubles Bucks from every sale; in co-op, the owner's pass counts for the shop | Large (§1) | **Done** (`Loop.luau` `DoubleCash`) |
| 2 | **Elf Helper** | Pass | 149 | A third helper, the elf, carries delivered crates in from the loading door to the backroom. It's free from the start of every run and never hired or paid. | Small: it saves walks, not money. It doesn't overlap the Stocker (a Legacy unlock) or the Wrapper. | Medium: new staff behaviour plus a placeholder model |
| 3 | **VIP** | Pass | 149 | A VIP sign over the owner's shop door, a gold name tag and a gold "VIP" chat tag | None (cosmetic) | Small |
| 4 | **Holiday Decor Pack** | Pass, **sold Dec 19 – Jan 3 only** | 79 | Snow-globe counter, garland shelves and gold-foil parcels in your shop, kept forever once bought | None (cosmetic) | Small once the art style exists |
| 5 | **Express Delivery** | Developer product | 25 | Everything on the truck arrives now. Offered in context, right after an order ("Deliver now · 25") | Small: it saves the truck wait, not money | Small–medium: receipt grant through the existing `ProcessReceipt` path |
| 6 | **Everything Bundle** | Pass | 299 | Passes 1–4 (476 Robux bought separately, so 177 off) | As above | Small |

**Why this shape:**
- **One pass that changes the economy, everything else convenience or cosmetic.** The roguelite stays intact for buyers of 2 to 6.
- **A limited-time pass for the peak.** Limited-time offers converted 2.1x better than permanent ones in Q4 2025 (`RESEARCH.md` §3), and the decor sells the holiday update's art.
- **A cheap, in-context product.** Express Delivery asks at the moment of impatience. In-context prompts convert 3–5x better than a store menu (`RESEARCH.md`). At 25 Robux it's an impulse buy, and it's repeatable without being a currency pack.
- **Not proposed:**
  - Bucks packs (banned).
  - "Pay off the bank" (selling loans is banned by the spec, and it would end the roguelite).
  - Auto-wrap (it would remove the hook, wrapping).
  - Selling the Legacy unlocks directly (it would gut the meta loop).
  - Anything random.

## 3. If approved by Dec 10: the path to Dec 19

| When | What | Who |
|---|---|---|
| Dec 10 | Owner picks option A/B/C and ticks the offers to build | Owner |
| Dec 10–14 | Build the offers behind `FeatureFlags`, with Lune receipt tests (grant, save, then `PurchaseGranted`; idempotent on retry) | Agents |
| By Dec 14 | Create the passes and the product in Creator Hub at the prices above and paste their IDs into `Config/Offers.luau` (one commit) | Owner (~20 min) |
| Dec 18 | A real-device purchase of each offer in the isolated test experience; rejoin and confirm it's still owned | Owner |
| Dec 19 | Checkout on, with the holiday publish | Owner |

Prices can be changed later in Creator Hub (then update `PriceNote` in `Config/Offers.luau` to match). Roblox can't delete a pass once it's created, so start with this small set rather than a long list.
