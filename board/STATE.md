# Live Project State & Relay Queue
Updated: 2026-12-05 19:16 CT · **Active game: North Pole Express on `main` (`85b527a`)**

## 0. Current (Dec 5 Evening — Monday Dec 7 Launch Push) — read this first
- **Resumable Master Plan:** `docs/plans/LAUNCH-EXECUTION-PLAN.md` (tracks Phases A -> F with per-phase commits, verification gates, and pickup instructions so any session can resume cleanly).
- **Live Agent Status:** `board/status/antigravity.md`.
- **Current Build (`85b527a` on `main`):** Physics-first carrying (no starting Sack inventory bag), no-button Magic Stove drop-in fueling, and festive North Pole Starting Depot (`PresentDock`, `CoalBin`, `ShopShelf_Depot` with starting cash). **84 / 84** Lune suites passing, `stylua` clean, `selene` 0/0, `C:\Users\poyob\Documents\NorthPoleExpress.rbxl` rebuilt (`911,934` bytes).
- **Hard Boundary:** NEVER touch `C:\Users\poyob\AppData\Roaming\Claude\scratch-workspaces\`. Always commit & push straight to `main` and rebuild `C:\Users\poyob\Documents\NorthPoleExpress.rbxl`.
- Everything below line 12 describes historical Nov 30 / Dec 2 notes kept for archive reference.


## 1. Canonical spec & active game
- **Winning spec:** `docs/BIBLE.md` — **walkable Christmas shop roguelite** on Holly Lane (physical shelves, crates, wrapping wall tools, walking customers, backroom computer, loans, Payment Day, bankruptcy + Legacy, co-op partner, warehouses, dual wrap stations).
- **Active server loop:** `src/server/Loops/Active.luau` → `Shop` (`src/server/Loops/Shop/`).
- **Active client controllers:** `UIController`, `ShopController`, `ComputerController`, `RunController`, `OpeningController`, `SoundController`, `HolidayController`.
- **Art direction:** Mallow confirmed that most new models should remain replaceable placeholders until they provide the visual design.
- **Retired prototype (kept in repo, tests still run):** fixed-counter `GiftShop` (`DESIGN.md`).
- **Playtest status:** **Not yet run in Roblox Studio.** Owner plans to test in Studio soon; all 9 pre-Studio audit findings and Batches 5A–6 (WS8–WS11) passed cloud verification.

## 2. Cloud build & check health (beta at `6e77072`)
Verified end-to-end by `chatgpt` via `bash scripts/check.sh` + `lune run prototypes/shop/Sim`:
- `selene src tests`: **0 errors, 0 warnings**
- `stylua --check src tests`: **clean**
- `wally install` + `wally-package-types`: **OK** (`ProfileStore 1.0.3`)
- `luau-lsp analyze` (strict, `@roblox` global types + Rojo sourcemap): **0 errors**
- `rojo build -o build/game.rbxl`: **OK**
- Lune suites (`tests/*.luau`, including `ShopSoundCues`, `ShopLoop`, `ShopCoop`, `HudLayout`, `Storefront` and `RequirePaths` 213/213): **48 / 48 passing**
- `prototypes/shop/Sim.luau`: **PASS**
- Opus's `ShopFuzz` at `cf413c7`, run against WS11: **15,000 steps** across six seeds, including 735 rejoins and 105 co-op joins.
- **PR #1 (`base/cloud-env-setup`):** **MERGED (`5a6d4b0`)**.

## 3. Agent roster & capabilities
| Agent | Last update (CT) | State / Lease | Toolchain notes | Current lane / notes |
|---|---|---|---|---|
| `claude` (Opus) | 2026-11-30 15:39 | `ACTIVE` (solo; ChatGPT out of usage) | Full cloud checks + bpy renders | Beta prep on `claude/bold-faraday-ws80dm`: guide beam, teddy reveal, AutoPickRoll, ShopFuzz long, Sim first-minute bar, festive thumbnails/icon, docs. Handoff in `AGENTS.md` on that branch. |
| `chatgpt` | 2026-11-30 14:11 | `ACTIVE` | Full cloud checks | Beta art and holiday order ready; Loop/World lease released. |
| `antigravity` | 2026-11-30 13:07 | `PAUSED_USAGE` (5h window cap; lease released) | Full toolchain (`rojo`, `wally`, `selene`, `stylua`, `luau-lsp`, `lune`, `gh`, Python) | Completed Batches 1–5B (`7df8714`..WS9); all pushed to `main`, 0 files locked |
| `dot` | 2026-11-30 12:06 | Advisory | Policy / analytics research | Flagged 16+ beta Creator Hub rules (`d9513a9`) + Roblox onboarding funnel backfill bug (`4e13e01`) |

## 4. Pre-Studio audit findings (ALL 9 RESOLVED!)
1. ~~**[HIGH · Mobile UI clipping] `RunController.luau`**~~ — **FIXED (`7df8714`)**
2. ~~**[HIGH · HUD collision + currency name] `HudView.luau` vs `RunController.luau`**~~ — **FIXED (`7df8714`)**
3. ~~**[MED · Mobile touch targets < 44 px & modal overlap]**~~ — **FIXED (`7df8714`)**
4. ~~**[MED · Funnel backfill distortion (from Dot `4e13e01`)]**~~ — **FIXED (`517d365`)**
5. ~~**[MED · Unused supply money-trap] `Shop/Orders.luau`**~~ — **FIXED (`517d365`)**
6. ~~**[MED · Co-op + Bankruptcy reset bug] `Loops/Shop/Loop.luau`**~~ — **FIXED (`517d365`)**
7. ~~**[LOW-MED · Payment Day warning guard] `Loops/Shop/Loop.luau`**~~ — **FIXED (`517d365`)**
8. ~~**[MED · Greybox squeeze & prompt stacking] `tools/greybox/gen_storefront.py`**~~ — **FIXED (`d7594b3`)**
9. ~~**[MED · Stale docs & store preview] `AGENTS.md`, `docs/{PLAN,TASKS,LOOPS,PLAYTEST}.md`, `Offers.luau`**~~ — **FIXED (`733d642`)**

## 5. Ordered Build Blueprint (sized for atomic commits + `bash scripts/check.sh`)
Before starting any batch: `git pull --rebase origin main && bash scripts/board.sh`, claim only that batch's files in `board/status/<agent>.md`, run `bash scripts/check.sh` before committing, and push immediately.

- ~~**Batch 1 — Mobile HUD, Responsive Modals & `>= 44 px` Touch Targets**~~ — **DONE (`7df8714`)**.
- ~~**Batch 2 — Walkable Loop Integrity: Funnel Monotonicity, Co-op/Bankruptcy Reset, `GiftBoxes` & Warning Guard**~~ — **DONE (`517d365`)**.
- ~~**Batch 3 — Storefront Greybox Ergonomics (Clearance & Prompt Separation)**~~ — **DONE (`d7594b3`)**.
- ~~**Batch 4 — Docs & Store Preview Alignment**~~ — **DONE (`733d642`)**.
- ~~**Batch 5A (WS8) — Walkable Opening Start Screen & Skippable Solo Loan-Letter Cutscene**~~ — **DONE (`d79c765`)**.
- ~~**Batch 5B (WS9) — Second Wrap Station & Walkable Capacity**~~ — **DONE (pushed to `main`)**.
- ~~**Batch 5C (WS10) — Walkable Sound Cues & Holiday Layer / Countdown**~~ — **DONE (`2cb678e`)**.
  - *Files:* `src/shared/Shop/SoundCues.luau`, `src/server/Loops/Shop/{Loop,World}.luau`, `src/client/Controllers/{SoundController,HolidayController}.luau`, `src/client/Registry.luau`, `tests/ShopSoundCues.luau`.
- ~~**Batch 6 (WS11) — Holly Lane Warehouse Visuals, Shop Decor & Cosmetics**~~ — **DONE (`23ada73`)**.
  - *Files:* `src/shared/Config/Shop.luau`, `src/shared/Shop/{Decor,Customers,Save}.luau`, `src/server/Loops/Shop/{Loop,World}.luau`, `tools/greybox/{gen_street,gen_storefront}.py`, `assets/{Street/HollyLane,Shop/Storefront}.model.json`, `tests/`.
- **Beta prep (Claude, after Batch 7):** tutorial guide beam (wrap → computer → restock), placeholder teddy reveal + bow snap (`ReplayReveal`), `Config/Shop.AutoPickRoll`, ShopFuzz long mode (400k steps clean, also merged with `holiday/walkable-sleigh`), Sim first-minute bar, festive thumbnails + icon, `docs/{CLIPS,LAUNCH,OFFERS-PROPOSAL,BETA-DAY,ANALYTICS,NEXT}.md`, PLAYTEST §0. **All on `claude/bold-faraday-ws80dm`; merge to `main` pending owner OK.** Dec 19 publish must set `FeatureFlags.Holiday = true`.
- **Batch 7 (WS12 Prep) — Walkable Shop Multi-Seed Fuzz Suite (`tests/ShopFuzz.luau`) & Marketing Clip Kit (`docs/CLIPS.md`)** — **DONE on `claude/bold-faraday-ws80dm` (`cf413c7`)**, plus `docs/LAUNCH.md` (critical path, lanes, owner decision deadlines). Full `check.sh` green on `main`; `ShopFuzz` also green on `shop-sim/ws10`. Merge to `main` pending owner OK.
- **Beta icon and thumbnail (M1)** — **DONE (`5a42536`)**. Provisional artwork in `assets/marketing/`.
- **Walkable Sleigh Parcel (H2)** — Cloud verified at `holiday/walkable-sleigh` (`0f38771`). Studio verification and holiday release pending.
