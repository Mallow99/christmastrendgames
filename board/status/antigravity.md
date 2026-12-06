# Antigravity status
Updated: 2026-12-05 19:44 CT
State: ACTIVE
Branch: main
Plan: `docs/plans/LAUNCH-EXECUTION-PLAN.md` (Phases A–E1 complete; ready for Stage E2 once owner reopens rebuilt `NorthPoleExpress.rbxl`)

**Files I own right now:** none (zero scratch-workspace files touched).

**Landed on `main`:**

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

**Pending Live Studio QA (Stage E2 — right after owner reopens rebuilt `NorthPoleExpress.rbxl`):**

- Starting Depot walkthrough (platform spawn, starting cash, Depot Outfitter Shelf buy, physics present pickup & sleigh loading, no-button Magic Stove drop-in fueling, Departure Arch, zero ambient zombies at Depot), `/loadout gunner` + `/wave 4` combat + damage numbers, `/station` Safe Stop services, `/town` + `/vault`, `/win` settlement + Run Summary Card + `ExpressPromptFavorite`.
- Minor visual observation from Stage E1 screenshot (`QA_Combat_Wave` on prior `bd648fc` build): `DashboardConsole` + `DriverSeat` sit tightly against the sleigh bench; consider trimming `DashboardConsole` width/offset slightly during Stage E2 if needed.

**Remaining Monday Dec 7 Launch Checklist (Owner steps):**

- Creator Hub Game Pass & Dev Product IDs in `src/shared/Contracts/MonetizationConfig.luau` (currently `0`).
- Roblox Group ID in `src/shared/Contracts/SocialConfig.luau` (`GroupId = 0`).
- Verified Christmas lobby music ID in `src/shared/Contracts/AssetIds.luau` (`LobbyMusic = 0`).
- Set `ExpressConfig.Debug.CreatorCommands = false` before public launch (`docs/PLAYTEST.md`).
- Store icon (`512x512`), 2-5 thumbnails (`1920x1080`), maturity questionnaire, experience settings, and private servers in Creator Hub.
- Real 2-player co-op and physical phone pass in a private published test experience (required to validate live Analytics, `PromptSetFavorite`, `ProcessReceipt`, and uploaded asset permissions).
