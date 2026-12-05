# Krampus's helpers: replacing the zombie elves

Owner idea, Dec 4: the zombie elves don't fit the theme. Make them Krampus's little helpers, evil elves who
attack the crew because the crew has Santa's sleigh. This is Claude's development of that idea. Nothing is built
until the owner picks.

## Why they attack you (fits the lore already in the game)

`LoreConfig` already says: Krampus shattered the line and locked Santa in the Sanctuary behind three Frost Seals,
and the crew is driving the last vehicle still running. Since Dec 3 that vehicle is **Santa's Sleigh**. So:

- **The sleigh is the only thing that can break the Seals.** Krampus wants it stopped, and his elves want it
  taken. Every attack on the run is about the sleigh.
- **Who they are: the Naughty List.** Every elf who ever made Santa's naughty list was "collected" by Krampus.
  Kids get this instantly, and it explains why they are elves, why they are many, and why they serve Krampus.
- **What they want:** the presents aboard (Krampus wants Christmas cancelled) and the sleigh itself.

## Look

Swap the zombie read for Krampus's style, using the same rig and part-built costumes (`EnemyModels.luau`):

- Coal-smudged faces with glowing red eyes, so they are readable at night. The eyes replace the zombie skin.
- Tattered elf green dyed black and red, with little horn nubs on the hats and bells that jingle wrong.
- Krampus props: birch switches, short chains, and coal sacks on their backs.
- The four outfits rolled per spawn stay: the switch carrier, the chain dragger, the coal thrower and the sack
  thief.

## Names (owner picked, Dec 4: Krampus's Krew + Naughty Elf)

| Option | Feel |
|---|---|
| **Naughty Elf** (Claude's pick) | Plainest for kids, and the naughty list carries the story |
| Krampus's Krew | Gang-like; good as a faction name with "Naughty Elf" as the unit |
| Coal Elf | Ties to the coal mechanic |
| Krampling | Cute-creepy, but it reads as a mini-Krampus rather than an elf |

Suggested pairing: **Krampus's Krew** as the faction (on HUD warnings and lore) and **Naughty Elf** as the
basic enemy.

## The rest of the roster under the same banner

These are display names and looks only. Internal IDs stay (`ElfZombie` has 41 references and appears in saves and
stats), so this is a config and model change, not a rename across the code.

| Now | Under Krampus |
|---|---|
| Christmas Elf Zombie | Naughty Elf |
| Shadow Elf | Shadow Elf (already fits: Krampus's scouts) |
| Midnight Bandit / Wanted Outlaw | Krew Raider / Wanted Krew Boss: the town gangs |
| Frost Walker | Frostbitten Elf, a Naughty Elf frozen solid (slower, tankier). Owner to confirm |
| Mimic Horror | Stays: Krampus's disguised spies (the "no footprints" lore fits) |
| Bosses (Snowman, Nutcracker King, Krampus) | Unchanged: they already guard the Seals |

## Gameplay hooks (options, not decisions)

1. **The sleigh is the target.** Naughty Elves go for the sleigh and its cargo first, and fight players who get
   in the way. That makes defending the sleigh the core of the fight.
2. **Present thieves.** The sack-thief outfit grabs a present off a car and runs. Kill it to drop the present.
3. **The jingle draws them.** The more presents aboard, the bigger the night waves (`presentsAboard` already
   exists). That makes a risk and reward of hoarding presents versus delivering them.

## Work to do once the owner picks

The `DisplayName`s in `ExpressConfig.Enemies`, the costumes in `EnemyModels.luau`, the lore notes in
`LoreConfig`, HUD and toast text ("Snow Town ahead... mind the gang"), and `docs/WIKI-DATA.md`. Hooks 1 to 3 are
separate tasks.
