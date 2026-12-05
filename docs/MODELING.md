# MODELING

How North Pole Express gets real models, animation and lighting. This turns a friend's Roblox R&D pack (shared with the owner on Dec 2, 2026) into rules for this repo. The pack is private, so this repo keeps only the lessons, written in our own words; the raw pack stays on the owner's Drive. The rules here sit on top of `docs/ASSETS.md` (art is replaceable, code reaches it through `AssetRegistry`, every stand-in carries `Placeholder = true`). The owner's Nov 30 direction still holds: **models stay placeholders until the owner signs off on the visual design**. This document covers how to build the real ones once they do.

Tools referenced here are in `tools/anim/`, `tools/rbx/` and `tools/upload/` (see `docs/TOOLS.md` → "Art and animation tools").

## 0. Where we are (Dec 2, 2026, checked in code; updated after the NPC pass the same day)

| Area | Today | Source |
|---|---|---|
| Meshes | **None yet.** Enemy bodies are now detailed part-built costumes (§7). Every visual is Parts built in code (`NpcBuilder`, `PlaceBuilder`, `PoiFactory`, `HouseService`, `TrainController`...) or Rojo `.model.json` greyboxes from `tools/greybox/`. | `grep MeshPart src` → 0 |
| Animation | **33 generated clips** (`src/shared/Anim/NpcClips.luau`) played by the client `NpcAnimator` into `Motor6D.Transform`. Still no uploaded `AnimationId`s, on purpose (§7). | `tools/anim/express_clips.py` |
| NPC rig | **Stock R6 joint frames** (option A below, done Dec 2), scaled by the `RigScale` attribute. The Humanoid is still labelled `R15`; nothing plays Roblox animations on it, so that label has no effect. | `NpcBuilder.Joints` |
| Lighting | Per-biome presets (14 biomes) blended on the client over the day/night cycle (§3). | `src/shared/Config/BiomeLighting.luau` |
| Offline renders | `tools/marketing/render_store_art.py` already drives Blender's `bpy` for store art. | `tools/marketing/` |

## 1. Rig decision (made Dec 2: option A)

Standard R6 clips (Roblox's Animation Editor, Blender R6 rigs, `tools/anim/r6min.py`) store each pose as a `Motor6D.Transform` **in stock R6 joint space**. Our NPC joints use different `C0`/`C1` frames, so a standard clip would twist every limb the wrong way.

| Option | What it takes | Result |
|---|---|---|
| **A. Give `NpcBuilder` stock R6 joint frames** (recommended) | Rebuild the six `Motor6D`s with the stock R6 `C0`/`C1` (positions scaled by the NPC's `scale`); rewrite the current procedural swings in that frame; keep the same part names. One focused commit plus a test that builds a rig and checks joint frames. | Enemies, bosses and passengers can play real `KeyframeSequence`s: generated in Python, hand-keyed in Studio, or polished in Blender. Every tool and number in §4 applies unchanged. |
| B. Keep the current frames | Convert each clip per joint: `T_ours = (C0_ours⁻¹ · C0_stock) · T_stock · (C1_stock⁻¹ · C1_ours)`. Clips would no longer open cleanly in Roblox's Animation Editor. | It works, but every tool needs a conversion step, and hand-keying in Studio fights it. |

Stock R6 frames (row-major rotation; `Part1.CFrame = Part0.CFrame * C0 * Transform * C1:Inverse()`):

| Joint (Part1) | Parent | C0 position · rotation | C1 position · rotation |
|---|---|---|---|
| RootJoint (Torso) | HumanoidRootPart | (0, 0, 0) · (−1,0,0, 0,0,1, 0,1,0) | (0, 0, 0) · same |
| Neck (Head) | Torso | (0, 1, 0) · (−1,0,0, 0,0,1, 0,1,0) | (0, −0.5, 0) · same |
| Right Shoulder (Right Arm) | Torso | (1, 0.5, 0) · (0,0,1, 0,1,0, −1,0,0) | (−0.5, 0.5, 0) · same |
| Left Shoulder (Left Arm) | Torso | (−1, 0.5, 0) · (0,0,−1, 0,1,0, 1,0,0) | (0.5, 0.5, 0) · same |
| Right Hip (Right Leg) | Torso | (1, −1, 0) · (0,0,1, 0,1,0, −1,0,0) | (0.5, 1, 0) · same |
| Left Hip (Left Leg) | Torso | (−1, −1, 0) · (0,0,−1, 0,1,0, 1,0,0) | (−0.5, 1, 0) · same |

Torso 2×2×1, arms and legs 1×2×1; the HumanoidRootPart sits 3 studs above the floor, and clips set `AuthoredHipHeight = 2`. Bosses at other scales multiply the positions by the scale.

Player avatars are a separate question. They follow the experience's Avatar Settings (owner, Creator Hub), not `NpcBuilder`. If the game ever plays custom clips on players, set the avatar type to match the clips (R6 Only plus the Standard R6 pack, or R15). A place that silently reverts to R15 on publish loses all R6 walk animations; this happened twice in the friend's projects.

## 2. Meshes: the pipeline that works

Python builds the shape from layout data, Blender exports it, Studio imports it once, and a placer script puts copies where the layout says. Layout data lives in git; meshes are rebuilt from it.

1. **Describe the model as data** in a Python builder (boxes, cylinders and bevels with material slots, or a `bpy` script). Same idea as our `tools/greybox/kit.py`, but the output is a mesh instead of `.model.json` Parts.
2. **Render a preview offline** before anything goes to Studio: a contact sheet from three-quarter, side and top views, at the same camera every time. The friend's prop sheets (pistol, camera, rail tool, battery packs) are renders like this, made before anything was imported.
3. **Export FBX** from Blender:
   - Apply all transforms (Ctrl+A → All Transforms) and set Apply Scalings to **FBX Unit Scale**. Unapplied transforms are the usual cause of wrong scale or facing.
   - Triangulate yourself so curved faces don't flip on import.
   - Rigged exports: untick **Add Leaf Bones**.
4. **Import in Studio** (owner step) with the 3D Importer. Re-importing a changed file updates the existing instances in place.
5. **Correct the import turn.** The friend's town came in with every mesh turned **180° about its own centre** (Blender writes FBX axis metadata that Studio reads the other way), so buildings faced backwards and windows floated off walls. Their placer stores `importYaw = 180` in the layout and turns each mesh back. Check the first import of any new mesh against its layout before importing the rest.
6. **Place from the layout**, never by hand. Studio's command bar caches `require`d modules, so clone the layout module before re-running the placer, or it keeps placing the old layout.
7. **Upload under the experience's owner** (group vs user), then wire the ids into `AssetRegistry` or the kind's config. Animations and sounds uploaded under the wrong owner work in Studio and silently fail in live servers.

### Budgets and settings

| Rule | Number or setting | Why |
|---|---|---|
| Triangles per mesh | ≤ 20,000 (Studio decimates above that) | Split big shells yourself so you control the result. |
| Scene budget | < 1,000 draw calls and < 1M triangles on a low-end phone (aim < 500 draws) | Most players are on phones. |
| Mesh reuse | Upload each mesh **once** and reuse its id | Four uploads of the same mesh are four draw calls; one id batches. |
| Textures | Large visible textures ≤ 512², small props ≤ 256² | Memory scales with pixel count (1024² = 4 × 512²). |
| Look | **No baked textures on big meshes.** Use tiling `MaterialVariant`s (colour, normal, roughness, metalness) with `StudsPerTile`, tinted by part `Color` | One texture set serves thousands of parts. The friend's reference city used 129 variants and only 31 SurfaceAppearances across 4,633 meshes. |
| UVs | Generate at **one fixed world scale** (for example 1 UV tile = 15 studs) | On MeshParts the mesh's UVs set the tiling, so a fixed scale makes snow, wood and brick match across models. |
| Collision | `CollisionFidelity` Box or Hull on decor; invisible box hulls for walkable shells | Studio builds expensive precise collision otherwise. **Set it after parenting**: Studio ignored the friend's setting on unparented parts and players walked on a hall's roof. |
| Shadows | `CastShadow` off on small details (lamps, trims, vents, ornaments); on for shells | Big saving under Future lighting. |
| Render fidelity | `Performance` on repeated detail, `Precise` on hero pieces | LOD where nobody looks closely. |
| Queries | `CanQuery` and `CanTouch` off on decoration | Raycasts and touch checks skip it. |
| Grid | One modular grid and one pivot rule for every kit piece (Roblox's city kit uses 7.5-stud modules with 45° snaps) | Pieces snap without gaps. |
| Lit windows and signs | Neon panels just inside the glass plus Bloom threshold ≈ 2.4; real lights only for lamps and interiors | Lit windows cost nearly nothing. The reference city had ~150 lights against 1,060 Neon parts. |

### Building the world from few designs

- **Few unique models, many copies:** about six base designs per area, each placed 5–14 times, turned and recoloured. Combine meshes on copies that never change, to cut instance count.
- **Detail lives in the first 15 studs.** Players look at ground level, so pack props, doors, signs and lights there; above that, shells and windows only.
- **Procedural buildings:** split each facade into floors (about 9 studs) and bays (about 4.5 studs). The ground floor is 1.5–2 floors tall with doors and shop fronts. Use one window-strip mesh per facade per floor band, in lit and dark versions picked by seed (55–60% lit). Write attachment sockets into the layout for details (lamps, wreaths, chimneys, signs) so the placer fills them with prefabs.
- **Ambient life is cheap:** steam vents, chimney smoke, sparks and a few beams (power lines, garlands) make a street feel inhabited.

### Express targets (once the owner approves a style)

These come from the run's own content, in rough order of how often a player sees them:

1. **The locomotive and train cars** (seen 100% of the run). Hero meshes, Precise fidelity, one `MaterialVariant` set (painted metal, brass, wood).
2. **Enemy and boss bodies** on the stock R6 rig from §1: Abominable Snowman, Nutcracker King, Krampus, then the common enemies. Bodies can be meshes welded to the six R6 parts, so the rig and animations stay the same.
3. **Station and safe-zone kits** per biome: platform, sign, lamp and fence pieces on one grid.
4. **Trackside props** (trees, rocks, ice, houses): few designs, many copies, Box collision, no shadows on small ones.
5. **Presents and loot** (the `ItemFactory` shapes): small, many copies, recoloured by part `Color`.

## 3. Lighting and atmosphere per biome

The friend's best lighting lesson came from studying how a polished open-world game handles it. Area lighting there is **data, tweened on the client**, not one global setup.

- **Presets as data.** Keep one table per area (and per state such as night or blizzard): Ambient, OutdoorAmbient, Brightness, ColorShift_Top, Atmosphere Density/Offset/Color/Decay/Haze/Glare. A client script tweens Lighting to the preset over about 5 s (Cubic Out) when the train enters the area. Lighting changed from a LocalScript only affects that player.
- **States are pre-built effects.** Keep named, disabled effects in Lighting (`LowHealth` tint, `ImpactFrame` one-frame flash, `Blizzard` haze) and toggle or tween them. Never create effects at runtime.
- **Night is cold and blue, not dark.** Their night presets *raise* Brightness to about 2 and use a saturated blue Ambient, so scenes stay readable and warm lights pop against the cool base. Darkness alone doesn't make a scene moody; the contrast between warm light and a cool base does.
- **Atmosphere `Decay` is a second colour.** Haze fades from `Color` near the camera to `Decay` far away, so distant scenery dissolves into a tint (cyan at night, white in a blizzard). Haze also hides pop-in.
- **Interiors and caves cut Brightness but keep Ambient.** Frosted Caves should drop Brightness to around 0.35 rather than going pitch black.
- **High Bloom threshold (~2.4).** Only Neon and bright lights bloom; snow and walls never glow.
- **Events get a full preset**, not a filter: a Krampus gate or a Nightmare run recolours everything.

Express mapping (built Dec 2): `src/shared/Config/BiomeLighting.luau` holds one preset per `RouteConfig` biome (Ambient, OutdoorAmbient, ColorShift_Top, Atmosphere Color and Decay, a Brightness multiplier and a density offset). `TrainEffectsClient` reads the run folder's `RouteBiome` attribute and drifts toward the preset over about 4 s; at night it mixes 60% toward a cold blue base, and night Brightness rose from 0.6 to 1.05 so scenes stay readable. Still to do: boss-gate and blizzard presets as named states.

## 4. Animation

### The quality bar, in numbers

Generated animation usually fails the same way: the arm path is fine, the body stays stiff, and the strike reads as arm-waving. The friend measured hand-keyed combat clips from a published game against their first generated ones:

| Measure | Hand-keyed hits | Naive generated | Target |
|---|---|---|---|
| Peak torso speed on a strike | 2,000–3,600 °/s | 160–510 °/s | **≥ 1,500 °/s** |
| Hip travel toward the strike | 0.7–1.4 studs | 0 | **0.5–1.5 studs**, dropping 0.2–0.4 at contact |
| Leg involvement | 60–93° | ~26° | **40–90°**: front leg bends, back leg drives |
| Torso twist at contact | 60–140° | small | **≥ 40°** |
| Head | steadies on the target | rides the torso | turns −0.4 to −0.7 × torso twist |

### Ten rules

1. **The body throws the blow; the arm delivers it.** Hips move first, the chest a frame later, the arm peaks 2–4 frames after that, and the head steadies early.
2. **Interpolate angles, not points.** Key each joint as named angles (lean, twist, raise, spread...) and interpolate the numbers, so limb ends sweep arcs. Solving each frame to a target point gives straight, mechanical lines. Keep IK for one job: putting a held weapon where it must go.
3. **Arrive with speed.** Never ease *into* a contact: easing to zero at the hit is a dead stop that reads as a pop. Use a snap (cubic out) into the cocked pose and a settle (small overshoot, about 0.12) out of the hit.
4. **Nothing parks.** Held keys keep creeping a few percent toward the next pose; a frozen statue mid-clip looks broken.
5. **Players are fast, enemies telegraph.** Player attacks get 0–3 frames of anticipation at 30 fps; enemy attacks get a long, readable wind-up, because enemies must be fair to dodge.
6. **R6 has no knees or elbows.** Depth comes from splitting the feet front and back, not spreading them wide. Fake an elbow by angling the arm and sliding the shoulder a little (≤ 0.9 studs).
7. **Legs hang from a pelvis.** The pelvis takes about 35% of the torso's twist and only 10% of its lean; then the leg slides straight down until the sole touches the floor. Grounding never changes the leg's angle.
8. **Overlap kills twinning.** Torso leads by 1 frame, the head trails by 1–2, and the free arm trails by 1–2. Drop the leads on looping clips or the seam breaks.
9. **Upper-body clips leave the legs unkeyed**, so walking during an attack doesn't become a sliding statue.
10. **Measure every clip, and look at it.** Pops, foot sinking, hip gaps and loop seams can all be computed; a contact sheet catches wrong intent.

### Timing

- An attack is anticipation → active → recovery. A typical 25-frame (30 fps) breakdown: anticipation 1–4, active 6–8, hold 8–13, recovery 13–25, with cancels from frame 13.
- The friend's strike spine at 60 fps: **guard (0) → chamber (4, linear) → cocked (7, snap) → hit (10, settle 0.12) → follow (18, recover 0.10) → guard (30)**. The hit lands about a third of the way in. Heavy weapons: hips go earlier, chest and arms trail more, longer hold after contact.
- Bake at **60 fps** with Linear easing on every frame (the smoothness lives in the spacing). Measured hand-keyed work looks the same: 99% Linear keys every 1–4 frames. If you write sparse keys instead, remember Roblox applies a Pose's easing to the tween *from* that keyframe, so the brake goes on the key before contact.
- Reference blows decay geometrically through the follow-through (33 → 9 → 4 → 2 → 1 °/frame) instead of braking to zero.

### Locomotion (if NPCs get walk cycles)

- One phase value per frame over a two-step cycle; right foot contacts at 0.25, left at 0.75. Hips are lowest at contact and highest at passing.
- Walk cycle 56 frames, run 36 at 60 fps; playback rate 1.0 at WalkSpeed 16 (walk) and 26 (run), scaled with speed so feet don't skate. Legs about ±50° cover 16 studs/s.
- Run torso drop stays 0.06–0.30 studs below standing; a 0.6-stud drop was rejected in playtests as "shrinking". Swing-foot lift ≤ 0.16 studs (no knee).

| Clip (measured references) | Torso lean | Legs | Arms | Bob | Length |
|---|---|---|---|---|---|
| Walk | 8–11° | −35..+55° | ±20–29° | 0.10–0.25 | 0.833 s |
| Run | 18–24° | −58..+80° | −37..+122°, forward arm high | 0.25–0.34 | 0.633 s |
| Idle | small | splay 6–10° | 2–7° | tiny | 1.883 s |
| Land | dips 15–33° | | | 0.32–0.39 dip | 0.167 s |

### The audit (flag as a bug)

| Check | Flag when |
|---|---|
| Joint pop | a part turns > 20°/frame and > 2.2× its neighbours, or > 90°/frame, outside the strike window |
| Slide pop | a socket moves > 0.5 studs in a frame |
| Socket gap | arm offset > 1.0, leg > 1.5, head > 0.15 studs |
| Feet | on grounded frames, a sole below −0.04 (dig) or the lower sole above +0.04 (hover) |
| Legs | centre lines < 0.75 studs apart, or crossing seen from front or side |
| Thigh / hip | thigh inside the torso > 0.025 beyond a 0.25 seam; leg top > 0.08 below the torso |
| Loop seam | last frame doesn't meet the first in pose and speed |
| Weapon (held) | axis snaps > 18°/frame (and > 2.4× neighbours), rolls > 40° in a frame, or clips the body by > 0.15 |

`tools/anim/r6min.py` runs the pop and feet checks; `tools/anim/measure_r6.py` reports angles, speeds, leads and twinning for any `.rbxmx` clip (including hand-keyed ones, so the owner's references can be measured too).

### In the game

- **Registry, not hard-coded ids:** one module maps clip name → `{id, priority, looped, speedRef}`; code asks for clips by name.
- **One track per Animator:** load once, cache, reuse. Calling `LoadAnimation` on every play leaks toward the 256-track limit.
- **Preload** clips, sounds and textures with `ContentProvider:PreloadAsync`, or the first play starts late.
- **Wait for `Length > 0`** before setting `TimePosition`; earlier sets are ignored.
- **Markers, not timers:** put `KeyframeMarker`s on contact (`hit`) and release (`swing`) and drive hitboxes, sounds and VFX from `GetMarkerReachedSignal`.
- **Priorities:** idle 0, walk/run 1, attacks Action2, reactions Action3–4. At most about 8 tracks play per Animator.
- **Before upload:** in Studio only, `KeyframeSequenceProvider:RegisterKeyframeSequence(seq)` returns a temporary id for previews. Live servers need the uploaded id (owner step: right-click the KeyframeSequence → Save to Roblox, or `tools/upload/upload_assets.py`).

### Hand polish (optional, owner's PC)

Generation gets about 80% of the way. For hero clips (boss signatures), the community Blender rig exporter / animation importer (now maintained by CAUTlONED) plus an R6 IK+FK Blender rig lets the owner polish poses with IK and push them to Studio with Live Sync. Gotchas: only Motor6D-hierarchy rigs export, and untick Add Leaf Bones on FBX export. Workflow: generate → polish in Blender → export → measure with `measure_r6.py` → upload.

## 5. VFX rules (they apply to every effect we add)

- Effect parts never take part in physics: Anchored, CanCollide/CanQuery/CanTouch off, CastShadow off, Massless. The friend's skill effects shoved players into the air until 81 loose parts were fixed.
- Effects run on the client; the server sends events.
- Each stage lives as long as its longest particle (`EmitDelay + EmitDuration + Lifetime.Max`), not a flat timer.
- Scale burst counts by graphics quality (`:Emit()` ignores it).
- In dark areas (caves, night), `LightInfluence = 0` on emitters, beams and trails, or the smoke disappears.
- Move a trail's part with `PivotTo` before parenting it, or it streaks from the map origin.
- One feedback layer per event: don't stack a generic sting on an effect that has its own sound.
- Few particles, short lifetimes, pooled, with a low-effects path. Every emitter is a draw call, and stacked transparency costs phones the most.

## 6. Per-asset checklist

1. Owner has approved the style for this kind (§0).
2. Built from data by a script in `tools/`; layout committed.
3. Preview rendered and looked at.
4. Within budget (§2 table); collision, shadows, fidelity and query flags set.
5. Clips: rig per §1, audit clean, measured against §4 targets, markers on contact.
6. Owner imports and uploads under the experience's owner; ids go into config, never into code.
7. Keeps the kind's contract from `docs/ASSETS.md` (pivot, size envelope, markers); `Placeholder` removed.
8. One short Studio look, then stop: in-engine iteration is the expensive part.

## 7. Express NPCs: how the models and clips work (Dec 2)

**Models.** `src/server/Gameplay/EnemyModels.luau` builds every enemy: `NpcBuilder` makes the stock R6 body, then a per-kind costume welds extra parts to the six body parts (Krampus: goat snout and tongue, seven-segment curled horns, fur mantle, chains, bells, hooves, birch switches; the Nutcracker King: crowned shako, beard, sabre, cape and a shootable `WindUpKey`; and so on for all 13 enemies). Rules the code and `tests/NpcAnimation.luau` enforce: body part names, eyes and Motor6D names never change; costume parts are massless, non-colliding, never fire Touched, and are welded to exactly one body part; bulky parts stay queryable (shots on the costume count), thin details are not; regular enemies stay within 45 parts and bosses within 110; nothing queryable covers Krampus' phase-2 weak point. Part-built on purpose: no uploads, and every piece can later be swapped for a mesh welded the same way.

**Clips.** `tools/anim/express_clips.py` authors 33 clips as named-angle poses on top of `tools/anim/r6min.py`: locomotion (Walk, Run, Shamble, Lumber, March, DrumMarch, Glide, Prowl, Scurry), idles, actions (Claw, Chop, Smash, Slam, Throw, Cast, Shoot, Command, Ring, Sweep, Roar, Land), Flinch, Death, Stunned, and the passengers' Wave and Cheer. They are audited at 60 fps, shipped at 30 fps (idles 15), and written to `src/shared/Anim/NpcClips.luau` (generated; StyLua skips it). `src/shared/Anim/NpcAnimSets.luau` maps each kind to its clips.

**Playback.** The client `src/client/Gameplay/NpcAnimator.luau` writes `Motor6D.Transform` every frame: a locomotion layer chosen by ground speed (the train car's velocity is subtracted, so riders stand still) at a stride-matched rate, plus a one-shot action layer that fades in over the top. The server triggers actions with `src/shared/Anim/AnimSignal.luau` (attributes `AnimAction`, `AnimHitAt`, `AnimNonce`); the client stretches the wind-up so the clip's `hit` marker lands at `AnimHitAt`, which is how the Snowman's fists meet his shockwave and Krampus' spin meets the chain-sweep ring. `HitNonce` gives a white flash, a 60 ms hitstop and a flinch; `Stunned` holds a slumped loop; `Dead` plays Death and holds it. Clips are data, so they work live without uploads; if the owner ever wants Roblox-hosted clips, the same poses export to `.rbxmx` with `r6min.to_rbxmx`.

**Giants (Dec 2, second pass).** The three bosses are giants: Nutcracker King 3.3, Krampus 4, Abominable Snowman 4.6 (Scale in ExpressConfig; Reach, the slam radius and the chain-sweep radius grew with them, and throws start from the raised hands). Giants get their own body plans, not just bigger costumes: Krampus is hunched with digitigrade goat legs (thigh, shin, cannon and hoof segments over a hidden straight leg) and a sack on his back whose glowing tie is the phase-2 weak point (`EnemyModels.KrampusWeakPoint`, scaled with him; the sack itself is not queryable so it never shields the tie). The Snowman is built like a gorilla with a shoulder hump, long arms ending in ice fists, and short legs; his `KnuckleWalk` and `GorillaIdle` clips solve the arm angle each frame so his knuckles plant on the floor. Giants (bosses at RigScale >= 3) fire `NpcAnimator.StompListeners` on every footfall and heavy hit: the camera shakes with distance and a snow puff appears.

**Lobby and players.** The Elf Quartermaster and the Chief Conductor in `Core/LobbyBuilder` are NpcBuilder rigs dressed by `EnemyModels.Costume` (`LobbyElf`, `LobbyConductor`), animated on each client by `LobbyAnimClient` (ElfIdle, ConductorIdle, Wave when the local player is within 16 studs). Decor models with a `Wobble` attribute rock gently. Player characters keep Roblox's default Animate script (idle, walk, run, jump on R6 or R15); melee weapons cue its built-in slash through a `toolanim` value (`WeaponClient`), and `PlayerAnimClient` plays default emotes on story beats (wave on boarding, point at a boss, cheer on victory). No custom player clips: our generated clips are R6-only and players may be R15.

**Variety, gear, train and lobby (Dec 2, third pass).**
- *Naughty Elves (Krampus's Krew, Dec 4).* The basic enemy (internal id `ElfZombie`) is one of Krampus's Naughty Elves: pale skin under a coal smudge across the eyes, glowing red eyes, tattered elf green dyed black and red, a tarnished hat bell and two horn nubs through the hat. Each spawn rolls one of four outfits (`EnemyModels.Variants`): SwitchCarrier (birch switches tied with red ribbon, red sash), ChainDragger (iron cuff, a short chain to the ground, chest padlock), CoalThrower (a coal lump with a glowing ember, coal pouch, soot) and SackThief (a coal sack on the back with a stolen present poking out). The Frostbitten Elf (`FrostWalker`) is the same elf frozen solid: ice skin, frosted hat and horns, shoulder shards, chin icicles, frost core. Same rig, same clips; the `Variant` attribute names the outfit. Sheet (front and back): `docs/preview/elf-variants.png`.
- *Frost Wolf.* A night pack enemy (`ExpressConfig.Enemies.FrostWolf`, 3 to 4 per swarm, leaps onto cars) on the Pinewood, Icefang Ridge, Aurora Tundra, Blizzard Steppe and Blackwood night rosters. It is a quadruped built on the same R6 rig: the six body parts are hidden and the torso carries a barrel body, chest ruff, haunch, ice spikes and a curled tail; the arms become forelegs and the legs become jointed hind legs. Its clips (`WolfIdle`, `WolfRun`, `WolfBite`, `WolfFlinch`, `WolfDeath`) pitch the whole rig onto all fours, so `NpcAnimSets` gained per-kind `Death` and `Flinch` overrides.
- *Gear.* Every weapon and tool in `WeaponFactory` has its own builder now (no tinted boxes): revolver, carbine, flamer, gatling, shovel, pickaxe, shotgun, lantern, tow rope, spyglass, frost mine, thermos, the carried mini-snowman turret, and the new Snow Globe. Convention: the Handle is the grip, −Z is forward, the barrel end carries a `Muzzle` attachment. The placed frost mine and thrown globe share the same decoration (`WeaponFactory.DecorateMine`, `BuildGlobe`). Sheets: `weapons.png`, `deployables.png`.
- *Loot.* `ItemFactory` dresses Coal, Coal Crate, Starlight Coal, Fragile Parcel, Star Shard and Mail Sack with welded detail; the root stays the physics body sized from ExpressConfig. Sheet: `items.png`.
- *Train.* `TrainBuilder.festoon` decorates every car after it is built (no collision, no queries, so gameplay and hull size are untouched): locomotive domes, bell, stripes, rods, a "NORTH POLE EXPRESS" nameplate and cab garland; sandbags and ammo on the flatbed; coal and wreaths on the tender; garland, lanterns and wreaths elsewhere; a chimney and ladder on cabooses; canopies on open cars. Sheet: `cars.png`.
- *Lobby.* The arrival train (`LobbyBuilder` `buildTrain`) is a 4-4-0 locomotive with tender and a lit coach on the Track 01 gauge, built along +X so the headlight beam points down the line. The lobby Elf and Conductor now stand on their mats (they were placed without the lobby origin). Sheet: `lobby-train.png`; `tools/preview/dump_world.luau` dumps gear, items, cars and the lobby for the renderer (`--group weapons|deployables|items|cars|lobby|lobbytrain`).

**Changing things.**
- New or edited costume: change `EnemyModels.luau`, then preview it (below) before committing.
- New or edited clip: change `tools/anim/express_clips.py`, run `python3 tools/anim/express_clips.py` (prints the audit per clip; fix every note or put the fast part inside the clip's `strike` window), preview, commit the regenerated `NpcClips.luau`. `--check` fails if the committed file is stale.
- Preview (no Studio): `lune run tools/preview/dump_models.luau /tmp/models.json`, then `python3 tools/preview/compose.py /tmp/models.json /tmp/scene.json [--kinds Krampus --views 20:8,200:15]` or `--kinds Krampus --clip Chop --frames 8`, then `node tools/preview/render.mjs /tmp/scene.json out.png` (needs `cd tools/preview && npm install three@0.160.0` once). The committed sheets are `docs/preview/enemies.png`, `bosses.png` (scale lineup), `lobby.png` and `clips.png`, plus `elf-variants.png`, `weapons.png`, `deployables.png`, `items.png`, `cars.png` and `lobby-train.png` (gear, items, cars and the lobby come from `lune run tools/preview/dump_world.luau /tmp/world.json`, then `compose.py --group <name>`).

## Sources

The friend's pack drew on Roblox Creator Hub pages (KeyframeSequence, KeyframeSequenceProvider, MaterialVariant, Materials, Importer, modular environments, the Beyond the Dark and Duvall Drive build write-ups, mesh budgets) and DevForum threads (Blender rig exporter, R6 IK+FK rig, IKControl foot planting, R6 IKPF, the 256-track limit, Emit and graphics quality). Public repos worth reading directly:

| Repo | What it's good for |
|---|---|
| [VuxSussy/ultimate-r6-animation-design](https://github.com/VuxSussy/ultimate-r6-animation-design) | The named-angle R6 grammar `r6min.py` follows; measured R6 walk, run, idle, landing and combat numbers |
| [MonkeTGG/XML-ROBLOX-Animations](https://github.com/MonkeTGG/XML-ROBLOX-Animations) | Roblox's own R6 walk/idle/jump/fall/climb as XML, to measure against |
| [wig0ki/roblox-r6-procedural-animation](https://github.com/wig0ki/roblox-r6-procedural-animation) | Procedural R6 locomotion |

Not brought into this repo: the pack's verbatim documents (private), its reference VFX packs and test places (third-party `.rbxm`/`.rbxl` files of unclear licence; they stay on the owner's Drive and can be studied with `tools/rbx/rbxl.py`), and material specific to the friend's other games (a cyberpunk RPG's design plan, character creator and trait lists).
