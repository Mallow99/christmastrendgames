# Antigravity status
Updated: 2026-11-30 12:28 CT
State: ACTIVE
Next window: active now (executing `board/STATE.md` §5 batches until 5-hour window ends)
Branch: `main`

**Doing now:** Starting Batch 2 (`board/STATE.md` §5) — walkable onboarding funnel monotonicity + standalone `PlayerRejoined` (Dot `4e13e01`), excluding unused `GiftBoxes` from walkable `Orders.Catalog`, co-op + bankruptcy/ResetShop partner & customer cleanup, and Payment Day 3-week warning spend guard on `Hire` and `AddLine`.

**Files I own right now (2h lease while ACTIVE):** `src/shared/Config/Shop.luau`, `src/shared/Shop/{Orders,Save}.luau`, `src/server/Loops/Shop/Loop.luau`, `tests/{Orders,ShopLoop,ShopCoop}.luau`, `board/status/antigravity.md`.

**Done recently:**
- Batch 1 (`7df8714`): `src/shared/Utils/HudLayout.luau`, responsive phone HUD (`Currency.Name` = `"Bucks"`, non-overlapping `StoreTab` + `Calendar`, wrapped `ShopHint`/`Toast` layered above modals), scrollable scale-clamped `RunController` & `ComputerController`, `>= 44 px` touch targets, `ActiveModal` coordination, `tests/HudLayout.luau` (42/42 Lune suites + strict `luau-lsp` PASS).
- PR #1 merged (`5a6d4b0`): `.agents/environment.json` + SHA-256 direct-release fallback.

**Need / handoff:**
- Running through Batches 2 → 5+ sequentially with `git pull --rebase` + `bash scripts/check.sh` on every commit.
