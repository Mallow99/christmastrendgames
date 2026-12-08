# TASKS

Ordered backlog for **Gift Wrap Rush** — **active spec: `docs/BIBLE.md`** (walkable Christmas shop roguelite on Holly Lane; live relay queue in `board/STATE.md`). Work the active **S, B, WS (Walkable Shop), C, M, H** sections first. Pick the **first unticked task whose dependencies are done**. When done: tick it, add the commit hash, and update `AGENTS.md` "Current phase" + `board/STATE.md` if the phase changed.

Legend: `[ ]` open, `[x]` done, **Studio** = needs the owner's Studio (cloud agents write the code and list the Studio steps), **Owner** = only the owner can do it, **Beta** = part of the minimum public 16+ beta.

## North Pole Express

- [x] **Playtest 1, phases 3 and 5: readability, combat feel, art and dialogue (Dec 8).** (branch
  `fix/playtest1-phase3`) Audit of every playtest note: `docs/plans/PLAYTEST-1-AUDIT.md`.
  - **Readability:**
    - Floating labels show within 45 studs (`BuildUtil.LabelRangeCap`); labels over 100 studs stay (waypoints).
    - Depot and outfitter text cut to one or two words.
    - Car health bars are smaller.
    - Day brightness 2.0 → 1.4, lobby bloom threshold 1.8, exposure 0.
    - Big Neon windows and edge strips became glass or matte.
    - Runs get their own Atmosphere, which fixes the black jagged "ceiling" in the night sky.
    - Hide HUD with `\` or Options, plus a small HUD button to bring it back.
  - **Combat and feel:**
    - Lightning only strikes players in the open. The ring sits under your feet and rides the car, with a 2 s warning
      and a personal alert; the storm banner explains it.
    - Daytime spawns are twice as frequent and closer to the line, with a scripted first encounter at 450 studs.
    - Crouch: C, Left Ctrl or touch. Half speed, lowered hips and camera, knees bent for everyone, houses notice half
      as fast.
    - Everyone starts with the Sack; B opens a Sack panel to take out a chosen item.
    - A caught house no longer turns its resident into a monster in the room; the commotion arrives outside 3 s later.
    - The holiday calendar never replaces the run report.
  - **Art (Roblox Studio AI tools, under the owner's account):**
    - 15 item models (`AssetIds.ItemMeshes`, shown by `ItemFactory` with a SpecialMesh; Part fallback).
    - Eight R15 NPC avatars (`assets/Characters/Npcs`, `Gameplay/NpcTemplates`; Part fallback).
    - Five MaterialVariants (`materials/ExpressMaterials.rbxm`) overriding Wood, Planks, Fabric, Brick and Metal
      (`Utils/MaterialOverrides`).
    - Train roofs use planks.
    - Re-export after Studio edits: `lune run tools/rbx/export_generated`.
  - **Dialogue:**
    - Hired hands talk at camps and boards.
    - Passengers speak when they board and when they're dropped off.
    - Keepers open with night, low-fuel or injury lines (`Contracts/NpcDialogue`, `Gameplay/NpcSpeech`).
  - Tests: ExpressRun (crouch, item mesh, boarding line, house delay), ExpressStormAndDefenses (shelter),
    ExpressPhysicsDepot (starting Sack), ExpressClient. Studio: `studio-qa --suite depot` PASS, NPCs and textures seen.

- [x] **Playtest 1, phase 2: train layout and driving (Dec 8).** (branch `fix/playtest1-phase2`) Plan:
  `docs/plans/PLAYTEST-1-FIXES.md` (Phase 2 plus the Addendum).
  - **Car order:** the caboose (or the Armored Caboose, which replaces it) always rides last. Bought cars and the
    Starting Passenger Car couple between the sleigh and the caboose (`TrainController.AddCar`, `CarIndex` renumbered).
    The crew starts with the sleigh plus one caboose.
  - **Driving from the seat:** the brass levers and their prompts are gone.
    - Sitting in the driver's seat gives W/S on a continuous lever (`TrainController.Drive`, `Lever` attribute).
    - S with the lever shut brakes hard (`Train.FullBraking` 40), and held at a stop it reverses.
    - H is the horn and L the headlight.
    - On touch, the seated driver gets Slower / Faster / Brake / Horn.
    - Braking is 16 → 24 (`Train.Braking`).
    - Leaving the seat with the train in reverse drops the throttle to STOP (no runaway reverse).
    - Throttle notices go to the driver only.
  - **Speedometer:** analog dials (`shared/Utils/GaugeDial`) replace the speed and fuel text plates on the dash.
    The client swings the needles smoothly, and the seated driver sees an on-screen km/h gauge with the throttle.
  - **Turrets are manned** (`Turret.Manned`): a gunner's seat behind each turret, no auto-fire. The gunner holds
    LMB (or taps Fire) to shoot from the barrel with line of sight (`TurretService.ManualFire`, 6° aim assist).
  - **Roofs** are 1.2 studs thick (were 0.5), hanging down over the wall tops.
  - Tests: ExpressRun (car order, seat driving, brake time, reverse guard, manned turret), ExpressClient (dash
    needle, driver gauge). The test engine now fires property-changed signals.

- [x] **Playtest 1, phase 1: run-breaking bugs (Dec 8).** (branch `fix/playtest1-phase1`) First friend playtest
  (notes and an 18-minute video): riders slid off the train, items floated, players got stuck in the cars, the camera
  snapped into first person, popups blocked the camera and death left a dead screen. Full plan in five phases:
  `docs/plans/PLAYTEST-1-FIXES.md`.
  - **Train carry** (`TrainRideClient`): runs before the camera (`BindToRenderStep`), uses the lead chassis as one
    rigid reference so walking between cars never drops a frame, and keeps carrying for 1.5 s in the air over the
    train (jumps used to leave riders behind at 55 studs/s). The held item moves with the rider.
  - **Items** (`ItemDragService`): loot that finds no deck when dropped is pulled inside the car instead of welding in
    mid-air; thrown items weld where they land on a car. Santa's sack gifts collide (`MeshLoader`).
  - **Train geometry:** the sleigh's rear bench back and the caboose's platform rail keep a 4.2-stud aisle open; the
    roof ladder no longer stays solid under the sleigh mesh; the caboose's five dead rear-wall rungs are gone.
    New unstuck: a rider wedged in train geometry for 1.2 s is set down on a sleigh spawn, and Options has an
    "Unstuck" button (10 s cooldown).
  - **Camera:** free zoom, third person by default (zoom 10, max 20); no forced first person and no Alt toggle.
    During runs the panel veil no longer swallows camera drag and zoom.
  - **Death:** a gentler downed camera dip; eliminated players watch a living crewmate (Q/E or tap to switch) with
    "You rejoin the crew at the next Safe Stop", instead of the locomotive floor.
  - **Frost and cold:** a FROSTED status label, the Magic Stove thaws the slow (`Fuel.StoveWarmRadius`), car roofs count
    as sheltered from whiteout, the frost overlay eases off aboard, and the ground hold is capped at 3 s.
  - **Owner test passes:** on live servers the experience owner keeps only passes Roblox says they own
    (`GameConfig.DropOwnerTestPasses`). This removes the Armored Caboose the owner never bought.
  - Tests: ExpressClient (carry in air and off the side, camera, spectator), ExpressMeshBodies (aisles, gift collider,
    no rungs). **Owner:** publish, then rejoin once so the test passes drop.

- [x] **Playtest 1, phase 4: stops that feel real (Dec 8).** (branch `claude/laughing-lamport-ca29be`, `bb0bfd8`..this
  commit; plan `docs/plans/PLAYTEST-1-FIXES.md` Phase 4 and its addendum)
  - **Shop** (`bb0bfd8`): General Store displays are the real items, weapons and car catalogues
    (`Gameplay/ShopDisplay`, anchored, not grabbable), name and price in the prompt only; goods on three tables, guns
    on two racks. The Sell Counter is inside the store. Outfitter shelves use the same displays, no price tags.
  - **Both sides of the line** (`a6802e8`): the Safe Stop is mirrored. Store side (+X): store, infirmary, Workshop
    Presents. Workshop side (-X): its own platform and palisade, Repair Yard, Coal Bunker, Hiring and Quest Boards.
    Level crossings at both ends, eight guards. Snow Towns stay one-sided.
  - **Presents** (`2de1aca`): the sack refills on every dock (90 s `Presents.RestockCooldown`); an empty sack reads
    "Restocks when you return".
  - **Boards** (`8bc5fbc`): grounded notice boards (`Gameplay/NoticeBoard`); hands wait behind a table. Recruits no
    longer float (double pivot height).
  - **Field notes** (`e94a679`, `66d2f67`): on a stump or crate at the real surface, no Neon or light.
  - **Ragdoll remains** (`e3532fe`): the body stays as an icy ragdoll whose torso is the FrozenRemains item; cap
    `HitFeel.RagdollCap = 6`, older ones compact into the block.
  - **Addendum** (`c2f8acd`, `13cb0b5`, `1a99cde`): the duplicate Outfitter counter across the track is gone; an
    Outfitter & Armory building holds it and the Sheriff board. Keepers talk (F, `Contracts/KeeperDialogue`). Pads are
    matte with a small light (Kid Delivery name and mechanic unchanged). Poles skip station compounds.
  - **Stop variety** (`b6a276d`, `5f93f3c`): a mid-leg Halt on legs 2-5 (Ice-Fishing Camp or Reindeer Livery,
    `World/HaltPlaces`), longest stretch between stops 6.1 km. Abandoned Toy Workshop with an Elite. Six more place
    kinds on the existing templates.
  - Tests: ExpressStations (mirror, presents, boards, keepers, armory), new ExpressRagdollRemains and ExpressHalts.
  - **Not done:** a separate Fuel Depot building (coal is at the bunker and in the store); the AI-mesh art pass
    (Phase 5). **Owner:** Studio look at a docked Safe Stop.
- [x] **Check gate green again (Dec 7).** (this commit) `tests/BetaContent.luau` now requires every direct class
  offer to carry its live pass ID instead of the old `0` placeholder (no IDs changed). `tests/ExpressMobileHud.luau`
  cancels with the live `ExtraCarInstant` product ID, which `ShopButton` matches; the UI was right. `studio-qa --suite
  depot` accepts `ArmoredCaboose` as the caboose, and `studio-qa`/`studio-sync` check the Studio lease as
  `AGENT_NAME` (`config.studio_holder()`), so the holder can run them. Checks: 85/85 Lune suites, Python 7/7,
  `studio-qa --suite depot` PASS in Studio as lease holder.
- [x] **Live depot fall fix (Dec 7).** (`001a9fc`) On the live game, run-start placed players under the depot
  platform; they fell into the void, died and a solo run ended. `CrewService.PlaceCharacter` now marks the root with
  `ExpressPlaceHold` when it sets a player down on still ground, and `GroundHoldClient` keeps the character frozen on the
  device until a ray hits solid ground (cap `Recovery.PlaceHoldCap`). `RecoveryService` catches anyone below
  `Recovery.VoidCatchY` and sets them back down instead of letting them die. Reserved run servers now greet the crew
  with "All aboard! This train is reserved for your crew." and print the server mode to the F9 console. Tests:
  ExpressRun void catch. **Owner:** publish and run a solo board on the live game (see `docs/PLAYTEST.md`).
- [x] **Roblox store listing.** (`8986548`) Title, short and long descriptions, five thumbnail captions, and launch update notes in `docs/launch/STORE-LISTING.md`.
- [x] **Depot trading post and fuel economy (Dec 6, launch).** (this commit)
  - Coal is bought at the Coal Bin (35 JB, `ExpressConfig.Depot.CoalPrice`) and is never free. Starting fuel is 50, so
    crews must buy before Sleighbell Halt at 4 km; one sack gets there.
  - The depot has a sell pad that works like the stations'.
  - Depot and station Outfitter counters use 4.8-stud spacing and a 3-stud prompt reach, so only one buy prompt is in
    reach at a time. Price tags show within 20 studs.
  - Station shelves moved off the telegraph-pole line.
  - The story panel opens on the first run only, and plain presents have no labels.
  - Tests: ExpressPhysicsDepot, which drives the train dry and with one sack, plus ExpressShopShelf, ExpressLaunchAudit
    and ExpressStarterGuide.
  - The parallel ChatGPT launch handoff is `docs/handoffs/HANDOFF-CHATGPT-LAUNCH.md`.
- [x] **Studio playthrough fixes (Dec 6).** (`2f65b59`) The General Store re-laid out so only one buy prompt is ever in reach, with a longer hold for buys of 150 JB or more. Presents loaded from beside or above a car are pulled inside it. The sleigh stove-to-seat aisle is widened to 3.6 studs. `docs/ROUTE.md` lists all seven Safe Stops. Added a Studio lease to `tools/agent_loop`. Asset `203785492` is not from the game; night 1 balance is left for real player data.
- [x] **Reserved server per crew.** (`5757de4`) Published lobbies teleport each crew to its own reserved server, using `TeleportOptions.ReservedServerId` with a GUID and a MemoryStore manifest. Run servers return the crew to a public lobby together after saving. Studio keeps the lanes. **Owner:** the private three-account check in `docs/PLAYTEST.md`. Optional rejoin prompt is still open.
- [x] **Aurora Line cosmetics.** (`287c25d`) Locomotive paint, personal Warmth Lantern skin, and 3D previews in Train Shop → Paint & Gear. Studio visual sign-off and Creator Hub IDs are pending.
- [x] Fix leaving and joining pad crews, add lodge invites and a collapsible side menu, and check the phone HUD. Gameplay regressions are covered in `tests/ExpressPlaytest.luau` (`c51303f`, `cf89dd2`). Device checks are in `docs/PLAYTEST.md`.

## Agent lanes

Coordinated via the **Relay Protocol** (`board/README.md`, `board/STATE.md`). Always run `git pull --rebase origin main && bash scripts/board.sh` before claiming files.

## S. Setup

- [x] **S1 Toolchain.** (`779a472`, `5a6d4b0`) Run `scripts/setup-agent-env.sh` (includes SHA-256 direct-release fallback for cloud VMs via `.agents/environment.json`). Done when `rojo`, `wally`, `selene`, `stylua`, `luau-lsp`, `lune`, and `wally-package-types` work and skills are vendored in `.agents/vendor/`.
- [x] **S2 Import the boilerplate.** (`1065d10`) Bring in frrazer/roblox-game-boilerplate (public domain) as the project skeleton. Merge its AGENTS.md rules into `AGENTS.md` → "Boilerplate rules"; merge `.gitignore`. Done when `wally install` and `rojo build -o build/game.rbxl` succeed and Selene/StyLua pass.

## B. Shared base (genre-agnostic; depends on S2)

- [x] **B1 Config.** (`1541822`) **Beta.** One offers module listing the launch offers with placeholder IDs (`0`), name, type and price note. Fixed-price only. `Tuning`, `Currency` (`Bucks`), `EVENT_END` (Jan 3, 2027 11:59 PM Central), and feature flags with safe defaults.
- [x] **B2 Currency + saving.** (`a422347`) **Beta.** Currency with formatting (1.2K, 3.4M), ProfileStore with session locking, versioned profile schema. Failed load blocks spending cleanly. Verified with real `ProfileStore 1.0.3` in `tests/DataProfile.luau`.
- [x] **B3 Monetization service.** (`f8b3337`) **Beta** (code only). Pass ownership checks (cached, re-checked on prompt finish), idempotent `ProcessReceipt` that saves before returning `PurchaseGranted`, consumable charges API, price lookup from `MarketplaceService`.
- [x] **B4 Loop module interface.** (`bc5ee4b`) **Beta.** Genre-agnostic loop runtime (`Loops/Active` → `Shop`).
- [ ] **B5 HUD + store shell.** **Beta.** Mobile-first HUD (`Currency.Name` = `"Bucks"`), non-overlapping top row, store preview showing only active walkable offers (`2x Bucks`, checkout off), `>= 44 px` touch targets, `ActiveModal` precedence (`7df8714`). Phone sign-off in **Studio** pending.
- [x] **B6 Prestige system.** (`75af63f`) Generic one-time prestige system (`tests/Prestige.luau`).
- [x] **B7 Event timer + flags.** (`fb4d746`) Reads `EVENT_END` and date windows; feature flags readable on server and client.
- [x] **B8 Analytics helper.** (`11c00e6`) Thin wrapper over onboarding funnel and custom events, logs build version.
- [x] **B9 Modular kit (counter prototype).** (`620338d`, `f2e45f1`) Counter shop kit kept for `GiftShop` regression tests; superseded for live play by **WS1 Holly Lane & Storefront**.
- [x] **B10 README.** (`66a4f27`) How to set up, build (`rojo build`), sync to Studio, add a loop, add an offer.

## WS. Walkable Shop (`docs/BIBLE.md` — Active Game)

- [x] **WS1 Holly Lane & Storefront greybox.** (`d7594b3`) **Beta.** 6-plot snowy dusk street (`assets/Street/HollyLane.model.json`), walkable storefront (`assets/Shop/Storefront.model.json`) with 4.2-stud behind-counter walkway, split `WRAPPING PAPER` / `RIBBONS` banks (>= 3.8-stud horizontal spacing), props (`Crate`, `PaperRoll`, `RibbonSpool`), and automated geometric contracts (`tests/Storefront.luau`). Studio feel check pending.
- [x] **WS2 Floor, crates, shelves & physical wrapping.** (`76fdda2`, `517d365`) **Beta.** Carry crates, stock shelves, grab multi-use paper rolls & ribbon spools as hotbar tools, wrap customers at the counter (paper then ribbon, teddy uses 3 wraps), wrong-roll shake & patience penalty, return-hands on leave so nothing is lost (`tests/Floor.luau`, `tests/ShopLoop.luau`).
- [x] **WS3 Customers, types, rating & seasonal events.** (`76fdda2`, `bcb5456`) **Beta.** Walking customers from sidewalk (`Kid`, `Grandparent`, `Couple`, 6% `Golden` paying 3×), shelf browsing, counter queue, patience bars & walk-outs, star rating sign, Black Friday (Nov 28) & Christmas Eve (Dec 24) rushes, walk bob/sway (`tests/Customers.luau`, `tests/ShopLoop.luau`).
- [x] **WS4 Backroom computer, deliveries, staff & credit line.** (`76fdda2`, `517d365`) **Beta.** Order gift crates & wrapping supplies (`PaperRoll`/`RibbonSpool`, unused `GiftBoxes` excluded), 20 s truck delivery to loading dock / backroom, hire visible Stocker & Wrapper staff, unlock new product lines (Oversized Teddy first), borrow on seasonal credit line (`tests/Orders.luau`, `tests/Staff.luau`, `tests/Lines.luau`, `tests/ShopLoop.luau`).
- [x] **WS5 Roguelite run, loans, Payment Day, Legacy & warehouses.** (`76fdda2`, `517d365`) **Beta.** Opening 500-Buck loan, season calendar, 3-week warning & atomic `SaveForPaymentDay` spend guard on `Hire`/`AddLine`, Payment Day settlement, off-season warehouse/machine buys (cash or expansion loan) + warehouse production billed on Payment Day, bankruptcy → Legacy → permanent unlocks (`tests/Run.luau`, `tests/ShopLoop.luau`, `prototypes/shop/Sim.luau`).
- [x] **WS6 Co-op partner.** (`aaf4748`, `517d365`) **Beta.** Start with a Partner, friends-only front-door `Help out` prompt (`IsFriendsWithAsync`, skipped in Studio), shared Bucks & run, independent hands, clean Solo/Partner bankruptcy reset and leave/quit handoff (`tests/ShopCoop.luau`).
- [x] **WS7 Mobile HUD, modals & monotonic onboarding funnel.** (`7df8714`, `517d365`) **Beta.** Responsive phone HUD (`Bucks`, non-overlapping `StoreTab` & `Calendar`), scrollable scale-clamped `Run`/`Computer` modals, `>= 44 px` touch targets, wrapped `ShopHint`/`Toast` layered above modals, strictly monotonic 10-step `Config/Shop.Funnel` (`FunnelLogged` prefix frontier, zero backfill) + standalone `PlayerRejoined` + `FirstSaleSeconds`/`FirstUpgradeSeconds` (`tests/HudLayout.luau`, `tests/ShopLoop.luau`).
- [x] **WS8 Opening start screen & skippable solo loan-letter cutscene.** (`d79c765`) **Beta.** Start Solo / Start with a Partner menu + skippable solo great-aunt loan letter (`Config/Shop.Run.OpeningLoan` + `Currency.Name`) + smooth Holly Lane camera sweep to front door (`SeenIntro` request, `tests/OpeningFlow.luau`). Studio camera feel check pending.
- [x] **WS9 Second wrap station & walkable capacity.** (cloud-complete; Studio check pending) In-season **Second Wrap Station** computer upgrade (300 Bucks, Payment Day warning guarded): 12-stud counter with `WrapSpot2`/`CustomerSpot2` 4.4 studs from Station 1, green cutting mat on purchase, simultaneous solo/co-op wrapping without mid-wrap shifts, +1 queue/shop capacity, faster Wrapper at Station 2 (12 s vs 20 s), bankruptcy reset (`tests/{Customers,ShopLoop,ShopCoop,Storefront}.luau`). Cashier / register-only supply shoppers deferred as optional polish after Studio test.
- [x] **WS10 Walkable sound cues & holiday hooks.** (`2cb678e`) Server-confirmed wrap, sale, upgrade and delivery cues, seasonal storefront and town-square dressing, and the `EVENT_END` HUD countdown. Studio preview steps are in `PLAYTEST.md`. Audio IDs and phone verification are pending.
- [x] **WS11 Walkable cosmetics & warehouse lot visuals.** (`23ada73`) Three independent warehouse pads per plot, with buildings for cash or financed purchases. The computer sells fireplace, toy train, window lights and gold roll trim for Bucks. Studio visual and touch check pending.
- [ ] **WS12 Studio phone playtest & 16+ Beta readiness.** **Beta.** **Owner** completes `docs/PLAYTEST.md` §2 in Studio phone emulator + isolated test experience save/co-op test, approves walkable pass lineup, completes 16+ Creator Hub setup (`docs/PLAN.md`), uploads thumbnail/icon, and publishes 16+ beta.

## W. Retired Fixed-Counter Gift Shop (`docs/DESIGN.md` — archived reference & regression tests)

- [ ] **W1 Counter station.** **Retired.** Cloud implementation: `2819fa0` (fixed camera, ticket panel). Superseded by WS1–WS7.
- [ ] **W2 Recipes + swatches.** **Retired (recipes/materials reused by walkable Shop).** Cloud implementation: `2819fa0`.
- [ ] **W3 Wrap interaction.** **Retired.** Cloud implementation: `2819fa0`.
- [ ] **W4 First minute.** **Retired.** Cloud implementation: `2819fa0`.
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

- [x] **M1 Provisional beta icon + thumbnail.** (`5a42536`) Two 512 × 512 icons and a 1920 × 1080 thumbnail rendered from the current teddy model. Files are in `assets/marketing/`. Use `tools/marketing/render_store_art.py` to regenerate after the owner's design pass.
- [ ] **M2 Clip kit.** `docs/CLIPS.md` with the 10-second teddy clip shot list, the secondary clips, camera setup and the exact title for captions.
- [ ] **M3 Share Links.** **Owner** makes one per recruiting channel; log them (names only) in `PLAN.md`.

## H. Holiday update (Dec 19; build on a branch from about Dec 7)

- [ ] **H1 Seasonal layer.** Snow banks, window lights, garland, sleigh, delivery music sting, as a separate layer the flag turns on until `EVENT_END`. Done (Claude): placeholder `assets/Decor/HolidayLayer` (garland, bulbs, wreath, window lights, sill snow, and snow banks and pines outside the window) as a new `Decor` asset kind; the server adds it while the window is open and removes it after, and `FeatureFlags.HolidayDecor` previews it early without holiday orders (`tests/GiftShopDecor.luau`, `tests/Assets.luau`). Left: a sleigh, the music sting (wired: paste a sound ID into `HolidaySting` in `src/shared/Config/Sounds.luau`), final art, a Studio check.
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
