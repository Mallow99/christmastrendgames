# ANALYTICS: reading the beta and choosing the next fix

How to turn the Creator Hub analytics into the next agent task, from the 16+ beta (Dec 5–7) through the Dec 14 checkpoint and the Dec 19 holiday update. The rule from `docs/PLAN.md`: **fix the first step where most players stop**, not the most interesting bug.

Written Nov 30, 2026 by Claude. Event names below are the code's (`src/server/Loops/Shop/Loop.luau`, `src/shared/Config/Shop.luau` → `Funnel`). If code changes a name, change it here too.

## 1. Before reading anything

- **Studio sends no analytics.** Only the published experience (test or production) reports.
- **The dashboard lags about 24 hours.** For a same-day check that events arrive at all, use the **View Events** tool on the analytics pages (near real time). ([Creator Hub: Funnel events](https://create.roblox.com/docs/production/analytics/funnel-events))
- **Small numbers lie.** Under ~50 players at a step, one friend's session swings the percentage. Read the absolute counts as well as the rates. Some extra analytics pages reportedly need 10+ daily players for a week before they appear (a forum report, unverified).
- **Budget:** Roblox throttles analytics at about 120 + 20 × CCU calls per minute ([Creator Hub: Event types](https://create.roblox.com/docs/production/analytics/event-types)). The pacing sim measures **4–7 calls a minute per player**, so a full 6-player server uses about 24–44 of its ~240 (`lune run prototypes/shop/Sim` prints it). There's plenty of room, but if a new feature logs per-tick events, re-check this line.

## 2. The onboarding funnel (10 steps, `Config/Shop.Funnel`)

Steps are logged strictly in order (`FunnelLogged`), so Roblox never backfills a skipped step (Dot's Nov 30 finding, fixed in `517d365`). Each row says what a big drop there most likely means and where the fix lives.

| # | Step (dashboard name) | A big drop here usually means | First fix to try (files) |
|---|---|---|---|
| 1 | Shop opened | Players leave during loading or the start screen | Load time; the Start Solo / Partner screen is unclear or doesn't fit the phone (`OpeningController`) |
| 2 | Run started | Players open the shop but never press Start, or the loan letter loses them | Shorter letter, a bigger Start Solo button, auto-advance sooner (`OpeningController`, `Shop/OpeningFlow`) |
| 3 | First roll grabbed | They don't find the wrapping wall or don't understand the customer's bubble | Hint text and prompt placement; a beam to the right roll (`Loop` hint, `World` prompts, `ShopController`) |
| 4 | First paper on a gift | They hold a roll but can't use it at the counter | Wrap prompt visibility and distance (`World` wrap prompts, `Config/Shop.World.PromptDistance`) |
| 5 | First sale | The ribbon step is missed, or the customer's patience runs out | First customer's patience, the ribbon hint (`Config/Shop.Customers`, `Loop` hint) |
| 6 | First new product | They don't go to the computer after the first sale | The tutorial banner text and timing (`Config/Shop.Tutorial`, `Loop` hint), the computer prompt |
| 7 | Second sale | The second customer feels like a repeat chore | Customer variety in the first minutes (`Shop/Customers`) |
| 8 | First shelf stocked | They never restock: crates and shelves are unclear | Crate labels and the empty-shelf cue (`World`) |
| 9 | First supplier order | The computer's ordering is confusing | `ComputerController` layout; order button wording |
| 10 | First Payment Day | They quit mid-season (the session is too long, or there's no goal) | Season length (`Config/Store.Year`), the "owe X by Payment Day" HUD line (`RunController`) |

**Timed events** (custom events, seconds since the shop loaded, i.e. from **join**, so they include the start screen, the loan letter and the camera sweep, up to ~15 s of the budget): `FirstSaleSeconds` with `FirstSaleOnTime` / `FirstSaleLate` (target 60 s), and `FirstUpgradeSeconds` with `FirstUpgradeOnTime` / `FirstUpgradeLate` (target 90 s). The pacing bot clears these in 14–22 s and 18–34 s (`docs/PACING.md`). If real players are mostly `Late`, the problem is understanding, not speed: look at steps 3–5, and at how long players sit on the start screen. (To time from **Start Solo** instead, set `Config/Shop.Funnel.TimeFromRunStart = true`. The bot numbers don't change, because it starts immediately.)

**Standalone:** `PlayerRejoined` counts returning players. It's deliberately outside the funnel so a rejoin can't fake earlier steps.

## 3. Other custom events worth a weekly look

| Event | Read it as |
|---|---|
| `CustomerWalkedOut` vs `CustomerServed` | Walk-outs above ~1 in 3 sales: the shop is overwhelming players (patience, arrival rate) |
| `CustomerServedByStaff` | Players hire and use the wrapper |
| `PaymentMade` / `Late` / `OnTime` vs `Bankrupt` | Bankruptcies should outnumber payments by year 2–3 (the roguelite working); bankruptcies in year 1 mean it's too hard |
| `RunStarted` (a second time per player) | Players restart after bankruptcy: the Legacy loop works |
| `StreakClaimed` (value = streak day) | Only with `Config/Shop.Streak.Enabled`. How many players come back on consecutive days; compare day-1 retention before and after switching it on |
| `ChristmasGift` (value = year) | Only with `Config/Shop.ChristmasGift.Enabled`. Players who came on Dec 25 |
| `PartnerJoined` | Co-op actually gets used; if it's ~0, stop investing in co-op features |
| `CreditDrawn`, `UpgradeBought`, `ShopUpgradeBought`, `LineAdded`, `StaffHired`, `SupplyOrdered` | Which systems players touch; unused ones are candidates to simplify, not to extend |

## 4. Daily routine (5 minutes, owner or any agent with a screenshot)

1. Funnel: find the **first** step whose conversion is below ~70% of the step before it.
2. Post on the board: the date, the step, its count and rate, and the matching row in §2.
3. The active agent turns it into **one** bounded fix with a done condition ("step 3 conversion up; hint shows the roll's colour"), commits it behind a flag if risky, and the owner publishes it with the next update.
4. Don't fix two steps at once: you won't know which change moved the number.

## 5. Checkpoints

- **Dec 14 (owner, ~30 min):** the funnel, the Audience Reach counter, and the clip-by-Share-Link joins (`docs/CLIPS.md`). This decides the finals-week agent queue.
- **Dec 18:** the five-phone test (`docs/PLAN.md`) beats the dashboard for the first-minute steps. Five silent observations show why a step drops; the funnel only shows that it does.
- **Week after Dec 19:** retention (day 1, days 2–7) on the Retention page. It's what Roblox's recommendations weigh (`docs/RESEARCH.md`), and the keep-or-kill call (`docs/PLAN.md`) uses it.
