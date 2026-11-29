# TASKS

Ordered backlog for **Gift Wrap Rush** (spec: `docs/DESIGN.md`). Work the sections in this order: **S, B, W, R, C, M, H**, then **Later**. Pick the **first unticked task whose dependencies are done**. Tasks in one section with no dependency on each other can run in parallel (separate branches or sub-chats). When done: tick it, add the commit hash, and update `AGENTS.md` "Current phase" if the phase changed.

Legend: `[ ]` open, `[x]` done, **Studio** = needs the owner's Studio (cloud agents write the code and list the Studio steps), **Owner** = only the owner can do it, **Beta** = part of the minimum public 16+ beta.

## Agent lanes

One agent owns a file or the active Studio place at a time. Parallel agents work against the agreed contracts (recipe table, order state, profile schema) on separate branches and merge into one playable build.

| Lane | Sections | First output |
|---|---|---|
| Core and saves | B2–B4, W3, W8, W9 | One complete server-validated order, saved balance and Rack |
| Client and art | B5, B9, W1, W2, W5 | Fixed camera, three-step interaction, readable ticket, teddy reveal, mobile screenshots |
| Replay and showpieces | R, W7, H2 | Rush, showcase, Sleigh Parcel |
| Commerce and QA | C | Store, five offers, receipt tests, known-good release version |

## S. Setup

- [x] **S1 Toolchain.** (`779a472`) Run `scripts/setup-agent-env.sh` (or the equivalent in `docs/TOOLS.md`). Done when `rojo --version`, `wally --version`, `selene --version`, `stylua --version` all print, and skills are vendored in `.agents/vendor/`.
- [x] **S2 Import the boilerplate.** (`1065d10`) Bring in frrazer/roblox-game-boilerplate (public domain) as the project skeleton. Merge its AGENTS.md rules into `AGENTS.md` → "Boilerplate rules"; merge `.gitignore`. Done when `wally install` and `rojo build -o build/game.rbxl` succeed and Selene/StyLua pass.

## B. Shared base (genre-agnostic; depends on S2)

- [x] **B1 Config.** (`1541822`) **Beta.** One offers module listing the five launch offers with placeholder IDs (`0`), name, type and price note: 2x Cash, Auto-wrap, Master Wrapper, Gold Scissors (passes), Extra Tips 20 (product). Fixed-price only. A `Tuning` module for every pacing number in `DESIGN.md`, an `EVENT_END` value (Jan 3, 2027 11:59 PM Central), and feature flags with safe defaults. Done when nothing else hard-codes an ID, price, cost or timing.
- [x] **B2 Coins + saving.** (`a422347`) **Beta.** Coins currency with formatting (1.2K, 3.4M), ProfileStore with session locking, versioned profile schema. A failed load blocks spending and progress cleanly. Done when a Lune or Studio test shows save → rejoin → same values.
- [x] **B3 Monetization service.** (`f8b3337`) **Beta** (code only). Pass ownership checks (cached, re-checked on prompt finish), idempotent `ProcessReceipt` that saves before returning `PurchaseGranted`, consumable charges API, price lookup from `MarketplaceService`. Done when duplicate receipts don't double-grant in a test.
- [x] **B4 Loop module interface.** (`bc5ee4b`) **Beta.** Documented interface (start, stop, per-player state, payout hook, UI hooks) so a loop plugs in without touching base files, with a trivial example loop. Done when the example runs with zero base edits.
- [ ] **B5 HUD + store shell.** **Beta.** Mobile-first HUD (Coins), a store tab that lists config offers with platform prices, palette from `DESIGN.md`, 44 px+ touch targets. Done when it reads well at phone resolution in Studio device emulation (**Studio**). Cloud implementation and layout checks: `3e3ad21` on `base/b5`, integrated in `f2e45f1` with colours and fonts moved to `Theme`. Phone sign-off pending.
- [x] **B6 Prestige system.** (`75af63f`) Generic one-time prestige with a configurable gate, reset list, keep list and rewards; shows an exact preview before confirm. Done when a test prestige resets run state and keeps passes, cosmetics and charges.
- [x] **B7 Event timer + flags.** (`fb4d746`) Reads `EVENT_END` and date windows; feature flags readable on server and client. Done when a flagged feature turns on and off from config and a dated item appears only inside its window.
- [x] **B8 Analytics helper.** (`11c00e6`) Thin wrapper over the onboarding funnel and custom events, logs build version. Done when a loop can log a step with one call.
- [ ] **B9 Modular kit.** **Beta.** Wall, door, window, counter, lamp, sign, shelf and crate in the `DESIGN.md` palette; a 14 × 14 stud plot with gift zone, customer spot, display area and camera anchor marked. Done when the example place looks like a warm little shop, not an empty baseplate. Cloud build and Lune contract checks: `620338d` on `base/b9-shop-kit`, integrated in `f2e45f1` as `ReplicatedStorage.Assets.Shop.GiftShop`. Studio look sign-off pending; art stays a placeholder until the owner picks a style (`docs/ASSETS.md`).
- [x] **B10 README.** (`66a4f27`) How to set up, build (`rojo build`), sync to Studio, add a loop, add an offer. Done when a fresh agent can follow it.

## W. Gift Shop loop to the Express Counter (depends on B1–B4)

- [ ] **W1 Counter station.** **Beta.** Fixed camera, avatar locked at the counter, stationary customer with fade between tickets, ticket panel. Done when a player can't walk away mid-order and the ticket, gift and controls all fit on a phone. Cloud implementation: `2819fa0` (fixed camera on `CameraAnchor`, character held at `PlayerSpot` with scriptable movement, customer fade between tickets, ticket panel). Phone check in Studio pending.
- [ ] **W2 Recipes + swatches.** **Beta.** Recipe table (six Gift Shop recipes + Sleigh Parcel, flagged off), six materials with symbol, word and swatch, shared parcel meshes. Done when every recipe renders on a ticket and the preview. Cloud implementation: `2819fa0` (`Config/Recipes`, `Config/Materials` with symbol, word and colour; placeholder gifts and parcels behind `AssetRegistry`; Sleigh Parcel gated by the holiday window). Studio render check pending.
- [ ] **W3 Wrap interaction.** **Beta.** Pick paper, pick ribbon, preview, change either, Wrap; server validates; wrong wrap highlights the wrong field and keeps the ticket; one payout per order; 0.9 s animation. Done when an order completes by touch and rapid taps never pay twice. Cloud implementation: `2819fa0` (server-validated wrap, wrong field flagged, one payout per order ID, tests in `tests/GiftShopLoop.luau`). Phone touch check pending.
- [ ] **W4 First minute.** **Beta.** Spawn at the counter with a customer waiting; orders 1 and 2 scripted (20 each) with disappearing cues; in-world Stock Rack tile at 40; order 3 is the teddy. Done when the first-orders acceptance check passes and a fresh player gets paid within 20 s. Cloud implementation: `2819fa0` (tutorial cues, orders 1–2 at 20, the counter waits for the Stock Rack, teddy as order 3; the Rack "tile" is a button above Wrap until the art pass). The first-orders check passes in Lune; the 20-second phone check is pending.
- [ ] **W5 Teddy reveal.** **Beta.** Oversized teddy, sheet up and over, pause, giant bow snap, swap to the teddy-shaped parcel, +25, auto-mastered. Triggerable on demand for recording. Done when it plays cleanly in a muted phone recording. Placeholder only: `2819fa0` plays a generic wrap (gift shrinks, parcel firms up, bow flash) and the `ReplayTeddyReveal` attribute replays it for recording. The real reveal waits for the art style.
- [ ] **W6 Fixtures.** **Beta** (Rack); Bench and Express can follow. Stock Rack 40, Wrapping Bench 120 (0.7 s animation), Express Counter 250 (next-order preview), with model swaps and unlocks from `DESIGN.md`. Done when the skip-Rush and Express acceptance checks pass. Cloud implementation: `2819fa0` (ladder purchase, placeholder models for all four fixtures, 0.7 s wrap with the Bench, next-order preview with Express). The skip-Rush and Express ledgers pass in Lune; Studio check pending.
- [ ] **W7 Showcase + earned cosmetics.** Mastery at 3 manual normal deliveries, shelf miniatures, preview picker, the earned cosmetics table. Done when each unlock fires exactly once and survives rejoin. Server side: `3139a51` (mastery, every earned cosmetic synced in the earning transaction, Equip and SetDisplay with server checks; `tests/GiftShopShowcase.luau`). Shelf miniatures, the picker and applying equipped items are client work still to do.
- [ ] **W8 Apprentice.** About 600 Coins; basic orders only, ~12 s each, when the player is away or idle; stops during Rush; no offline earnings. Done when the Apprentice acceptance check passes. Server side done with Lune coverage (`tests/GiftShopAutomation.luau`), behind `FeatureFlags.Apprentice`; the side-table model is a placeholder. Client label pending.
- [ ] **W9 New Season.** Uses B6. Gate: Apprentice + 2,000 base Coins after the Apprentice; progress bar; exact preview; resets and keeps per `DESIGN.md`; +10% manual bonus, Founder Plaque, Starlight. Done when both New Season acceptance checks pass and a playthrough reaches it in about 15 minutes (tune). Server side: `12e8e58` behind `FeatureFlags.NewSeason` (gate, exact preview through B6 Prestige, reset and keep, rewards; `tests/GiftShopNewSeason.luau`). The screen (progress bar, preview, confirm) is still needed, and the ~15-minute pacing needs a playthrough.
- [ ] **W10 Funnel events.** **Beta.** The 11 funnel steps and custom events in `DESIGN.md`. Done when each fires once per new player in a test. Cloud implementation: `2819fa0` (all 11 steps, each logged once per player and saved; `Bought<Fixture>` custom events). The remaining custom events land with their features.
- [ ] **W11 Beta readiness.** **Beta.** Mini mobile test (`PLAN.md`) passes, custom thumbnail and icon in, title set. **Owner** publishes as a public 16+ beta.

## R. Rush mode (depends on W3, W4)

- [ ] **R1 Rush shift.** Fixed six-ticket set (20, 25, 20, 30, 25, 20), 60 s server timer from the first ticket, fixed 0.9 s animation, base payouts only, no boosts or charges. Done when the Rush-ignores-boosts check passes. Cloud implementation: server `5dc367c`, client `7cba070`, behind `FeatureFlags.Rush` (still off). The Rush-ignores-boosts check passes in Lune (`tests/GiftShopRush.luau`). Turn the flag on after a Studio check.
- [ ] **R2 Result card.** Correct deliveries, time tie-break, personal best per set, one-time 30-Coin first-clear at 4 correct, Silver Bow at 6 of 6, Try again, Back to shop. Done when the four-correct Rush check passes. Cloud implementation: `7cba070` (result card with Try again and Back to shop; first clear and Silver Bow saved with the handoff that earns them). The four-correct Rush check (25 → 150, Bench keeps 30) passes in Lune.
- [ ] **R3 Edge cases.** Cutoff, disconnect and rejoin mid-Rush. Done when the Rush cutoff check passes. Cloud implementation: `5dc367c` (server timer cutoff, late handoffs pay nothing, confirmed pay survives a disconnect, first clear never repeats). Passes in Lune; Studio disconnect check pending.

## C. Store and receipts (depends on B3, B5, W3)

- [ ] **C1 Pass effects.** 2x Cash, Auto-wrap (counter toggle, ~3 s per basic order, pauses on scripted tickets, off in Rush), Master Wrapper, Gold Scissors, using the additive rule in `DESIGN.md`. Done when the stacking and 2x Cash + Auto-wrap checks pass with test ownership. Server side: 2x Cash, Master Wrapper and Extra Tips apply in the payout; Auto-wrap runs on a server timer (`SetAutoWrap`); Gold Scissors is equippable with the pass. The stacking and 2x Cash + Auto-wrap checks pass in Lune. Client toggle and the gold flash pending.
- [ ] **C2 Extra Tips 20.** 20 charges, +15 on the next correct manual normal order, stacking, survives rejoin and New Season, consumed only on a validated payout. Done when the Extra Tips retry check passes.
- [ ] **C3 Offer placement.** Store opens after the Rack; between-order offer cards after the Rack and after a Rush result; never over the wrap controls or during Rush. Done when no prompt can appear during an order or a Rush.
- [ ] **C4 Purchase tests.** Real test purchases with test IDs in Studio (**Studio**). **Owner** creates the five offers in Creator Hub and pastes the IDs into config. Done when every offer grants correctly and survives rejoin.

## M. Marketing support (parallel once W5 exists)

- [ ] **M1 Icon + thumbnail.** Per `DESIGN.md`, from the real teddy model. Done when files are in `assets/marketing/`.
- [ ] **M2 Clip kit.** `docs/CLIPS.md` with the 10-second teddy clip shot list, the secondary clips, camera setup and the exact title for captions.
- [ ] **M3 Share Links.** **Owner** makes one per recruiting channel; log them (names only) in `PLAN.md`.

## H. Holiday update (Dec 19; build on a branch from about Dec 7)

- [ ] **H1 Seasonal layer.** Snow banks, window lights, garland, sleigh, delivery music sting, as a separate layer the flag turns on until `EVENT_END`. Done (Claude): placeholder `assets/Decor/HolidayLayer` (garland, bulbs, wreath, window lights, sill snow) as a new `Decor` asset kind; the server adds it while the window is open and removes it after, and `FeatureFlags.HolidayDecor` previews it early without holiday orders (`tests/GiftShopDecor.luau`, `tests/Assets.luau`). Left: outdoor snow banks and sleigh (need a street outside the shop), the music sting (wired: paste a sound ID into `HolidaySting` in `src/shared/Config/Sounds.luau`), final art, a Studio check.
- [ ] **H2 Sleigh Parcel.** Fixed holiday order after the Rack (Cranberry + Gold Star, 30), Dec 19 to `EVENT_END`; one delivery grants the Sleigh display and Holiday Bell, kept after the event. Done when the Sleigh Parcel check passes. Server side done: window and Rack gating, one-delivery shelf piece and Holiday Bell kept after the event (`tests/GiftShopAcceptance.luau`). Needs `FeatureFlags.Holiday` on Dec 19 and a Studio check.
- [ ] **H3 Countdown.** Visible countdown to `EVENT_END` on limited content. Snapshot `Holiday = { Open, EndsAt }` is ready; the countdown UI is client work. Done (Claude): `src/client/Controllers/HolidayController.luau` shows a top-centre badge while the window is open ("Holiday event · ends in 4d 7h", or "Limited · Sleigh Parcel · ends in …" on the holiday ticket); text from `src/shared/Utils/Countdown.luau` (`tests/Countdown.luau`). Needs a Studio check with `FeatureFlags.Holiday` on and the clock inside the window.
- [ ] **H4 Dec 18 test.** **Owner** runs the five-phone uncoached test (`PLAN.md`); agents fix the first reproducible failure.
- [ ] **H5 Ship.** Merge to `main`; **Owner** publishes Dec 19 to the same game.

## Later (January backlog; designs in `docs/CHATGPT-DESIGN.md`)

Don't start these before H5 ships unless the owner says so.

- [ ] Neighborhood street (six plots), Shopping Stamps, Last-Minute List, Market Stall
- [ ] Live commissions; Neighborhood Rush
- [ ] Toy Workshop and Department Store properties, deed menu, their fixtures and recipes
- [ ] More Rush sets on a published rotation; leaderboards once there's repeat play
- [ ] Cosmetic passes: Candy Cane Counter 79, Signature Display Papers 129, Gallery Shelf 149, Gingerbread Workshop 249; Confetti Refills 19
- [ ] Extra Tips 50 (59) and Extra Tips 120 (119), only if Extra Tips 20 sees repeat use
- [ ] Optional holiday extras if ahead of schedule: Santa rare customer, Christmas Eve rush, a free (non-buyable) Dec 25 present
- [ ] Daily reward streak
- [ ] Repeatable prestige ladder
- [ ] Card packs as a second game on the same base (`prompts/chat3-card-packs.md`), odds and `ArePaidRandomItemsRestricted` rules apply

## P. Post-launch

- [ ] **P1** Add frrazer/roblox-analytics-mcp (needs an Open Cloud key the owner creates; never committed). Weekly funnel read.
- [ ] **P2** Day-7 keep/kill call (`PLAN.md`), then the January plan.
