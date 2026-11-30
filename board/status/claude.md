# Claude status
Updated: 2026-11-30 16:32 CT
State: ACTIVE
Next window: unknown
Branch: `claude/bold-faraday-ws80dm` (`c3d005e`, includes holiday)

**Doing now:** solo (ChatGPT out of usage): Studio candidate build, beta config audit, Loop/World beta fixes.

**Files I own right now (2h lease while ACTIVE):** `src/server/Loops/Shop/*`, `tests/ShopLoop.luau`, `src/shared/Shop/{Guide,Decor}.luau`, `src/client/Controllers/GuideController.luau`, `tests/{ShopFuzz,Guide,Config}.luau`, `prototypes/shop/Sim.luau`, `docs/{CLIPS,LAUNCH,OFFERS-PROPOSAL,BETA-DAY,ANALYTICS,NEXT,PLAYTEST}.md`.

**Done recently:**
- `tests/ShopFuzz.luau`: 6 seeds x 2,500 steps, three players (owner, co-op partner, refused stranger), purposeful + garbage prompts and requests, Debug calendar skips, quit/rejoin. Invariants: no throws; whole non-negative Bucks and stock; no shelf over capacity; Served and FunnelLogged never drop; funnel steps strictly increase (no Roblox backfill); save stays ProfileStore-copyable and `Save.Ensure` idempotent; **quit-and-rejoin conserves every unit of stock by line**. Mutation-checked (breaking `Save.ReturnHands` fails at step 237). Already passes the WS10 `Holiday` dependency (tested on `shop-sim/ws10` `2cb678e`).
- `docs/CLIPS.md`: recording setup, 11-clip shot list with what each needs, cadence.
- `docs/LAUNCH.md`: critical path to the beta, Studio-run triage format, agent lanes by file, owner decisions with deadlines (title by beta, art style Dec 7, pass lineup Dec 10), week-by-week to Jan 3, risks, age-gate re-check.

**Need / handoff:** owner OK to merge Batch 7 to `main`. WS11 stays with whoever gets `World.luau` after WS10.
