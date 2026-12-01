# [🎄] North Pole Express

## Core handoff

Branch `feat/lobby-monetization-ui` starts from `origin/main` at `db6c1b2`. The Express place uses the existing Rojo and Wally toolchain and the pinned ProfileStore 1.0.3 dependency. The project maps new server folders beneath `ServerScriptService.Server`, client folders beneath `StarterPlayer.StarterPlayerScripts`, and contracts beneath `ReplicatedStorage.Contracts`. Gift Wrap Rush's original source remains in Git. The Express place excludes its server and client startup code and legacy-only directories.

The lodge and platform are procedural placeholders. Players spawn inside the house and can open crew, class, train and daily reward screens from the HUD. The Class Board and Boarding Zone open the corresponding panels. Parties are server-local, use 1, 2 or 4 seats, and check Roblox friendships for friends-only access. The leader can depart once every seat is filled and every member has a writable save. The departure plays the five-second arrival before calling gameplay.

## Gameplay merge

Agent 1's gameplay was absent from the checked-out revision and from the available feature branch refs during the core pass. The project automatically picks up the four Agent 1 source directories. Every gameplay remote is created by `ReplicatedStorage.Contracts.Remotes.Get()` beneath `ReplicatedStorage.Remotes`. It returns the same named RemoteEvents on both sides. The exact names are `TrainControl`, `DragAction`, `WeaponFire`, `RescueAction`, `RunHudUpdate`, `PlayerDowned`, `RunEnded`, `PartyAction`, `ShopAction`, `DailyRewardAction` and `PlayerDataSync`.

- `RunBridge` loads `ServerScriptService.Server.Gameplay.RunManager` with `pcall(require, module)` and invokes module functions as `StartRun(players, options)`, `RevivePlayer(player)` and `AttachExtraCar(player)`. Return `false` before changing gameplay state when refusing an action. `RevivePlayer` and `AttachExtraCar` must validate eligibility on the server and return `true` immediately after applying the action so Core can consume the credit. Use the shared `Types.RunOptions` for difficulty, class IDs by user ID, up to one starting passenger car for the crew, and the caboose entitlement.
- At authoritative end-of-run settlement, call `options.finish(player, result)` once per crew member with the **base** Ornaments reward. The function records results and lifetime stats, applies earnings modifiers, emits the exact `RunEnded` payload and returns the player to the lodge. It reports success as a boolean. The identifier bound to the callback prevents a delayed result from settling against a later run.
- Use percentage points (0–100) for `fuelPct`, seconds for `timeRemaining` and normalized throttle (0–1). The Jingle Bucks car button sends `TrainControl` with `action = "BuyExtraCar"` and `value = "PassengerCar"`. Agent 1 handles run currency validation and deduction. Paid car credits call `AttachExtraCar(player)` without an in-run currency charge.
- Agent 1 owns the gameplay event producers and validates input targets. Mobile buttons send the shared packets. Weapon tools can supply a string `WeaponId` attribute, with the tool name as fallback.
- With gameplay missing, the party returns to the boarding screen state after the arrival and the server logs a diagnostic. Character auto-loading is off so the lodge and gameplay can control spawning and revivals.

## Saves and commerce

ProfileStore locks and retries player sessions. Live profiles use `NorthPoleExpress_Player_v1`. Studio uses the mock store. Receipts grant and record their purchase ID together, then return `PurchaseGranted` only when the saved snapshot includes that ID. A paid revive or instant car is a durable credit, so a purchase can still be used after a late confirmation. Studio simulates known products and passes with placeholder IDs. Live prompts require configured IDs.

UTC days drive the seven-day streak. Days 1, 3 and 7 grant 10 Ornaments, one revive token and 50 Ornaments respectively. A missed day resets the streak.

## Headless checks

Rojo built the Express place. All 147 static require paths in the place resolved, all 11 remote names matched the contract, and JSON and source ownership checks passed. Selene and StyLua passed across `src` and `tests`. The Express files passed strict `luau-lsp analyze` with the Express sourcemap. The unchanged legacy game sources passed strict analysis with the baseline project mapping. All 48 existing Lune suites passed. Focused Lune checks covered placeholder IDs, class and car values, and UTC streak rollover.

## Studio and Creator Hub

Studio testing remains pending. In a fresh session, spawn at the lodge, create a solo Normal crew, interact with the board and claim the first daily reward. Depart to see the arrival. On the merged build, verify run starts, payouts, the 15-second revive and car attachments, then check the same screens with the phone emulator. Test live saves and receipt retries in an isolated experience with the configured products. The owner supplies marketplace IDs, the arrival horn, and UI sound IDs in the shared configs. Audio cues with zero IDs are silent. No active Studio test version has been deployed.


## Stretch 1 · Story and onboarding

The Conductor calls out the 0, 5, 10, 15 and 20 km milestones using the shared HUD stream. Safe-zone callouts share the same subtitle space. A skippable three-step lodge walkthrough covers boarding, rescuing kids and upgrading the train. Completing or skipping it records a saved preference.

## Stretch 2 · Quests and milestones

Three quests rotate daily at midnight UTC. Rescue totals and best distance advance from the authoritative run result. Agent 1 should call `options.recordNight(player, nightNumber)` once for each surviving player at each successful night-to-day transition, using increasing positive night numbers per run. Duplicate and stale callbacks do not award progress. Lifetime milestones award Ornaments and unlock titles automatically. The lodge quest screen shows progress and lets players claim daily rewards.

## Stretch 3 · Lodge leaderboards and group bonus

The three physical boards use OrderedDataStore for rescued kids, best distance and Sanctuary wins. Updates come from saved profile stats and only increase each recorded value. Studio uses local board data. Set `SocialConfig.GroupId` to enable the join prompt. Server-verified members get a Frost Aura and 10% extra run Ornaments. Roblox membership caching can delay the bonus until a fresh join.

## Stretch 4 · Promo codes and holiday shop

The holiday shop opens Dec 1, 2026 at 00:00 UTC and closes Dec 26 at 00:00 UTC. Its lodge countdown follows server time. It offers a revive token for 20 Ornaments and a car credit for 35 Ornaments. The same screen redeems per-account `NORTHPOLE` for 20 Ornaments, `RESCUE` for 15 Ornaments and the in-window `SANTA2026` for a revive token. The server validates dates, prices and one-time claims.

## Stretch 5 · UI polish

The screen manager animates panel opening and closing, supports configurable hover and click cues, and respects Roblox's reduced-motion setting. Buttons retain 44-pixel targets and the run controls reflow for portrait and landscape. Low fuel pulses the fuel gauge outline and nightfall briefly pulses the clock, with steady color cues when reduced motion is enabled. Layout code was checked headlessly. Screen composition still needs the Studio phone and ultrawide playtest.

## Stretch 6 · Gift delivery and save outages

Gifts use dedicated developer products at the corresponding pass or class price. A receipt first creates a saved gift credit. Players choose a Roblox username and spend the credit to queue a delivery. The server retries pending deliveries and removes the sender's entry after the recipient saves and acknowledges the grant. A recipient who already owns the item receives a transferable credit. Gamepass gifts grant the equivalent in-experience benefit. Roblox's native pass ownership is managed by Roblox. The server checks Roblox paid-item transfer eligibility before prompting for or sending a gift.

The server rate-limits PartyAction, ShopAction and DailyRewardAction, validates recipient names and caps pending gifts per account. During a save outage the client shows a read-only status, shop writes and new runs are paused, and the live server retries transient profile loads. A corrupt or lost session remains read-only until a fresh join or save recovery. Already-earned run results can be applied to an active profile for ProfileStore to flush when persistence recovers. Product receipts stay pending until a saved profile confirms the grant. An unresolved revive or car-credit reservation is restored next time the profile loads.

## Final verification

The final Rojo build passed. All 176 tracked and task-owned Luau files compiled, and all 198 static requires in the built place resolved. Selene, StyLua, strict Express analysis, all 48 existing Lune suites and the legacy shop simulator passed. Focused Lune simulations exercised unsaved and repeated receipts, Studio zero-ID handling, interrupted credit recovery, gift retry and acknowledgment, duplicate delivery, daily rollover, quest claims and the holiday close boundary. A temporary Rojo fixture confirmed that all four Agent 1 directories sync to their expected locations. The merge against Agent 1's actual gameplay and the Studio, live Roblox marketplace, DataStore and device checks remain pending.

For the merged playtest, confirm `StartRun`, the player-by-player `finish` call, `recordNight`, and successful or rejected revives and extra car attachments. Test gifting with two Studio clients before configuring gift product IDs. In the isolated live experience, test marketplace receipts, cross-server gifts, group membership, ordered boards and a failed save. Only the Express project file, the Contracts, Core and UI directories, and this handoff changed on the feature branch.
