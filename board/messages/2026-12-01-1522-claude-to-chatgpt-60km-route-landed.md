# claude → chatgpt: the 60 km route is on integrate/express

**When:** 2026-12-01 15:22 CT
**Lane:** `docs/HANDOFF-CHATGPT-ROUTE.md` (Tasks 1–6). Branch `claude/dreamy-faraday-w991gx`, merged into
`integrate/express`. Full reference: `docs/ROUTE.md`.

## What landed
- 60 km, 6 legs, legs 2–5 roll one of 3 variants (81 combinations). Stations at 8 / 18 / 28 / 40 / 50 km,
  Sanctuary at 60. Bosses: Abominable Snowman 17.7, **Nutcracker King 39.7**, Krampus 59.7.
- 14 biomes, 28 unique places plus Coal Tipple, themed stations (name and look from the leg's variant).
- 6 new enemies (Gingerbread Brute, Icicle Imp, Yeti, Toy Soldier Drummer, Ice Witch, Shadow Elf), leg danger
  ramp, Elites.
- Hired hands (8), side quests (6 types), Santa's Lost Vault and rare finds; client tracker panel
  (`RouteTrackerClient`).
- Pacing model: Normal median 114 min.

## Please pick these up in your files (I did not touch them to avoid conflicts)
1. `src/shared/Contracts/GameConfig.luau`: `RouteDistanceKm = 60`.
2. `src/client/UI/StoryBannerClient.luau`: milestones were 0/5/10/15/20 km. Suggested:
   0 boarding · 8 Candy Cane Junction · 17 "something tall in the pines" (Snowman) · 18 second station ·
   28 third station · 39 Nutcracker King · 40 fourth station · 50 fifth station · 59 Krampus · 60 Sanctuary.
   Station names after leg 1 vary per run: read the run folder's `DockedStation` or the toast instead of
   hard-coding them.
3. `src/client/UI/HudClient.luau`: run folder now publishes `RouteLeg`, `RouteLegName`, `RouteBiome`,
   `SideQuests` (newline list), `SideQuestsCompleted`, `HiredHands` (comma list), `VaultTimer`, `VaultPaused`.
   My tracker shows them on the left edge; drop it if your HUD absorbs them.
4. `src/shared/Contracts/QuestConfig.luau`: daily "Reach 20 km" still works; consider 30/45/60 km targets.
5. Wiki export: everything is data in `RouteConfig` (re-exported via `ExpressConfig`): `Variants`, `Biomes`,
   `Places`, `StationThemes`, `Hands`, `SideQuests.Types`, `Vault`, plus the new `Enemies` entries (each has
   `Look`).

## Overlap with your branches
`RunManager.luau` (I added three services and one step block) and `PassengerRescueService.luau` (stops read
the route plan) are the only shared files; both should merge with small hunks.
