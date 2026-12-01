# CLAUDE_HANDOFF_REPORT — `[🎄] North Pole Express` (Agent 1: Train, World, Rescue & Combat)

Branches: `feat/train-world-core` (gameplay; mirrored to `claude/kind-newton-8umuvh`), **`integrate/express`**
(gameplay merged with Agent 2's `feat/lobby-monetization-ui` — **build and playtest this one**), `archive/old-game`
(Gift Wrap Rush snapshot). Everything is pure code; **nothing has run in Roblox Studio yet** (headless VM).

## Hired Hands, Side Quests, Rare Finds (Dec 1, round 4: Task 5 of `docs/HANDOFF-CHATGPT-ROUTE.md`)

Built on today's 20 km route but independent of the route length: everything plans from the station list, the boss
gates and `Track.FinishZ`, so it carries over to the 60 km spine. All data lives in the new
`src/server/Gameplay/ExpeditionConfig.luau` (kept out of `ExpressConfig` so the unpushed route rewrite merges
cleanly). Every entry has `DisplayName`, `Tier`, `Description`, `WhereFound`, plus its numbers, for the wiki export.

| System | What it does |
|---|---|
| **Hired Hands** (`Gameplay/HiredHandService.luau`) | Five specialists. Each station's **Hired Hand Post** offers two of them (rolled per run). They ride for the whole run, 3 at most. **Bellows Bertie** (Stoker, 160 JB) burns coal/wood riding in the train when fuel drops below 35%, never presents. **Tinsel-Eye Tess** (Roof Sharpshooter, 240) shoots from the caboose roof (18 damage / 1.2 s, 70 studs). **Sprocket** (Rail Tinkerer, 180) repairs the most damaged car at 6/s. **Ledger Lou** (Quartermaster, 260) adds +20% on the Sell Pad and gives rumours of Rare Finds ahead. **Nurse Juniper** (Tundra Medic, 220) heals within 25 studs at 3/s and makes revives 35% quicker. Monsters reaching a hand knock it out; it recovers at the next Safe Zone. |
| **Side Quests** (`Gameplay/SideQuestService.luau`) | Every station has a **Quest Board** with one rolled quest; one active at a time. Quests: **Monster Bounty** (15 kills), **House Calls** (3 houses), **Silent Night** (3 deliveries, never caught), **Good Samaritan** (2 riders dropped off), **Night Watch** (a night with no car breached; also a free Hired Hand), **Fragile Express** (carry a Fragile Parcel to the next station). Most are "before the next station", judged when the train docks there. |
| **Rare Finds** (`World/RareFindService.luau`) | 1–2 per run, no duplicates, at least 4 km apart, 400 studs clear of stations and boss gates, never before 3.5 km. **Santa's Lost Vault** (Mythic): crack it (an 8 s hold, divided among elves at the door), beat the 5-guard wave, then loot 2 Golden Presents, 2 Starlight Coal, 2 Ammo Boxes, an Icicle Shotgun for everyone nearby and 15 Ornaments. **Gilded Steam Wreck** (Legendary): a guarded salvage pile (Starlight Coal ×2, shutter, planks, Golden Present). **Aurora Shrine** (Legendary): pray once for a full train repair, crew heal, whiteout lifted, a Golden Present and 5 Ornaments. The crew gets a toast at 350 studs. |
| New items | **Starlight Coal** (60 fuel, sells for 40) and **Fragile Parcel** (quest cargo), in `ExpressConfig.Items`. |
| Station fixtures | Quest Board and Hand Post are their own streamed feature (`StationFixtures`, 75–130 studs before each station marker, on the platform), so `SafeZoneService` only gained one line (the Quartermaster's sell bonus). |
| Debug | `/hire <role>`, `/quest [station]`, `/rare`. |

**For the HUD (Agent 2):** run folder attributes `HiredHands` (names, "(out)" when knocked out),
`HiredHandCount`, `QuestName`, `QuestText`, `QuestProgress`, `QuestGoal`, `QuestState` (`Active`/`Done`/`Failed`,
cleared 6 s after finishing), `QuestsCompleted`. Hand NPCs carry `HiredHand = <role>` and `KnockedOut`. Add
`ExpeditionConfig` to `scripts/export-wiki.luau`.

**When the 60 km route lands:** wire the Rare slot kinds to `RareFindService` (or let it keep planning its own),
and point the Quest Board / Hand Post at the themed station anchors (currently placed relative to each station's
z on the platform side).

## Elf delivery pivot (Dec 1, round 3)

Owner direction: the crew are **elves delivering presents** along the line (the train look stays). There are about 20
classes split by rarity, nobody starts with a rifle, kids occasionally ask for a ride, and Mimics are rarer.

### What changed in gameplay

| Area | Now |
|---|---|
| Starting loadout | Snow Shovel only. The Candy-Cane Rifle is in the Supply Shop (250 JB) and in the kits of four classes. |
| Classes | 22 elf classes across Common to Mythic (table below), keyed by **ClassConfig id**. They are sidegrades, not a power ladder: rarity means a more distinct kit. Legacy names still resolve (`engineer` → `Conductor`, `medic` → `ElfMedic`, …). New perk types: walk speed, regen, car repair, frost immunity, kill bounty, loot find, start fuel, train speed, throwable and turret damage, delivery bonus, stealth, Mimic sense. |
| Present cargo | The caboose departs loaded with 6 presents, plus 2 per extra crew member (max 12), welded in the aisle. Every station has a free one-time **Workshop Restock** (4 presents to carry aboard). The Supply Shop sells a **Present Sack (x3)** for 60 JB. |
| Found presents | POIs drop Lost Presents (Toy Shop: Golden ones too). Monsters sometimes drop a Lost Present, and every boss drops a **Golden Present**. Deliver them to a house, or turn them in on the Sell Pad. |
| Houses | A house every ~640 studs, 32–42 studs off the track, each wanting 1–3 presents. The driver stops wherever they like; nothing is automatic. **Sneak** one under the tree (×1.5 pay) or **flick it down the chimney** (base pay). A full wish list pays +2 Ornaments. |
| Night owls | 70% of houses have someone awake: a sight cone (26 studs, 90°) sweeping ±35°, dozing 5 s in every 14 (`Zzz`). Being in sight fills a meter over 1.4 s (on screen: `? |||...`). A full meter means **caught**: the house is spoiled for the run and three monsters come out of the dark. Lantern Keeper and Rudolph's Navigator stretch the meter. |
| Throwing | Swing the mouse and release mid-swing to throw (the server clamps to 75 studs/s and adds lift). **T** / gamepad **B** / touch **Throw** throws straight ahead. |
| Present Cannon | Supply Shop, 400 JB. Fire at a chimney (16-stud aim assist, 170 range). It loads the cheapest present aboard and lobs it in. With no lock it launches the present as loose loot. |
| Ride requests | Replace the old flare stops. Every 1.6–3 km someone by the tracks asks for a ride to a named station; 30% ask to go one station further for ×1.75. The crew is told on approach. Stop and **Give a Ride**, or roll past with no penalty. Riders get off only at **their** station. |
| Mimics | Now about 1 in 10 (Easy 6%, Normal 10%, Hard 14%, Nightmare 18%). |
| Text | Tips, toasts and signs updated (two new tips: house ahead, being noticed). |

### Contract additions (all optional fields; nothing removed)

- `RunHudUpdate`: `presentsAboard`, `presentsDelivered`.
- `RunEnded` (and the summary passed to `finish`): `presentsDelivered`, `housesCompleted`.
- `OnRunEnded` detail: `stats[userId].deliveries`.
- `ExpressFx` kinds: `Delivered` (now with `method` = `Tree` / `Chimney` / `Cannon` for houses), `PresentArc`, `Caught`, `Throw`, `RideRequest`.
- `DragAction` `Drop` accepts an optional `throw: Vector3` (validated, clamped).
- Player attribute `Noticed` (0–1, nil when clear). Item attributes `DeliverValue`, `LastHeldBy`.

### Spec for Agent 2 (ChatGPT): lobby and monetisation side

1. **ClassConfig.** Add these 22 entries (ids must match exactly; the six existing ids keep their saved ownership). Prices are suggestions. Mythics are not sold: they come from the free daily spin or events.

| ClassConfig id | Display name | Rarity | Suggested price | Kit |
|---|---|---|---|---|
| `Traveler` | Trainee Elf | Common | Free | A free seat on the last delivery train. 100 health and a trusty Snow Shovel. |
| `CoalStoker` | Coal Stoker | Common | 30 Ornaments | Adds 20% fuel to the furnace at departure. The crew burns 10% less fuel. |
| `ToyPacker` | Toy Packer | Common | 35 Ornaments | Presents delivered by the crew pay 15% more. |
| `SnowballScout` | Snowball Scout | Common | 40 Ornaments | Moves 15% faster and starts with a Candy-Cane Rifle. |
| `Conductor` | Conductor | Uncommon | 60 Ornaments / 99 R$ | The crew burns 20% less fuel. Starts with a Snowball Turret. |
| `StockingStuffer` | Stocking Stuffer | Uncommon | 70 Ornaments | Every loot stop holds one extra item for the crew. |
| `SledMechanic` | Sled Mechanic | Uncommon | 75 Ornaments | Repairs the train car they stand in (5 health a second). 110 health. |
| `CocoaBrewer` | Cocoa Brewer | Uncommon | 80 Ornaments | Slowly regains health (2 a second) and revives teammates faster. |
| `ElfMedic` | Elf Medic | Rare | 110 Ornaments / 149 R$ | Revives teammates in one quick hold. 110 health. |
| `SantasGuard` | Santa's Guard | Rare | 120 Ornaments / 199 R$ | Deals 25% more ranged damage. 115 health. Starts with an Icicle Shotgun. |
| `ReindeerWrangler` | Reindeer Wrangler | Rare | 125 Ornaments | Immune to Frost Walker chills, moves 10% faster, 125 health. |
| `CandyCaneMarksman` | Candy-Cane Marksman | Rare | 130 Ornaments | Starts with a Candy-Cane Rifle and deals 35% more ranged damage. |
| `LanternKeeper` | Lantern Keeper | Rare | 140 Ornaments | Houses take twice as long to notice them sneaking in. Mimics near them twitch constantly. |
| `RichKid` | Rich Kid | Epic | 180 Ornaments / 199 R$ | Adds 150 Jingle Bucks to the crew wallet at departure. Loot sells for 30% more. |
| `KrampusHunter` | Krampus Hunter | Epic | 200 Ornaments / 249 R$ | 50% more melee and 35% more boss damage. 135 health. Starts with Present Bombs. |
| `NutcrackerCaptain` | Nutcracker Captain | Epic | 210 Ornaments | 30% more melee damage, 150 health, and double Jingle Bucks from kills. |
| `PresentBomber` | Present Bomber | Epic | 220 Ornaments | Starts with Present Bombs that hit 40% harder. |
| `HeadElf` | Head Elf | Legendary | 350 Ornaments / 399 R$ | Leads the crew: deliveries pay 20% more and the crew burns 10% less fuel. Starts with a rifle. |
| `SnowQueensElf` | Snow Queen's Elf | Legendary | 375 Ornaments / 399 R$ | Turrets they place hit 60% harder. Immune to chills. Starts with a Snowball Turret. |
| `SantasApprentice` | Santa's Apprentice | Legendary | 400 Ornaments / 449 R$ | 15% more damage of every kind, 125 health, 10% faster. Starts with a rifle. |
| `RudolphsNavigator` | Rudolph's Navigator | Mythic | Spin/event only | The train runs 10% faster while they ride. Houses take 50% longer to notice them. |
| `ReformedGrinch` | Reformed Grinch | Mythic | Spin/event only | Knows a thief: double Jingle Bucks from kills, 30% more melee damage, and every loot stop holds an extra item. |

2. **Free daily Present Wheel** (owner pick: buy + free daily spin). Rules:
   - One free spin per day.
   - No paid spins, and no spins bought with anything Robux can buy.
   - Show the odds on the wheel.
   - Suggested odds: Common 45%, Uncommon 28%, Rare 16%, Epic 8%, Legendary 2.5%, Mythic 0.5%.
   - A duplicate class converts to Ornaments (about 50% of its price; 150 for Mythics).
   - Because the spin is free with no paid path, PolicyService paid-random-item rules don't apply. Keep it that way: never add a Robux re-spin.
3. **Quests and leaderboards:** add "deliver N presents", "complete N wish lists", "give N rides" and "deliver without getting caught". `presentsDelivered` and `stats[userId].deliveries` arrive in RunEnded/detail for this.
4. **Lodge copy:** elves on Santa's last delivery train; stops are houses and stations. Never use the trademarked train-film name.
5. **HUD:** show presents aboard and delivered from `RunHudUpdate`. Our placeholder "noticed" meter sits top-centre at y=96; replace it freely.

### Coordination note

Another chat is restructuring the journey (stations, route, pacing) and merging into `integrate/express`. Houses
and ride requests plan themselves from `ExpressConfig.SafeZones.Stations`, `Track.FinishZ` and
`WorldStreamer:IsAreaFree`, so they follow whatever layout lands. The only coupling is that houses avoid 220 studs
around a station, and riders' destinations are drawn from the station list.

## Pre-playtest pass (Dec 1, after the overnight run)

| Item | Result |
|---|---|
| Harnesses saved | `tests/ExpressRun.luau` (server, ~250 checks), `tests/ExpressClient.luau` (33), `tests/ExpressBridge.luau` (19, Core's real RunBridge), `tests/ExpressPacing.luau` (Monte Carlo), engine mock in `tests/support/`. All run in `scripts/check.sh`. |
| Integration with Agent 2 | Merged on `integrate/express` with no textual conflicts. Full `check.sh` green on the merged tree. See "Integration status" below. |
| Playtest debug commands | Studio-only chat commands (`/help`, `/km`, `/boss`, `/station`, `/night`, `/whiteout`, `/spawn`, `/kids`, `/loot`, `/car`, `/fuel`, `/bucks`, `/god`, `/down`, `/revive`, `/win`, `/lose`). |
| Riding fallback | `ExpressConfig.Train.CarryMode = "ClientDelta"` switches from conveyor carry to client-side platform carry with no other change. |
| Pacing model | See "Pacing" below. |
| Mobile | Touch grabs are tap-only; my carry buttons hide while Core's touch panel is up (no duplicate controls). |
| Performance | One run peaks around 2,800 parts (world ~2,000, train ~170, NPCs/enemies/loot the rest). |
| Softlock fixes | Stuck enemies jump/sidestep (non-bosses stuck 8 s with no crew near are removed; bosses hop); crew more than 300 studs from the train for 10 s are hauled back aboard (15 frostbite, never lethal); a stranded train with an empty furnace and nothing burnable within 160 studs gets emergency coal after 25 s (120 s cooldown). Numbers in `ExpressConfig.Recovery`. |
| Feedback | Floating health bars over damaged cars (BREACHED at zero). The horn now scatters ordinary enemies near the locomotive for 2.5 s (12 s cooldown). |
| Onboarding | Eight one-time contextual tips (driving, low fuel, flares ahead, loot ahead, Safe Zone ahead, Mimics before nightfall, downed teammate, loose loot) — one per player per 20 s, remembered for the server session. |
| Test stability | After the harness fixes, 16/16 consecutive full server-suite runs green. |
| Elimination | Eliminated crew rejoin only at the next Safe Zone (owner decision: elimination must keep revives worth buying). A timed rejoin exists behind `Recovery.EliminatedRespawnSeconds`, set to 0. |
| Boss ammo | The Snowman's enrage knocks 2 ammo boxes loose; every Krampus stun spills 2 more (rewards weak-point play, prevents ammo starvation in the armoured phase). |
| Weapons | Swap-to-reload: re-equipping a part-empty magazine weapon reloads it (the contract has no reload action), with a tip that teaches it. |
| Cowcatcher | At 14+ studs/s the leading car hits ordinary enemies on the rails (up to 90 damage at FULL, scaled by speed) and throws them clear, instead of physics clipping/flinging. Bosses exempt. |
| Run stats | `OnRunEnded` detail now includes `stats[userId] = {className, kills, rescues, revives}` for results screens and quests. |

### Integration status

Agent 2's latest `RunBridge` (merged into `integrate/express` at 3464e06) passes its options straight through:
raw ClassConfig IDs, `startingPassengerCars`, `armoredCaboose` (the native Armored Caboose: 4 seats, factory
shutters, turret) and a `recordNight` hook; it still settles in `OnRunEnded` and lets gameplay send `RunEnded`.
`tests/ExpressBridge.luau` (20 checks) runs that exact code. History, for reference:

- **Their bridge** translates class IDs (Traveler→Conductor, Conductor→Engineer, SantasGuard→Gunner,
  ElfMedic→Medic, KrampusHunter→Brawler, RichKid→Scavenger), passes `{difficulty, extraCars, classMap}`, records
  nights from `dayNight.cycle`, settles in `OnRunEnded` (then `RemovePlayer` + lodge return), and fits its armored
  caboose as an Armored Flatbed with 2 extra seats. Verified by `tests/ExpressBridge.luau`.
- **Gameplay also accepts** Core's raw `RunOptions` (`classes` by user ID with the same mapping,
  `startingPassengerCars`, `armoredCaboose` → a dedicated Armored Caboose car with 4 seats, factory shutters and a
  turret, plus `finish` / `recordNight` hooks), adopts a pre-set `ExpressRunId` GUID, and accepts
  `AttachExtraCar(player)`. Agent 2 can switch to passing options straight through whenever they like.
- Fixed for the merge: shop prices are read at use time (Core overrides the Passenger Car to 150 JB), the
  class keys match Core's mapping, cleanup never clears a newer run tag, and decoration-part grabs resolve to the
  item.
- `scripts/check.sh` (on `integrate/express`) now skips the files the Express project excludes
  (`globIgnorePaths`), which were reporting unresolvable requires.
- Classes in perks terms: Engineer −20% fuel + turret; Medic one-hold revives; Gunner +25% ranged + shotgun;
  Brawler +50% melee, 135 HP, Present Bombs, +35% boss damage; Scavenger +30% sell value, +150 JB at departure.

### Pacing (tests/ExpressPacing.luau, 400 runs per row, crew of 2)

| Difficulty | Win % | Median run | Fuel low point p10 | Kids delivered | Ornaments per win |
|---|---|---|---|---|---|
| Easy | 100 | 34 min | 29% | 22 | ~190 |
| Normal | 100 | 34 min | 19% | 20 | ~200 |
| Hard | 98 | 34 min | 5% | 18 | ~290 |
| Nightmare | 93 | 34 min | −1% (buys ~5 coal) | 16 | ~400 |

The model covers fuel, money, seats and time and assumes the crew survives fights, so combat is what actually
separates the difficulties. Two owner-level calls it surfaces:

1. **Ornament economy.** A Normal win pays ~200 Ornaments while Core's classes cost 50–150 and holiday items 20–35;
   one run unlocks nearly everything, which undercuts the Robux class prices. Levers: `Rescue.KidPayoutOrnaments`
   (5), boss Ornaments (25), `SafeZones.VictoryOrnaments` (50), or Core's prices.
2. **Run length ~34 min**, of which ~26 are stops the crew chooses (POIs, passengers, stations, bosses). Lever:
   `Poi.Spacing` (1500) and stop spacing; 2 km POIs would trim ~3–4 min.

### First playtest script (Studio, `integrate/express`)

Use Test → Clients and Servers with 2 players and the phone emulator on one of them. Chat commands work in Studio.

1. **Lodge → departure.** Create a 2-seat Normal crew, pick classes, depart. Expect the arrival, then both players
   in the locomotive cab, HUD showing fuel/time/seats.
2. **Riding (biggest unknown).** Throttle up to FULL (E in the cab or the touch panel) and walk the length of the
   train. If you slip, stop, set `ExpressConfig.Train.CarryMode = "ClientDelta"`, and repeat.
3. **Loot and fuel.** `/loot coal 2` → grab (hold left click / tap), carry to the furnace, drop → fuel rises.
   Grab a crate, carry it into a car, press F to weld, drive: it should ride along.
4. **Passengers.** `/kids 3` → stop beside them, board (E). The last one is a Mimic: watch for its tells, kick it
   (hold X). `/station` → dock → payouts and delivery.
5. **Combat + downed.** `/spawn elfzombie 4`, use rifle and shovel. `/down` on one player, revive with the other.
6. **Night + hazards.** `/night` (lighting, blizzard, spawns), `/whiteout 20`.
7. **Bosses.** `/boss snowman`: boulder rings, slam ring, enrage. Then `/boss krampus`: bells, phase 2 weak
   point on his back, stun. `/god` helps if you only want to watch.
8. **Finish.** `/km 19.9` after Krampus, stop at the Sanctuary → victory → lodge with the result panel.
9. **Phone pass.** Repeat 2–5 on the emulated phone: touch panel, tap-to-grab, prompts, readability.

## Status

| Milestone | State |
|---|---|
| Core 1 — Straight-track train, furnace, throttle, coupling | ✅ |
| Core 2 — Streamed world, loot POIs, Safe Zones, day/night | ✅ |
| Core 3 — Passenger rescue, delivery payouts, Mimics | ✅ |
| Core 4 — Drag/weld/burn, 5 enemies + bosses, 3 weapons, downed/revive, clients | ✅ |
| Core 5 — Headless verification pass | ✅ (see Verification) |
| Stretch 1–6 | ✅ all six — see "Stretch queue" at the bottom |

## File ownership (only these paths were touched)

```
src/server/Train/      TrainBuilder, TrainController, ExtraCarManager
src/server/World/      WorldStreamer, PoiFactory, SafeZoneService, DayNightService, TrackHazardService
src/server/Gameplay/   RunManager (public API), _ContractFallback, ExpressConfig (all tuning), RunUtil, Cleaner,
                       BuildUtil, CrewService, PassengerRescueService, NpcBuilder, ItemFactory, ItemDragService,
                       EnemyService, BossService, BossMechanics, CombatService, WeaponFactory, TurretService,
                       DebugCommands, StandaloneLobby, ExpressBootstrap.server.luau
src/client/Gameplay/   ExpressClient.client.luau, ClientRun, DragClient, WeaponClient, TrainEffectsClient,
                       CameraJuiceClient, TrainRideClient
tests/                 ExpressRun, ExpressClient, ExpressBridge, ExpressPacing, support/ExpressEngine,
                       support/RunSettlementStub   (added with the owner's OK on Dec 1)
CLAUDE_HANDOFF_REPORT.md
```

On `integrate/express` only: `scripts/check.sh` + `scripts/project-ignores.luau` (analysis honours the project's
`globIgnorePaths`). Not touched anywhere: `default.project.json`, `src/shared/Contracts/`, `src/server/Core/`,
`src/client/UI/`, `docs/`.

## Shared contract — how this side implements it

All seven remotes are resolved by name from `ReplicatedStorage.Remotes` through `_ContractFallback`. If Agent 2's
code already created them they are reused (RemoteEvent or UnreliableRemoteEvent); if not, the shim creates
plain `RemoteEvent`s with the exact contract names. Nothing is ever renamed or replaced.

| Remote | Direction | Server behaviour |
|---|---|---|
| `TrainControl` | C→S | `Throttle`: `value` = `"REVERSE"/"STOP"/"HALF"/"FULL"`, `"UP"/"DOWN"`, or a number in [-1, 1]. Player must be Up and within 30 studs of the train. `Horn`: 2.5 s cooldown. `BuyExtraCar`: `value` = `"PassengerCar"` (default) or `"ArmoredFlatbed"` (aliases accepted); charges the shared Jingle Bucks wallet; works anywhere, even while moving. Extra (non-contract) action `Headlight` toggles the lamp. Rate limit 6/s. |
| `DragAction` | C→S | `Grab` (≤14 studs, not held by others), `Drop` (auto-burns at the furnace), `Weld` (held or nearby item, must be inside a car), `Fuel` (burns held/target item at the furnace). 10 actions/s. |
| `WeaponFire` | C→S | `{origin, direction, weaponId}`; validates run, Up state, equipped tool with that `WeaponId`, cooldown, finite vectors; origin is clamped to the character (12 studs). Server resolves every hit. |
| `RescueAction` | C→S | `BoardPassenger` / `KickPassenger` with `npc` = the passenger Model (children of `workspace.ExpressRuns.<id>.Passengers`). Same rules as the in-world prompts. 4/s. |
| `RunHudUpdate` | S→C | Every 0.25 s per player: `distanceKm` (2 dp), `fuelPct` (0–100 int), `speed` (abs studs/s, int; ≈ km/h), `isNight`, `timeRemaining` (**seconds left in the current day/night phase**), `passengersOnboard`, `maxSeats`, `jingleBucks` (shared crew wallet), `safeZoneNearby` (docked or a station ≤400 studs ahead). |
| `PlayerDowned` | S→C | `{reviveWindowSec = 15, canRevive}` — `canRevive` is true when at least one teammate is Up. |
| `RunEnded` | S→C | `{victory, distanceKm, kidsRescued, ornamentsEarned}` to every run player. |

### Public server API (`ServerScriptService.Gameplay.RunManager`)

Contract:
- `RunManager.StartRun(players, {difficulty, extraCars, classMap}) -> string` (returns `""` if no eligible player)
- `RunManager.RevivePlayer(player) -> boolean` (for a paid/scripted revive inside the 15 s window)
- `RunManager.AttachExtraCar(runId, carType) -> boolean` (a **free grant**, e.g. after a Robux purchase; the in-game button path charges Jingle Bucks)

Extras Agent 2 may want:
- `RunManager.OnRunEnded(fn(runId, detail)) -> unsubscribe` — `detail` adds `players`, `reason`, `jingleBucks`,
  `enemiesKilled`, `difficulty` to the RunEnded payload. **Persist Ornaments here.**
- `RunManager.AddPlayerToRun(runId, player, className?)`, `RemovePlayer(player)`, `EndRun(runId, victory, reason?)`,
  `GetRun`, `GetRunForPlayer`, `GetActiveRunIds`.
- Lifecycle-compatible: `Name = "RunManager"`, `Init`, `Start`, `Destroy` (Start is idempotent), so it can sit in
  Agent 2's server `Registry.luau`.

`difficulty`: `Easy | Normal | Hard | Nightmare` (case-insensitive). `classMap` values are matched
case-insensitively with aliases: Conductor (default), Engineer/Stoker (–20% fuel burn, +Snowball Turret),
Medic (1-hold revives, 110 HP), Gunner (+25% ranged), Brawler (+50% melee, 135 HP), Scavenger/Scout (+30% sell).

## Integration notes for Agent 2

1. **Bootstrapping.** `Gameplay/ExpressBootstrap.server.luau` calls `RunManager.Start()` (connects remotes; never
   starts a run). If `ServerScriptService.Core` does **not** exist 3 s after boot, it enables `StandaloneLobby`
   (dev fallback: all players start a run after 5 s). Once Core exists the fallback stays off. Set the workspace
   attribute `ExpressStandalone = false` to force it off.
2. **The old game still boots.** `src/server/Bootstrap.server.luau` + `Loops/` still run Gift Wrap Rush on `main`.
   That is outside my ownership; Core should replace/remove it. Runs use lanes starting at X = 3000 so they never
   overlap the old Holly Lane world at the origin.
3. **Characters.** `CharacterAutoLoads = false` is fine: CrewService calls `LoadCharacterAsync` at run start and for
   respawns at Safe Zones. A player who already has a live character keeps it and is teleported into the cab.
4. **Lighting** is applied client-side per run (`TrainEffectsClient`), restored when the player leaves the run.
5. **Placeholder UI in my client folder** (replace freely): toasts (top-centre), boss health bar, ammo readout,
   hit marker, damage flash. Toasts arrive on `ExpressFx {kind="Toast", text, tone}`; Agent 2's UI can listen to
   the same channel and I can drop mine.
6. **Run folder attributes** (`workspace.ExpressRuns.<runId>`): `RunId, LaneX, Difficulty, StartedAt, TrainZ,
   TrainRearZ, TrainSpeed, Fuel, Throttle, Headlight, CarCount, Phase, IsNight, PhaseEndsAt, PhaseDuration,
   CycleCount, Visibility, Weather, JingleBucks, Ornaments, KidsRescued, DockedStation, BossName, BossHealth, BossMaxHealth, BossPhase, BossStunned, PassengerSpeedBonus,
   Ended, Victory`. Player attributes: `ExpressRunId, ExpressClass, Downed, Noticed`.
7. **`ExpressFx`** (`ReplicatedStorage.ExpressGameplay.ExpressFx`, S→C, presentation only) kinds: `Toast, Tracer,
   Shots, Swing, Explosion, Telegraph, Damage, Hitmarker, Horn, Mutate, Poof, Burn, Heal, Weld, Sold, Delivered,
   CarCoupled, Leap, CarHit, BossIntro, Swipe, Boulder, Bell, Stun, PresentArc, Caught, Throw, RideRequest`.
8. **Audio** IDs live in `ExpressConfig.Sounds` and are empty (never played) until the owner picks sounds.
9. `docs/TASKS.md`, `docs/PLAN.md` and `AGENTS.md` "Current phase" need updating for the pivot — Agent 2/owner files.

## Gameplay summary (what a run does)

- Locomotive + Caboose (2 seats) start at the Last Stop Depot, fuel 70%. Cab prompts: Throttle Up (E), Throttle
  Down (Q), Horn (H), Headlight (L), furnace "Burn Held Item" (G).
- 20 km dead-straight `+Z` track per lane, streamed in 200-stud chunks (snow terrain, ballast, sleepers, rails,
  pines, rocks, telegraph line, invisible side walls) ahead of the train and around crew on foot.
- Loot POIs every ~1.5 km (Snowed-In Cabin, Abandoned Toy Shop, Frozen Depot) with physical loot and an ambush.
- Houses every ~640 studs wanting presents (sneak under the tree past the night owl, or throw/cannon down the
  chimney). Present cargo starts in the caboose and restocks at stations.
- Ride requests every 1.6–3 km ("NEED A RIDE?" sign, flare). Stop and Give a Ride, or roll past. About 10 % (by
  difficulty) are Mimics with two visual tells; they mutate at nightfall or ambush at night stops.
- Safe Zones at 5 / 10 / 15 km: docking repairs the train (50 % of missing HP), heals the crew, respawns the
  eliminated, drops off riders bound for that station (+100 JB, +5 Ornaments each, × destination bonus × difficulty payout),
  Workshop Restock, Sell Pad, Supply Shop.
- Abominable Snowman blocks the line at 9.7 km; Krampus seals the Sanctuary gate at 19.7 km. Stop at the 20 km
  Sanctuary with Krampus down = victory (+50 Ornaments × payout).
- Day 180 s / blizzard night 120 s; night burns 15 % more fuel and spawns enemy groups every 9 s.

## Verification (Core 5)

| Check | Result |
|---|---|
| `selene` on all four owned folders | 0 errors, 0 warnings |
| `stylua` | formatted; `--check` clean |
| `luau-lsp analyze` strict (Roblox defs 1.70.1) | 0 errors in owned folders |
| `rojo build` + `tests/RequirePaths` | all 305 requires resolve in the built place |
| `bash scripts/check.sh` (whole repo) | exit 0 — every existing Lune suite still passes |
| Remote-name audit | all server lookups go through `_ContractFallback.GetRemote`, which asserts the name is one of the 7 contract names; client uses the same literals |
| Leak audit | per-run `Cleaner` owns every connection/instance/subsystem; module-level per-player tables cleared on leave; verified by the harness (Heartbeat connection count returns to baseline) |
| **Headless runtime harness (server)** | **~250 checks pass, 0 runtime warnings** (count varies with random stop sizes) |
| **Core bridge integration** | **19 checks pass** against Agent 2's real RunBridge |
| **Headless client smoke test** | **33 checks pass, 0 warnings** — boots `ExpressClient`, drives all 27 Fx payload kinds (plus malformed ones), lighting/snow/boss bar, NPC animation, riding rattle/FOV, headlight beam, weapon fire contract + auto-fire, dragging/weld/drop, lighting restore and spectator camera |

The runtime harness (`Engine.luau` + `Run.luau`, kept in the session scratchpad, not committed because `tests/` is
outside my ownership) mocks the engine — instances, signals, weld/Motor6D propagation, humanoid walking, raycasts
and box queries — around Lune's real CFrame/Vector3 math, loads the **actual source files**, and plays: start run →
drive → buy car while moving → board/kick/re-board → mimic boarding & nightfall mutation → drag/weld/burn → rifle,
shovel and turret kills → downed/medic revive/two-pump revive/API revive → POI ambush → dock, deliver, sell, shop,
respawn → Snowman gate → armored flatbed → Krampus → Sanctuary victory → cleanup → solo bleed-out defeat →
mid-run disconnects, plus every stretch feature. It found and fixed four real issues: a train pinned against a boss
gate with the throttle open kept burning full-rate fuel (now idles while blocked); a station the train had run far
past despawned for good, so reversing back docked at an invisible station (stations now rebuild on approach); the
boss bar only tracked the most recently spawned boss (now the nearest undefeated one); and Krampus rang for minions
before anyone arrived, so they despawned unseen (now he waits for the crew).

## Known risks (need a Studio playtest to confirm)

- **Conveyor carry** at 55 studs/s: characters ride via the chassis `AssemblyLinearVelocity`. Expect slight slip on
  sharp throttle changes; if it feels bad, set `ExpressConfig.Train.CarryMode = "ClientDelta"` (already built
  and tested).
- Anchored CFrame stepping replicates without interpolation; remote players may see the train step slightly.
- Custom enemy rigs use `RigType = R15` with an explicit `HipHeight` and non-colliding limbs — standard for custom
  rigs, but untested in Studio.
- Drag uses client network ownership + a server-created `AlignPosition` whose target the client moves locally.
- Terrain `FillBlock` per chunk (760×12×200) — watch server frame time on low-end hosts.
- Mobile aiming: tapping the screen with a tool fires at the tapped point (`Mouse.Hit`); Core's touch Fire button
  fires at the centre reticle. Both reach the same server checks.
- Two UIs share the screen (Core's HUD/panels and my toasts, boss bar, ammo readout). Check for overlaps on a phone.

## Owner steps

1. Studio playtest on `integrate/express` — follow the "First playtest script" above.
2. Decide the Ornament economy (see Pacing) and, if wanted, shorten runs.
3. Pick audio for `ExpressConfig.Sounds` (horn, furnace, rifle, shovel, explosion).
4. When happy, merge `integrate/express` into `main` (or have Agent 2 review it first).

## Stretch queue

| # | Item | State |
|---|---|---|
| 1 | Icicle Shotgun, Present Bomb, Barricade Repair / Steel Shutters | ✅ Shotgun (7 pellets, 7° spread, 6 shells; Gunner starts with it), Present Bomb (thrown physics gift, 1.5 s fuse, 18-stud falloff blast, x3; Brawler starts with them), Repair Planks (weld onto a car: +200 HP), Reinforced Steel Shutters (weld near a window: snaps over it, +120 max HP, -10% car damage each, cap -50%). All in the Supply Shop and POI/enemy loot. |
| 2 | Blizzard Whiteout, Frozen Track Blockade, Sleigh Crash Site | ✅ `World/TrackHazardService`. Whiteout: rolled every 35 s (18% day / 40% night, 90 s cooldown, never while docked), 40–70 s, `Visibility` 0.3 (client fog/snow) and ×1.5 fuel burn. Blockades: 2–3 per run, away from stations/gates; the train stops short, 3–5 Elf Zombies ambush, the crew shovels 5 pieces (≈15 swings) or clears it with one Present Bomb. Sleigh Crash Site: 1–2 per run, 2–3 guaranteed Golden Gifts, 6 heavy guards. |
| 3 | 5 passenger archetypes + 4 Mimic tells | ✅ Lost Kid; Injured Elf Engineer (+10% train speed each, cap +30%); Rich Caroler (2x JB); Hot Cocoa Vendor (heals crew within 22 studs, 4 HP/s); Lantern Grandma (1.5x Ornaments; Mimics in her car show every tell constantly). Prompts show each ability. Mimics draw 2 of 5 tells: red eye flash, backwards head glance, frost breath indoors (humans fog outdoors only), no footprints (humans leave a trail to the stop), wrong shadow. A Mimic posing as an engineer grants nothing. |
| 4 | Boss polish (Snowman boulder + slam telegraph, Krampus 2-phase siege) | ✅ `Gameplay/BossMechanics`. Snowman: snowball-boulder throws at crew 14–110 studs away (blue landing ring, 1.4 s, dodgeable), ground slam when anyone is within 16 studs (red ring, 1.2 s wind-up), enrage at 50% (+25% speed, faster throws). Krampus: phase 1 bell-ring summons (4 minions / 14 s); phase 2 below 50% — 75% damage reduction, a glowing weak point opens on his back (3x damage), 3 weak-point hits in 6 s stun him 5 s (2x damage taken), faster summons (6 / 10 s) and a telegraphed chain sweep. Boss bar now follows the nearest undefeated boss; `BossPhase` / `BossStunned` attributes published. Client draws the arcing boulder, bell burst and stun popup. |
| 5 | Client juice (rattle/sway, recoil, directional vignette, snow screen, headlight beam) | ✅ `client/Gameplay/CameraJuiceClient`: rattle + sway via `Humanoid.CameraOffset` and up to +5 FOV while riding (scaled by train speed), per-weapon recoil kick and shake (bound after the default camera), explosion shake by distance, directional damage vignette (edge facing the attacker), blizzard screen flakes + frosted edges at night/in whiteouts, and a client-side volumetric beam in front of the locomotive headlight that strengthens in fog. Muzzle flashes and pellet tracers live in WeaponClient. |
| 6 | Difficulty scaling audit + isolation edge cases | ✅ Every multiplier is wired: enemy HP / speed / damage (bosses + specials too), spawn rate (ambient, cap, POI and blockade ambush sizes, Krampus summons), Mimic rate, fuel burn, payouts (delivery, bounties, selling, Mimic bonus, boss and victory Ornaments), start wallet; Mimic mutation burst scales with enemy damage. Profiles are strictly ordered Easy < Normal < Hard < Nightmare. New hard ceiling of 45 enemies per run, forced spawns included (bosses exempt). Krampus only summons once the crew is within 160 studs. Isolation verified headlessly with two concurrent runs: no cross-run looting, driving, damage or purchases; disconnects drop held loot and the run carries on; the last player leaving ends and cleans the run; a reviver downed mid-revive cannot finish it, both get the full 15 s window (for a paid revive) and then the run ends in defeat while the other run is untouched; buying a car while moving couples cleanly. |

```text
Milestone and task: North Pole Express Agent 1 — core tasks 1-5 and stretch 1-6 all complete.
Branch / commit and active Studio test version: feat/train-world-core (mirrored to claude/kind-newton-8umuvh);
  old game on archive/old-game. No Studio run yet.
Changes made and files touched: src/server/{Train,World,Gameplay}, src/client/Gameplay, CLAUDE_HANDOFF_REPORT.md only.
How to see the change in a fresh play session: rojo build; with no ServerScriptService.Core the standalone lobby
  starts a run 5 s after joining. With Core, call RunManager.StartRun(players, {difficulty, extraCars, classMap}).
Checks run with expected and observed results: selene 0/0, stylua clean, luau-lsp strict 0 errors, rojo build +
  RequirePaths (320 requires) OK, scripts/check.sh exit 0, server harness ~197 checks, client harness 26 checks.
Known bugs and decisions that still matter: see "Known risks"; the old Gift Wrap Rush bootstrap still runs on this
  branch until Core replaces it; audio IDs empty; all art is placeholder parts.
Next task, file ownership, and done condition: Studio playtest (phone + 2-player); tune ExpressConfig from feel.
Owner steps needed: Studio playtest, audio IDs, decide whether to commit the headless harnesses to tests/.
```
