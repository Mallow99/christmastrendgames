# Handoff for ChatGPT — Beta Content, Lobby Unification, Story, Gear & Wiki/Community Hooks

**Prepared:** 2026-12-01  
**Base branch:** `integrate/express` (create a feature branch, e.g. `feat/beta-content-and-lobby`, off `integrate/express`)  
**Parallel lane rule:** **Claude** will resume the 60 km route / biome variants / themed safe zones / enemy roster / hired hands / side quests / rare finds work (`docs/handoffs/HANDOFF-CHATGPT-ROUTE.md`) once its usage resets. **Do NOT edit Claude's route/world/enemy files** so both branches merge cleanly with zero wasted work.

---

## Strict File-Lane Separation (Avoid Merge Conflicts with Claude)

### Files ChatGPT OWNS for this task
- `src/server/Core/*` (LobbyBuilder, ClassShop/Monetization/Quests/Codes/RunBridge/RunSettlement/ProfileSchema)
- `src/client/UI/*` (ClassShopUiClient, StoryBannerClient, HudClient, RunSummary/Codex UI, LobbyUiClient, TrainShopUiClient)
- `src/client/Gameplay/WeaponClient.luau` (and new client modules if needed)
- `src/shared/Contracts/*` (`ClassConfig.luau`, `MonetizationConfig.luau`, `QuestConfig.luau`, `CarUpgradeConfig.luau`, `SocialConfig.luau`, `Types.luau`, plus **new** additive contract/data modules like `ArsenalConfig.luau`, `LoreConfig.luau`)
- `src/server/Gameplay/WeaponFactory.luau`, `CombatService.luau`, `ItemFactory.luau`
- `src/server/Train/TrainBuilder.luau`, `ExtraCarManager.luau`
- **New modular server files** (zero conflict with Claude):
  - `src/server/Gameplay/LoreNoteService.luau`
  - `src/server/Gameplay/QuarantineService.luau` (or inside `ExtraCarManager` / new car module)
- `scripts/export-wiki.luau` → generates `docs/WIKI-DATA.md`
- New test files under `tests/` (e.g., `tests/BetaContent.luau`, `tests/WikiExport.luau`)

### Files ChatGPT MUST AVOID editing (Claude's active lane)
- `src/server/World/RouteGenerator.luau`, `WorldStreamer.luau`, `PoiFactory.luau`, `SafeZoneService.luau`, `TrackHazardService.luau`, `DayNightService.luau`, `HouseService.luau`
- `src/server/Gameplay/EnemyService.luau`, `BossService.luau`, `BossMechanics.luau`
- `tests/ExpressRoute.luau`, `tests/ExpressPacing.luau`
- **Minimize or avoid edits to `src/server/Gameplay/ExpressConfig.luau`:** Put new weapons, tools, train cars, and lore notes in additive modules (e.g., `src/shared/Contracts/ArsenalConfig.luau` / `LoreConfig.luau`) and merge/reference them cleanly so Claude's 60 km `ExpressConfig.luau` changes don't conflict! *(For `RunManager.luau`, keep any hook-ups tiny and isolated at the bottom/init.)*

---

## Workstream Checklist (Execute in Order)

### Task 1 — Merge Lobby Updates & Expose All 22 Elf Classes
1. Merge `origin/feat/lobby-monetization-ui` (`87cf5cb`) into your feature branch (brings Midnight Dream Town lighting, looping music, Train Shop Conductor NPC, Elf NPC, Donation Spot & Goals, base kiosks, auto-depart pads).
2. **Sync all 22 Elf Classes** from `ExpressConfig.Classes` / `ExpressConfig.ClassCatalog` into `src/shared/Contracts/ClassConfig.luau`:
   - Preserve exact IDs, DisplayNames, Rarities (`Common`, `Uncommon`, `Rare`, `Epic`, `Legendary`, `Mythic`), Ornament costs, optional fixed-price Robux unlocks (placeholder IDs `0` in `MonetizationConfig.luau` — never create real IDs), and descriptions.
   - Update `ClassShopUiClient.luau` so all 22 classes browse cleanly on mobile (rarity tabs or grouped scrollable sections, rarity color badges, clear perk breakdown, fixed-price Ornament/Robux buttons; Mythic classes clearly labeled as milestone/event/unlockable — **no paid random lootboxes**).
   - Verify `RunBridge.luau` passes all 22 class IDs cleanly to `RunManager.StartRun`.

### Task 2 — Unified Story & Collectible Lore ("The Last Midnight Express")
1. **Unify the premise** (from `docs/BETA-ROADMAP.md`): Krampus shattered the North Pole rail line and raised **Three Frost Seals** (Abominable Snowman, Nutcracker King, Krampus) trapping Santa inside the Sanctuary; your rogue elf crew rides the last working locomotive to deliver presents, rescue travelers, and break all three seals before dawn dies.
2. **Dynamic `StoryBannerClient.luau`** (route-length agnostic so it works on both 20 km today and Claude's 60 km when merged!):
   - Add a crisp, skippable 1-screen **Boarding Dispatch** on departure.
   - Replace hardcoded 0/5/10/15/20 km strings with dynamic event-driven **Conductor Radio Dispatches** driven by `RouteLeg`, `RouteLegName`, `RouteVariant`, `BossName`, first delivery, first Mimic warning, and Sanctuary victory.
3. **Collectible Field Notes / Torn Journals (10–12 lore scraps):**
   - Data-driven in `src/shared/Contracts/LoreConfig.luau` (Title, Number, Category, WhereFound, 2–3 sentence text with both lore and real gameplay tips like Mimic tells & boss weak points).
   - `LoreNoteService.luau` spawns interactive note pickups at safe roadside/station/POI offsets and awards discovery (persisted in `ProfileSchema.luau` as `DiscoveredNotes`).
   - Add a clean **Codex / Journal** tab in the lobby/HUD UI so players can read collected notes and see locked silhouettes (`3/12 Notes Found`).

### Task 3 — Expanded Weapons & Survival Tools (2-Hour Progression Curve)
Define all new gear in `src/shared/Contracts/ArsenalConfig.luau` (with `DisplayName`, `Tier`, `Category`, `Cost`, `WhereFound`, `Description`, stats) and implement in `WeaponFactory.luau`, `CombatService.luau`, `WeaponClient.luau`, and `ItemFactory.luau`:
1. **5 New Weapons:**
   - `PeppermintRevolver` — cheap early-run 6-shot sidearm (bridges Snow Shovel → Candy-Cane Rifle).
   - `IcePickaxe` — heavy upgraded melee that deals **2× damage to Frozen Track Blockades** and staggers armored/frost foes.
   - `FrostbiteCarbine` — high-precision sniper with bonus weak-point multiplier (rewards aim on Nutcracker King & Krampus).
   - `FurnaceFlamer` — short-range cone flamer that deals bonus damage to ice enemies & thaws blockades fast, consuming a small fuel/canister charge.
   - `TinselGatling` — endgame high-fire-rate heavy weapon (heavy recoil, ammo-hungry, Vault / late-station tier).
2. **5 New Utility / Co-op Tools:**
   - `WarmthLantern` — widens visibility in blizzards/darkness + active pulse (on cooldown) that forces nearby disguised Mimics to flash a tell.
   - `TowRope` (Grappling Hook) — snags loose coal/presents/loot toward the player/train OR pulls a downed teammate closer for rescue.
   - `Spyglass` — toggles a zoomed-in forward FOV to scout track blockades, stops, and elites ahead.
   - `FrostMine` — placeable floor trap that roots & damages enemies or mutating Mimics stepping on it.
   - `HotCocoaThermos` — quick personal heal + 15 s immunity to frost chills & whiteout frostbite.
3. Ensure all new weapons/tools have mobile-friendly touch controls and server-authoritative cooldown/range/damage validation.

### Task 4 — New Train Cars & Co-op Gimmicks
Add 3 specialized cars to `CarUpgradeConfig.luau` / `TrainBuilder.luau` / `ExtraCarManager.luau`:
1. **Coal Tender Car:** Adds a reserve fuel hopper (+60% effective fuel capacity) that trickles fuel into the locomotive furnace when it drops below 40%.
2. **Workshop / Armory Car:** Includes an onboard crafting bench prompt letting crews convert Jingle Bucks or spare loot items into **Ammo Boxes**, **Repair Planks**, or **Present Bombs** while moving.
3. **Medbay & Quarantine Car:** Passive onboard heal aura + a **lockable Quarantine Cage** where crews can seat/lock a suspicious passenger until nightfall to safely test whether they are a Mimic (if it mutates inside, it's trapped/weakened instead of ambushing the main passenger car!).

### Task 5 — Community, Discord & Wiki/Trello Launch Hooks
1. **Lobby Community Fixtures (`LobbyBuilder.luau`):**
   - **Codes & Updates Board** near the spawn/promenade (opens the existing `CodeService` redeem UI + shows current version highlights & active promo codes prompt).
   - **Roblox Group Perk Stand** next to the Boarding Station advertising the `+10% Ornaments` group bonus (`SocialConfig.luau`).
2. **Screenshot-Ready End-of-Run Summary Card (`src/client/UI/`):**
   - Upgrade the run-end modal into a high-contrast, shareable summary card showing: **Outcome (Victory/Defeat), Distance (km), Duration, Route Seed, Legs/Variants Visited, Bosses Defeated, Presents Delivered, Passengers Rescued, Class Used, Ornaments Earned** — formatted cleanly for phones and Discord `#run-flex` screenshots.
3. **Wiki-Bait Titles & Milestones (`QuestConfig.luau` + `ProfileSchema.luau`):**
   - Keep approachable daily quests (10/15/20 km) and add aspirational titles/milestones (*Mimic Detective*, *Vault Breaker*, *Nutcracker Slayer*, *60 km Nightmare Survivor*, *Lore Collector*, *Master Elf*).
4. **Wiki / Trello Auto-Exporter (`scripts/export-wiki.luau` → `docs/WIKI-DATA.md`):**
   - Write a Lune script that reads `ExpressConfig`, `ClassConfig`, `ArsenalConfig`, `CarUpgradeConfig`, `LoreConfig`, `QuestConfig`, and `HolidayConfig`, and outputs a clean, Trello-column-formatted Markdown reference (`docs/WIKI-DATA.md`) covering every class, weapon, tool, car, enemy, boss, biome, POI, lore note, and milestone.

---

## Verification & Done Condition

Before finishing:
1. Add/update headless Lune tests covering: 22-class lobby/bridge sync, new weapons/tools server validation, new train cars (Tender/Workshop/Quarantine), Lore Note collection/persistence, End-of-Run Summary payload, and `lune run scripts/export-wiki.luau`.
2. Run `bash scripts/check.sh` — **Selene, StyLua, Wally, strict `luau-lsp`, `rojo build`, and ALL Lune test suites must pass with 0 errors**.
3. Push your feature branch (or merge into `integrate/express` if clean) and update the `Latest handoff` block in `AGENTS.md`.
