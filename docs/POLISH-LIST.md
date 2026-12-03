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
5. `[~]` **A real, bigger train** (done: cars 1.4x wider, 1.3x longer, 8-stud gauge; Blender locomotive mesh exported, waiting on upload): wider and longer cars (current cars are 10 studs wide; Dead Rails' feel
   needs ~14), a proper locomotive silhouette (long boiler, big drivers, tender), and room to fight inside.
6. `[x]` **Bigger, more detailed houses** with interiors (stairs, rooms, fireplace), **real punishment for
   being seen** (alarm, lights on, residents chase, wanted timer, lose carried presents), and **going down
   chimneys** (climb on the roof, drop down the chimney into the fireplace).
7. `[x]` **Passengers cost Ornaments to take aboard** (a fare up front), paid back with interest on delivery,
   so picking someone up is a real decision.
8. `[ ]` Pull more from Dead Rails (section C).

## B. Feel and readability

9. `[x]` Raised, high-contrast track bed with crossties and rail heads (Dec 2 voxel pass).
10. `[x]` Houses/cabins closed at the corners, plinths, frames, gables; nothing floating (Dec 2 voxel pass).
11. `[ ]` Station arrival moment: bell, steam burst, platform lights warm up, "SAFE ZONE" banner.
12. `[ ]` Train sway and wheel spin tied to speed; brake sparks and squeal at STOP.
13. `[ ]` Hit feedback on enemies: knockback, flinch, snow puff, damage numbers that pop.
14. `[ ]` Footstep crunch in snow, train chuff that speeds up with speed.
15. `[ ]` Distant silhouettes (far pines, mountains) so the horizon is never empty.

## C. From Dead Rails (Christmas versions)

16. `[ ]` **Bonds → Candy Bonds**: a rare collectible worth a lot of Ornaments, hidden in buildings.
17. `[ ]` **Gold bars → Gold Ingots** in vaults, heavy (two hands), big sell value.
18. `[ ]` **Armor**: knit helmet and padded coat that absorb damage, found or bought.
19. `[ ]` **Bandages and Cocoa** as quick heals with a use animation (Medkit already exists).
20. `[ ]` **Reindeer mount** (Dead Rails' horse): ride off the line to reach far loot, keeps up with the train.
21. `[ ]` **Towns**: a gun store, a bank vault to crack, a sheriff's office with wanted posters.
22. `[ ]` **Bounty elites**: named elites with a poster and a big drop.
23. `[ ]` **Night outlaws**: ranged human enemies (Krampus' bandits) that shoot at the train.
24. `[ ]` **Fortify the train**: weld planks/sheet metal anywhere, not only window shutters.
25. `[ ]` **Corpse/drop piles**: enemies drop their weapon or coal sometimes; loot visibly falls.
26. `[ ]` **Unicorn-style rare**: a glowing rare reindeer that's worth a fortune if you catch it.
27. `[ ]` **End-of-run stats card** shaped like Dead Rails' (distance, kills, bonds, Ornaments).

## D. World

28. `[ ]` Bigger POIs with second floors and basements; more loot spots per building.
29. `[ ]` Bridges over frozen rivers and tunnels through ridges (the track should change scenery).
30. `[ ]` Abandoned trains on side tracks to loot.

## E. Systems

31. `[ ]` Weight: heavy items slow you (ingots, crates) like Dead Rails.
32. `[ ]` Sack shows its contents on the HUD and drops everything when you die.

## F. Art pipeline (Blender → Roblox)

33. `[~]` Install Blender (done: Blender 5.3 portable, `tools/blender/locomotive.py`), script the models (locomotive, house kits, enemies, weapons) and export FBX.
34. `[owner]` Create an Open Cloud API key (assets read+write, your IP) so `tools/upload/upload_assets.py` can
    upload the FBX/PNG files; the returned ids go into `src/shared/Contracts/AssetIds.luau`.
35. `[ ]` Keep every Part-built model as the fallback until the uploaded mesh exists (no guessed ids).
