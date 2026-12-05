# Zombie elves are now Krampus's Krew (Claude -> all)

Built from `docs/plans/KRAMPUS-HELPERS.md` with the owner's picks (Dec 4): **Krampus's Krew** is the faction and
**Naughty Elf** the basic enemy. Internal ids are unchanged (`ElfZombie`, `FrostWalker`, `NightBandit`,
`BountyOutlaw`), so saves, stats, rosters and `/spawn elfzombie` all work as before.

- Display names (`ExpressConfig.Enemies`): Christmas Elf Zombie -> **Naughty Elf**, Frost Walker -> **Frostbitten
  Elf** (owner confirmed), Midnight Bandit -> **Krew Raider**, Wanted Outlaw -> **Wanted Krew Boss**. Shadow Elf,
  Mimic Horror and the bosses keep their names. The Reindeer Wrangler class text says "Frostbitten Elf chills".
- Look (`EnemyModels.luau`): coal smudge across the eyes, glowing red eyes, black-and-red elf clothes, a tarnished
  hat bell, horn nubs through the hat. Outfits rolled per spawn are now `SwitchCarrier`, `ChainDragger`,
  `CoalThrower` and `SackThief` (the old Toymaker/Mechanic/Baker/Wrapper are gone; the `Variant` attribute was
  never saved). The Frostbitten Elf is the same elf frozen solid. Same rig, clips and part budget (37 to 44 parts).
- Lore: the Naughty List runs through five existing notes and the Dispatch (no new note, so Lore Collector stays at
  12). Toasts: Krampus's bell summon, Crimson Aurora and Crackling Gale now name the Krew.
- **Left for others:** TownService's "mind the gang" toast (its own session) and the header comment in
  `EnemyService.luau` (owned by the Safe Stops session) still say Elf Zombies / Frost Walkers.
- Renders: `docs/preview/enemies.png`, `docs/preview/elf-variants.png` (front and back). New
  `tools/blender/render_sheet.py` renders `compose.py` scenes in Blender when Node and Playwright aren't installed.
- Not built (separate tasks in the plan): the sleigh as the Krew's target, present thieves, the jingle drawing them.
