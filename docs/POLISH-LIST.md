# North Pole Express — Big Polish List (Dec 3, 2026)

Built from the owner's Dec 3 playtest notes plus what makes Dead Rails feel good (big readable train, loot you
gamble on, risky stops, night pressure, flashy guns). Status: `[x]` done, `[~]` partly done, `[ ]` not started,
`[owner]` needs an owner step (Studio, Creator Hub, an Open Cloud key).

## A. Owner's own notes

1. `[x]` **Open presents for a random item, at the cost of their delivery money**, with an unwrap animation
   (box shakes, lid pops, ribbon bursts, item pops out). Golden presents roll from a better table.
2. `[owner]` **Real Roblox-looking NPCs**: textured faces, shirts and pants instead of bare block faces, and
   smoother animation. Needs uploaded decals/clothing templates or Blender meshes (see section F).
3. `[~]` **Weapon flair** (done: gun kick, ejected shells; to do: reload spin, screen shake): equip/fire/reload animations on the held tool (recoil kick, muzzle flash, shell
   ejection, shovel swing arc, sack toss), screen shake on shotgun, hit sparks.
4. `[~]` **Better snowfall** (done: near flake layer, wind gusts, heavier nights; to do: cowcatcher puffs): layered near/far snow, wind gusts that lean the flakes, heavier blizzard at night,
   snow puffs on the cowcatcher.
5. `[x]` **A real, bigger train — now Santa's sleigh** (cars 1.4x wider, 1.3x longer; uploaded Blender meshes: locomotive, Santa's sleigh + reindeer team, sled carriages; `ExpressConfig.Vehicle.Kind` switches Sleigh/Train): wider and longer cars (current cars are 10 studs wide; Dead Rails' feel
   needs ~14), a proper locomotive silhouette (long boiler, big drivers, tender), and room to fight inside.
6. `[x]` **Bigger, more detailed houses** with interiors (stairs, rooms, fireplace), **real punishment for
   being seen** (alarm, lights on, residents chase, wanted timer, lose carried presents), and **going down
   chimneys** (climb on the roof, drop down the chimney into the fireplace).
7. `[x]` **Passengers cost Ornaments to take aboard** (a fare up front), paid back with interest on delivery,
   so picking someone up is a real decision.
8. `[~]` Pull more from Dead Rails (section C; most of it is in as of Dec 3 afternoon).

## B. Feel and readability

9. `[x]` Raised, high-contrast track bed with crossties and rail heads (Dec 2 voxel pass).
10. `[x]` Houses/cabins closed at the corners, plinths, frames, gables; nothing floating (Dec 2 voxel pass).
11. `[x]` Downed first-person collapse camera + sprint head-bob (`CameraJuiceClient`).
12. `[x]` Signature Night Events (`SilentBlizzard`, `BlueFrostMoon`, `CrimsonAurora`, `CracklingStorm` in `DayNightService` + `EnemyService`).
13. `[x]` Minimal overhead enemy health bars + low-fuel emergency coal drops (`EnemyService`).
14. `[x]` Direct Sack-to-firebox burn (`F` near furnace), Hot Cocoa speed/regen surge ("Snake Oil"), and catch-up tailwind boost (`ItemDragService`, `SurvivalTools`, `RecoveryService`, `HintService`).
15. `[x]` (StationBell, lantern glow, banner) Station arrival moment: bell, steam burst, platform lights warm up, `"SAFE ZONE"` banner.
16. `[~]` (done: brake sparks and squeal, sleigh gold dust; to do: reindeer gallop tied to speed, front snow spray) Train mechanical juice: spinning drive wheels and piston rods tied to speed, smokestack steam puffs scaling with throttle, cowcatcher snow spray, brake sparks and squeal at `STOP`.
17. `[~]` (done: flinch, knockback, crit hitmarkers; to do: damage numbers) Hit feedback on enemies: knockback, flinch, snow puff, pop-up damage numbers.
18. `[~]` `[owner]` (done: 7 uploaded SFX wired in; to do: lobby music) Full soundscape: Christmas lobby music (`AssetIds.LobbyMusic` currently `0`), winter wind/storm ambience, speed-synced steam chuff, rail-joint wheel clack, footstep crunch in snow, firebox crackle, weld clanks, gunshots, and brass whistle.
19. `[x]` Distant silhouettes (far pines, mountains) so the horizon is never empty.
20. `[ ]` First-30-second live starter checklist (yellow top-center prompts: sell starter gift -> bag coal `F` -> burn in firebox `G` -> pull throttle) + chunky visible 3D Sack viewmodel in first person.

## C. From Dead Rails (Christmas versions)

21. `[x]` (ShopShelfService) **Physical shop counters & drag-to-buy**: physical items on wooden shelves with floating `$` price tags + `"Place items here to purchase/sell"` counter mat instead of menu-only kiosks.
22. `[x]` (World/TownService: 4 towns, 6 buildings each) **Real multi-building Snow Towns**: 4–6 buildings per town (Toy Bank with a physical **5-digit combo dial vault** + hidden code note nearby, Gunsmith, Clinic, Sheriff/Bounty Office, General Store) with dense zombie/raider packs.
23. `[~]` (BarricadeService, barbed wire) **Freeform train fortification & Barbed Wire traps**: weld planks, sheet metal, barbed wire, or crates *anywhere* on any car (doors, windows, roof, flatbed), with enemies slowed/damaged by wire and chewing through barricades.
24. `[x]` (FinalSiegeService) **4-minute Final Siege Finale ("Lower the Frozen Drawbridge / North Pole Gate")**: crank/activate mechanism at the final outpost and survive a timed multi-wave siege while the bridge/gate lowers before driving across to victory.
25. `[x]` **Draggable enemy corpses as emergency fuel** (drag bodies into the firebox when out of coal) + named outlaw bounty turn-ins with Wanted Posters at the Sheriff's office.
26. `[x]` (LightningStormService) **Lightning / frost-bolt strikes + weldable Lightning Rods**: actual storm strikes during `CracklingStorm` nights that zap exposed players unless diverted by a Lightning Rod welded to the train (which can supercharge nearby turrets).
27. `[x]` **Bonds → Candy Bonds**: a rare collectible worth a lot of Ornaments, hidden in vaults and buildings.
28. `[x]` **Gold bars → Gold Ingots** in vaults, heavy (two hands), big sell value.
29. `[x]` **Armor**: knit helmet, padded parka, and chestplate that absorb damage and equip visibly, found or bought.
30. `[~]` (done: bandages, cocoa, shell casings; to do: reload spin) **Bandages & Cocoa**: hold LMB 3–4s on Bandages to channel-heal yourself or speed-revive a teammate (alongside `HotCocoaThermos` speed/regen surge); full reload spin/cocking animation & shell casings on firearms.
31. `[x]` (ReindeerMountService) **Reindeer mount** (Dead Rails' horse): ride off the line to reach far loot, tethers to / keeps up with the train.
32. `[x]` **Bounty elites**: named elites with a Wanted Poster and a big drop.
33. `[x]` **Night outlaws**: ranged human enemies (Krampus' bandits) who take cover and shoot at the train.
34. `[~]` (EnemyService CorpseDropChance; check it reads as a pile) **Corpse/drop piles**: enemies visibly drop their weapon, ammo, or coal on death.
35. `[x]` (World/AuroraReindeer: ~45% of runs, flees and tires, hold E to catch, sells for 1500) **Unicorn-style rare**: a glowing rare Aurora Reindeer worth a fortune if you catch or deliver it.
36. `[x]` (RunSummaryUiClient by ChatGPT; Haul section: vaults, wrecks, Jingle Bucks earned, Snow Towns, Aurora Reindeer banner) **End-of-run stats card** shaped like Dead Rails' (distance, kills, Candy Bonds, presents delivered, Ornaments).

## D. World

37. `[~]` (town Saloon has a second floor; POIs still single-storey) Bigger POIs with second floors and basements; more loot spots per building.
38. `[x]` (World/CrossingBuilder: 4 frozen rivers with trestle bridges, 2 ridge tunnels) Bridges over frozen rivers and tunnels through ridges (the track should change scenery).
39. `[x]` (DerailmentService) Abandoned trains on side tracks/spurs to loot.

## E. Systems

40. `[x]` Weight: heavy items slow you while carried (ingots, crates, turrets) like Dead Rails.
41. `[x]` (HUD contents: ChatGPT; drop pile: Gameplay/SackPile, marked heap that rides the car if you fall aboard) Sack shows its contents on the HUD and drops everything as a recoverable pile when you die.

## F. Art pipeline (Blender → Roblox)

42. `[x]` Install Blender (Blender 5.3 portable; `tools/blender/{locomotive,sleigh,sled_cars}.py`), script the models (locomotive, weapon viewmodels, house kits, enemies, armor) and export FBX.
43. `[x]` Create an Open Cloud API key (done Dec 3) (assets read+write, your IP) so `tools/upload/upload_assets.py` can upload the FBX/PNG files; the returned ids go into `src/shared/Contracts/AssetIds.luau`.
44. `[x]` (MeshLoader falls back to Parts) Keep every Part-built model as the fallback until the uploaded mesh exists (no guessed ids).
