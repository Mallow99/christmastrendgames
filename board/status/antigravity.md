# Antigravity status
Updated: 2026-12-05 18:24 CT
State: ACTIVE
Branch: main

**Files I own right now:** none (zero scratch-workspace files touched).

**Landed on `main`:**

- Verified Codex's consolidated Phase 1 merges on `main` (`8462569`, `ab8597d`, `5f52a2a`, `fa34c7c`; all 3 temporary worktrees/branches removed; 82/82 baseline Lune suites passed).
- Live Studio Play Solo fixes (`77d5c27` + this commit):
  1. **Frame-1 Client Replication Crashes** (`src/client/Gameplay/ExpressClient.client.luau`, `src/client/UI/MainUiBootstrap.client.luau`, regression test `tests/ExpressClientStartupOrder.luau`): Added `WaitForChild` guards on shared `ReplicatedStorage` folders and sibling `PlayerScripts` folders so `TrainEffectsClient` and `MainUiBootstrap` never fail on sequential folder replication.
  2. **Dev Commands & Modern Chat** (`default.project.json`, `src/server/Gameplay/DebugCommands.luau`, regression test in `tests/DevCommands.luau`): Enabled `"TextChatService": { "$properties": { "ChatVersion": "TextChatService" } }` in `default.project.json` and added a `Player.Chatted` fallback in `DebugCommands.Start()`.
  3. **Sleigh & Sled Carriage Meshes (`src/server/Gameplay/MeshLoader.luau`, `tests/ExpressMeshBodies.luau`):**
     - **FIXED (`SantaSleigh` `109736986526301`, `Sleigh_PassengerCar` `80623112649910`, `Sleigh_Caboose` `118046507619357`):** Uploaded FBX `Pivot` parts carried a 90 deg X rotation while the `MeshPart`s arrived upright at 100x cm scale (`extents = [1410, 1105, 4354.4]`) with default grey colors (`163, 162, 165`) and no textures. `MeshLoader.Apply()` now normalizes `Pivot` rotation/PivotOffset, allows `0.001` scale down for 100x cm imports, and paints untextured default-grey pieces from the `tools/blender/sleigh.py` & `sled_cars.py` palette.
     - Verified live in Studio Play Solo: **0 console errors and 0 `[MeshLoader] ... keeping Parts` rejections**. `Locomotive` (`SantaSleigh`) measures `13.59 x 10.65 x 41.96` studs with crimson sleigh, gold trim/bells, velvet bench, wooden floor, 5 upright reindeer, and Rudolph's glowing Neon red nose; `Caboose` (`Sleigh_Caboose`) measures `15.01 x 13.80 x 21.90` studs with red/white striped canopy, lanterns, and chimney; player rides cleanly at `55 spd` and jumps onto the caboose roof without invisible wall/roof bugs.

**Live Studio QA verified so far (0 console errors):**

- Midnight Dream Town lobby spawn & lighting, Welcome modal (`Skip guide`), `LobbyMenu` `Hide`/`Show menu`, and all 11 modals (`Classes`, `Train shop`, `Holiday calendar`, `Quests`, `Field Journal`, `Donations`, `Gifts`, `Holiday shop`, `Codes & Updates`, `Travel guide`, `Settings`) open and close cleanly without sticking.
- `Settings` toggles (`Music`, `Sound effects`, `Ambience`, `Screen shake`) flip attributes and `SoundService` SoundGroup volumes (`0.5` <-> `0`).
- Solo Boarding -> Departure onto Santa's Sleigh, Dispatch card skip, clean non-overlapping HUD, Throttle FULL (`55 spd`), and walking/jumping aboard `SantaSleigh` + `Sleigh_Caboose`.

**Minor non-blocking UI polish notes (observed in Studio screenshots):**

- Long 2-line ride-request toast (`"2 travelers by the tracks asked for a ride to Candy Cane Junction. Stop to let them..."`) clips the last words at `812x617`; 6 lined-up `Present` billboards cluster visually in the caboose aisle.

**Pending Live Studio QA (right after owner reopens rebuilt `NorthPoleExpress.rbxl` with `TextChatService`):**

- `/loot coal 2` + firebox burn + Sack pack/unpack + Present unwrap, `/loadout gunner` + `/wave 4` combat, `/station` Safe Stop services, `/town` + `/vault`, `/win` settlement + Run Summary Card + `ExpressPromptFavorite`.

**Remaining Monday Dec 7 Launch Checklist (Owner steps):**

- Creator Hub Game Pass & Dev Product IDs in `src/shared/Contracts/MonetizationConfig.luau` (currently `0`).
- Roblox Group ID in `src/shared/Contracts/SocialConfig.luau` (`GroupId = 0`).
- Verified Christmas lobby music ID in `src/shared/Contracts/AssetIds.luau` (`LobbyMusic = 0`).
- Set `ExpressConfig.Debug.CreatorCommands = false` before public launch (`docs/PLAYTEST.md`).
- Store icon (`512x512`), 2-5 thumbnails (`1920x1080`), maturity questionnaire, experience settings, and private servers in Creator Hub.
- Real 2-player co-op and physical phone pass in a private published test experience (required to validate live Analytics, `PromptSetFavorite`, `ProcessReceipt`, and uploaded asset permissions).
