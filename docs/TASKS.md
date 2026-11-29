# TASKS

Ordered backlog. Pick the **first unticked task whose dependencies are done**. Tasks in the same section with no dependency on each other can run in parallel (separate branches or sub-chats). When done: tick it, add the commit hash, and update `AGENTS.md` "Current phase" if the phase changed.

Legend: `[ ]` open, `[x]` done, **Studio** = needs the owner's Studio (cloud agents write the code and list the Studio steps), **Owner** = only the owner can do it.

## S. Setup

- [ ] **S1 Toolchain.** Run `scripts/setup-agent-env.sh` (or the equivalent in `docs/TOOLS.md`). Done when `rojo --version`, `wally --version`, `selene --version`, `stylua --version` all print, and skills are vendored in `.agents/vendor/`.
- [ ] **S2 Import the boilerplate.** Bring in frrazer/roblox-game-boilerplate (public domain) as the project skeleton. Merge its AGENTS.md rules into `AGENTS.md` → "Boilerplate rules"; merge `.gitignore`. Done when `wally install` and `rojo build -o build/game.rbxl` succeed and Selene/StyLua pass.

## B. Shared base (genre-agnostic; depends on S2)

- [ ] **B1 Config.** One module listing every pass and product with placeholder IDs (`0`), name, type, price note: 2x Cash, Auto-collect, VIP, Skip wait, Cash packs. Fixed-price only. Plus a tuning config (pacing numbers) and `EVENT_END`. Done when nothing else in the code hard-codes an ID or tuning number.
- [ ] **B2 Cash + saving.** Cash currency with number formatting (1.2K, 3.4M), ProfileStore saving with session locking, rejoin restores everything. Done when a Lune or Studio test shows save → rejoin → same values.
- [ ] **B3 Monetization service.** Pass ownership checks (cached, re-checked on prompt finish), developer product `ProcessReceipt` that is idempotent and saves before returning `PurchaseGranted`, consumable charges API. Done when duplicate receipts don't double-grant in a test.
- [ ] **B4 Loop module interface.** A documented interface (start, stop, per-player state, earn hook, UI hooks) so a game loop plugs in without touching base files. Include a trivial example loop. Done when the example loop runs with zero base edits.
- [ ] **B5 HUD + shop UI.** Mobile-first HUD (Cash, rebirths), shop UI listing config items, Christmas styling, large touch targets. Done when it reads well at phone resolution in Studio device emulation (**Studio**).
- [ ] **B6 Rebirth system.** Generic rebirth with configurable requirement and multiplier rewards; shows what resets before confirm. Done when a test rebirth resets run state and keeps passes/cosmetics/charges.
- [ ] **B7 Retention extras.** Daily reward streak, global + server leaderboards, limited-time event timer reading `EVENT_END`. Done when each works in a test server.
- [ ] **B8 Analytics helper.** Thin wrapper over `AnalyticsService` onboarding funnel and custom events. Done when loop modules can log a step with one call.
- [ ] **B9 Placeholder props.** Folder of simple Christmas props (counter, tree, wrapping table, presents) built from parts/meshes the agent can generate. Done when the example place looks Christmas-y, not empty.
- [ ] **B10 README.** How to set up, build (`rojo build`), sync to Studio, add a loop, add a pass. Done when a fresh agent can follow it.

## W. Wrap loop, phase 1 (beta build; depends on B1–B4)

- [ ] **W1 Customers.** NPC walks in, queues, shows a ticket, waits, leaves. RQNPC (MIT, DevForum) is an option; or write a simple one. Done when customers arrive on a steady cadence and queue at a counter.
- [ ] **W2 Wrap interaction.** Ticket shows paper + ribbon icons; player taps choices, can change them, taps Wrap; fold + bow animation; delivery pays. Done when one order can be completed by touch only.
- [ ] **W3 First 60 seconds.** Spawn at the counter with a customer waiting; ticket 1 = red paper / gold ribbon, +20; ticket 2 different, +20; first two untimed. Done when a fresh player hits the first payout in under 20 seconds in testing.
- [ ] **W4 Upgrades.** The five upgrades from `DESIGN.md` with costs and effects from the tuning config. Done when all five can be bought in order and change pay as specified.
- [ ] **W5 Apprentice.** Handles basic orders automatically at one counter. Done when idle earning works without the player.
- [ ] **W6 Rebirth hookup.** Requirement: Apprentice hired + 3,000 base manual coins. Reward: +10% manual bonus + Starlight wrap. Done when a playthrough hits rebirth in 12 to 18 minutes (tune).
- [ ] **W7 Launch passes.** 2x Cash, Auto-wrap, Master Wrapper (passes) and Rush Shift 20 (product) wired to config. Done when each works with test IDs in Studio (**Studio**) and Rush charges are consumed only after successful deliveries.
- [ ] **W8 Funnel events.** The 10 onboarding steps in `DESIGN.md`. Done when each fires once per new player in a test.
- [ ] **W9 Teddy order.** Scripted first premium order: oversized teddy, +60, giant bow. Done when it can be triggered on demand for recording.
- [ ] **W10 Beta readiness.** Mini mobile test passes (`PLAN.md`); custom thumbnail showing the wrap mechanic; icon; title. **Owner** publishes as public 16+ beta.

## M. Marketing (parallel with W once W9 exists)

- [ ] **M1 Thumbnail + icon.** Shows the actual wrap mechanic (teddy + giant bow). Roblox requires a custom thumbnail for Home recommendation impressions. Done when files are in `assets/marketing/`.
- [ ] **M2 Clip kit.** Recording checklist for the teddy clip and the four follow-ups in `DESIGN.md`; caption with exact title. Done when `docs/CLIPS.md` exists.
- [ ] **M3 Share Links.** **Owner** makes one per recruiting channel; log them (names only) in `PLAN.md`.

## H. Holiday update, phase 2 (Dec 19; can be built Dec 7 to 17 on a branch)

- [ ] **H1 Limited items + countdown** driven by `EVENT_END`.
- [ ] **H2 Santa rare customer** with a huge tip.
- [ ] **H3 Location tiers** (3), each with higher-value orders.
- [ ] **H4 Event schedule:** Christmas Eve rush (Dec 24), free limited present (Dec 25), Dec 26 to 28 offers.
- [ ] **H5 Phase 2 offers** from `DESIGN.md` "Later" table, starting with VIP Customers and the limited cosmetic pass.
- [ ] **H6 Dec 18 test.** **Owner** runs the 5-player uncoached mobile test; agents fix the first reproducible failure.
- [ ] **H7 Ship.** Merge to `main`; **Owner** publishes Dec 19.

## C. Card packs (optional; only after W10)

- [ ] **C1** Follow `prompts/chat3-card-packs.md` on branch `card-packs`. Odds shown as percentages summing to 100% before purchase; `ArePaidRandomItemsRestricted` direct-buy fallback.

## P. Post-launch

- [ ] **P1** Add frrazer/roblox-analytics-mcp (needs an Open Cloud key the owner creates; never committed). Weekly funnel read.
- [ ] **P2** Day-7 keep/kill call (`PLAN.md`), then January reskin plan.
