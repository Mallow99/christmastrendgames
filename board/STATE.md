# Live Project State & Relay Queue
Updated: 2026-11-30 12:09 CT · Verified commit on `main`: `4e13e01` (code at `8fbce93`)

## 1. Canonical spec & active game
- **Winning spec:** `docs/BIBLE.md` — **walkable Christmas shop roguelite** on Holly Lane (physical shelves, crates, wrapping wall tools, walking customers, backroom computer, loans, Payment Day, bankruptcy + Legacy, co-op partner, warehouses).
- **Active server loop:** `src/server/Loops/Active.luau` → `Shop` (`src/server/Loops/Shop/`).
- **Active client controllers:** `UIController`, `ShopController`, `ComputerController`, `RunController`.
- **Retired prototype (kept in repo, tests still run):** fixed-counter `GiftShop` (`DESIGN.md`). **Warning:** `AGENTS.md` ("Current phase" / "Latest handoff") and `docs/TASKS.md` have not yet been rewritten for `BIBLE.md`; read `docs/BIBLE.md` and `docs/PLAYTEST.md` first.
- **Playtest status:** **Not yet run in Roblox Studio.** Owner won't run Studio for ~1–2 days; agents are clearing pre-Studio bugs, UX polish, and walkable depth in the meantime.

## 2. Cloud build & check health (`8fbce93` + PR #1 `base/cloud-env-setup`)
Verified end-to-end by `antigravity` via `bash scripts/check.sh`:
- `selene src tests`: **0 errors, 0 warnings**
- `stylua --check src tests`: **clean**
- `wally install` + `wally-package-types`: **OK** (`ProfileStore 1.0.3`)
- `luau-lsp analyze` (strict, `@roblox` global types + Rojo sourcemap): **0 errors**
- `rojo build -o build/game.rbxl`: **OK** (`236 KB`)
- Lune suites (`tests/*.luau`, all 41 files incl. `DataProfile` & `BaseIntegration`): **41 / 41 passing**
- **PR #1 (`base/cloud-env-setup`):** Adds `.agents/environment.json` + SHA-256 direct GitHub release downloads in `scripts/setup-agent-env.sh` so all Linux x86_64 agent VMs bypass Rokit's `api.github.com` 403.

## 3. Agent roster & capabilities
| Agent | Last update (CT) | State / Lease | Toolchain notes | Current lane / notes |
|---|---|---|---|---|
| `claude` | 2026-11-30 10:15 | `PAUSED_USAGE` (checks ~13:10 CT) | Gets `luau-lsp` & `wally` once PR #1 merges | Built walkable `Shop` loop, world, greybox, co-op, funnel, debug shortcuts; conserving weekly cap |
| `chatgpt` | 2026-11-30 08:20 | Lease expired (>3.5h since `b27dee8`) | Full cloud checks | Holds **unpushed** local `OpeningController` & store/doc edits; needs to push to `origin` on next window |
| `antigravity` | 2026-11-30 12:09 | `ACTIVE` (ready to run ordered build queue on Neon) | Full toolchain (`rojo`, `wally`, `selene`, `stylua`, `luau-lsp`, `lune`, `gh`, Python) | Completed setup PR #1, full audit, and ordered execution blueprint below |
| `dot` | 2026-11-30 12:06 | Advisory | Policy / analytics research | Flagged 16+ beta Creator Hub rules (`d9513a9`) + Roblox onboarding funnel backfill bug (`4e13e01`) |

## 4. Pre-Studio audit findings (open issues on `4e13e01`)
1. **[HIGH · Mobile UI clipping] `RunController.luau:25`** — `PANEL_SIZE` is `440 × 470` px with no `ScrollingFrame` or viewport-scale clamp. Landscape phones (~`390 px` tall, ~`330 px` safe area) clip `"Open next season"` and `"Start a new business"` off-screen.
2. **[HIGH · HUD collision + currency name] `HudView.luau:123,213` vs `RunController.luau:217`** — HUD caption still reads `"Coins"` instead of `Currency.Name` (`"Bucks"`), and after sale #1 (`StoreUnlocked = true`), `StoreButton` (`(1, -12, 0, 8)`) renders directly over `RunController`'s `Calendar` badge (`(1, -8, 0, 8)`).
3. **[MED · Mobile touch targets < 44 px & modal overlap] `ComputerController.luau:20-256`, `RunController.luau:27,70`, `ShopController.luau:143`** — Computer close button is `32×32`, row buttons are `32 px` tall, Run buttons are `40 px` tall (`AGENTS.md` requires `>= 44 px`); `Computer` `360 px` fixed height overflows narrow landscape safe areas; `ShopHint` uses unwrapped `AutomaticSize.X`; and `Computer` / `Run` / `Store` modals don't coordinate visibility.
4. **[MED · Funnel backfill distortion (from Dot `4e13e01`)] `Config/Shop.luau:114-147` & `Loops/Shop/Loop.luau:289-316,1500-1503`** — Roblox `LogOnboardingFunnelStepEvent` auto-completes all earlier steps when a later step fires. `Rejoined` at step 11 (or buying `OversizedTeddy` with the 500-Buck loan before `FirstSale`) backfills `FirstSale` / `FirstPaymentDay` in Creator Hub charts. Fix: move `Rejoined` to standalone `Analytics:Event("PlayerRejoined")` and keep funnel steps strictly sequential (require step `N-1` or guard non-linear actions).
5. **[MED · Unused supply money-trap] `Config/Store.luau:24,40` & `Shop/Orders.luau:42`** — Backroom computer sells `"Gift boxes ×24"` for 24 Bucks, but `GiftBoxes` is never consumed by `Floor.GrabRoll` or `Staff.TryWrap` nor sold in `Loops/Shop`.
6. **[MED · Co-op + Bankruptcy bug] `Loops/Shop/Loop.luau:1021-1076` & `RunController.luau:190`** — Bankrupt screen hardcodes `Mode = "Solo"`, `startRun` doesn't call `endPartnership` when switching Partner → Solo (stranding partner with no shop), and `startRun` replaces `state.Crowd` without `world.RemoveCustomer` on `Leaving` walkers (leaking models and colliding `Customer1` IDs).
7. **[LOW-MED · Payment Day warning guard] `Loops/Shop/Loop.luau:929-987`** — `BIBLE.md` §5 says upgrades can't dip below `Run.Owed` during the 3-week warning (`Year.TaxWarning`), but `Hire` and `AddLine` don't enforce it.
8. **[MED · Greybox squeeze & prompt stacking] `tools/greybox/gen_storefront.py:62,120,130-135`** — `WrapCounterTop` (`Z = -2.7`, `X = -5.2..5.2`) leaves only **2.0 studs** to `PartitionLeft/Right` (`Z = -4.7`) beside the backroom doorway (`X = -4..4`, can wedge R15 avatars); and `WrappingWall` stacks Paper (`Y = 6.0`) and Ribbon (`Y = 3.2`) in identical `(X, Z)` columns (6 `E` prompts competing under `OnePerButton`).
9. **[MED · Stale docs] `AGENTS.md`, `docs/PLAN.md`, `docs/TASKS.md`** — Still describe the retired counter game; `PLAN.md` 16+ prep row conflates 16+ with All Ages requirements.

## 5. Ordered Build Blueprint (sized for atomic commits + `bash scripts/check.sh`)
Before starting any batch: `git pull --rebase origin main && bash scripts/board.sh`, claim only that batch's files in `board/status/<agent>.md`, run `bash scripts/check.sh` before committing, and push immediately.

- **Batch 1 — Mobile HUD, Responsive Modals & `>= 44 px` Touch Targets**
  - *Files:* `src/client/Controllers/UIController/HudView.luau`, `src/client/Controllers/{RunController,ComputerController,ShopController}.luau`, `tests/HudAvailability.luau` (or new UI layout test).
  - *Done when:* HUD shows `Currency.Name` (`"Bucks"`); `StoreTab` and `Calendar` never overlap (e.g., `StoreTab` sits beside `CoinLedger` at top-left or `Calendar` shifts left when `StoreTab` is visible); `Run` and `Computer` panels use scale-clamped heights (`UDim2.fromScale(0.92, 0.88)` + `UISizeConstraint` + `ScrollingFrame` in `RunController`) so `"Open next season"` / `"Start a new business"` fit `320 px` phone safe height; all buttons/close targets are `>= 44×44 px`; `ShopHint` wraps cleanly within viewport width; opening `Run` modal closes `Computer` & `Store`.
- **Batch 2 — Walkable Loop Integrity: Funnel Monotonicity, Co-op/Bankruptcy Reset, `GiftBoxes` & Warning Guard**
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
