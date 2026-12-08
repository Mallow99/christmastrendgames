# North Pole Express — the Route (60 km, ~2 hours)

The line from the Last Stop Depot to the North Pole Sanctuary. All numbers live in
`src/server/Gameplay/RouteConfig.luau` and are re-exported through `ExpressConfig` (`Route`, `Variants`,
`Biomes`, `Places`, `StationThemes`, `Hands`, `Hiring`, `SideQuests`, `Vault`); enemies and bosses are in
`ExpressConfig.Enemies` / `Bosses` / `BossMechanics`.

| Code | What it does |
|---|---|
| `World/RouteGenerator.luau` | Rolls the run's plan from the seed: leg variants, every slot, limits, hired hands, station names. Pure, deterministic. |
| `World/WorldStreamer.luau` + `World/BiomeProps.luau` | Streams chunks dressed in the rolled biome (19 prop types); leg signs; leg announcements; leg fuel modifier. |
| `World/PoiFactory.luau` + `World/PlaceBuilder.luau` | Places every loot, fuel and rare place; 8 templates recoloured per place; guards come from the leg's roster. |
| `World/SafeZoneService.luau` + `World/StationDecor.luau` | Seven Safe Stops (five themed after the rolled legs, two fixed) plus Hiring and Quest Boards. |
| `Gameplay/EnemyService.luau` | Leg danger ramp, Elites, biome rosters, Lob / Aura / Stealth / Swarm / CarDamage. |
| `Gameplay/BossService.luau` + `BossMechanics.luau` | Abominable Snowman, Nutcracker King, Krampus. |
| `Gameplay/HiredHandService.luau` | Hired hands: boards, wanderers, Blitzen, abilities, modifiers. |
| `Gameplay/SideQuestService.luau` | In-run side quests from Quest Boards and Job Posts. |
| `World/RareFindService.luau` | Santa's Lost Vault; rare-find call-outs; Blitzen's stable. |
| `client/Gameplay/RouteTrackerClient.luau` | Left-edge panel: leg, side quests, hands, vault timer. |
| `tests/ExpressRoute.luau`, `tests/ExpressRouteSystems.luau`, `tests/ExpressPacing.luau` | Generator invariants (1,500 seeds), live systems (80 checks), 2-hour pacing model. |

## Decision: fixed spine, rolled legs, rolled slots

The structure never changes: six legs, seven Safe Stops (one at the end of each of legs 1–5, plus Sleighbell Halt
at 4 km and Last Watch Fort at 55 km; `ExpressConfig.SafeZones.Stations`), three bosses, the Sanctuary. Legs 2–5 each roll one of
three variants (81 combinations), each with its own scenery, enemy mix, two unique places and a themed station
with its own name. Inside a leg every slot rolls a structure from a weighted table, within per-leg limits.
Players learn the shape of the run; the details are new every time.

## The spine

```
 0    4   8            18             28               40             50    55        60 km
 | LEG 1  |   LEG 2     |    LEG 3     |     LEG 4      |    LEG 5     |     LEG 6     |
 |Foothill|  Lowlands   |  Highlands   |   Deep Woods   |  Long Night  |   Blackwood   |
Depot Stop 1 Stop 2  Snowman Stop 3   Stop 4      Nutcracker Stop 5   Stop 6 Stop 7 Krampus Sanctuary
      4 km  8 km    17.7 km 18 km     28 km       King 39.7  40 km    50 km  55 km  59.7    60 km
```

Stop 1 is Sleighbell Halt (Candy theme) and stop 7 is Last Watch Fort (Fort theme), with fixed names. Stops 2–6
end legs 1–5 and take the name and theme of the leg variant the run rolled. Dev commands number them the same
way (`/stop 1` … `/stop 7`).

**Mid-leg Halts (Dec 8).** Legs 2–5 each have a fixed Halt at 13, 23, 34 and 45 km (`Route.Spine` `Fixed`,
`Roll = "Halt"`, `Side = -1`). Each Halt sits across the line from that leg's Snow Town and rolls an Ice-Fishing Camp
(fish the holes, trade the catch for coal) or a Reindeer Livery (one free locomotive patch per run). With them, the
longest stretch between two stops is about 6 km, roughly 10 minutes (`tests/ExpressHalts`). Safe Stops now have a
platform on each side of the line: the store side and the workshop side (`World/SafeStopBuilder`).

| Leg | km | Variants (one rolled) | Danger: HP / dmg / spawn / Elite | Fuel burn | Ends at |
|---|---|---|---|---|---|
| 1 Foothills | 0–8 | Pinewood Foothills (fixed) | 0.6 / 0.55 / 0.55 / 0% | ×1 | Candy Cane Junction |
| 2 Lowlands | 8–18 | Frozen Lakes · Winter Wonderland · Frosted Caves | 0.8 / 0.75 / 0.8 / 0% | ×1 | Abominable Snowman, then station |
| 3 Highlands | 18–28 | Icefang Ridge · Aurora Tundra · Gingerbread Ruins | 1.0 / 0.95 / 1.0 / 3% | ×1.1 | station |
| 4 Deep Woods | 28–40 | Glacier Pass · Sugarplum Marsh · Tinsel Forest | 1.2 / 1.1 / 1.15 / 8% | ×1.1 | Nutcracker King, then station |
| 5 Long Night | 40–50 | Blizzard Steppe · Frozen Graveyard · Ice Shelf | 1.5 / 1.3 / 1.3 / 15% | ×1.2 | station |
| 6 Blackwood | 50–60 | Krampus's Blackwood (fixed) | 1.8 / 1.5 / 1.45 / 25% | ×1.15 | Krampus, then Sanctuary |

Danger multiplies on top of the chosen difficulty. An enemy in leg 6 has 3× the health of the same enemy in
leg 1. Every night after the first also spawns 4% faster.

## Leg variants

| Variant | Biome look | Unique places | Station | Enemies (day → night adds) |
|---|---|---|---|---|
| Pinewood Foothills | Dense pines, rocks | Logger's Camp, Ranger Tower | Candy Cane Junction (trees, candy canes) | Naughty Elves → Frostbitten Elves |
| Frozen Lakes | Sparse trees, frozen ponds; whiteouts ×1.5 | Ice Fishing Shacks, Frozen Coal Barge | Icefisher's Landing (huts, lanterns) | Naughty Elves, Frostbitten Elves → Ice Witches |
| Winter Wonderland | Candy canes, gumdrops, light strings | Candy Factory, Carolers' Gazebo | Gumdrop Station (candy canes, gumdrops) | Naughty Elves, Gingerbread Brutes, Drummers |
| Frosted Caves | Glacier ground, ice arches over the line, crystals, walls; little weather | Crystal Mine, Icicle Den | Crystal Grotto Halt (glowing crystals) | Icicle Imp swarms, Naughty Elves → Frostbitten Elves |
| Icefang Ridge | Canyon walls, rocks | Miners' Outpost, Cliffside Chapel | Frostbite Station (stone walls) | Naughty Elves, Yetis, Frostbitten Elves → Nutcrackers |
| Aurora Tundra | Flat, aurora ribbons | Nomad Yurts, Weather Station | Aurora Camp (tents) | Frostbitten Elves, Ice Witches → Shadow Elves |
| Gingerbread Ruins | Ruined gingerbread walls | Gingerbread Manor, Bakery Ruins | Gingerbread Crossing (gingerbread huts) | Gingerbread Brutes, Naughty Elves, Drummers |
| Glacier Pass | Ice spires, ice walls | Avalanche Shelter, Frozen Bridge Camp | Glacier Watch (walls, crystals) | Yetis, Icicle Imps, Frostbitten Elves → Ice Witches |
| Sugarplum Marsh | Purple ponds, reeds, dead trees, purple lanterns | Witch's Cottage, Bog Mill | Sugarplum Depot (lanterns, huts) | Naughty Elves, Ice Witches → Shadow Elves |
| Tinsel Forest | Silver and gold trees | Ornament Workshop, Tinsel Mine | Tinsel Hollow (silver trees) | Nutcrackers, Drummers → Shadow Elves |
| Blizzard Steppe | Mounds, fences; whiteouts ×2 | Supply Bunker, Storm Shelter | Stormbreak Outpost (palisade, tents) | Frostbitten Elves, Yetis, Ice Witches → Shadow Elves |
| Frozen Graveyard | Tombstones, dead trees | Mausoleum, Toy Graveyard | Lantern Chapel (tombstones, chapel bell) | Shadow Elves, Mimic Horrors → Ice Witches |
| Ice Shelf | Glacier, ice spires, a sea cliff | Wrecked Icebreaker, Sealer's Hut | Shelf's End Lighthouse (lighthouse) | Yetis, Icicle Imps → Ice Witches |
| Krampus's Blackwood | Dark pines, dead trees, red lanterns | Krampus Shrine, Coal Pits | — (the Sanctuary) | Everything late-game |

Common places anywhere: Snowed-In Cabin, Abandoned Toy Shop, Frozen Depot, Coal Tipple (fuel), Sleigh Crash
Site, passenger stops, Frozen Blockades, Job Posts, Wanderers.

## Slots and limits

Slots every 480 m (`Route.SlotSpacing`, the main run-length lever), 600 m clear of stations and boss gates,
with a fixed Supply slot 420 m before each boss. Each leg cycles a `Pattern` of roll tables (Gentle, Open, Rough,
Haunted, Rare, Wayside); `@Local` expands to the variant's own places and `@RareFinds` to the rare-find table.

| Limit | Per leg | Whole route |
|---|---|---|
| Passenger stops | 5–10 | 30–60 |
| Loot places | 4–9 | — |
| Coal Tipples (fuel) | 1–3 | — |
| Job Posts (side quests) | 1–2 | 5–10 |
| Wanderers (hands) | 0–1 | 1–3 |
| Blockades | leg 1: 0, leg 2: 0–1, legs 3–5: 1–2, leg 6: 1–3 | 4–9 |
| Sleigh Crash Sites | — | 1–3 |
| Rare finds | — | 0–2 |
| Santa's Lost Vault | — | 0–1 |

Averages over 1,500 seeds: 39 stops, 41 loot places, 8 Coal Tipples, 7.5 Job Posts, 2.5 Wanderers, 6 blockades,
2.5 crash sites, 1.7 rare finds. Santa's Lost Vault shows up in about **1 run in 10**.

## Enemies

| Enemy | Role | Signature |
|---|---|---|
| Naughty Elf | Basic | Climbs aboard slow trains |
| Frostbitten Elf | Leaper | Leaps onto a moving train; slows on hit |
| Nutcracker | Ranged | Musket from 75 studs |
| Mimic Horror | Ambusher | Mutated Mimic passenger |
| Gingerbread Brute | Tank | 260 HP, double damage to cars |
| Icicle Imp | Swarm | Arrives 3–5 at a time, leaps |
| Yeti | Lobber | Snowball with a dodgeable ring, 16–90 studs |
| Toy Soldier Drummer | Support | Aura: nearby enemies +30% speed, +25% damage. Kill it first. |
| Ice Witch | Caster | Frost ring that slows (dodgeable) |
| Shadow Elf | Stealth | Nearly invisible until within 28 studs |

**Elites** (from leg 3; 3% rising to 25% by leg 6): "Elite" name, gold glow, +60% HP, +25% damage, double
bounty, 60% drop chance.

**Bosses**: Abominable Snowman (17.7 km; boulders, slam, enrage). **Nutcracker King** (39.7 km; phase 1 marks up
to three crew with red rings and fires a volley on the marks, calls Nutcracker soldiers; phase 2 at half health
drops ammo, speeds up and fires a wide cannon at the crew's centre, which punishes a clumped crew). Krampus
(59.7 km; bells, weak point, stun, chain sweep).

## Hired hands

Up to 3 per run, each once. Station Hiring Boards offer two; a Wanderer by the line offers one at half price;
Blitzen is only at a Reindeer Stable. They ride the rear car (re-seated when cars are added). Monsters next to a
hand hurt it (120 HP, 12/s per monster); knocked out, it stops working until the train next docks. A Night Watch
quest pays a free hire.

| Hand | Tier | Role | Cost | Effect |
|---|---|---|---|---|
| Stoker Sam | Common | Fireman | 300 | −15% fuel burn; shovels loose coal and wood in the cab into the furnace |
| Sharpshooter Holly | Rare | Marksman | 450 | Shoots the nearest enemy within 95 studs every 1.6 s (26 dmg) |
| Nurse Noelle | Rare | Medic | 350 | Heals crew near the train 3 HP/s; revives 35% quicker |
| Tinker Tobias | Common | Mechanic | 350 | Repairs the most damaged car 6 HP/s |
| Scout Wren | Common | Lookout | 250 | Calls out every place, blockade and rare find 1.5 km ahead |
| Quartermaster Bertie | Epic | Trader | 300 | Loot sells for +20%; shop items −15%; rumours of rare finds 2.5 km ahead |
| Engineer Ida | Epic | Engineer | 400 | Train +8% speed |
| Blitzen the Reindeer | Legendary | Reindeer | free | Train +15% speed (Reindeer Stable only) |

## Side quests

Up to 3 at once. Station Quest Boards offer two on the first visit; Job Posts offer one. Rewards scale with the
leg's danger.

| Quest | Tier | Goal | Base reward |
|---|---|---|---|
| Special Delivery | Common | Carry the Mail Sack to the next station | 180 JB, 6 Ornaments |
| Fragile Express | Epic | Carry the Fragile Parcel to the next station | 300 JB, 12 Ornaments |
| Bounty | Common | Defeat 5–9 of one enemy before the next station | 220 JB, 8 Ornaments, Ammo Box |
| Rescue Run | Common | Deliver 3–6 passengers at the next station | 200 JB, 8 Ornaments |
| Salvage | Rare | Have 2–3 Gift Crates aboard when docking at the next station (taken) | 260 JB, 7 Ornaments |
| Scouting | Common | Reach a named place ahead | 140 JB, 5 Ornaments, Medkit, Coal |
| House Calls | Common | Deliver presents to 3–4 houses before the next station | 160 JB, 6 Ornaments |
| Silent Night | Rare | Deliver 3–4 presents before the next station without a night owl catching you | 220 JB, 9 Ornaments |
| Night Watch | Rare | Get through the next night with nobody downed | 260 JB, 10 Ornaments, a free hire |

Cargo (Mail Sack, Fragile Parcel) fails the job if burned, lost, or left more than 300 studs from the train for
20 s while the train isn't docked.

## Rare finds

- **Santa's Lost Vault** (Mythic, about 1 run in 10): hold 5 s to crack; the alarm starts a 45 s defence with
  three waves (Elites in the last). The timer pauses if nobody is within 40 studs. Opens on 4–6 Golden Gifts,
  1–2 Star Shards (500 JB each), 1–2 Starlight Coal and 30 Ornaments.
- **Derailed Treasure Train** (Legendary): rich loot (Golden Gifts, Coal Crates, Starlight Coal, a chance of a
  Star Shard).
- **Gilded Steam Wreck** (Legendary): a derailed luxury engine full of Starlight Coal, shutters and planks.
- **Aurora Shrine** (Legendary): pray once to fully repair the train, heal the crew and lift any whiteout; leaves
  a Golden Gift and 5 Ornaments.
- **Reindeer Stable** (Legendary): Blitzen the Reindeer joins free, plus supplies.
- Every rare find is announced when it first comes into view. **Starlight Coal** (60 fuel) is the high-grade
  fuel; it also turns up rarely in fuel stops.

## Fuel and day/night

- Fuel: same furnace system. Legs 3–6 burn 10–20% more, Stoker Sam −15%, whiteouts ×1.5. Coal Tipples
  (1–3 per leg) and the Coal Crate (45 fuel) keep 60 km fair.
- Day 6 min, night 4 min (about 12 nights per run). Night spawns ramp up 4% per night.

## Pacing (tests/ExpressPacing.luau, 400 runs per row, crew of 2)

| Difficulty | Win % | Median run | Fuel low p10 | Kids |
|---|---|---|---|---|
| Easy | 100 | 114 min | 45% | 47 |
| Normal | 99 | 114 min | 30% | 44 |
| Hard | 99 | 114 min | 27% | 42 |
| Nightmare | 96 | 114 min | 6% | 41 |

The model covers time, fuel, seats and money for a competent crew that survives fights; combat is where the
legs actually get hard, and real crews will be slower, so expect about 2 hours. Assumptions are at the top of the
test (stop times, houses delivered by sneaking, one side quest per station). Target: Normal median 100–140 min.

## Tuning

- Run length: `Route.SlotSpacing` first, then the leg windows in `Route.Spine`.
- Difficulty curve: `Danger` per spine leg; `Spawning.Elite*`, `Spawning.NightDangerStep`.
- What appears where: `Route.Rolls`, each variant's `Rolls.Local`, the leg `Pattern`, and `Limits`.
- A new variant: add it to `RouteConfig.Variants` (biome, station, places, rosters) and to a spine leg's
  `Variants`.
- A new place: add it to `RouteConfig.Places` with a template (Camp, Tower, Huts, Yard, Hall, Cave, Wreck,
  Tipple), loot and footprint; put it in a roll table.
- Run `lune run tests/ExpressRoute` and `lune run tests/ExpressRouteSystems` after any change.

## Studio chat (playtest)

`/route` (next four structures; full plan in Output), `/leg <1-6>`, `/km <0-60>`, `/boss snowman|king|krampus`,
`/station`, `/hire <hand>`, `/quest <kind>`, `/rare`.
