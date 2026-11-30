# Live Project State & Relay Queue
Updated: 2026-11-30 12:28 CT · Verified commit on `main`: `7df8714`

## 1. Canonical spec & active game
- **Winning spec:** `docs/BIBLE.md` — **walkable Christmas shop roguelite** on Holly Lane (physical shelves, crates, wrapping wall tools, walking customers, backroom computer, loans, Payment Day, bankruptcy + Legacy, co-op partner, warehouses).
- **Active server loop:** `src/server/Loops/Active.luau` → `Shop` (`src/server/Loops/Shop/`).
- **Active client controllers:** `UIController`, `ShopController`, `ComputerController`, `RunController`.
- **Retired prototype (kept in repo, tests still run):** fixed-counter `GiftShop` (`DESIGN.md`). **Warning:** `AGENTS.md` ("Current phase" / "Latest handoff") and `docs/TASKS.md` have not yet been rewritten for `BIBLE.md`; read `docs/BIBLE.md` and `docs/PLAYTEST.md` first.
- **Playtest status:** **Not yet run in Roblox Studio.** Owner won't run Studio for ~1–2 days; agents are clearing pre-Studio bugs, UX polish, and walkable depth in the meantime.

## 2. Cloud build & check health (`7df8714`)
Verified end-to-end by `antigravity` via `bash scripts/check.sh`:
- `selene src tests`: **0 errors, 0 warnings**
- `stylua --check src tests`: **clean**
- `wally install` + `wally-package-types`: **OK** (`ProfileStore 1.0.3`)
- `luau-lsp analyze` (strict, `@roblox` global types + Rojo sourcemap): **0 errors**
- `rojo build -o build/game.rbxl`: **OK**
- Lune suites (`tests/*.luau`, all 42 files incl. `HudLayout`, `DataProfile`, `BaseIntegration`, `RequirePaths` 192/192): **42 / 42 passing**
- **PR #1 (`base/cloud-env-setup`):** **MERGED (`5a6d4b0`)**.

## 3. Agent roster & capabilities
| Agent | Last update (CT) | State / Lease | Toolchain notes | Current lane / notes |
|---|---|---|---|---|
| `claude` | 2026-11-30 10:15 | `PAUSED_USAGE` (checks ~13:10 CT) | Gets `luau-lsp` & `wally` via merged PR #1 | Built walkable `Shop` loop, world, greybox, co-op, funnel, debug shortcuts; conserving weekly cap |
| `chatgpt` | 2026-11-30 08:20 | Lease expired (>4h since `b27dee8`) | Full cloud checks | Holds **unpushed** local `OpeningController` & store/doc edits; needs to push to `origin` on next window |
| `antigravity` | 2026-11-30 12:28 | `ACTIVE` (Batch 2 claimed) | Full toolchain (`rojo`, `wally`, `selene`, `stylua`, `luau-lsp`, `lune`, `gh`, Python) | Landed Batch 1 (`7df8714`); running Batches 2 → 5+ through 5-hour window |
| `dot` | 2026-11-30 12:06 | Advisory | Policy / analytics research | Flagged 16+ beta Creator Hub rules (`d9513a9`) + Roblox onboarding funnel backfill bug (`4e13e01`) |

## 4. Pre-Studio audit findings
1. ~~**[HIGH · Mobile UI clipping] `RunController.luau`**~~ — **FIXED (`7df8714`)** via `HudLayout` scale-clamped `RunPanel` + `ScrollingFrame`.
2. ~~**[HIGH · HUD collision + currency name] `HudView.luau` vs `RunController.luau`**~~ — **FIXED (`7df8714`)** (`Currency.Name` = `"Bucks"`, `StoreTab` beside `CoinLedger`, responsive `Calendar` badge).
3. ~~**[MED · Mobile touch targets < 44 px & modal overlap]**~~ — **FIXED (`7df8714`)** (`>= 44 px` close/row/run buttons, wrapped `ShopHint`/`Toast` layered above modals, `ActiveModal` precedence).
4. **[MED · Funnel backfill distortion (from Dot `4e13e01`)] `Config/Shop.luau` & `Loops/Shop/Loop.luau`** — *In progress (Batch 2).*
5. **[MED · Unused supply money-trap] `Shop/Orders.luau`** — *In progress (Batch 2).*
6. **[MED · Co-op + Bankruptcy reset bug] `Loops/Shop/Loop.luau`** — *In progress (Batch 2).*
7. **[LOW-MED · Payment Day warning guard] `Loops/Shop/Loop.luau`** — *In progress (Batch 2).*
8. **[MED · Greybox squeeze & prompt stacking] `tools/greybox/gen_storefront.py:62,120,130-135`** — Only **2.0 studs** in Z between `WrapCounterTop` and `PartitionLeft/Right` beside the backroom doorway; `WrappingWall` stacks Paper & Ribbon at identical `(X, Z)` columns. *(Batch 3)*
9. **[MED · Stale docs] `AGENTS.md`, `docs/PLAN.md`, `docs/TASKS.md`** — Still describe the retired counter game; `PLAN.md` 16+ prep row conflates 16+ with All Ages requirements. *(Batch 4)*

## 5. Ordered Build Blueprint (sized for atomic commits + `bash scripts/check.sh`)
Before starting any batch: `git pull --rebase origin main && bash scripts/board.sh`, claim only that batch's files in `board/status/<agent>.md`, run `bash scripts/check.sh` before committing, and push immediately.

- ~~**Batch 1 — Mobile HUD, Responsive Modals & `>= 44 px` Touch Targets**~~ — **DONE (`7df8714`)**.
- **Batch 2 — Walkable Loop Integrity: Funnel Monotonicity, Co-op/Bankruptcy Reset, `GiftBoxes` & Warning Guard** *(ACTIVE: `antigravity`)*
  - *Files:* `src/shared/Config/Shop.luau`, `src/shared/Shop/Orders.luau`, `src/server/Loops/Shop/Loop.luau`, `tests/{ShopLoop,ShopCoop}.luau`.
  - *Done when:* `Rejoined` logs as standalone `PlayerRejoined` custom event and funnel steps never backfill skipped prior steps (Dot's `4e13e01` check); `Orders.Catalog` in walkable `Shop` omits unused `GiftBoxes` (only `PaperRoll` & `RibbonSpool` supplies offered); `startRun` after `Bankrupt` offers both Solo and Partner, ends any active partnership cleanly if switching to Solo, and calls `world.RemoveCustomer` on remaining walkers; `Hire` and `AddLine` refuse spending below `Run.Owed` while `Run.View(state.Run).Warning` is true (with a clear toast).
- **Batch 3 — Storefront Greybox Ergonomics (Clearance & Prompt Separation)**
  - *Files:* `tools/greybox/gen_storefront.py`, `assets/Shop/Storefront.model.json`, `tests/Storefront.luau`.
  - *Done when:* Gap between `WrapCounterTop` and `PartitionLeft/Right` is `>= 4.0 studs` so R15 avatars never wedge walking into the backroom; `WrappingWall` separates Paper rolls and Ribbon spools horizontally (or staggered sufficiently) so mobile `ProximityPrompt` selection never fights at identical `(X, Z)` columns; regenerated `Storefront.model.json` passes `tests/Storefront.luau` + new clearance assertions.
- **Batch 4 — Docs & Store Preview Alignment**
  - *Files:* `AGENTS.md`, `docs/PLAN.md`, `docs/TASKS.md`, `docs/LOOPS.md`, `src/shared/Config/Offers.luau` (ifChatGPT hasn't pushed).
  - *Done when:* `AGENTS.md` ("Current phase", "Latest handoff", read order), `docs/TASKS.md` (walkable backlog), and `docs/PLAN.md` (16+ beta prep row per Dot's `d9513a9` note + Nov 30 decisions) match `docs/BIBLE.md`.
- **Batch 5 — Walkable Opening Screen, Second Wrap Station, Sound & Holiday Hooks**
  - *Files:* `src/client/Controllers/OpeningController.luau` (only if ChatGPT still hasn't pushed to `origin`!), `src/client/Registry.luau`, `src/server/Loops/Shop/{Loop,World}.luau`, `src/client/Controllers/{SoundController,HolidayController}.luau`.
  - *Done when:* Skippable solo loan-letter intro + Solo/Partner start screen replaces `BasicStartButton`; walkable `Shop` snapshot/world wires `SoundCues` and `Holiday` countdown/decor; optional second wrap spot upgrade at computer uncaps mid-game throughput (`docs/PACING.md`).
