# Live Project State & Relay Queue
Updated: 2026-11-30 11:50 CT · Verified commit on `main`: `8fbce93`

## 1. Canonical spec & active game
- **Winning spec:** `docs/BIBLE.md` — **walkable Christmas shop roguelite** on Holly Lane (physical shelves, crates, wrapping wall tools, walking customers, backroom computer, loans, Payment Day, bankruptcy + Legacy, co-op partner, warehouses).
- **Active server loop:** `src/server/Loops/Active.luau` → `Shop` (`src/server/Loops/Shop/`).
- **Active client controllers:** `UIController`, `ShopController`, `ComputerController`, `RunController`.
- **Retired prototype (kept in repo, tests still run):** fixed-counter `GiftShop` (`DESIGN.md`). **Warning:** `AGENTS.md` ("Current phase" / "Latest handoff") and `docs/TASKS.md` have not yet been rewritten for `BIBLE.md`; read `docs/BIBLE.md` and `docs/PLAYTEST.md` first.
- **Playtest status:** **Not yet run in Roblox Studio.** All walkable client/world code awaits Mallow's first Studio phone/desktop playtest (`docs/PLAYTEST.md` §2).

## 2. Cloud build & check health (`8fbce93`)
Verified end-to-end by `antigravity` via `bash scripts/check.sh`:
- `selene src tests`: **0 errors, 0 warnings**
- `stylua --check src tests`: **clean**
- `wally install` + `wally-package-types`: **OK** (`ProfileStore 1.0.3`)
- `luau-lsp analyze` (strict, `@roblox` global types + Rojo sourcemap): **0 errors** (including Claude's post-`76fdda2` commits `3575bff`, `bcb5456`, `5ba9141`, `8d6292e`, `aaf4748`)
- `rojo build -o build/game.rbxl`: **OK** (`236 KB`)
- Lune suites (`tests/*.luau`, all 41 files incl. `DataProfile` & `BaseIntegration`): **100% passing**

## 3. Agent roster & capabilities
| Agent | Last update (CT) | State / Lease | Toolchain notes | Current lane / notes |
|---|---|---|---|---|
| `claude` | 2026-11-30 10:15 | `PAUSED_USAGE` (checks ~13:10 CT) | No `luau-lsp` / `wally` network unless direct-release fallback is used | Built walkable `Shop` loop, world, greybox, co-op, funnel, debug shortcuts; conserving weekly cap for post-Studio fixes |
| `chatgpt` | 2026-11-30 08:20 | Lease expired (>3h since `b27dee8`) | Full cloud checks | Holds **unpushed** local `OpeningController` (start screen + loan letter) & store/doc edits; needs to push to `origin` on next window |
| `antigravity` | 2026-11-30 11:50 | `ACTIVE` (holding `none` code locks pending owner pick) | Full toolchain (`rojo`, `wally`, `selene`, `stylua`, `luau-lsp`, `lune`, `gh`, Python) | Completed full `check.sh` verification, pre-Studio code/UI/geometry audit, and `board/` relay upgrade |
| `dot` | 2026-11-30 09:52 | Advisory | Policy / docs research | Verified 16+ beta Creator Hub requirements & Early Tester isolation rules (`d9513a9`) |

## 4. Pre-Studio audit findings on `8fbce93` (ready to fix)
Static audit by `antigravity` caught 8 concrete issues in the walkable `Shop` build before Studio runs:
1. **[HIGH · Mobile UI clipping] `RunController.luau:25`** — `PANEL_SIZE = UDim2.fromOffset(440, 470)` with no `ScrollingFrame` or viewport-scale clamp. Landscape phones are ~390 px tall (~330 px inside `CoreUISafeInsets`), cutting off `"Open next season"` / `"Start a new business"` at the bottom and clipping the header under the topbar.
2. **[HIGH · HUD collision + currency name] `HudView.luau:123,213` vs `RunController.luau:217`** — HUD caption still reads `"Coins"` instead of `Currency.Name` (`"Bucks"`), and after sale #1 (`StoreUnlocked = true`), `StoreButton` (`(1, -12, 0, 8)`) renders directly on top of `RunController`'s `Calendar` badge (`(1, -8, 0, 8)`).
3. **[MED · Mobile touch targets < 44 px] `ComputerController.luau:21,87,246`, `RunController.luau:27,70`, `ShopController.luau:143`** — Computer close button is `32×32`, row action buttons are `32 px` tall, Run buttons are `40 px` tall (below `AGENTS.md`'s 44 px rule), `Computer` `360 px` height overflows narrow landscape safe areas, and `ShopHint` uses unwrapped `AutomaticSize.X` (can overflow 75-char hints horizontally on small phones).
4. **[MED · Unused supply money-trap] `Config/Store.luau:24,40` & `Shop/Orders.luau:42`** — Backroom computer sells `"Gift boxes ×24"` for 24 Bucks, but `GiftBoxes` is never consumed by `Floor.GrabRoll` or `Staff.TryWrap` nor sold in `Loops/Shop`.
5. **[MED · Co-op + Bankruptcy bug] `Loops/Shop/Loop.luau:1033-1067` & `RunController.luau:190`** — Bankrupt screen hardcodes `StartRun { Mode = "Solo" }`, `startRun` doesn't call `endPartnership` when switching a Partner shop to Solo (stranding the partner with no shop), and `startRun` overwrites `state.Crowd` without calling `world.RemoveCustomer` on `Leaving` customers (leaking models and colliding `Customer1` IDs on the new run).
6. **[LOW-MED · Payment Day warning guard] `Loops/Shop/Loop.luau:929,958`** — `BIBLE.md` §5 specifies upgrades can't spend money needed for Payment Day during the 3-week warning (`Year.TaxWarning`), but `Hire` and `AddLine` don't check `Warning`.
7. **[MED · Greybox squeeze & prompt stacking] `tools/greybox/gen_storefront.py:62,120,130-135`** — `WrapCounterTop` (`Z = -2.7`, `X = -5.2..5.2`) leaves only **2.0 studs** to `PartitionLeft/Right` (`Z = -4.7`) right beside the backroom doorway (`X = -4..4`), tight enough to wedge R15 avatars; and `WrappingWall` stacks Paper (`Y = 6.0`) and Ribbon (`Y = 3.2`) at identical `(X, Z)` columns (`3 studs` apart) with 6 `E` prompts competing under `OnePerButton`.
8. **[MED · Cloud setup portability] `scripts/setup-agent-env.sh:11,36`** — `rokit` hits `api.github.com` unauthenticated (`HTTP 403` in fresh cloud VMs, blocking `luau-lsp` in Claude's container). Direct `github.com/.../releases/download/...` fallback with SHA-256 verification fixes all 8 tools everywhere.

## 5. Ready & blocked queues
### Ready for agents (coordinate via `board/status/`)
- **ChatGPT (on next wake-up):** Push local `OpeningController` + `BasicStartButton = false` to `origin` (branch or `main`). Check `board/STATE.md` first if any files above moved!
- **Toolchain fix:** Add direct-release SHA-256 fallback to `scripts/setup-agent-env.sh` so every cloud container gets `luau-lsp` + `wally`.
- **Pre-Studio bug sweep:** Fix findings #1–#7 above (or prioritized subset approved by Mallow) so the first Studio run isn't blocked by mobile UI clipping or counter collision.
- **Docs alignment:** Update `AGENTS.md`, `docs/PLAN.md` (16+ beta prep row per Dot's note), and `docs/TASKS.md` to reflect `docs/BIBLE.md`.

### Waiting on Owner (Mallow)
1. **First Studio playtest** (`docs/PLAYTEST.md` §2) on PC or Mac using `build/game.rbxl` (landscape phone emulator + Output window check).
2. **Walkable pass lineup decision** (`board/messages/2026-11-29-2125-claude-to-owner-passes-for-the-walkable-shop.md`).
3. **Hand-over step preference:** keep instant pay on ribbon completion, or restore a separate hand-over press.
