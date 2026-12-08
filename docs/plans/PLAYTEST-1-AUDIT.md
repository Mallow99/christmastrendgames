# Playtest 1 — issue audit (Dec 8, 2026)

Every note from the first friend playtest, the 18-minute video and the second write-up
(`playtest_issues_for_claude.md`), and where it stands on `main` after phases 1–5. Plan:
`docs/plans/PLAYTEST-1-FIXES.md`.

Status: **Fixed** (in code, tests pass), **Studio** (in code, needs a look in Studio or live), **Kept** (owner
decision), **Open** (not done yet).

| # | Issue | Status | Where |
|---|---|---|---|
| 1 | Too many signs, can't read them ("cluttered, abrasive…") | Fixed | Phase 3: labels show within 45 studs (waypoints excepted), depot text cut to one or two words, item labels within 12, outfitter labels shortened; phase 4 removed the duplicate outside counter and price tags |
| 2 | Hard to move the camera because of popups | Fixed | Phase 1: the run panel veil no longer swallows drag and zoom |
| 3 | "It's very bright" | Fixed (Studio) | Phase 3: day brightness 2.0→1.4, lobby bloom threshold 0.95→1.8, exposure 0; big Neon windows and strips are glass or matte |
| 4 | No textures; the hot cocoa is a blob | Fixed (seen in Studio) | Phase 5: 15 AI-generated item models (cocoa, coal, three presents, crates, medkit, ammo, bandage, mail sack, star shard, helmet, coat, firewood) and AI material textures overriding Wood, Planks, Fabric, Brick and Metal everywhere (the generated snow read as water, so snow keeps the built-in look) |
| 5 | Leftover ladder steps on a car wall | Fixed | Phase 1 |
| 6 | Turret isn't at the back of the train | Fixed | Phase 2: the caboose always rides last |
| 7 | Remove the buttons; sitting down should give controls | Fixed | Phase 2: driver's seat, W/S lever, S brake, H horn, L light |
| 8 | Hard to walk into the back of the train | Fixed | Phase 1: aisles through the bench back and caboose rail |
| 9 | Players lag backward off the train | Fixed (Studio) | Phase 1: carry before the camera, 1.5 s air grace |
| 10 | Not seeing any enemies | Fixed | Phase 3: daytime spawns twice as often, 12–45 studs off the line, a scripted first encounter 450 studs out |
| 11 | No crouching | Fixed (Studio) | Phase 3: C / Left Ctrl / touch button; half speed, lower camera, knees bent for everyone, houses notice you half as fast |
| 12 | Throttling could be better | Fixed | Phase 2: continuous lever |
| 13 | You can get cold on the sleigh | Fixed | Phase 1 |
| 14 | Items float and can't keep up with the train | Fixed (Studio) | Phase 1 |
| 15 | Too slow to stop | Fixed | Phase 2: full brake, FULL→stop under 2 s |
| 16 | Starting turret trivialises early enemies | Fixed | Phase 1 (owner test passes dropped) and phase 2 (turrets are manned) |
| 17 | Frozen with no counterplay | Fixed | Phase 1: FROSTED label, the stove thaws you |
| 18 | Driving "detail bricks" → a real speedometer | Fixed | Phase 2: analog dials and a driver gauge |
| 19 | No bag | Fixed | Phase 3: everyone starts with the Sack |
| 20 | Can't get to the front because of momentum | Fixed (Studio) | Phase 1 carry |
| 21 | Frozen remains are blocks; ragdoll the models | Fixed | Phase 4 |
| 22 | Hiring board looks bad | Fixed | Phase 4 |
| 23 | Gift box needs collision | Fixed | Phase 1 |
| 24 | Safe zones on both sides of the track | Fixed | Phase 4 |
| 25 | Better models for NPCs (nurses, tinkerers…) | Fixed (seen in Studio) | Phase 5: AI-generated R15 avatars for all six Safe Stop keepers (Shopkeeper Mabel, Clerk Tinsel, Nurse Ivy, Gunsmith Flint, Mechanic Bolt, Collier Soot) and two hired hands (Tinker Tobias, Quartermaster Bertie), with an idle animation (`Gameplay/NpcTemplates`); others keep the Part-built body |
| 26 | Shop should sell real things, and sell inside the store | Fixed | Phase 4 |
| 27 | Quest board is a floating cube | Fixed | Phase 4 |
| 28 | "Continue human trafficking" (Lost Kids) | Kept | Players loved it; name and mechanic unchanged, pads calmer |
| 29 | Item sack as an inventory | Fixed | Phase 3: B opens the Sack panel, tap an item to take it out |
| 30 | Randomly locks to first person | Fixed | Phase 1: free zoom, third person default |
| 31 | No way to refuel presents at safe zones | Fixed | Phase 4: Workshop Presents restock every dock |
| 32 | Stuck in the train (screenshot 3) | Fixed | Phase 1 unstuck + phase 2 thicker roofs |
| 33 | Lightning strikes feel arbitrary | Fixed | Phase 3: only players out in the open, 2 s ring under your feet that rides the car, a personal warning, a banner that explains it |
| 34 | Change the name | Kept | Owner: keep North Pole Express |
| 35 | Less generic "AI" feel | Fixed (Studio) | Phase 4–5: fewer signs, real models and textures, talking NPCs |
| 36 | NPCs need dialogue | Fixed | Phase 4 keepers talk; phase 5 hired hands talk, passengers speak when boarding and at drop-off, keepers notice night, low fuel and injuries |
| 37 | Can't put the GUI away | Fixed | Phase 3: `\` or Options → Hide HUD; a small HUD button brings it back on touch |
| 38 | Workshop presents only at some stops | Fixed | Phase 4 |
| 39 | Needs more variety of stops | Fixed | Phase 4: mid-leg Halts, Abandoned Toy Workshop, nine new place kinds |
| 40 | Field notes float | Fixed | Phase 4 |
| 41 | Dying kills your screen | Fixed | Phase 1: spectate a crewmate, rejoin note |
| 42 | Killing inhabitants immediately kills you | Fixed | Phase 3: a caught house no longer turns its resident into a monster in the room; the commotion's monsters arrive outside 3 s later |
| 43 | Runaway reverse with nobody driving | Fixed | Phase 2 |
| 44 | Turret beams pass through the cab | Fixed | Phase 2: barrel origin and line of sight |
| 45 | Black jagged "ceiling" across the sky | Fixed (Studio) | Phase 3: runs get their own Atmosphere (legacy fog never tinted the night sky) |
| 46 | Advent popup over the Run Summary | Fixed | Phase 3: the calendar never replaces the run report |
| 47 | Lightning rods should visibly divert strikes | Fixed | Already drew a gold bolt to the rod; the storm banner now names rods |

## Still open

- Weapons (rifle, shotgun, shovel) keep their Part-built models: a tool's grip needs a known orientation, which the
  AI generator doesn't guarantee. Repair Planks, Barbed Wire and Steel Shutter keep theirs too (the planks came out
  wrong; the others hit a rate limit).
- NPC avatars for the other hired hands (Stoker Sam, Sharpshooter Holly, Nurse Noelle, Scout Wren, Engineer Ida). Lost Kids and other passengers keep the Part-built body on purpose:
  their wave, seat and mimic animations are built for it.
- Generated meshes, textures and avatars were uploaded under the owner's account. If the experience is
  group-owned, check in a published test that they load for other players.

## Studio check (Dec 8)

Fresh `rojo build`, Play Solo, solo run, `/station`: no console errors (`studio-qa --suite depot` PASS). Seen: planked
deck and wall grain from the material overrides, the new present / cocoa / bandage models on the depot dock and
counter, round speed and fuel dials on the dash, and the generated keepers standing at Sleighbell Halt (Mabel behind
her counter, Mechanic Bolt at his bench). Not yet seen: a full night storm, a multiplayer carry test, and a phone.
