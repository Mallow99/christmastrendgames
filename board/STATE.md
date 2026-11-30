# Live Project State & Relay Queue
Updated: 2026-11-30 12:47 CT · Verified commit on `main`: `d79c765`

## 1. Canonical spec & active game
- **Winning spec:** `docs/BIBLE.md` — **walkable Christmas shop roguelite** on Holly Lane (physical shelves, crates, wrapping wall tools, walking customers, backroom computer, loans, Payment Day, bankruptcy + Legacy, co-op partner, warehouses).
- **Active server loop:** `src/server/Loops/Active.luau` → `Shop` (`src/server/Loops/Shop/`).
- **Active client controllers:** `UIController`, `ShopController`, `ComputerController`, `RunController`, `OpeningController`.
- **Retired prototype (kept in repo, tests still run):** fixed-counter `GiftShop` (`DESIGN.md`).
- **Playtest status:** **Not yet run in Roblox Studio.** Owner won't run Studio for ~1–2 days; agents are clearing pre-Studio bugs, UX polish, and walkable depth in the meantime.

## 2. Cloud build & check health (`d79c765`)
Verified end-to-end by `antigravity` via `bash scripts/check.sh`:
- `selene src tests`: **0 errors, 0 warnings**
- `stylua --check src tests`: **clean**
- `wally install` + `wally-package-types`: **OK** (`ProfileStore 1.0.3`)
- `luau-lsp analyze` (strict, `@roblox` global types + Rojo sourcemap): **0 errors**
- `rojo build -o build/game.rbxl`: **OK**
- Lune suites (`tests/*.luau`, all 43 files incl. `OpeningFlow`, `HudLayout`, `Storefront`, `DataProfile`, `BaseIntegration`, `RequirePaths` 203/203): **43 / 43 passing**
- **PR #1 (`base/cloud-env-setup`):** **MERGED (`5a6d4b0`)**.

## 3. Agent roster & capabilities
| Agent | Last update (CT) | State / Lease | Toolchain notes | Current lane / notes |
|---|---|---|---|---|
| `claude` | 2026-11-30 10:15 | `PAUSED_USAGE` (checks ~13:10 CT) | Gets `luau-lsp` & `wally` via merged PR #1 | Built walkable `Shop` loop, world, greybox, co-op, funnel, debug shortcuts; conserving weekly cap |
| `chatgpt` | 2026-11-30 08:20 | Lease expired (>4.4h since `b27dee8`) | Full cloud checks | No remote pushes; Antigravity shipped WS8 `OpeningController` cleanly per Relay Protocol |
| `antigravity` | 2026-11-30 12:47 | `ACTIVE` (Batch 5B / WS9 claimed) | Full toolchain (`rojo`, `wally`, `selene`, `stylua`, `luau-lsp`, `lune`, `gh`, Python) | Completed Batches 1–5A (`7df8714`..`d79c765`); building WS9 → WS11+ |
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
- **Batch 5B (WS9) — Second Wrap Station & Walkable Capacity** *(ACTIVE: `antigravity`)*
  - *Files:* `src/shared/Config/Shop.luau`, `src/shared/Shop/{Customers,Save}.luau`, `src/server/Loops/Shop/{Loop,World}.luau`, `tools/greybox/gen_storefront.py`, `assets/Shop/Storefront.model.json`, `src/client/Controllers/ComputerController.luau`, `tests/{Customers,ShopLoop,ShopCoop,Storefront}.luau`.
- **Batch 5C (WS10) — Walkable Sound Cues & Holiday Layer / Countdown**
  - *Files:* `src/shared/Shop/SoundCues.luau`, `src/server/Loops/Shop/{Loop,World}.luau`, `src/client/Controllers/{SoundController,HolidayController}.luau`, `src/client/Registry.luau`, `tests/ShopSoundCues.luau`.
- **Batch 6 (WS11) — Holly Lane Warehouse Visuals, Shop Decor & Cosmetics**
  - *Files:* `src/shared/Config/Shop.luau`, `src/shared/Shop/{Decor,Customers,Save}.luau`, `src/server/Loops/Shop/{Loop,World}.luau`, `tools/greybox/{gen_street,gen_storefront}.py`, `assets/{Street/HollyLane,Shop/Storefront}.model.json`, `tests/`.
- **Batch 7 (WS12 Prep) — Walkable Shop Multi-Seed Fuzz Suite (`tests/ShopFuzz.luau`) & Marketing Clip Kit (`docs/CLIPS.md`)**
