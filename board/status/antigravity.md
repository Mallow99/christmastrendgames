# Antigravity status
Updated: 2026-12-06 17:53 CT
State: IDLE
Branch: main
Plan: `docs/plans/LAUNCH-EXECUTION-PLAN.md` (Phases A–E2 COMPLETE; Phase F Owner Launch Gate remains) + Closed-Loop Agent Harness (`docs/AGENT-LOOP.md`)

**Files I own right now:** none (zero scratch-workspace files touched).

**Landed on `main`:**

- **Closed-Loop Agent Engineering & Studio QA Harness (`tools/agent_loop/`, `scripts/loop.cmd`, `scripts/check.cmd`, `scripts/loop.ps1`, `scripts/check.ps1`, `board/queue.json`, `docs/AGENT-LOOP.md`, `prompts/AGENT-LOOP.md`):**
  1. Native Windows check pipeline (`check --fast` / `check --full`) covering strict-mode + forbidden-path guardrails, `stylua`, `selene` (0/0), `luau-lsp analyze` (0 errors), `rojo build` (with fallback to `build/game.rbxl` if Studio locks the canonical `.rbxl`), and affected or all 85 Lune test suites with JSON/Markdown reports in `build/agent-loop/`.
  2. Live Roblox Studio MCP integration (`studio_mcp.py`, `studio_sync.py`, `studio_qa.py`) supporting Edit-mode script drift detection & live hot-sync (194/194 scripts checked, no Studio restart needed), automated `smoke`/`depot`/`full`/`mobile` Play Solo QA suites with screenshot capture and runtime console-error gating, and `RojoManagedPlugin.rbxm` installed in `%LOCALAPPDATA%\Roblox\Plugins`.
  3. Task queue (`board/queue.json`) separating autonomous-ready engineering tasks (`NPE-001`..`NPE-004`) from `owner_only` Phase F launch work (`NPE-OWNER-001`), plus `watch` and bounded `autopilot` modes.
  4. Verified green: Python unit tests (5/5 OK), `check --full` (85/85 Lune suites + `luau-lsp` 0 errors + `selene` 0/0 + `stylua`), `studio-sync --dry-run` (194/194 in sync), `studio-qa --suite depot` (PASS, 12.36s, `console_errors=0`, `01_lobby.png` & `02_depot.png`), `check --fast` (13.61s), `status`, `preflight`, `queue list`, `autopilot --dry-run`.

- Verified Codex's consolidated Phase 1 merges on `main` (`8462569`, `ab8597d`, `5f52a2a`, `fa34c7c`; all 3 temporary worktrees/branches removed; 82/82 baseline Lune suites passed).
- Live Studio Play Solo fixes (`77d5c27`, `bd648fc`):
  1. **Frame-1 Client Replication Crashes** (`src/client/Gameplay/ExpressClient.client.luau`, `src/client/UI/MainUiBootstrap.client.luau`, regression test `tests/ExpressClientStartupOrder.luau`): Added `WaitForChild` guards on shared `ReplicatedStorage` folders and sibling `PlayerScripts` folders so `TrainEffectsClient` and `MainUiBootstrap` never fail on sequential folder replication.
  2. **Dev Commands & Modern Chat** (`default.project.json`, `src/server/Gameplay/DebugCommands.luau`, regression test in `tests/DevCommands.luau`): Enabled `"TextChatService": { "$properties": { "ChatVersion": "TextChatService" } }` in `default.project.json` and added a `Player.Chatted` fallback in `DebugCommands.Start()`.
  3. **Sleigh & Sled Carriage Meshes (`src/server/Gameplay/MeshLoader.luau`, `tests/ExpressMeshBodies.luau`):** Normalized `Pivot` rotation/PivotOffset, allowed `0.001` scale down for 100x cm FBX imports, and painted untextured default-grey pieces from the `tools/blender/sleigh.py` & `sled_cars.py` palette. Verified live in Studio Play Solo (`0` console errors, `SantaSleigh` `13.59 x 10.65 x 41.96` studs, `Sleigh_Caboose` `15.01 x 13.80 x 21.90` studs, clean riding at `55 spd`).
- **Physics-First Carry, Drop-In Magic Stove & North Pole Starting Depot (latest commit on `main`):**
  1. **No Starting Sack / Physics-First Carrying (`ExpressConfig.luau`, `DragClient.luau`, `MobileControlsClient.luau`, `FirstPersonClient.luau`):** Changed `BaseLoadout` from `{"Sack", "SnowShovel"}` to `{"SnowShovel"}` so players spawn with empty hands ready for physics grabbing. Removed `[G]`/`ButtonX`/`Fuel`/`Burn`/`Pack` carry buttons from desktop/gamepad/touch HUDs, gated `[F]` Sack store behind explicit `Sack` equip, added mouse-wheel carry distance adjustment (`4..10` studs), and added an orange `ExpressFurnaceHighlight` on `FurnaceMouth` whenever holding fuel.
  2. **No-Button Magic Stove Fueling & Deck Snap (`TrainBuilder.luau`, `MeshLoader.luau`, `ItemDragService.luau`):** Removed `StokePrompt` from `FurnaceMouth`, added an iron `FurnaceHopper` collar, ember particles, and `"MAGIC STOVE\nDROP FUEL IN"` billboard. `ItemDragService` now continuously auto-burns held fuel pushed within `3.8` studs of `FurnaceMouth` AND loose/tossed fuel entering within `4.2` studs of `FurnaceMouth` (in addition to dropping near the stove), and raycast-snaps dropped items onto car decks/cargo before welding.
  3. **Festive North Pole Starting Depot (`WorldStreamer.luau`, `ShopShelfService.luau`, `PresentService.luau`, `CrewService.luau`, `StarterGuide.luau`, `RunManager.luau`):** Upgraded `_buildDepot` into a festive dispatch compound (`DepotPlatform` flush at `Y = 3.9` with two `BoardingBridge` spans to Caboose & Sleigh, north/south access steps, overhead canopy & snow trim, hanging warm lanterns, `DepotSign`, `PresentDock`, `CoalBin`, `DepartureArch` at `StartZ + 16`, and `BufferStop` at `StartZ - 60`). Players now spawn on the Depot platform with their difficulty's starting cash (`$200 JB` Normal / `$300 JB` Easy / `$150 JB` Hard / `$100 JB` Nightmare), buy physical starter supplies (`Coal`, `Bandage`, `HotCocoa`, `RepairPlanks`, `BarbedWire`, `AmmoBox`, `KnitHelmet`) from `ShopShelf_Depot`, grab un-welded starting presents from `PresentDock` to load onto the sleigh, put starter coal from `CoalBin` straight into the Magic Stove, and follow the updated `Load -> Fuel -> Drive` starter guide.
  4. **Verification (`84/84` Lune suites passing):** `stylua --check src tests` clean, `selene src tests` 0 errors / 0 warnings, `tests/ExpressPhysicsDepot.luau` (19 checks, 0 warnings), `tests/ExpressStarterGuide.luau` (8 checks), `tests/ExpressClient.luau` (89 checks, 0 warnings), `tests/ExpressMobileHud.luau` (556 checks), `tests/ExpressShopShelf.luau` (18 checks), `tests/ExpressRun.luau` (441 checks, 0 warnings), plus `83/83` remaining suites in `tests/*.luau` and `src/server/Core/tests/*.luau`.

**Live Studio QA verified on prior `bd648fc` build (0 console errors):**

- Midnight Dream Town lobby spawn & lighting, Welcome modal (`Skip guide`), `LobbyMenu` `Hide`/`Show menu`, and all 11 modals (`Classes`, `Train shop`, `Holiday calendar`, `Quests`, `Field Journal`, `Donations`, `Gifts`, `Holiday shop`, `Codes & Updates`, `Travel guide`, `Settings`) open and close cleanly without sticking.
- `Settings` toggles (`Music`, `Sound effects`, `Ambience`, `Screen shake`) flip attributes and `SoundService` SoundGroup volumes (`0.5` <-> `0`).
- Solo Boarding -> Departure onto Santa's Sleigh, Dispatch card skip, clean non-overlapping HUD, Throttle FULL (`55 spd`), and walking/jumping aboard `SantaSleigh` + `Sleigh_Caboose`.

**Minor non-blocking UI polish notes (observed in Studio screenshots):**

- Long 2-line ride-request toast (`"2 travelers by the tracks asked for a ride to Candy Cane Junction. Stop to let them..."`) clips the last words at `812x617`; 6 lined-up `Present` billboards cluster visually in the caboose aisle.

**Stage E2 Live Studio Play Solo QA + Fixes (latest commit on `main` — `0` Studio script errors):**

- **Starting Depot & Departure:** Verified spawn on `DepotPlatform`, `$200 JB` starting cash, `0` ambient enemies at depot, `ShopShelf_Depot` purchase (`Coal` `$35 JB` -> `$165 JB` spawning on `CounterMat`), physics `Present` grab/drop welding onto `Caboose`, `Coal` carried into `FurnaceMouth` triggering orange `ExpressFurnaceHighlight` and auto-burning (`+25%` fuel to `90%`) with zero button press (`StokePrompt = false`, `FurnaceHopper = true`), and `FULL` throttle driving smoothly through `DepartureArch` with 2-line toast wrapping cleanly.
- **Full Run Loop (`/cmd` Pass):** Verified `/loadout gunner` + `/god` + `/wave 4` (`Icicle Shotgun` firing, 7x `ExpressPopup` damage numbers, enemy kill bounty), `/station` Safe Stop (`SellPad` selling `/loot coal 1` for `+$10 JB`, Infirmary `/hurt 60` armor-mitigated + `HealPrompt`, Repair Yard `/damage 50` + `SleighRepairPrompt`, Outfitter stands, 6 `Station Guard`s), `/town` + `/vault` (`Frostbite` setback + 5-digit `ToyBankVault`), `/boss krampus` + `/win` Victory Run Report (`59.62 km`, `+50 Ornaments`), clean return to Midnight Dream Town lobby, and clean Pad 1 re-board/leave.
- **3 Live Bugs Caught & Fixed:**
  1. `src/server/Gameplay/DebugCommands.luau` (`tests/DevCommands.luau`): Reparent `Express_*` `TextChatCommand`s into `TextChatService.TextChatCommands` via `ChildAdded` when Roblox creates `TextChatCommands` after frame 1.
  2. `src/client/Gameplay/DragClient.luau` (`tests/ExpressClient.luau`): Clear `hovered` & sync `updateTooltip` every frame when carrying ends or an item is destroyed so `ExpressDragTooltip` hides immediately when coal burns in the Magic Stove.
  3. `src/server/Train/TrainBuilder.luau` (`tests/ExpressMeshBodies.luau`): Narrow `DashboardConsole` to `7.8` design studs (`±5.46` world) inside `SleighSide` and raise/space `TimeGauge`, `FuelGauge`, `SpeedGauge`, `DistanceGauge` (`FLOOR + 4.72`, `dashboardZ - 0.28`) cleanly atop the sloped console.
- **Verification (`84/84` Lune suites passing):** `stylua --check src tests` clean, `selene src tests` 0/0, `luau-lsp analyze` 0 errors across all 188 Rojo-mapped scripts, all 84 Lune suites passing (`DevCommands`, `ExpressClient` 102 checks, `ExpressMeshBodies` 111 checks, `ExpressPhysicsDepot` 20 checks, `ExpressRun`, `ExpressMobileHud`, etc.), `C:\Users\poyob\Documents\NorthPoleExpress.rbxl` rebuilt.

**Remaining Monday Dec 7 Launch Checklist (Phase F — Owner-only steps):**

- Creator Hub Game Pass & Dev Product IDs in `src/shared/Contracts/MonetizationConfig.luau` (currently `0`).
- Roblox Group ID in `src/shared/Contracts/SocialConfig.luau` (`GroupId = 0`).
- Verified Christmas lobby music ID in `src/shared/Contracts/AssetIds.luau` (`LobbyMusic = 0`).
- Set `ExpressConfig.Debug.CreatorCommands = false` before public launch (`docs/PLAYTEST.md`).
- Store icon (`512x512`), 2-5 thumbnails (`1920x1080`), maturity questionnaire, experience settings, and private servers in Creator Hub.
- Real 2-player co-op and physical phone pass in a private published test experience (required to validate live Analytics, `PromptSetFavorite`, `ProcessReceipt`, and uploaded asset permissions).
