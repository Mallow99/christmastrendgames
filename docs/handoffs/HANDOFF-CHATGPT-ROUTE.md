# Route Overhaul Spec & Resume Checklist (Claude's Lane) — 60 km, Variants, Enemies, Quests & 2-Hour Pacing

**Prepared:** 2026-12-01  
**Owner lane:** **Claude** resumes this 60 km route/world/enemy/quest branch when usage resets (so none of its completed Tasks 2–3 are remade).  
**Parallel lane:** **ChatGPT** is executing `docs/handoffs/HANDOFF-CHATGPT-BETA.md` (22-class lobby sync, story/lore notes, weapons/tools, new train cars, community/Discord hooks, and Wiki/Trello exporter) in non-overlapping files.  
**Base branch:** `integrate/express` (base `7cd4506`, combining `claude/dreamy-faraday-w991gx` `a8eb1f2` and `feat/train-world-core` `f6d8c05`)  
**Previous Claude session:** `https://claude.ai/code/cshk_017CZHfaunzKShbdxP2MJ2AKDnVQ5NQVQ4HcSD3bjR8YFZ`

> **Status (2026-12-01 15:22 CT, Claude): Tasks 1–6 are done and merged into `integrate/express`** from
> `claude/dreamy-faraday-w991gx`. The full reference is `docs/ROUTE.md`. Differences from the plan below: stations
> sit at 8 / 18 / 28 / 40 / 50 km (leg 1 is 8 km, leg 4 is 12 km), the Snowman is at 17.7 km, and the leg 2–5
> variants are listed in `docs/ROUTE.md`. Still open, for ChatGPT's lane (shared files I left alone):
> `GameConfig.RouteDistanceKm = 60`, StoryBannerClient milestones, HudClient fields. See
> `board/messages/2026-12-01-1522-claude-to-chatgpt-60km-route-landed.md`.

---

## Step 0 — Do NOT Remake Claude's Work (Check for Pushed WIP First!)

Before writing code, check whether the owner has pushed Claude's in-progress 60 km branch from the session above:

```bash
git fetch --all
git branch -a
git log --oneline --all --graph -n 20
```

- **If Claude's WIP branch IS pushed** (look for commits newer than `a8eb1f2` / `7cd4506` mentioning 60 km, 6 legs, leg variants, themed safe zones, or Nutcracker King):
  1. Branch off or continue directly from that WIP branch.
  2. Audit what is already finished vs. half-finished — in Claude's last screenshot, **Task 2 (Biome scenery + unique places for all variants)** and **Task 3 (Themed safe zones per leg variant)** were marked complete, while **Task 1 (60 km spine / route generator)** and **Task 4 (Enemy roster, danger ramp, elites, Nutcracker King)** were in progress, and **Tasks 5 & 6** were not started.
  3. **Keep Claude's finished biome/POI/safe-zone code** — fix any broken references or strict Luau issues, then complete the remaining tasks cleanly.
- **If Claude's WIP branch is NOT pushed yet** (as of Dec 1 19:27 UTC, `origin/claude/dreamy-faraday-w991gx` is still at the old 20 km / 4 fixed legs commit `a8eb1f2`):
  - Ask the owner to push Claude's WIP branch from the session URL above if they still have it open, **or** proceed cleanly from `integrate/express` across Tasks 1–6 below.

> Also note: `origin/feat/lobby-monetization-ui` (`87cf5cb`) has 5 newer lobby commits (Midnight Dream Town lighting, music, Train Shop Conductor NPC, Elf NPC, Donation Spot, auto-depart countdown). Keep `integrate/express` compatible with it (and merge it when the owner gives the green light).

---

## Owner's Exact Requirements (from the Claude Session)

1. **~2-hour full run pacing** ("more like 2 hours, maybe a bit longer or a bit shorter") — **easy/forgiving beginning, skill-demanding endgame**.
2. **Spine with rolled leg variants** — between the start and the end, middle legs roll from multiple biome options per run (e.g., Frozen Lakes vs. Frosted Caverns vs. Winter Wonderland, etc.), and **each variant has its own unique randomizable places (POIs)** in addition to core POIs.
3. **Themed Safe Zones per leg variant** — safe spots look and feel distinct depending on which leg/variant the crew is in.
4. **Full enemy roster + progressive danger ramp + elites + mid/late bosses** (including the **Nutcracker King**).
5. **In-run Side Quests**, **unique Hired Hands** you can recruit for the run, and **really rare finds** (like a rare vault).
6. **Fuel system & Day/Night system** retuned for the 2-hour 60 km run (both already exist in `TrainController.luau` and `DayNightService.luau` — tune and deepen them, do not duplicate them).
7. **Wiki / Trello readiness** (see `docs/BETA-ROADMAP.md`) — every biome variant, unique POI, enemy, elite affix, boss, hired hand, side quest, rare find, item, and weapon should have clean, named definitions in `ExpressConfig.luau` so the whole game can be documented on a community Trello / Wiki.

---

## What Already Exists on `integrate/express` (`7cd4506`)

Do not rebuild these from scratch; extend and retune them:

| System | Existing File(s) | Current State (20 km) |
|---|---|---|
| Route spine & slot rolling | `src/server/World/RouteGenerator.luau`, `src/server/Gameplay/ExpressConfig.luau` | 20 km, 4 fixed legs, deterministic seed rolling + per-leg/global `Limits`, `varyLoot`. |
| Streaming & biome props | `src/server/World/WorldStreamer.luau` | Chunk streaming, terrain `FillBlock`, rails, telegraph poles, pines, rocks, frozen ponds, cliffs, dead trees, lanterns, leg signs. |
| Safe Zones & Shop | `src/server/World/SafeZoneService.luau` | Stations at 5/10/15 km + 20 km Sanctuary; Sell Pad, Kid Delivery Zone, Supply Shop kiosk, Present Pile, docking repair/heal/respawn. |
| POIs & Hazards | `src/server/World/PoiFactory.luau`, `src/server/World/TrackHazardService.luau` | `SnowedInCabin`, `AbandonedToyShop`, `FrozenDepot`, `SleighCrashSite`, whiteouts (biome-scaled), track blockades. |
| Houses & Present Delivery | `src/server/World/HouseService.luau`, `src/server/Gameplay/PresentService.luau` | Roadside cottages with night-owl stealth / chimney throws / Present Cannon. |
| Day / Night | `src/server/World/DayNightService.luau`, `src/client/Gameplay/TrainEffectsClient.luau` | 3 min day / 2 min night cycle, per-run folder attributes, client lighting/snow/fog. |
| Fuel & Train | `src/server/Train/TrainController.luau`, `TrainBuilder.luau`, `ExtraCarManager.luau`, `RecoveryService.luau` | Throttle states, fuel burn by throttle/night/whiteout, furnace stoking, emergency coal drops, cowcatcher plow, horn scare. |
| Enemies & Bosses | `src/server/Gameplay/EnemyService.luau`, `BossService.luau`, `BossMechanics.luau`, `NpcBuilder.luau` | 4 regular enemies (`ElfZombie`, `FrostWalker`, `Nutcracker`, `MimicHorror`) + 2 bosses (`AbominableSnowman`, `Krampus` 2-phase with weak point & stun). |
| Rescued Passengers | `src/server/Gameplay/PassengerRescueService.luau` | 5 temporary rider archetypes + 5 Mimic visual tells (leave at their destination station). |
| Classes | `src/server/Gameplay/ExpressConfig.luau` vs `src/shared/Contracts/ClassConfig.luau` | **22 elf classes across 6 rarities** in `ExpressConfig` (only 6 exposed in lobby `ClassConfig` so far — see `docs/BETA-ROADMAP.md`). |
| Client HUD & Debug | `src/client/UI/HudClient.luau`, `StoryBannerClient.luau`, `TrainEffectsClient.luau`, `src/server/Gameplay/DebugCommands.luau` | HUD distance/fuel/speed/time/passengers/bucks, story milestones, boss bar, `/km`, `/leg`, `/route`, `/boss`, etc. |
| Verification | `scripts/check.sh`, `tests/ExpressRoute.luau`, `tests/ExpressPacing.luau`, `tests/ExpressRun.luau` | Selene, StyLua, Wally, strict `luau-lsp`, `rojo build`, 48+ Lune test suites + Monte Carlo pacing sim. |

---

## Remaining Work Checklist (Tasks 1–6)

### Task 1 — Spine: 60 km, 6 Legs, Variant Legs, Danger Ramp, Route Generator
- Update `ExpressConfig.Track` (`FinishZ = 60000`, `EndZ = 60180`) and `src/shared/Contracts/GameConfig.luau` (`RouteDistanceKm = 60`).
- Define **6 legs × 10 km**:
  - Leg 1 (`0–10 km`): Fixed onboarding leg (*Pinewood Foothills* — gentle, fixed first stop & cabin, 0 blockades, 0 elites).
  - Legs 2–5 (`10–50 km`): Each leg defines **2–3 named biome variants**; `RouteGenerator.Generate(seed)` picks one variant per leg deterministically from the seed, uses that variant's `Biome`, `StationName`/`StationTheme`, `Rolls` (including its variant-exclusive POIs), and `Limits`.
  - Leg 6 (`50–60 km`): Endgame gauntlet (*Krampus's Blackwood* — highest danger ramp, culminating in Krampus at `59.7 km` and Sanctuary at `60.0 km`).
- Add a per-leg `Danger` block (enemy HP/damage/speed/spawn multipliers, elite chance, night intensity) so Leg 1 is welcoming and Legs 5–6 genuinely test crew skill.
- Publish `RouteLeg`, `RouteLegCount`, `RouteLegName`, `RouteVariant`, `RouteBiome`, `RouteDanger` on `run.folder`.
- Update `HouseService.luau` spacing/jitter to stay balanced across 60 km without overlapping stations, bosses, or rare finds.

### Task 2 — Biome Scenery + Unique Places for All Variants *(check if already done on Claude's WIP branch)*
- Give every variant its own `BiomeDef` in `ExpressConfig.Biomes` and distinct prop builders in `WorldStreamer.luau` (e.g., crystal arches/stalagmites, giant candy canes/fairy lights, glacier spires, snowed-in clockwork gears, aurora monoliths, burnt deadwoods).
- Add **2+ unique POIs per variant** in `PoiFactory.luau` following the existing `PoiLayout` (`model`, `lootPoints`, `guardPoints`, `guards`) contract, registered in `ExpressConfig.Poi.Kinds` and `RouteGenerator` category maps.

### Task 3 — Themed Safe Zones per Leg Variant *(check if already done on Claude's WIP branch)*
- Replace the static 3-station list with 5 leg-end Safe Zones (`10, 20, 30, 40, 50 km`) whose names, color palettes, archway/signage, lighting, and centerpiece props match the **rolled variant of the leg**.
- Preserve all functional zones (Platform, Sell Pad, Kid Delivery Zone, Supply Shop kiosk, Present Pile, `SafeRadius`) and add anchors for the **Hired Hand Post** and **Quest Board**.

### Task 4 — Enemy Roster, Danger Ramp, Elites, Nutcracker King Boss
- Expand `ExpressConfig.Enemies` and `EnemyService.luau` from 4 regular enemies to **8–10 distinct archetypes** (e.g., `FrostHound` pack leaper, `GingerbreadGolem` armored heavy, `IcicleSniper` long-range chiller, `SapperElf` explosive car/turret attacker, `BlizzardWraith` fast frost-aura flanker) with biome-specific spawn weights and leg-gated unlocks.
- Apply the per-leg **danger ramp** in `EnemyService.Spawn` and ambient spawn cadence.
- Implement **Elite promotion** (from Leg 2 onward, scaling into Leg 6): scaled rig, glowing crown/aura, elite affix (`Armored`, `Frenzied`, `Frostbitten`), higher HP/damage, guaranteed bonus Bucks + loot drop, distinct nametag.
- Add **Nutcracker King** as the Leg 4 (`39.7 km`) boss in `BossService.luau` + `BossMechanics.luau` (with Abominable Snowman at `19.7 km` and Krampus at `59.7 km`):
  - Custom royal gate/arena, telegraphed **Clockwork Volley**, **Royal Charge / Stomp**, **Nutcracker Guard** summons, and a **Phase 2 Wind-Up Key weak point** with stagger window + ammo drops so crews don't run dry.

### Task 5 — Hired Hands, In-Run Side Quests, Really Rare Finds
- **Hired Hands (`src/server/Gameplay/HiredHandService.luau`):**
  - Distinct from temporary rescued passengers: Hired Hands stay aboard for the **entire run** (cap: e.g., 3 active per train).
  - Recruitable at Safe Zone Hired Hand Posts (for Jingle Bucks) or rescued from rare roadside camps.
  - Suggested 5 unique specialists:
    1. *Coal Stoker* — auto-feeds carried coal/wood into the furnace when fuel drops low.
    2. *Roof Sharpshooter* — fires at nearby enemies from the train roof/flatbed.
    3. *Rail Tinkerer* — passively repairs damaged train cars over time.
    4. *Quartermaster* — boosts loot sell value and highlights nearby Mimics / Rare Finds.
    5. *Tundra Medic* — gentle onboard heal aura + faster revives.
  - If knocked out, they recover at the next Safe Zone (so hiring feels rewarding, not punishing).
- **In-Run Side Quests (`src/server/Gameplay/SideQuestService.luau`):**
  - Distinct from lobby daily quests (`QuestConfig.luau`): offered at each Safe Zone Quest Board (1 active per leg) or roadside triggers.
  - 5+ quest types: *Elite Bounty Hunt*, *Clear Variant Outpost*, *Fragile Express Delivery to Next Station*, *Night Watch (survive a night without a car breach)*, *Salvage Run*.
  - Rewards: Jingle Bucks, Ornaments, rare supplies, or a discounted/free Hired Hand. Replicate active quest state via `run.folder` attributes for the HUD tracker.
- **Really Rare Finds (`Rare` / `Mythic` route slots, 1–2 per 60 km run, no duplicates per run):**
  - *Santa's Lost Vault* — timed vault breach prompt with elite guard wave → Golden Gifts, high-tier weapon/gear, Starlight Coal, bonus Ornaments.
  - *Gilded Steam Wreck* — derailed luxury engine with Starlight Coal, Steel Shutters/Repair Planks, high-value relics.
  - *Aurora Shrine* — restores train/crew health, calms whiteouts temporarily, grants Golden Gift + Ornaments.

### Task 6 — Fuel / Day-Night Retune, 2h Pacing, Client Tracker, Docs & Merge
- **Fuel retune:** Tune `ExpressConfig.Train.Speeds`, `ExpressConfig.Fuel`, and add high-grade fuel (*Starlight Coal* from depots/rare finds) so 60 km fuel management stays engaging without unfair softlocks.
- **Day/Night retune:** Tune `ExpressConfig.Cycle` for a ~2-hour run, add leg-scaled night intensity, and add biome-aware fog/tint/snow transitions in `TrainEffectsClient.luau`.
- **Client tracker & debug tools:**
  - Update `RunManager` HUD payload, `HudClient.luau`, `StoryBannerClient.luau` (update milestones from 0/5/10/15/20 km → 0/10/20/30/40/50/60 km!), and `TrainEffectsClient.luau` to show: 60 km progress, `Leg X/6 · <Variant Name>`, active Side Quest objective/progress, Hired Hand roster count, and all 3 Boss bars.
  - Update `DebugCommands.luau`: `/km <0-60>`, `/leg <1-6>`, `/boss snowman|nutcracker|krampus`, `/route`, plus `/quest`, `/hire`, `/rare`.
- **Tests & Pacing Sim:**
  - Update `tests/ExpressRoute.luau` (3,000+ seeds validating 60 km, 6 legs, variant rolling, per-leg/global limits, rare finds, safe-zone/boss clearances).
  - Update `tests/ExpressPacing.luau` (verify **~110–130 min (~2h) median full run**, fair Leg 1, skill-demanding Leg 5–6, healthy fuel/economy across Normal/Hard/Nightmare).
  - Update `tests/ExpressRun.luau` and `tests/ExpressBridge.luau`, plus add tests covering Elites, Nutcracker King, Hired Hands, Side Quests, and Rare Finds.
- **Docs & Full Check:**
  - Update `docs/ROUTE.md` with the 60 km / 6-leg / variant table and new pacing report.
  - Run `bash scripts/check.sh` — **Selene, StyLua, Wally, strict `luau-lsp`, `rojo build`, and all Lune tests must pass with 0 errors**.
  - Merge cleanly into `integrate/express` and leave a handoff note.

---

## Hard Repo Rules Reminder

- `--!strict` at the top of every Luau script; StyLua formatting (tabs, 110 cols, double quotes); Selene clean.
- Modern Roblox APIs only (`task.wait`/`task.spawn`/`task.delay`, no `wait()`/`spawn()`, no `BodyVelocity`/`BodyGyro`).
- **Placeholder art only** (`Placeholder = true` on generated models, built-in materials) until the owner provides final art.
- Server owns all state, payouts, drops, quest completion, and boss/enemy authority. Clients only render and send requests.
- Never create/edit/delete Roblox gamepasses/products or publish places via Open Cloud / MCP.
- Always run `bash scripts/check.sh` before committing.
