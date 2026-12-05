# North Pole Express — Beta Finish-Line Roadmap, Wiki/Trello Standard & Community Strategy

**Last updated:** 2026-12-01  
**Applies to:** `integrate/express` (and `feat/lobby-monetization-ui` once merged)

This document defines **everything needed beyond the 60 km route/enemy/quest overhaul (`docs/handoffs/HANDOFF-CHATGPT-ROUTE.md`) to turn North Pole Express into a finished, replayable, community-building beta game**.

---

## Locked Product Requirements (Owner Direction — Dec 1, 2026)

### 1. Wiki / Trello Content Depth Standard (Mandatory)
> **Requirement:** North Pole Express MUST have enough named, distinct, discoverable content, mechanics, drops, and secrets to sustain a genuine **community Trello board or Fandom Wiki**.

Why this matters for Roblox growth and monetization:
- High-retention survival/roguelite hits (*Dead Rails*, *Doors*, *99 Nights*, *Fisch*) explode on YouTube/TikTok and Discord because players constantly ask: *"What does this class do?", "How do I open Santa's Lost Vault?", "What counters the Nutcracker King?", "Which biome variant spawns the best weapon?", "What's the S-tier class?"*
- A thin game has nothing to look up. A Trello-worthy game creates free word-of-mouth, tier-list videos, and Discord traffic.

**Design rule for every new feature:**
- Every class, biome variant, unique POI, rare find, enemy, elite affix, boss, hired hand, side quest, weapon, tool, train car, and collectible note lives in **data tables** (`ExpressConfig.luau` / `src/shared/Contracts/*`) with an explicit `DisplayName`, `Rarity`/`Tier`, `Description`, `WhereFound`/`Unlock`, and concrete numeric stats.
- **Auto-exportable Wiki/Trello sheet:** Add a pure Lune script `scripts/export-wiki.luau` that reads `ExpressConfig` and `Contracts` and writes `docs/WIKI-DATA.md` (organized directly into Trello columns below) so the owner or community mods can copy/paste accurate stats into Trello/Wiki/Discord without ever transcribing by hand.

**Target Trello Board / Wiki Structure (Minimum Beta Coverage):**

| Trello Column / Wiki Category | Target Beta Count | Status / Notes |
|---|---|---|
| **Classes (Common → Mythic)** | **22 classes** | Already built in `ExpressConfig.Classes` (`78b0d6d`)! Needs to be surfaced in Core's `ClassConfig.luau` & Lobby shop. |
| **Route Legs & Biome Variants** | **6 legs / 14+ biome variants** | Covered in `docs/handoffs/HANDOFF-CHATGPT-ROUTE.md` (Tasks 1–2). |
| **Unique Places (POIs) & Safe Zones** | **20+ POIs + themed Safe Zones** | Core POIs + variant-exclusive landmarks + themed stations. |
| **Rare Finds & Secrets** | **4–5 Rare Finds** | *Santa's Lost Vault*, *Gilded Steam Wreck*, *Aurora Shrine*, plus 1–2 secret encounters (e.g., *Phantom Caboose*, *Frozen Workshop*). |
| **Enemies, Elites & Bosses** | **9–10 enemies, 3+ elite affixes, 3 bosses** | Abominable Snowman (20 km), Nutcracker King (40 km), Krampus (60 km). |
| **Weapons & Tools** | **11–12 weapons + 5–6 utility tools** | Currently only 6 tools — needs expansion below so a 2-hour run has a real gear progression curve. |
| **Train Cars & Upgrades** | **6–7 car types + upgrades** | Currently 4 cars + Shutters/Planks — needs specialized late-run cars/gimmicks below. |
| **Hired Hands & Passengers** | **5 Hired Hands + 5 Passenger archetypes + 5 Mimic tells** | Passengers/Mimics exist; Hired Hands in `docs/handoffs/HANDOFF-CHATGPT-ROUTE.md` Task 5. |
| **Side Quests & Weather/Rail Events** | **5–6 quest types + 3–4 rail/weather events** | Whiteouts & Blockades exist; add Rail Switches, Black Ice, Krampus-Bell Nights. |
| **Lore Notes, Badges & Promo Codes** | **8–12 collectible notes + 10+ Badges + live Codes** | Fuels wiki lore pages and Discord code hunting. |

### 2. Community & Discord Retention Loop (Audience Carry-Over Engine)
The owner plans to build a **Discord server** to gather players and carry that community into future games. Build lightweight, TOS-safe in-game hooks that naturally funnel engaged players into the Roblox Group & Discord:
1. **Promo Codes Board in Midnight Dream Town:** `CodeService.luau` already supports per-account and seasonal codes (`NORTHPOLE`, `RESCUE`, `SANTA2026`). Add a visible in-lobby **"Codes & Updates" board** showing active update notes and prompting players to check the Roblox Group / community links for new Ornament & Revive codes.
2. **Roblox Group Perk Stand:** `SocialConfig.luau` already wires `GroupId` + `+10% Ornaments`. Display a clear perk sign next to the Boarding Station so joining the group is an obvious free boost.
3. **Screenshot-Ready End-of-Run Summary Card:** Upgrade the run-end screen to display a clean, high-contrast summary card — **Victory/Defeat, Distance (km), Run Time, Seed, Legs Rolled, Bosses Defeated, Presents Delivered, Kids Rescued, MVP, Class Used** — explicitly laid out to be screenshotted and posted in Discord `#run-flex` / `#bug-reports`.
4. **Nightmare & 4-Player LFG Incentive:** Make **Nightmare (60 km)** genuinely punishing solo and highlight "Best played with a 4-elf crew!" in the lobby — players naturally join Discord to form Nightmare squads.
5. **Wiki-Bait Badges & Titles:** Add trackable milestone/challenge titles (e.g., *Mimic Detective*, *Vault Breaker*, *Nutcracker Slayer*, *Zero-Breach Conductor*, *60 km Nightmare Survivor*, *World Traveler* for visiting all biome variants) that players show off in the lobby and ask about in Discord.

---

## What Else Is Needed to Make It a Finished Beta Game

Ordered by **highest player-impact per engineering hour** (after `docs/handoffs/HANDOFF-CHATGPT-ROUTE.md` Tasks 1–6).

### Priority 1 — Unify Core Lobby & Gameplay (Massive Immediate Win)
1. **Merge `feat/lobby-monetization-ui` (`87cf5cb`) into `integrate/express`:** Brings Midnight Dream Town lighting, looping Christmas music, Train Shop Conductor NPC, Elf NPC, Donation Spot & Goals, base kiosks, and auto-depart Boarding Pads into the live gameplay build.
2. **Expose all 22 Elf Classes in the Lobby (`ClassConfig.luau` + `ClassShopUiClient.luau`):**
   - `ExpressConfig.Classes` already implements **22 fully functional elf classes across 6 rarities** (Common → Mythic), while `ClassConfig.luau` currently only lists **6**.
   - Sync `ClassConfig.luau` to mirror all 22 classes (grouped by rarity badge in the Class Shop UI, showing exact perks, Ornament price, optional fixed-price Robux unlock where applicable, and unlock condition for Mythic/event classes — keeping fixed-price / non-random compliance unless paid-random odds + `PolicyService` checks are explicitly approved).
3. **Sync 60 km Contracts Across Core & UI:**
   - Update `GameConfig.RouteDistanceKm` (`20 → 60`), `StoryBannerClient.luau` milestones, and `QuestConfig.luau` milestones (keep easy daily quests like 10/15/20 km approachable for quick sessions, and add 40 km / 60 km / Nutcracker King milestones).

### Priority 2 — Cohesive Story & Lore ("Why Are We Heading to Krampus?")
Right now, `StoryBannerClient.luau` frames the run as rescuing stranded kids to the Sanctuary while `HouseService.luau` frames players as elves delivering presents while dodging night owls. Unify both into **one punchy premise** with zero heavy cutscene cost:

- **The Premise — *The Last Midnight Express*:**
  > On Christmas Eve, **Krampus** shattered the North Pole rail network and raised **Three Frost Seals** across the 60 km tundra — stranding Santa inside the **North Pole Sanctuary** while corrupted toys, frost monsters, and disguised Mimics overrun the countryside. Your crew of rogue elves fires up the last working locomotive at **Last Stop Depot** with two jobs: **save Christmas Eve along the line** (deliver presents to snowed-in homes and rescue stranded travelers) and **smash through all three seals** (the Abominable Snowman at 20 km, the Nutcracker King at 40 km, and Krampus at 60 km) to reopen the Sanctuary before dawn dies.
- **How to tell it cheaply & effectively in-game:**
  1. **1-Screen Boarding Dispatch** (skippable, shown once on departure): 3 short lines establishing the mission ("Three Seals. 60 Kilometers. Break Krampus's lock on the Sanctuary.").
  2. **Dynamic Conductor Radio Dispatches** (`StoryBannerClient.luau` + server cues): Trigger short flavor lines on departure, first house delivery, first Mimic warning, entering each rolled biome variant, approaching each of the 3 bosses, cracking a Rare Vault, and opening the Sanctuary Gates.
  3. **Collectible Field Notes / Torn Journals (8–12 lore scraps):** Physical glowing pages placed inside unique POIs, Safe Zones, and Rare Finds. Interacting pops a short 2–3 sentence lore toast (explaining Krampus's curse, how Mimics imitate travelers, the Nutcracker King's fall, hints about Rare Vaults & boss weak points) and logs the note into a simple **Journal / Codex** tab — pure Wiki/Trello gold.
  4. **Sanctuary Gate Finale:** When Krampus falls at 59.7 km, shatter the crimson seal barrier with a golden light burst, open the Sanctuary archway, light the giant Sanctuary Tree & beacon, and play a celebratory victory toast + run summary card.

### Priority 3 — Weapons & Tools Expansion (Real 2-Hour Progression Curve)
Currently there are only **6 tools** (`SnowShovel`, `CandyCaneRifle`, `IcicleShotgun`, `PresentBomb`, `SnowballTurret`, `PresentCannon`). For a 2-hour run and a real Wiki arsenal, add tiered gear unlocked across stations and Rare Finds:

**New Weapons (5–6 additions):**
| Weapon | Role / Tier | How It Feels & Why It Matters |
|---|---|---|
| **Peppermint Revolver** | Early Sidearm (Leg 1–2 shop, cheap ~100 JB) | Bridges the gap from bare Snow Shovel to Rifle; snappy 6-shot sidearm so early crews feel armed without breaking economy. |
| **Ice Pickaxe / Bell Mace** | Upgraded Melee (Leg 2–3 shop / POI) | Heavy melee that breaks Frozen Track Blockades **2× faster** than Snow Shovel and staggers Frostbitten Elves / armored enemies. |
| **Frostbite Carbine / Icicle Lance** | Precision Sniper (Leg 3–4 shop / Vault) | High single-target & weak-point multiplier; counters `IcicleSniper` enemies and rewards skilled aim on Nutcracker King's Wind-Up Key & Krampus's back. |
| **Furnace Flamer / Cocoa Torch** | Fuel-Powered Heavy (Leg 4–5 shop / Rare Find) | Close-range cone that melts ice enemies, deals bonus damage to Frostbitten Elves/Snowman minions, and rapidly thaws blockades — **unique trade-off: burns a tiny bit of coal/fuel or special canisters**. |
| **Tinsel Gatling** | Endgame Heavy (Santa's Lost Vault / Leg 5 shop) | High-rate sustained fire for Leg 6 & Krampus siege; heavy recoil and ammo-hungry so crews must manage Ammo Boxes. |

**New Survival Tools & Consumables (5 additions):**
| Tool / Item | Function / Gimmick |
|---|---|
| **Warmth Lantern / Flare Gun** | Cuts through blizzard whiteouts/darkness in a wide radius AND briefly forces nearby disguised Mimics to flash a tell (cooldown-gated so it aids detective work rather than trivializing it). |
| **Grappling Hook / Tow Rope** | Snag loose coal/presents/loot from the roadside onto a moving train, OR reel a downed teammate back onto the caboose! Instant clip-worthy co-op tool. |
| **Spyglass / Binoculars** | Zoom down the track ahead to scout upcoming blockades, POI types, elites, and passenger stops before committing to brake. |
| **Frost Mine / Bear Trap** | Placeable floor trap inside train cars or outside doors — roots/damages leapers, sappers, or mutating Mimics. |
| **Hot Cocoa Thermos** | Quick personal heal + 15 s immunity to Frostbitten Elf chills & whiteout frostbite. |

### Priority 4 — Train Cars & Track Gimmicks (Signature Moments)
Make the **train itself** evolve over the 2-hour journey and create memorable co-op decisions:
- **New Train Cars (3 additions):**
  1. **Coal Tender Car:** Increases effective fuel storage (+60% reserve hopper) and auto-feeds the furnace slowly when stoked; huge quality-of-life purchase for 60 km runs.
  2. **Workshop / Armory Car:** Lets crews convert spare loot/scrap into **Ammo Boxes**, **Repair Planks**, or **Present Bombs** while rolling between stations.
  3. **Medbay & Quarantine Car:** Slowly regenerates crew health while riding AND has a **lockable quarantine cage** where crews can isolate a suspicious passenger until nightfall to test if they're a Mimic! *(Signature clip-worthy gimmick.)*
- **Track & Weather Gimmicks (3 additions):**
  1. **Rail Switch / Siding Fork (1–2 per run):** A glowing manual track lever ~400 studs before a siding. A crew member can jump off, flip the lever before the locomotive reaches the switch, and divert briefly onto a high-risk siding leading directly to a **Rare Find** or supply cache before rejoining the main line.
  2. **Heavy Cowcatcher Ram (Locomotive Upgrade):** Bought at mid-run stations; lets the locomotive smash through Frozen Track Blockades at `FULL` speed with reduced hull damage (still costing fuel + triggering an ambush).
  3. **Krampus-Bell Night (Late-Leg Event):** Starting in Leg 4–6, a chance for a night to become a **Blood-Bell Night** (crimson aurora sky, distant bell toll, faster spawns, +50% Bounty payout + bonus Ornaments for surviving until dawn).

### Priority 5 — Audio, Juice & Beta Launch Gate
Before opening a public beta, complete these concrete polish & owner steps:
1. **Audio Pass:** Populate `ExpressConfig.Sounds` (train horn, chug/furnace loop, rifle/shotgun/revolver/flamer shots, shovel/pickaxe swing, explosion, boss roar, bell toll, vault crack, station bell) and `src/shared/Contracts/AssetIds.luau` with licensed Roblox audio IDs.
2. **Studio Phone & Co-op Playtest (`docs/handoffs/CLAUDE_HANDOFF_REPORT.md` / `docs/handoffs/CHATGPT_HANDOFF_REPORT.md`):**
   - Verify `ExpressConfig.Train.CarryMode` (`Conveyor` vs `ClientDelta`) on a moving train with 2+ players.
   - Audit mobile landscape/portrait HUD for overlaps between Core HUD (`HudClient`) and Gameplay overlays (`TrainEffectsClient` toasts, boss bar, ammo, quest tracker).
   - Verify custom R15 enemy/boss rigs and terrain `FillBlock` frame time on low-end mobile emulation.
3. **Wiki Auto-Export Script:** Implement `scripts/export-wiki.luau` → generates `docs/WIKI-DATA.md` directly from live config tables so Trello/Wiki launch is day-one ready.
4. **Owner Creator Hub & Community Steps:**
   - Paste approved Gamepass & DevProduct IDs into `src/shared/Contracts/MonetizationConfig.luau`.
   - Set `SocialConfig.GroupId` to the owner's Roblox Group ID and seed launch promo codes in `CodeService.luau`.
   - Set up the **Trello board** (seeded from `docs/WIKI-DATA.md`) and **Discord server** (`#announcements`, `#codes`, `#lfg-nightmare`, `#run-flex`, `#wiki-trello`, `#bug-reports`) and link both on the Roblox Experience & Group pages.
   - Run an isolated test-experience check (saves, revives, gifts, leaderboards) before opening the public beta.

---

## Recommended Build Sequence for Next Sessions

1. **Session A (ChatGPT — `docs/handoffs/HANDOFF-CHATGPT-ROUTE.md`):** Recover/finish Claude's 60 km route, 6 legs, biome variants, themed safe zones, expanded enemies + elites + Nutcracker King, hired hands, side quests, rare finds, 2h pacing, client tracker, and `scripts/check.sh`.
2. **Session B (Lobby & Class Unification):** Merge `feat/lobby-monetization-ui` into `integrate/express`, expose all **22 Elf Classes** in `ClassConfig.luau` & `ClassShopUiClient.luau`, add Lobby Codes/Community board + upgraded End-of-Run Share Card, and sync 60 km quests/milestones.
3. **Session C (Story, Weapons, Tools & Gimmicks):** Add the unified *Last Midnight Express* story dispatches & collectible Field Notes/Codex, the 5 new weapons + 5 utility tools, the 3 new train cars (including the Mimic Quarantine Car), Rail Switches / Blood-Bell Nights, and `scripts/export-wiki.luau` (`docs/WIKI-DATA.md`).
4. **Session D (Studio Playtest & Beta Launch):** Owner Studio phone + 2-player playtest, audio IDs, Creator Hub IDs, Roblox Group & Discord/Trello setup, and public beta launch.
