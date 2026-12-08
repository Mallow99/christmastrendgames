# PLAN

Last updated: Nov 30, 2026. All times are US Central (America/Chicago).

## Goal

Maximum profit for minimum owner time, work and polish. A fast, AI-built, pass-supported Roblox game that rides a live trend, launched before Christmas with a holiday window into early January. No outside IP needed. The owner directs; agents build.

## Locked decisions

| # | Decision | Why |
|---|---|---|
| 1 | **Game: Gift Wrap Rush** (working title), a **walkable Christmas shop roguelite** on Holly Lane (currency: **Bucks**) | The shop-sim wave ("Empire" walkable shops) was the freshest wave still producing new hits in late Nov 2026. Owner pivoted from the fixed counter to a physical walkable shop on Nov 29 (`docs/BIBLE.md`). |
| 2 | **Signature moment: physical wrapping + the oversized teddy** (3 wraps' worth of paper, first new product line at the computer) | Hands-on physical wrapping with paper rolls and ribbon spools; clip-able big reveal within the first 90 seconds. |
| 3 | **Active spec is `docs/BIBLE.md`** (walkable shop, loans, Payment Day, Legacy unlocks, co-op, warehouses). `docs/DESIGN.md` is the retired fixed-counter prototype kept for reference and regression tests. | See the Nov 29–30 decisions log entries. |
| 4 | **Shared base first**, genre-agnostic, loop plugs in (`Loops/Active` → `Shop`) | Currency, saves, offers and UI can be reused for the next game. |
| 5 | **Fixed-price only.** No paid random items, no Bucks/Coin packs | Paid random items need odds disclosure and regional handling. |
| 6 | **Two-phase release on one game:** public 16+ beta as early as possible, then the holiday update Dec 19 | New games start 16+ only; younger players need an evaluation that takes unknown time. Starting early is the only lever. |
| 7 | December scope is Holly Lane + walkable Gift Shop + off-season warehouses; extra properties and post-holiday systems wait for January | Fits the owner's time and finals week. |
| 8 | Skip the 50,000 Robux expedited review and spend **zero on ads for the first cohort** | Refundable but large; still needs review. Reconsider only with a committed audience. |

## Timeline

| Date | What | Who |
|---|---|---|
| Nov 29 to 30 | Base + walkable Shop loop (`BIBLE.md`), Holly Lane greybox, co-op, computer, loans, mobile HUD, monotonic funnel, cloud checks green | Agents |
| ~Nov 30 to Dec 2 | Owner's PC (the only machine with Studio) back from repair (Mac Studio also viable for local `.rbxl` check) | Owner |
| Before 16+ beta | **16+ beta prep:** account in good standing (>= 2 days old), Roblox developer age check, and the first content-rating question in **Publish settings → Manage Audience**. *(Do NOT pay the All Ages publishing fee or rely on 2FA/subscription rules until checking Manage Audience for All Ages qualification below.)* | Owner |
| **Dec 2 to 6** | **First playable** as soon as Studio is open: walk Holly Lane, wrap first customer, stock shelves, order at computer, test co-op (`docs/PLAYTEST.md` §2) on phone emulation and closed test place. | Agents + owner in Studio |
| **Dec 5 to 7 (target)**, Dec 10 to 12 at the latest | **Public 16+ beta**: walkable Shop loop, readable phone UI, saves in isolated test place verified, monotonic `Config/Shop.Funnel` + `FirstSaleSeconds`/`FirstUpgradeSeconds`, custom thumbnail. Pass the mini mobile test first. | Owner publishes |
| Dec 7 to 13 | Recruit qualifying players (age gate below); fix funnel drop-offs; complete remaining depth (opening cutscene, second wrap station, sounds, holiday layer, approved passes) | Agents + owner |
| **Dec 14** | **Checkpoint:** read the qualification counter and the `Config/Shop.Funnel` mobile funnel, queue bounded fixes for agents, put unfinished features behind flags | Owner |
| Dec 15 to 17 | Finals. **Nothing ships.** Agents may keep building on branches. | Agents |
| **Dec 18** | **Five-phone uncoached test** of the release candidate (bar below). Wave check. | Owner |
| **Dec 19** | **Holiday update** pushed to the same game and saves: seasonal layer, holiday specials, validated features and offers | Owner publishes |
| Dec 20 to 23 | Clip, measure, fix the first repeated problem | Agents + owner |
| **Jan 3, 2027, 11:59 PM** | `EVENT_END`: holiday layer and limited items end (one config value; the owner may change it to Jan 1) | Config |
| Jan 4+ | Keep, kill or extend (see "After launch") | Owner decides |

Owner time budget: about 3 to 6 hours a week (weeks of Nov 30, Dec 7, Dec 14, Dec 21). Agents fill the gaps.

### Release bars

- **Before the beta (mini test):** 2 to 3 people on phones in a **separate isolated test experience** (not a second place inside production), real share link, uncoached: join → start run → first sale → first new product (Oversized Teddy) → leave → rejoin with stock and Bucks intact; plus co-op partner test (`Start with a Partner → Help out → wrap one order → verify host Bucks → rejoin`). Zero lost progress.
- **Dec 18 (full test):** 5 first-time players on phones (ideally one lower-spec Android), real share link, watched silently. Bar: **4 of 5 paid within 60 seconds (`FirstSaleSeconds`) and bought the first upgrade within 90 seconds (`FirstUpgradeSeconds`), zero release-blocking crashes, zero lost saves.** Count actual sales and upgrades separately and include players who do neither. If it fails, fix the first reproducible failure before adding any offer or feature.
- **Offers:** an offer goes live only after its real-device purchase and receipt test passes (checkout stays off and preview shows only `2x Bucks` until the owner approves the walkable pass lineup).
- **Wave check (Dec 18):** if Barber Empire and Build a Bakery both sit under half their Nov 27 player counts, the owner decides whether to change course.

## The Roblox age gate (16+ Beta vs. Kids & Select / All Ages)

Verified on create.roblox.com (Nov 28–30, 2026; tier split clarified by Dot on Nov 30):

- **Qualifying Public 16+ Beta:** requires a Roblox account in good standing (>= 2 days old), a developer **age check**, and completing the **first content-rating question** in Creator Hub → **Publish settings → Manage Audience**. It does **not** require the All Ages publishing fee/Premium subscription or 2FA up front — check **Manage Audience** for the experience before budgeting or spending Robux.
- **Reaching All Ages / Kids and Select (ages 5–15):** requires **100 unique plays from highly engaged, age-checked players within 60 days**, plus a safety evaluation, **2-Step Verification**, and either the conditionally refundable publishing fee or 2 consecutive months of Roblox Premium.
- **Expedited review:** optional, 50,000 Robux, refundable afterward; still reviewed (we skip this).
- Roblox gives no typical time for evaluation, so launching the 16+ beta early is the only lever before Christmas.
- **Analytics dashboard note:** monitor **`Config/Shop.Funnel`** (10 strictly sequential steps, monotonic emission so Roblox never backfills skipped steps) plus standalone **`PlayerRejoined`** and timed **`FirstSaleSeconds` / `FirstUpgradeSeconds`** events — not the retired fixed-counter `Config/Funnel`.

### Plan to get 100 qualifying players

1. Open the beta as early as possible; every day counts toward the 60-day window.
2. Give each recruiting channel its own **Roblox Share Link**.
3. Recruit age-checked 16+ players who already play tycoons/shop sims; post a real gameplay clip in 2 to 3 communities that allow playtest posts, with a way to report friction.
4. Post 4 to 6 short clips (teddy clip first, see `DESIGN.md`) to TikTok and YouTube Shorts with the exact title.
5. Offer 5 to 10 small Roblox tycoon creators the playable challenge and a ready clip; plan for zero pickups.
6. Check the counter daily from the beta's opening. Rough math: at a 10% qualification rate, 100 qualifying players needs about 1,000 genuine joins; at 25%, about 400.
7. **No ad spend for the first cohort.** Later backup: Roblox Ads Manager's "Qualify for Kids and Select" campaign, only if the owner approves and funds it; agents never start or pay for ads.

## Working across usage limits (from ChatGPT's design)

1. Before a session, check both usage screens and note the next short and weekly windows, any free or banked resets, and expiry dates.
2. Queue the next **two things a player can try** before a big implementation window (window 1: one payable order and one owned upgrade; window 2: the teddy reveal and a replayable Rush). Small windows take customer variants, animations, copy, test cases or targeted fixes.
3. One assistant implements a bounded change; the next window or assistant runs the build and produces evidence. Later tasks need only the relevant contract, the exact files and the expected result.
4. Spend a banked reset on a ready milestone, an expiring benefit, or a blocker before a real test date. Keep enough allowance to review and repair before a public release.
5. Before switching models, keep together: the source, project sync state, latest screenshot or clip, allowed files for the next task, and the release/test version. Every session ends with the handoff note in `AGENTS.md`.

## After launch

- **Keep or kill, 7 days after Dec 19:** keep updating if it averages about 100+ concurrent players or is still climbing; park it under about 50 and flat. (Analyst's suggestion, not a benchmark.)
- **January:** pick from `TASKS.md` → Later by what players do: if they reach the Express Counter and New Season and want more, build the Toy Workshop; if they replay Rush, add Rush sets; if they enjoy one wrap and leave, fix the next unlock first. Or reskin the base onto a new Roblox-native wave (trend check runs until about Jan 3).
- **Week-one diagnosis order:** few impressions → reach; impressions but few joins → title/thumbnail; joins but few first payouts → loading, mobile controls, unclear tickets, bugs; upgrades but few returns → progression.

## Owner-only steps (agents list these, never do them)

- Roblox developer age check, 2SV, Premium or publishing fee
- Publishing, audience/maturity settings, the content questionnaire, and confirming the Universe ID / lineup before agents create Game Passes or Developer Products via Open Cloud and paste IDs into config
- Thumbnail and icon upload, Share Links
- Ads, expedited review, any Robux or money
- Running Studio, Studio MCP and playtests on the owner's PC
- Recruiting testers and posting clips

## Decisions log

- **2026-12-08 (Central)** — **AI-generated art lives in the repo:** Studio's generators upload meshes, textures and
  avatars under the owner's account. Item meshes are referenced by ID (`AssetIds.ItemMeshes`, a SpecialMesh on the
  item's physics part). Avatars and MaterialVariants are exported from a saved place into `.rbxm` files
  (`tools/rbx/export_generated`), so `rojo build` keeps them. Everything falls back to the Part-built look.
- **2026-12-08 (Central)** — **No snow material override:** the generated snow read as blue water on the ground in
  Studio, so Snow keeps Roblox's built-in material.
- **2026-12-08 (Central)** — **Lost Kids keep the Part-built body:** their wave, seat and mimic animations drive the R6
  Part rig, and the playtest liked them as they are.

- **2026-12-08 (Central)** — **Start with the sleigh plus one caboose; the caboose is always last:** the owner asked
  for fewer starting cars ("just the sleigh ... or just one train car ... make sure it's consistent"). Passenger seats,
  cargo and haul-back all hang off the caboose, so the start stays sleigh + caboose, and every other car couples
  ahead of it. The owner's extra starting cars came from `/pass` test grants (dropped on live servers since Phase 1).
- **2026-12-08 (Central)** — **Drive with S as the brake, not Space:** Space unseats the driver in Roblox, so S closes
  the throttle, brakes when shut, and reverses when held at a stop.
- **2026-12-08 (Central)** — **All turrets manned:** an auto-aiming turret from the first second trivialised leg 1
  (playtest). The paid Armored Caboose keeps its turret, now at the rear and fired by a seated gunner.
- **2026-12-08 (Central)** — **Keep "Lost Kid":** the second playtest report says players loved the kid pickups, so the
  planned "Kids" → "Passengers" rename is dropped.

- **2026-12-08 (Central)** — **Playtest 1 fixes, phased (owner approved):** fix run-breaking bugs first, then train and
  driving, readability, stops and shop, and an art pass (`docs/plans/PLAYTEST-1-FIXES.md`). Owner choices: real
  materials plus AI meshes for the most-seen items and NPCs; free camera, third person by default; keep the name;
  start with one bigger sleigh, and the caboose (with its turret) is always the last car.
- **2026-12-08 (Central)** — **Owner test passes dropped on live servers:** the owner's save carried the Armored Caboose
  from the `/pass` test command (Studio already uses ProfileStore's Mock store, so the grant came from a live server
  while creator commands were on). On a live server the experience owner now keeps only the passes Roblox says they own.
  Other players are untouched, because gifted passes are not recorded per pass.
- **2026-12-08 (Central)** — **Camera is the player's choice:** the per-frame `LockFirstPerson` and the Alt toggle are
  gone. Runs start at zoom 10 (max 20); scrolling in gives first person. Aiming already follows the mouse.
- **2026-12-08 (Central)** — **Playtest 1 phase 4 (stops):**
  - **Safe Stops span both sides of the line.** The workshop side is the same builders in a half-turned frame. Level
    crossings past the platform ends join the sides when the sleigh isn't between them. The station part budget goes
    800 → 1150: a second platform and palisade plus real shop goods, still fine for one or two streamed stations.
  - **Presents refill on every dock after 90 s.** Stopping and starting again at one platform must not farm presents.
  - **Ragdoll remains are capped at 6 per run.** The oldest loose one becomes the block item, so no fuel is lost and
    physics stays bounded.
  - **The station Outfitter moved into an Outfitter & Armory building.** Removing the counter across the track would
    have lost the storm gear and the Sheriff board. The guns stay on the General Store racks. No separate Fuel Depot:
    coal is sold at the bunker and in the store.
  - **Mid-leg Halts sit across the line from the Snow Towns.** The towns already occupy the leg midpoints on +X.
    Halts give one service each (fish for coal, or a one-off locomotive patch) and have no ambush.
  - **`check.cmd` from a worktree overwrites the canonical place.** This branch backed it up and restored it after the
    gate, so the owner's place stays on main.

- **2026-12-07 (Central)** — **Tests treat direct class passes as live, not placeholders:** since `0564f0d` wired the
  Universe 10780667718 IDs, a `0` ID on a sold class would hide it from players (`ShopButton.IsAvailable` needs a
  real ID outside Studio), so `BetaContent` now fails on a placeholder instead of requiring one.
- **2026-12-07 (Central)** — **Ground hold on the device, not the server:** the place has `StreamingEnabled = false`,
  so the live depot fall was not a streaming race but the phone getting its moved character before the newly built
  depot. The server only tags the root (`ExpressPlaceHold`); the owning client anchors it locally until a downward ray
  hits ground, because server-side anchoring would strip network ownership and desync the character. Holds apply only
  on still ground (depot, docked station, stopped train), since a held player on a rolling train would be left behind.
  A void catch (`Recovery.VoidCatchY = -60`) backs it up so a fall never ends a run.

- **2026-12-06 evening (Central)** — **Studio playthrough fixes:**
  - **General Store.** It stocks 29 items, which sat 1.9 studs apart with an 8-stud prompt reach, so pressing E at Coal could buy the Passenger Car. Shelves are now 4-stud two-sided tables, one stand per face slot about 5.3 studs apart, with a 3-stud reach. A floor sweep test proves no spot has two buy prompts in reach. Buys of 150 JB or more need a 0.8 s hold.
  - **Presents.** A present welded from beside a car or above its roof is pulled inside the hull and settled on the deck. Barbed wire and crates keep their placement, since players put those outside on purpose.
  - **Sleigh cab.** The driver seat moved toward the right side, widening the only aisle between the cab front and the rest of the sleigh from 2.7 to 3.6 studs.
  - **Not changed.**
    - Night 1 difficulty: one scripted solo defeat is not enough evidence, and enemy caps already scale with crew size (10 alive solo, 22 for four).
    - Shovel aim: it already follows the aim direction.
    - Asset `203785492`: not in the code, its history, the built place, the sleigh meshes, the tester's avatar or the plugin UI, and seen only during Studio sessions agents were driving.
  - **Studio lease.** Agents share one Studio, so `tools/agent_loop` now has a Studio lease (`build/studio-lease.json`). `studio-qa` and live sync skip Studio while another holder has it.
- **2026-12-06 (Central)** — **Reserved run servers (Dead Rails style):** one place runs in two modes. A reserved server, meaning a private server id with no owner, is a run server. Everything else is a lobby, and Studio is always a lobby with lanes. Crews leave by `TeleportAsync` with `ReservedServerId = GenerateGUID(false)`. The deprecated access-code flow is not used. The crew list and run options go to a MemoryStore hash map (`RunManifests`, 15-minute expiry) keyed by that id, and the run server trusts nothing else. The return trip is one group teleport with no routing fields. Per the creator docs, a group sent to a public server is matched on its first player, so the crew lands together. A VIP lobby therefore isn't needed. A GUID lobby would itself be a reserved server and read as a run server. The run report rides in teleport data for display only, and rewards are saved before the teleport. A player whose return teleport fails twice is kicked with a note that the run is saved, so nobody is left on a finished train. If MemoryStore is unreachable in the lobby, the crew runs on a lane in that server instead. `GameConfig.ReservedRunServers = false` is the kill switch.
- **2026-12-04 (Central)** — **Krampus's Krew built (`docs/plans/KRAMPUS-HELPERS.md`):** the owner took the suggested pairing, Krampus's Krew as the faction and Naughty Elf as the basic enemy, and confirmed Frost Walker becomes Frostbitten Elf. Midnight Bandit and Wanted Outlaw are now Krew Raider and Wanted Krew Boss. Display names, models, lore and toasts only: internal ids (`ElfZombie`, `FrostWalker`, `NightBandit`, `BountyOutlaw`) stay because saves and stats use them, and the elf outfit variants were renamed (they are not saved). The Naughty List is woven into five existing lore notes instead of a 13th note, so the Lore Collector milestone stays at 12. TownService's "mind the gang" toast is left to its own session.
- **2026-12-04 (Central)** — **Lobby overhaul steps 1-3, 5, 6:** followed `docs/plans/LOBBY-OVERHAUL.md` except where its positions collided on inspection (hearth lamp, perk stand, donation posts, notice-board lamps; recorded in its Progress table). Lodge sign turned to face the plaza and raised above the welcome arch. The DreamTown clip test uses 0.3 studs, tighter than the scanner's 0.35, which caught shop signs cutting into the windows. Step 5 went before step 4, leaving step 4 about 39 parts under the 1800 budget.
- 2026-12-02 — Roblox friend invites open in the lodge. Players choose a crew after joining so the invite still makes sense if the original train has departed.
- **2026-12-01 (Central)** — Aurora Line pairs a teal locomotive livery with a matching Warmth Lantern skin. Equip both through the saved livery selection and test a single fixed-price 249 Robux cosmetic pass in Studio before configuring live IDs.

- 2026-11-29: Shop sim locked over card packs after Astra and ChatGPT reviews agreed (see `REVIEWS.md`).
- 2026-11-29: Release split into early 16+ beta + Dec 19 holiday update because of the Kids and Select gate.
- 2026-11-29: Luck boosts and mystery-present rolls cut from phase 1 (paid random item rules). The base config lists fixed-price items only.
- 2026-11-29: Launch offers are Auto-wrap, 2x Cash, Master Wrapper and the Rush Shift product (Claude's merge of ChatGPT's list; ChatGPT's list was mostly cosmetic).
- 2026-11-29: First rebirth target moved from ~45 minutes (first prompt draft) to 12 to 18 minutes (ChatGPT's loop). Tune from playtests.
- **2026-11-28 (Central): Final spec locked as Gift Wrap Rush** (owner asked Claude to decide). Adopted from ChatGPT's design (`CHATGPT-DESIGN.md`): first-session ledger (20, 20, Rack 40, teddy 25), Wrapping Bench 120, Express Counter 250, six recipes + Sleigh Parcel, symbol-and-word swatches, avatar stays at the counter, no-penalty wrong wraps, the 60-second personal Rush with a fixed six-ticket set and 30-Coin first clear, showcase and mastery, earned cosmetics, art palette, interface map, state ownership, acceptance checks, funnel, marketing assets, handoff note, usage-limit workflow. Kept from this repo: the Apprentice (~600) as the idle loop and a one-time New Season (Apprentice + 2,000 base Coins, ~15 min) keeping passes, cosmetics, mastery and charges, with +10% manual payout, Founder Plaque and Starlight. Store: 2x Cash 99, Auto-wrap 79, Master Wrapper 99, Gold Scissors 49, Extra Tips 20 for 29 (renamed from Rush Shift to avoid clashing with Rush mode). Progression boosts never apply to Rush. Additive stacking. Cut to January: street, Stamps, list, Market Stall, commissions, Neighborhood Rush, Toy Workshop, Department Store, other cosmetic passes, bigger Tips packs. Old upgrade ladder (Pattern Board, Quick Fold, Second Counter) and old rebirth gate (3,000 manual Coins) replaced. Sleigh Parcel runs to `EVENT_END` (Jan 3) rather than ChatGPT's Dec 31, to match one end date. Zero ad spend for the first cohort.

- **2026-11-28 (Central)** — Pinned the six project tools to the verified cloud releases. Setup reuses them when their versions match, installs project-local skill links, and keeps the main pack’s monetization skill as the default where the two libraries overlap.
- **2026-11-28 (Central)** — Imported the lifecycle, registries, and Rojo service mappings from the public-domain boilerplate at `d389bbd`. ProfileStore 1.0.3 is server-only. The sample purchases and sample gameplay were omitted so each production system has a single owner. Pinned Selene’s Roblox standard library and wally-package-types 1.7.0 so the cloud checks the real APIs and ProfileStore types.
- **2026-11-28 (Central)** — The holiday window starts at midnight Central on Dec 19 and closes at the configured Jan 3 11:59 PM Central instant. Live prompts and unfinished feature flags start off. An Apprentice considers a player idle after one normal 12-second Apprentice interval.
- **2026-11-28 (Central)** — The base selects its server loop through `Loops/Active`. It publishes private loop snapshots after ProfileStore loads, keeps Studio data in `PlayerData_Studio`, and confirms product grants against ProfileStore’s saved receipt marker. A two-server Lune check covers the combined loop payout and receipt retry after rejoin.
- **2026-11-28 (Central)** — Onboarding and custom analytics attach the published place version. Studio and unpublished builds skip telemetry. A server-published between-order flag controls when the player can enter the store.
- **2026-11-29 (Central)** — Claude is acting lead while ChatGPT is out of usage (owner's call): it integrates branches into `main`, keeps `TASKS.md` and the current phase up to date, and builds the Gift Shop skeleton.
- **2026-11-29 (Central)** — The visual style is deferred until the playable skeleton exists (owner's call). All art must stay replaceable without code changes: art lives in `assets/`, code reaches it through `AssetRegistry` by kind and key, and relies only on the contracts in `docs/ASSETS.md`. Placeholders carry `Placeholder = true`. A stop-motion "holiday special" look was mocked up as an option and not adopted.
- **2026-11-29 (Central)** — B9 shop: the template lives at `ReplicatedStorage.Assets.Shop.GiftShop` and the server clones one per player onto a plot. The oversized teddy rests on the counter inside `GiftZone` (one anchor for every recipe). The fixed camera faces the player from the open front at a 54° field of view so the gift and customer clear the bottom control band on a 19.5:9 phone.
- **2026-11-29 (Central)** — Gift Shop skeleton choices. After the two tutorial orders the counter waits for the Stock Rack, so the teddy is always order 3 (first session only; a New Season never re-gates). The active order is derived from saved progress rather than stored, and its ID is completed orders + 1, which makes Wrap idempotent. After first appearances, orders follow a fixed rotation per fixture tier (`Recipes.Rotations`) that restarts when the tier changes; the rotations are chosen so the `DESIGN.md` ledgers hold (120 after skip-Rush, 260 before Express). The Stock Rack "tile" is a button above Wrap until the art pass. Characters don't auto-load: the server spawns each one inside its own shop, on plots 24 studs apart.
- **2026-11-29 (Central)** — Rush: the 60-second timer starts when the player taps Rush (the first ticket is ready at once). Every award (base pay, the one-time first clear, the Silver Bow, the personal best) is saved in the same transaction as the handoff that earns it, so a disconnect can't lose or repeat one. Rush deliveries count toward neither mastery nor the New Season base-Coin bar. Normal orders and fixture purchases pause during a run. `FeatureFlags.Rush` stays off until a Studio check.
- **2026-11-29 (Central)** — **Walkable Shop pivot (`docs/BIBLE.md`):** owner replaced the fixed-counter game with a physical walkable Christmas shop roguelite on Holly Lane (dusk lighting, currency renamed to **Bucks** via `Config/Currency`, physical shelves/crates/wrapping wall tools, walking customers with types & golden shoppers, backroom computer & delivery truck, loans + Payment Day + bankruptcy/Legacy + off-season warehouses, co-op partner). `Loops/Active` switched to `Shop`; `Loops/GiftShop` remains in the repo for reference and regression tests.
- **2026-11-30 (Central)** — **Cloud toolchain & Relay Protocol:** PR #1 (`5a6d4b0`) added `.agents/environment.json` and SHA-256 direct GitHub release downloads in `scripts/setup-agent-env.sh` so Linux agent VMs bypass Rokit's `api.github.com` 403 and run full `luau-lsp` + `wally` checks. `board/` upgraded with `STATE.md`, `scripts/board.sh`, Rotating Relay Lead, and 2-hour file leases.
- **2026-11-30 (Central)** — **Pre-Studio Batches 1–4:** responsive phone HUD (`Bucks` label, `StoreTab` beside `CoinLedger`, responsive `Calendar`, `>= 44 px` touch targets, scrollable modals, `ActiveModal` precedence in `HudLayout.luau`); strictly monotonic `Config/Shop.Funnel` (`FunnelLogged` prefix frontier + standalone `PlayerRejoined` custom event per Dot's backfill finding); unused `GiftBoxes` excluded from walkable computer orders; atomic Payment Day 3-week warning spend guard on `Hire`/`AddLine`; co-op/bankruptcy cleanup; 4.2-stud behind-counter walkway with split Paper/Ribbon walls; store preview limited to implemented `2x Bucks` while checkout stays off.
- **2026-11-30 (Central)** — **WS8 Opening & WS9 Second Wrap Station:** replaced `RunController`'s basic start overlay (`BasicStartButton = false`) with `OpeningController` + pure `Shop/OpeningFlow` (Start Solo / Partner menu, skippable solo great-aunt loan letter using `OpeningLoan` & `Currency.Name`, smooth Holly Lane camera sweep to shop door with guaranteed `CameraType.Custom` restore). Added in-season **Second Wrap Station** computer upgrade (300 Bucks, Payment Day warning guarded): widened counter to 12 studs with `WrapSpot2`/`CustomerSpot2` 4.4 studs apart, green cutting mat on purchase, simultaneous solo/co-op wrapping without shifting Station 2 mid-wrap, +1 shop/queue capacity, and faster hired Wrapper cadence (12 s vs 20 s) at Station 2.
- **2026-11-30 (Central)** — **WS10:** Use one real-time window for the town square, storefronts and countdown, with a 10-minute server-wide Studio preview. Play paper and wrong-roll feedback for the person wrapping. Both shop members hear sales, upgrades and supplier arrivals. Supplier arrivals during the holiday window add a short sting.
- **2026-11-30 (Central)** — **WS11:** Give each of the six street plots its own three warehouse pads for simultaneous businesses. Bankrupt lots go back on sale. Decor is bought with Bucks in season and saved for the business. Each attraction increases its customer type's arrival weight by 50%, and the fireplace grants grandparents 15 extra seconds of patience. Roll trim is cosmetic.
- **2026-12-02 (Central)** — **Friend's R&D pack distilled, not copied:** the owner shared a friend's private Roblox research and tooling pack (Drive). The repo is public, so the owner chose to keep only our own distillation: `docs/MODELING.md` (meshes, lighting, animation), `docs/QUALITY-BAR.md` (standards, bug checklist, combat feel, launch bar, Express gap audit), and the generic tools in `tools/anim/`, `tools/rbx/` and `tools/upload/` (friend's group id and project names removed). Their raw documents, third-party VFX packs and place files stay on the owner's Drive.
- **2026-12-02 (Central)** — **NPC models and animation pass (owner asked for modeling and animation):** `NpcBuilder` switched to stock R6 joint frames (MODELING.md §1 option A) so standard R6 clips work. All 13 enemies got part-built costumes (`EnemyModels.luau`); the owner's Nov 30 "keep placeholders" direction is lifted for these by the Dec 2 request, and they stay mesh-swappable. Animation ships as generated data played by a client animator instead of uploaded AnimationIds: it needs no owner upload step and works in Studio and live. Melee damage timing is unchanged (clips start at contact); telegraphed boss attacks stretch their wind-up to land on the server's hit time. Night Brightness 0.6 → 1.05 with per-biome tints (readability over "dark").
- **2026-12-02 (Central)** — **Giant bosses, lobby and player animation (owner request for tomorrow's playtest):** boss Scale King 2.5 → 3.3, Krampus 2.4 → 4, Snowman 2.6 → 4.6, with Reach 9/10/11 → 11/15/17, SlamRadius 16 → 19 and ChainRadius 12 → 15 so the bigger bodies still connect. Krampus' weak point moved from mid-back to the glowing tie of his new sack (owner asked for the sack; it sat where the old weak point was). Lobby NPCs became animated rigs. Players keep Roblox's default Animate (works on R6 and R15) plus built-in slash and emotes, instead of custom R6 clips that would break on R15 avatars.
- **2026-12-02 (Central)** — **Variety and modeling pass (owner request):** four Elf Zombie outfits rolled per spawn; a new Frost Wolf pack enemy (48 HP, speed 26, 9 damage, bounty 9, packs of 3 to 4) on five night rosters, built on the shared R6 rig so it needs no second animation system; a new Snow Globe gear (Midgame tool, 160, 2 uses: a 14-stud burst that freezes regular enemies for 3.5 s and makes them take 1.5x damage; bosses are only slowed). Every weapon, tool, deployable and the main loot got real part-built models; every train car got a decoration pass that never collides or blocks rays; the lobby arrival train was rebuilt and the lobby NPCs moved onto their mats (they were missing the lobby origin). Added `/give <gear>` for testing.
- **2026-12-02 (Central)** — **Playtest dev commands:** save-editing chat commands (currencies, classes, liveries, test pass ownership, calendar, quests, milestones, lore, resets) that work in the lodge and target other players with `@name`/`@all`, plus a server-wide dev clock (`/time`) so dated content can be tested on any day. The experience owner gets commands in a published copy while `ExpressConfig.Debug.CreatorCommands` is true, so the friends' test place needs no user-ID setup; that flag must be false at launch. All edits go through `DataService.Edit` and the save validator. The owner declined an in-game notes tool (screenshots instead).
- **2026-12-05 (Central)** — **Snow Towns made bigger and roomier (owner: "a lot bigger, and more spaced out... it doesn't make good gameplay"):** the street between the two rows went from 26 to 48 studs (38 open, was 16), it runs 150 studs instead of 120, and buildings are about 20% larger with 16 to 18 stud alleys between them. The arch spans the wider street and the plaza tree scaled up to match. The Toy Bank stays where it is because it wraps BankVaultService's vault at lane x 38. Clipping in the towns fell from 257 pairs to 0; `tests/ExpressTowns` now fails on any new clip.
- **2026-12-05 (Central)** — **Snow Towns walled (owner: Dead Rails towns are wider and walled; enemies still come and the guards shoot them, so a town is safer, not safe):** a 13-stud log palisade (208 x 152 studs) rings every town, with one 50-stud gate under the welcome arch facing the line. The town moved 16 studs off the line to make room, and the vault moved with it (`BankVaultService.SiteX`, now 54, read by TownService). Footprint x 8..228, z -120..40 around the site. `tests/ExpressTowns` checks every building is inside the wall and the gate stays clear. Previews: `docs/preview/town_gate.png`, `town_aerial.png`.
- **2026-12-04 evening (Central)** — **Snow Towns set back from the line (stops overhaul):** the whole town (street, wall, buildings) moved 48 studs further off the line (`TownService.Setback`) so the crew stops at a trackside halt (boardwalk, sign, lantern) and walks a 49-stud road to the gate, instead of stepping off 9 studs from it. The vault moved with it (`BankVaultService.SiteX` 54 → 102) and the footprint is now x 8..276. The street ambush springs just inside the gate, out of reach of the halt. Towns have no NPCs and sell nothing (owner answers 2 and 3).
- **2026-12-04 evening (Central)** — **Owner clarified stops:** the walls, guards and stores he asked for are for the **Safe Stops** (stations), which must be safe because of their guard NPCs. **Snow Towns** are optional stops beside the line, set back with a way in, and keep their gangs. The beta target stays Dec 5 to 7. **Enemy theme:** the zombie elves become Krampus's helpers, evil elves who attack because the crew has Santa's sleigh (concept in `docs/plans/KRAMPUS-HELPERS.md`, names pending).
