# CLAUDE_HANDOFF_REPORT — `[🎄] North Pole Express` (Agent 1: Train, World, Rescue & Combat)

Branches: `feat/train-world-core` (gameplay; mirrored to `claude/kind-newton-8umuvh`), **`integrate/express`**
(gameplay merged with Agent 2's `feat/lobby-monetization-ui` — **build and playtest this one**), `archive/old-game`
(Gift Wrap Rush snapshot). Everything is pure code; **nothing has run in Roblox Studio yet** (headless VM).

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
   Ended, Victory`. Player attributes: `ExpressRunId, ExpressClass, Downed`.
7. **`ExpressFx`** (`ReplicatedStorage.ExpressGameplay.ExpressFx`, S→C, presentation only) kinds: `Toast, Tracer,
   Shots, Swing, Explosion, Telegraph, Damage, Hitmarker, Horn, Mutate, Poof, Burn, Heal, Weld, Sold, Delivered,
   CarCoupled, Leap, CarHit, BossIntro, Swipe, Boulder, Bell, Stun`.
8. **Audio** IDs live in `ExpressConfig.Sounds` and are empty (never played) until the owner picks sounds.
9. `docs/TASKS.md`, `docs/PLAN.md` and `AGENTS.md` "Current phase" need updating for the pivot — Agent 2/owner files.

## Gameplay summary (what a run does)

- Locomotive + Caboose (2 seats) start at the Last Stop Depot, fuel 70%. Cab prompts: Throttle Up (E), Throttle
  Down (Q), Horn (H), Headlight (L), furnace "Burn Held Item" (G).
- 20 km dead-straight `+Z` track per lane, streamed in 200-stud chunks (snow terrain, ballast, sleepers, rails,
  pines, rocks, telegraph line, invisible side walls) ahead of the train and around crew on foot.
- Loot POIs every ~1.5 km (Snowed-In Cabin, Abandoned Toy Shop, Frozen Depot) with physical loot and an ambush.
- Passenger stops every 1–1.5 km (HELP sign, lantern, red flare). Stop beside them, board with the prompt. 20 % (by
  difficulty) are Mimics: red eye blink + wrong/no shadow; they mutate at nightfall or ambush at night stops.
- Safe Zones at 5 / 10 / 15 km: docking repairs the train (50 % of missing HP), heals the crew, respawns the
  eliminated, delivers passengers (+100 JB, +5 Ornaments each, × difficulty payout), Sell Pad, Supply Shop.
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
