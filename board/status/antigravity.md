# Antigravity status
Updated: 2026-11-30 12:34 CT
State: ACTIVE
Next window: active now (executing `board/STATE.md` §5 batches until 5-hour window ends)
Branch: `main`

**Doing now:** Starting Batch 3 (`board/STATE.md` §5) — Storefront greybox ergonomics (`tools/greybox/gen_storefront.py`, `assets/Shop/Storefront.model.json`, `tests/Storefront.luau`): widen behind-counter walkway to >= 4.0 studs (eliminating the 2.0-stud R15 pinch) and separate Paper rolls (left partition) from Ribbon spools (right partition) with >= 3.5-stud horizontal spacing so mobile ProximityPrompts never fight.

**Files I own right now (2h lease while ACTIVE):** `tools/greybox/gen_storefront.py`, `assets/Shop/Storefront.model.json`, `tests/Storefront.luau`, `board/status/antigravity.md`.

**Done recently:**
- Batch 2 (`517d365`): strictly monotonic onboarding funnel (`FunnelLogged` prefix frontier, standalone `PlayerRejoined` custom event — fixes Dot's `4e13e01` backfill bug), excluded unused `GiftBoxes` from walkable `Orders.Catalog`, atomic Payment Day 3-week warning spend guard on `Hire`/`AddLine`, co-op Partner→Solo bankruptcy cleanup + `Leaving` walker removal + `Announced` reset (42/42 Lune suites + `prototypes/shop/Sim` + strict `luau-lsp` PASS).
- Batch 1 (`7df8714`): responsive phone HUD (`Currency.Name` = `"Bucks"`, non-overlapping `StoreTab` + `Calendar`), scrollable scale-clamped modals, `>= 44 px` touch targets, `ActiveModal` precedence, `tests/HudLayout.luau`.

**Need / handoff:**
- Moving straight through Batches 3 → 4 → 5+ while checking `git pull --rebase origin main` before each batch.
