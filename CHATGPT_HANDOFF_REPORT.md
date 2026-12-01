# [🎄] North Pole Express

## Core handoff

Branch `feat/lobby-monetization-ui` starts from `origin/main` at `db6c1b2`. The Express place uses the existing Rojo and Wally toolchain and the pinned ProfileStore 1.0.3 dependency. The project maps new server folders beneath `ServerScriptService.Server`, client folders beneath `StarterPlayer.StarterPlayerScripts`, and contracts beneath `ReplicatedStorage.Contracts`. Gift Wrap Rush's original source remains in Git. The Express place excludes its server and client startup code and legacy-only directories.

Midnight Dream Town is a procedural Roblox lobby. Players spawn facing the town from its open-front warming lodge. The Crew Classes and Train Shop storefronts open the existing shops, and the Boarding Station opens the same-server crew queue. The leader can depart when every seat is filled, every member has a writable save, and the platform is clear. The five-second arrival plays before gameplay starts.

## Gameplay merge

The combined place was verified against `feat/train-world-core` at `4f2f708`. Rojo maps the gameplay modules under `ServerScriptService.Server.Gameplay`. Core starts `RunManager` directly and the project excludes the gameplay-only bootstrap, so the standalone dev lobby does not start runs alongside the lodge. Core creates all 11 shared remotes beneath `ReplicatedStorage.Remotes` and gameplay reuses the seven instances it handles.

- `RunBridge` passes difficulty, lobby class IDs by user ID, the starting passenger-car count, the armored caboose flag, and a dawn callback to `StartRun`. Gameplay maps Traveler to Conductor, Conductor to Engineer, Santa's Guard to Gunner, Elf Medic to Medic, Krampus Hunter to Brawler, and Rich Kid to Scavenger. Gameplay owns `ExpressRunId` and the active `ExpressClass` attribute.
- The bridge applies the shared 150 Jingle Buck price before gameplay reads its purchase and station-shop config. A starting passenger-car pass adds one four-seat car per crew. An armored-caboose pass upgrades the standard two-seat caboose to the native four-seat variant with factory shutters and a mounted turret.
- The Jingle Bucks car button keeps sending `TrainControl` with `action = "BuyExtraCar"` and `value = "PassengerCar"`. A paid credit uses `AttachExtraCar(runId, "PassengerCar")` without a Jingle Bucks charge. Touch throttle sends relative `UP` and `DOWN` commands so it follows the crew's current throttle setting.
- Paid or token revives use `RevivePlayer(player)` after checking the live run's deadline. A false `PlayerDowned.canRevive` means there is no teammate available to help. A solo player can still use a token or buy a revive within the same 15-second window.
- Core subscribes to `OnRunEnded`, records each player's stats and reward once per run, applies the player's earnings modifiers, removes their gameplay membership and respawns them at the lodge. Gameplay sends the shared `RunEnded` packet. The Core results panel displays the individual payout from settlement.
- Gameplay owns the HUD update and input validation. Fuel uses percentage points (0–100), and the timer displays seconds remaining in the current day/night phase. Without gameplay, the lodge starts on its own and offers a departure diagnostic.

## Saves and commerce

ProfileStore locks and retries player sessions. Live profiles use `NorthPoleExpress_Player_v1`. Studio uses the mock store. Receipts grant and record their purchase ID together, then return `PurchaseGranted` only when the saved snapshot includes that ID. A paid revive or instant car is a durable credit, so a purchase can still be used after a late confirmation. Studio simulates known products and passes with placeholder IDs. Live prompts require configured IDs.

UTC days drive the seven-day streak. Days 1, 3 and 7 grant 10 Ornaments, one revive token and 50 Ornaments respectively. A missed day resets the streak.

## Headless checks

Rojo built the Express place. All 147 static require paths in the place resolved, all 11 remote names matched the contract, and JSON and source ownership checks passed. Selene and StyLua passed across `src` and `tests`. The Express files passed strict `luau-lsp analyze` with the Express sourcemap. The unchanged legacy game sources passed strict analysis with the baseline project mapping. All 48 existing Lune suites passed. Focused Lune checks covered placeholder IDs, class and car values, and UTC streak rollover.

## Studio and Creator Hub

Studio testing remains pending. In a fresh session, spawn at the lodge, create a solo Normal crew, interact with the board and claim the first daily reward. Depart to see the arrival. On the merged build, verify run starts, payouts, the 15-second revive and car attachments, then check the same screens with the phone emulator. Test live saves and receipt retries in an isolated experience with the configured products. The owner supplies marketplace IDs, the arrival horn, and UI sound IDs in the shared configs. Audio cues with zero IDs are silent. No active Studio test version has been deployed.


## Stretch 1 · Story and onboarding

The Conductor calls out the 0, 5, 10, 15 and 20 km milestones using the shared HUD stream. Safe-zone callouts share the same subtitle space. An on-demand three-step travel guide at the lodge covers boarding, rescuing kids and upgrading the train. Completing or skipping it records a saved preference.

## Stretch 2 · Quests and milestones

Three quests rotate daily at midnight UTC. Rescue totals and best distance advance from the authoritative run result. Gameplay calls Core at each dawn. Core records the completed night for players who are still up or downed. Duplicate and stale callbacks do not award progress. Lifetime milestones award Ornaments and unlock titles automatically. The lodge quest screen shows progress and lets players claim daily rewards.

## Stretch 3 · Lodge leaderboards and group bonus

The three physical boards use OrderedDataStore for rescued kids, best distance and Sanctuary wins. Updates come from saved profile stats and only increase each recorded value. Studio uses local board data. Set `SocialConfig.GroupId` to enable the join prompt. Server-verified members get a Frost Aura and 10% extra run Ornaments. Roblox membership caching can delay the bonus until a fresh join.

## Stretch 4 · Promo codes and holiday shop

The holiday shop opens Dec 1, 2026 at 00:00 UTC and closes Dec 26 at 00:00 UTC. Its lodge countdown follows server time. It offers a revive token for 20 Ornaments and a car credit for 35 Ornaments. The same screen redeems per-account `NORTHPOLE` for 20 Ornaments, `RESCUE` for 15 Ornaments and the in-window `SANTA2026` for a revive token. The server validates dates, prices and one-time claims.

## Stretch 5 · UI polish

The screen manager animates panel opening and closing, supports configurable hover and click cues, and respects Roblox's reduced-motion setting. Buttons retain 44-pixel targets and the run controls reflow for portrait and landscape. Low fuel pulses the fuel gauge outline and nightfall briefly pulses the clock, with steady color cues when reduced motion is enabled. Layout code was checked headlessly. Screen composition still needs the Studio phone and ultrawide playtest.

## Stretch 6 · Gift delivery and save outages

Gifts use dedicated developer products at the corresponding pass or class price. A receipt first creates a saved gift credit. Players choose a Roblox username and spend the credit to queue a delivery. The server retries pending deliveries and removes the sender's entry after the recipient saves and acknowledges the grant. An acknowledgment stall on the receiving side allows the same player's outgoing gifts to proceed. A recipient who already owns the item receives a transferable credit. Gamepass gifts grant the equivalent in-experience benefit. Roblox's native pass ownership is managed by Roblox. The server checks Roblox paid-item transfer eligibility before prompting for or sending a gift.

The server rate-limits PartyAction, ShopAction and DailyRewardAction, validates recipient names and caps pending gifts per account. During a save outage the client shows a read-only status, shop writes and new runs are paused, and the live server retries transient profile loads. A corrupt or lost session remains read-only until a fresh join or save recovery. Already-earned run results can be applied to an active profile for ProfileStore to flush when persistence recovers. Product receipts stay pending until a saved profile confirms the grant. Receipt replays grant neither a second balance update nor a second purchase notification. Newly purchased revive tokens stay in the balance until the player chooses to use one. A confirmed gamepass grant received during an outage resumes when the profile becomes writable. An unresolved revive or car-credit reservation is restored next time the profile loads.

## Standalone verification

The standalone Rojo build passed. All 176 tracked and task-owned Luau files compiled, and all 198 static requires in the built place resolved. Selene, StyLua, strict Express analysis, all 48 existing Lune suites and the legacy shop simulator passed. Focused Lune simulations exercised unsaved and repeated receipts, Studio zero-ID handling, interrupted credit recovery, gift retry and acknowledgment, duplicate delivery, daily rollover, quest claims and the holiday close boundary. A temporary Rojo fixture confirmed that all four Agent 1 directories sync to their expected locations. This was the standalone pass. The combined results follow below.

## Combined verification

A temporary Git merge tree combined the feature branches without conflicts. The refreshed place built with a single server bootstrap. Selene, StyLua, strict analysis of all 122 mapped Luau files, all 48 baseline regression suites, and all 327 require paths passed. Agent 1's client suite passed 33 checks with zero warnings. After an initial frostbite assertion failure, the combined gameplay rerun passed 265 checks with zero warnings. Studio, live Roblox marketplace, DataStore, and device checks remain pending.

The combined Core smoke test used Agent 1's Roblox engine mock and the real gameplay, bridge, quest, and settlement modules. It checked departure, the 150 Jingle Buck purchase, paid car credit, starting passenger car, native armored caboose, class perks, dawn progress, individual payouts and checkpoints, and return to the lodge.


## Headless launch checks

Run `lune run src/server/Core/tests/CommerceStress` from the repository root after sourcing `scripts/agent-env.sh`. The test uses the actual Core services with simulated ProfileStore, MarketplaceService, and server timing. It covers 243 receipt attempts, overlapping checkout requests, a failed ownership lookup, pass grants during a read-only period, offline gift delivery, a delayed gift acknowledgment, and run checkpoints that resume after saves recover. The combined build excludes the test module.

Robux buttons show availability using the same ID validation as the server. Zero IDs remain usable in Studio tests. Duplicate IDs disable both affected offers in their category. The class shop shows the actual gameplay perks before purchase.

## Studio playtest order

1. Open the combined `build/north-pole-express-merged.rbxl`. Start at the lodge, face the town, and locate both storefronts and the Boarding Station without using the HUD. Read the optional guide. Test solo and two-player departure from the station, including the five-second arrival and platform reset.
2. Claim the first daily reward, equip a class, and try the zero-ID Studio purchase flow. Verify that a purchase adds one token, that using the token is a separate action, and that an unused token remains available after the revive timer expires.
3. Compare the standard and armored cabooses and the starting passenger car. Confirm the HUD purchase and the station shop both charge 150 Jingle Bucks for the extra passenger car.
4. Finish a run with two players. Compare individual Ornaments rewards with ownership modifiers, confirm the quest and lifetime stats, and rejoin to verify the saved balances.
5. Use the phone emulator for boarding, shop scrolling, vehicle controls and the revive screen. In an isolated published test experience, repeat purchase, cross-server gift, ordered leaderboard, and save-outage checks with real Roblox services.

Creator Hub configuration lives in `src/shared/Contracts/MonetizationConfig.luau`. The current catalog has six regular developer products, eight gamepasses, and eight separate gift products. Enter positive IDs for the offers you intend to enable. The shared audio and group settings are in `AssetIds.luau` and `SocialConfig.luau`. Gameplay audio is in Agent 1's `ExpressConfig.Sounds`.


## Midnight Dream Town lobby

The warming lodge opens onto a snowy promenade lined with oversized candy canes. The Crew Classes storefront is left, the Train Shop is right, and the station is straight ahead. A star-topped Christmas tree with red baubles and wrapped presents sits just off the main walk. Strings of gold, red, and green lights run over the walk and trim the lodge, shops, and station. Wreaths mark the two storefronts and the lodge hearth. The starfield, moon, aurora, and off-center roofs carry through the dream-town look. Controls and camera are available immediately. The guide lives at the lodge and in the compact HUD's secondary menu alongside quests, gifts, rewards, and the holiday shop.

Friends join the same Roblox server and use the existing Solo, Duo, or four-player queue. Boarding shows blockers for open seats, unavailable saves, and another crew's arrival. The leading player can depart when the crew is ready. The gate and train reset after launch or interruption. An interrupted crew receives the reason and the boarding panel reopens if its players have no other panel open.

Run `lune run src/server/Core/tests/DreamTown` from the combined source tree. The headless smoke test exercises the spawn sightline, storefront paths, prompt destinations, friend gate, competing departures, all three crew sizes, interrupted arrivals, failed run startup, and return. The decorated lobby uses 817 parts before leaderboard stands. The smoke test also checks that the hanging bulbs clear the walkways, the presents and aurora are outside collision and ray queries, and the taller candy canes remain in place. A headless render of the generated scenery is available at `build/dream-town-preview.png`. Studio still needs to confirm the actual lighting, Roblox spawn camera, and portrait and landscape appearance.

The festive build combines this branch with `feat/train-world-core` at `6444668`. Rojo, Selene, StyLua, strict lobby analysis, all 327 require paths, and the updated DreamTown smoke test passed. Agent 1's updated bridge suite checks the native four-seat armored caboose and passed all 20 checks. The integrated gameplay suite passed all 269 checks and the client suite passed all 33 checks.
