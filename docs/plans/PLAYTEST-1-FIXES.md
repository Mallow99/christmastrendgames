# North Pole Express — playtest 1 fix plan

## Context

First friend playtest (Dec 7, 18-min video + ~40 notes). The run ended in defeat at 9.3 / 60 km. The friend found the game cluttered, too bright, untextured and hard to control. Players slide off the train, items float, you get stuck in the car geometry, the camera snaps into first person, and death leaves a broken screen. Repo: `C:\Users\poyob\Documents\Codex\2026-12-05\express-chatgpt` (live game, `main`). CutLoose is a different game and is not touched.

**Owner decisions (this session):**
- Art: real materials everywhere, plus AI meshes for the most-seen items and NPCs.
- Camera: free zoom, third person by default.
- Keep the name.
- Train: start with one **bigger sleigh**. The caboose is **always the last car** and holds the turret. Passes and classes must stay consistent.
- The owner never bought a pass. Their save has `Entitlements.ArmoredCaboose`, most likely from the dev `/pass` command, which writes test grants into the saved profile (`DevProfileCommands.luau:357-386`).

**Findings that change the fix:**
- No code kills a player for killing an NPC. The likely trigger is town ambush guards spawning on top of you (`TownService.luau:1437-1464`). That item needs a repro.
- The sack inventory already exists (Sack tool with 10 slots, `ItemDragService.luau:747-837`), but nobody is ever given it.
- "[Alt] Unlock House" is really "Unlock Mouse".

Work lands on `main` in small commits, one phase at a time. After each phase: rebuild `NorthPoleExpress.rbxl`, then the owner publishes. Every phase must pass `.\scripts\check.cmd` (stylua, selene, luau-lsp, rojo build, Lune suites).

---

## Phase 1 — Stop the run-breaking bugs

1. **Riders slide off the train.** Cars are anchored and CFramed by the server. `TrainRideClient.luau:25-61` carries the player by the car's movement each frame. Fixes:
   - Run the carry before the camera, using `RunService:BindToRenderStep` at `Enum.RenderPriority.Camera.Value - 1`, not on Heartbeat.
   - Keep the last car for up to 1.5 s while airborne, so jumps still get carried. Lengthen the ray to 14 studs.
   - Never drop a frame of movement when stepping from one car to the next: carry by the new car's movement since last frame.
   - Smooth car CFrames on the client. Interpolate the replicated chassis, or have the server publish speed and distance so the client extrapolates.
   - Extend `tests/` with a carry test. In Studio, confirm you can jump and walk end to end at FULL speed.
2. **Items float, trail the train, or slide off** (`ItemDragService.luau`):
   - Generalise `seatPresentInCar` (:365-383) to every item dropped or thrown inside a car hull: seat it on the floor, then weld.
   - Thrown items: on touching a chassis, seat and weld.
   - While the holder is aboard, add the car's velocity to the grab target (`Grab` :252-287), so held items don't lag.
   - Add colliders for `SackGift*` in `MeshLoader.PROFILES` so the gift box has collision.
3. **Stuck in the train, blocked rear, leftover ladder bars:**
   - Remove the full-width `BenchBack` (sleigh) and `PlatformRail` (caboose) colliders, and leave a 4-stud aisle gap (`MeshLoader.luau:359-400`).
   - Drop `RoofLadder` and the cab parts from the kept-visible/colliding list under a mesh (`MeshLoader.luau:35-47, 482-489`).
   - Delete or re-home the outer `LadderRung` bars (`TrainBuilder.luau:1508-1518`). Check `CabStep` (:1625-1635).
   - Add an **unstuck guard** (new, client + server):
     - Detect a root part overlapping train geometry for more than 1 s (`GetPartsInPart`), then nudge the player to the nearest car floor.
     - Add an "Unstuck" button in Options with a 10 s cooldown.
4. **Camera** (`FirstPersonClient.luau:290-401`, `default.project.json:93-95`):
   - Remove the per-frame `LockFirstPerson` and the Alt toggle.
   - Default zoom 10, range 0.5–20, so players can scroll into first person.
   - Aiming and driving must work in both views. Check `WeaponClient` raycasts from the camera.
5. **Popups block the camera** (`Ui.luau:303-320, 472`):
   - During runs the veil is `Active=false` with no `Modal` cursor unlock, so panels no longer eat right-drag and scroll.
   - Story banner and field note become non-blocking cards.
6. **Death screen:**
   - Downed: clamp the `CameraJuiceClient.luau:251` drop so the camera stays above the floor. The revive panel becomes a small bottom card, not a veil.
   - Eliminated: replace the chassis-pinned spectator (`TrainEffectsClient.luau:994-1014`) with an orbit camera that cycles living crew (Q/E or tap). Show "You rejoin at the next Safe Stop" with the distance.
7. **Frozen with no counterplay:**
   - Show a Frosted status icon with its timer.
   - Standing near the Magic Stove thaws you, as well as Hot Cocoa.
   - `GroundHoldClient`: cap 8 s → 3 s, and show "Landing…" while held.
8. **Cold on the sleigh:**
   - Whiteout exposure counts the reindeer area and the whole consist as aboard (`SurvivalTools.StepWhiteout:201-216`).
   - The frost screen overlay fades out while aboard or near the stove (`CameraJuiceClient.luau:291-318`).
9. **Test pass grants persisting:**
   - `/pass` grants become session-only: a `TestEntitlements` field that is never saved, read through `PassEntitlement`.
   - The owner runs `/pass revoke all` once on their live account.
   - Check that the QA scripts (`studio-qa depot` hasCaboose) still pass.

## Phase 2 — Train layout and driving

1. **Starting train:**
   - Start with one larger sleigh: a longer chassis and mesh (`TrainBuilder`, `MeshLoader.AUTHORED_LENGTH`) with driver seat, Magic Stove, present cargo bay and 4 passenger seats.
   - Bought cars insert **before** the caboose (`TrainController.AddCar:94-111`). The Caboose / ArmoredCaboose is always last.
   - The Starting Passenger Car pass adds exactly one car behind the sleigh.
   - Update the HUD capacity to match.
2. **Turret:**
   - The ArmoredCaboose turret mounts on the rear platform of the last car.
   - It becomes a manned seat: a player sits and aims, with no auto-aim (`TurretService.Step:202-246`). This keeps the paid pass valuable without trivialising leg 1.
   - Class-granted turrets (`ExpressConfig.luau:1225, 1368`) follow the same manned rule.
3. **Seat-based controls:**
   - Delete the 3D ThrottleUp/Down, Horn and Headlight levers (`TrainBuilder.luau:671-722`) and the always-on mobile Brake/Throttle/Horn row (`MobileControlsClient.luau:100-118`).
   - Sitting in the driver seat binds the controls (`TrainRideClient.onDriverInput:74-91`):
     - hold W/S to move a continuous throttle lever (0–100%)
     - S at a stop engages reverse after a 0.5 s hold
     - Space is the brake
     - H horn, L lights
   - On mobile, the controls (a throttle slider plus a brake button) appear only while seated.
4. **Momentum:**
   - Braking 16 → about 30, plus a full-brake rate when the brake is held. Tune so FULL → STOP takes about 3 s.
   - Throttle toasts go to the driver only.
   - All numbers live in `ExpressConfig` (:44-48).
5. **Speedometer:** replace the "SPEED n · STATE" dash text (`TrainBuilder.luau:723-775`, `TrainController.luau:635`) with an analog dial: a SurfaceGui needle in km/h, plus fuel and lever-position needles. The driver also gets a small on-screen gauge.

## Phase 3 — Readability, HUD and combat feel

1. **Fewer signs:**
   - Remove the floating price tags (`ShopShelfService.luau:401`) and the per-item name labels (`ItemFactory.luau:946`). Put name and price in the ProximityPrompt `ObjectText` / `ActionText` instead.
   - At most one sign per building.
   - Give remaining BillboardGuis `MaxDistance` of about 40.
   - Delete the duplicate across-track station shelf built on every dock (`RunManager.luau:509` → `EnsureStationShelf`).
   - Trim depot labels to the dispatch sign plus one arrow (`WorldStreamer._buildDepot:819-1093`).
   - Shrink the big centre Locomotive health bar into the dashboard.
2. **Brightness:**
   - Day brightness 2.0 → about 1.4.
   - Bloom threshold 0.95 → about 2.4 (`TrainEffectsClient.updateLighting:849-868`, `BiomeLighting`, `LobbyBuilder.setupLighting:1758`).
   - Replace decorative Neon (sell pads, counter mats, store stands, general store wall blocks) with lit non-neon materials plus small PointLights.
3. **Hide HUD:** an Options toggle and a keybind that hides every run HUD ScreenGui except toasts. Add a compact-dashboard option.
4. **Framing:**
   - "Kids" → "Passengers" in every player-visible string (HUD, mobile button, leaderboard title, quest text).
   - "Kick" → "Drop off".
   - Data keys stay unchanged.
5. **Lightning** (`LightningStormService.luau`):
   - Only target exposed players (upward ray; under a roof or inside a car is safe).
   - Draw the warning disc at floor level, relative to the car the target stands on. Lengthen it to 2.2 s, with a crackle sound.
   - The CracklingStorm banner explains lightning and cover (`DayNightService.luau:19`).
6. **Enemies visible early** (`EnemyService._ambientSpawns:630-693`):
   - A scripted first encounter about 60–90 s after departure: 2–3 weak elves running at the train from ahead, inside view.
   - Ambient spawns pick intercept points ahead of the train, not 30–90 studs to the side.
   - A minimum leg-1 density.
7. **Crouch:**
   - C or Ctrl toggles crouch: lower camera, 0.5× walk speed, crouch pose.
   - Crouching lowers the house-break "Noticed" meter gain, so it has a use.
   - Mobile button.
8. **Sack inventory:**
   - Add `Sack` to the default loadout (`ExpressConfig.luau:1440`).
   - Add an inventory panel listing the 10 slots, where tapping a slot takes the item out. It reuses Store/Unstore.
9. **"Killing inhabitants kills you":**
   - Repro in Studio: shoot town ambush guards, a mimic, and a house encounter.
   - Likely fix: ambush guards spawn at building doors with a 1.5 s telegraph and never within 8 studs of a player (`TownService.luau:1437-1464`, `EnemyService._checkAmbushes:695-726`).

## Phase 4 — Stops, shop and economy

1. **Shop sells real things** (`SafeStopBuilder.generalStore:520-530`, `ShopShelfService`):
   - Each entry shows that item's real model, using ItemFactory/WeaponFactory dressings (later the AI meshes) on shelves and racks.
   - Fuel shows as coal sacks and cans, guns hang on a wall rack.
   - The sell counter moves inside the General Store (move `sellCounter` :604 and the station sell area `SafeZoneService.luau:391`).
   - The depot outfitter uses the same displays.
2. **Safe stops on both sides of the track:**
   - Mirrored platforms. One side has store, infirmary and presents; the other has repair yard, hiring board and quest board.
   - Towns stay one-sided (`SafeZoneService.luau:186`, `SafeStopBuilder.luau:1138`).
3. **Presents:**
   - Workshop Presents restock on every dock, not once per stop (`SafeZoneService.luau:407-438`).
   - When the sack is empty, the label changes to "Restocks when you return".
   - The Present Sack stays buyable.
4. **Boards:**
   - Hiring and quest boards become grounded notice boards: posts, a small roof, paper notices (`HiredHandService._buildBoard:434`, `SideQuestService._buildBoard:270`).
   - Hands for hire stand at a table beside the board.
5. **Field notes:** raycast to the real surface and sit the note on a stump, table or crate. Remove the Neon slab and point light (`LoreNoteService.luau:18-35, 104-116`).
6. **Ragdoll remains:**
   - On enemy death, keep the body: convert Motor6Ds to BallSocketConstraints, tint it icy, and make the torso the draggable `FrozenRemains` item. This replaces the 2.2×1×1.4 block (`EnemyService.luau:573-588`, `ItemFactory.Create:918`).
   - Cap it at 6 bodies per run area for performance.
7. **Stop variety:**
   - Add 3 new place templates in `PlaceBuilder` / `RouteConfig.Places`, for example:
     - an ice-fishing camp (trade fish for fuel)
     - a reindeer stable (repair the locomotive's health)
     - an abandoned toy workshop (loot and an elite)
   - Guarantee one mid-leg Halt per leg, so no gap exceeds about 10 min (the open owner item in NEXT-STEPS step 4).

## Phase 5 — Art and life

1. **Materials pass:**
   - `BuildUtil.Part` takes a `role` (wood / metal / fabric / brick / snow / paint / brass) that maps to built-in materials plus a few MaterialVariants, made with Studio MCP `generate_material` and saved in the place.
   - Sweep the builders: TrainBuilder, SafeStopBuilder, TownService, HouseService, LobbyBuilder, WorldStreamer, PoiFactory.
   - No more default SmoothPlastic.
2. **AI meshes:**
   - Use Studio MCP `generate_mesh` for about 15 most-seen items: Hot Cocoa, coal, lantern, bandage, fuel can, present variants, rifle, shotgun, shovel, sack, crates.
   - Register the IDs in `AssetIds.Meshes`. Generalise `MeshLoader` so `ItemFactory` and `WeaponFactory` use a mesh when its ID is set, and fall back to the current dressing.
   - Give ArmoredCaboose and ArmoredFlatbed sled-style meshes so the consist matches the sleigh.
3. **NPCs:**
   - Use `generate_avatar` or HumanoidDescription rigs for Nurse, Mechanic, Tinkerer, Store Keeper, the hired-hand archetypes and passengers. Store them under `assets/Characters` through `AssetRegistry`, with idle animations.
   - `NpcBuilder` keeps the part-built body as a fallback.
4. **Dialogue:**
   - A small data-driven `DialogueService`: 3–5 lines per NPC role in `src/shared/Contracts/Dialogue.luau`, plus context lines (night, low fuel, wounded).
   - A "Talk" prompt shows a speech bubble and the service options.
   - NPCs now explain what signs used to.

## Verification

- Every commit: `.\scripts\check.cmd` green. Add or extend Lune suites for:
  - train carry and aisle colliders (`ExpressMeshBodies`)
  - item seating
  - car order (caboose last)
  - manned turret
  - throttle and brake stop time
  - safe-stop mirror (`ExpressStations`)
  - present restock
  - session-only `/pass`
- Each phase: `.\scripts\loop.cmd verify --fast --sync --qa depot`, then a Studio MCP Play Solo pass (take the Studio lease first). Drive FULL → STOP, walk front to back at speed, jump between cars, drop and throw items aboard, die and spectate, trigger a Crackling Storm with debug commands, then dock at a Safe Stop and buy and sell inside the store. Capture `screen_capture` shots next to the video frames for a before/after.
- Rebuild `C:\Users\poyob\Documents\NorthPoleExpress.rbxl`. Update `docs/TASKS.md`, `docs/PLAN.md` decisions log and the AGENTS.md handoff.
- Owner: publish after each phase, run `/pass revoke all` once, then a second friend playtest against this same note list.

---

## Addendum (Dec 8): second report from the same playtest

A second write-up of the same video (`playtest_issues_for_claude.md`, Antigravity) mostly repeats the items above. Its
additions and corrections:

- **Keep the "Lost Kid" mechanic and naming.** The players loved it ("continue human trafficking" was a compliment).
  Drop Phase 3 item 4 (no "Kids" → "Passengers" rename). Only calm the `KID DELIVERY` pad's neon (Phase 4).
- **Name:** the report suggests renaming for the sleigh-train hybrid. The owner chose to keep the name; unchanged.
- **Phase 2 additions:**
  - Runaway reverse: an accidental Reverse sent the unmanned train backwards (05:45). With no driver seated, a reverse
    throttle eases to STOP; reverse needs a held S at a stop.
  - Roof clipping (11:55–13:15, a minute stuck in the cab roof): thicker roof colliders on the part-built cars, on top
    of the Phase 1 unstuck.
  - Turret beams pass through the cab and crew: shots start at the barrel and need line of sight.
  - No free turret at the start: the turret only comes from the Armored Caboose pass (manned, at the rear) or later
    purchases. Class starting turrets follow the manned rule.
- **Phase 3 additions:**
  - Lightning: a 1.5–2 s ground ring plus crackle before each strike, and lightning rods visibly arc the strike away.
  - Stove warmth: a "Warming up by the Magic Stove" cue (the thaw itself landed in Phase 1).
  - Black jagged shape across the top of the sky during runs (00:40, 01:18, 03:45, 13:45): find the high geometry,
    cloud layer or horizon wall responsible and fix its material or fog.
  - Lobby: the Advent popup opened on top of the Run Summary (15:20). Queue it until the summary closes.
  - "Hitting a house inhabitant kills you" (14:55–15:20) happened inside a house: start the repro with
    `HouseService` getting caught (fine plus ambush, ~:1040-1098).
- **Phase 4 additions:** remove the exposed outside counter (the duplicate station shelf from `RunManager` docking,
  moved here from Phase 3); make the shopkeepers talk and interact; Armory/Gunsmith and Fuel Depot alongside the
  General Store; Workshop Presents at every Safe Stop, every time; more POI types (frozen trainwreck, watchtower,
  bandit camp, logging mill, mine, lodge).
