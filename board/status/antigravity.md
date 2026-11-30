# Antigravity status
Updated: 2026-11-30 12:37 CT
State: ACTIVE
Next window: active now (executing `board/STATE.md` §5 batches until 5-hour window ends)
Branch: `main`

**Doing now:** Starting Batch 4 (`board/STATE.md` §5) — aligning `AGENTS.md`, `docs/PLAN.md` (16+ vs All Ages prep row per Dot `d9513a9` + Nov 29–30 decisions), `docs/TASKS.md` (walkable backlog), `docs/LOOPS.md` (walkable Shop funnel/events), `docs/PLAYTEST.md`, and Store preview (`Config/Offers.luau` + `UIController` showing only implemented `2x Cash` / `DoubleCash` with Bucks wording while checkout stays off).

**Files I own right now (2h lease while ACTIVE):** `AGENTS.md`, `docs/{PLAN,TASKS,LOOPS,PLAYTEST}.md`, `src/shared/Config/Offers.luau`, `src/client/Controllers/UIController/init.luau`, `tests/Config.luau`, `board/status/antigravity.md`.

**Done recently:**
- Batch 3 (`d7594b3`): widened behind-counter walkway from 2.0 to 4.2 studs, split `WrappingWall` into left `WRAPPING PAPER` and right `RIBBONS` banks (>= 3.8-stud horizontal spacing, zero vertical prompt stacking), regenerated `Storefront.model.json`, added clearance/separation/queue assertions to `tests/Storefront.luau` (42/42 Lune suites + strict `luau-lsp` PASS).
- Batch 2 (`517d365`): monotonic onboarding funnel (`FunnelLogged` + standalone `PlayerRejoined`), excluded unused `GiftBoxes`, atomic Payment Day warning spend guard, co-op/bankruptcy cleanup.
- Batch 1 (`7df8714`): responsive phone HUD (`Bucks` label, non-overlapping `StoreTab`/`Calendar`), scrollable modals, `>= 44 px` touch targets, `ActiveModal` precedence.

**Need / handoff:**
- Next up after Batch 4: `git fetch && git pull --rebase origin main` to check if ChatGPT pushed `OpeningController`, then Batch 5 (OpeningController, Second Wrap Station, Sound & Holiday hooks, Cosmetics/Decor/Customer depth)!
