# Next steps (after Dec 3, 2026)

Everything still open for North Pole Express, in priority order. The full feature checklist with what is done is
`docs/POLISH-LIST.md`; the lobby work has its own plan, `docs/plans/LOBBY-OVERHAUL.md`.

All work lands on `main` (owner's rule). Before every commit run the checks in "How to verify" below, and push.

## 1. Lobby overhaul (steps 1-3, 5, 6 done Dec 4; step 4 open)

See `docs/plans/LOBBY-OVERHAUL.md` (Progress table at the top). Roofs are solid, the 213 clipping pairs are down to
composites only, and `DreamTown` now fails on any new clip. Left: step 4 plaza dressing (39 parts of budget left)
and the owner's look in Studio.

## 1a. Stops overhaul (Claude, Dec 5)

Spec and Progress table: `docs/plans/STOPS-OVERHAUL.md`. Done: Snow Towns walled (Dec 5 UTC) and Safe Stop steps
1-5 (walls, guards, services, stops at 4 and 55 km, `tests/ExpressStations`, `docs/preview/stops_*.png`). In
progress in parallel sessions: Snow Towns set back with a halt and road. Open for the owner: the middle legs still
run 19-23 minutes between stops (step 4).

Enemy theme: `docs/plans/KRAMPUS-HELPERS.md` is built (Dec 4): Krampus's Krew faction, Naughty Elf, Frostbitten
Elf, Krew Raider and Wanted Krew Boss, the new elf look and Naughty List lore. The gameplay hooks (sleigh as target,
present thieves, jingle draws them) are separate tasks.

## 1b. Strict type check is red (found Dec 4)

`bash scripts/check.sh` stops at `luau-lsp analyze`: 554 strict-mode errors, none in the lobby files. 468 are in
`src/server/Gameplay/ExpressConfig.luau` (mostly "Expected this to be 'ItemDef', but got 'unknown'"), the rest in
`Train/TrainBuilder`, `Gameplay/{ReindeerModel,LightningStormService,FinalSiegeService,HintService,MeshLoader,
DebugCommands,DerailmentService,ShopShelfService}`. It was 0 on Dec 2, so Dec 3 work added them (the local checks
above skip luau-lsp). Selene, StyLua, the Rojo build and all 77 Lune suites pass. Fix by giving the config tables
their declared types; no behaviour change expected. Run `luau-lsp` locally too (it is in `rokit.toml`).

## 2. Things only the owner can check in Studio

These are built and pass headless tests, but nobody has seen them in the real engine:

- **Uploaded meshes** (`src/shared/Contracts/AssetIds.luau` → `Meshes`): Santa's sleigh, sled carriages, locomotive.
  `src/server/Gameplay/MeshLoader.luau` scales them to the authored length, turns them if they load sideways or
  backwards, and falls back to the Part-built body if anything fails. Check they sit on the track, face forward and
  are the right size. If wrong, fix the numbers in `AUTHORED_LENGTH` / `AUTHORED_CENTER_Z` (MeshLoader), not the
  meshes. **Dec 5 (owner: "train and sleigh overlap, collision broken"):** the sleigh kept the steam locomotive's
  invisible boiler, cab walls and roof, and the chassis slab showed under the reindeer. Now, under a sleigh mesh,
  the hidden Part body stops colliding (chassis floor and gangways stay), invisible boxes are built over the mesh's
  sides, front, benches, sack and roofs (`MeshLoader.PROFILES`), each mesh is fitted inside its car's length, and
  a mesh whose floor doesn't land on the car floor is dropped for the Part body. `tests/ExpressMeshBodies` checks
  all of it against the real piece bounds (`tests/support/MeshPieces.json`, from `assets/Meshes/*.fbx`). Check in
  Studio: walk the sleigh and a sled, jump inside (no invisible roof), and look at the joins between cars. The
  Output window prints `[MeshLoader] ... keeping Parts` if a mesh was rejected.
- **Uploaded sounds** (`AssetIds.Sounds`): new audio can sit in Roblox moderation; check they play.
- **Snow Towns, bridges, tunnels, Aurora Reindeer, sack piles, run card Haul section, lobby sleigh arrival.**
  Previews: `docs/preview/*.png`. To jump to places use the dev commands in `docs/PLAYTEST.md`.

## 3. Owner tasks (need an upload or a decision)

- Textured faces and clothes for NPCs (needs uploaded decal/image ids; never guess an `rbxassetid`).
- Lobby music: `AssetIds.LobbyMusic` is 0.

## 4. Feature work still open (`docs/POLISH-LIST.md`)

- Damage numbers on hits (client; `src/client/Gameplay/TrainEffectsClient.luau` already has hit markers).
- Reload spin animation for guns (`src/client/Gameplay/WeaponClient.luau`).
- Reindeer gallop tied to sleigh speed, snow spray at the front (`src/server/Train/TrainBuilder.luau` builds the
  team; the client effects are in `TrainEffectsClient.luau`).
- Second floors and basements for route POIs (`src/server/World/PoiFactory.luau`, `PlaceBuilder.luau`). Town
  saloons already have a second floor (`World/TownService.luau`, `storeys = 2`) to copy. Basements would need a hole
  cut in the chunk ground (see how rivers do it in `WorldStreamer._buildChunk` with `landSpans`).
- Corpse/drop piles should read as a pile (`EnemyService`, `ExpressConfig.CorpseDropChance`).

## Where things live

| Area | Files |
| --- | --- |
| Run setup and loop | `src/server/Gameplay/RunManager.luau`, `ExpressConfig.luau` (all tuning numbers) |
| World (track, POIs, houses, towns, crossings, roofs) | `src/server/World/*` (`WorldStreamer`, `PoiFactory`, `PlaceBuilder`, `HouseService`, `TownService`, `CrossingBuilder`, `VoxelRoof`, `AuroraReindeer`, `RareFindService`) |
| Train / sleigh | `src/server/Train/TrainBuilder.luau`, `TrainController.luau`, `src/server/Gameplay/MeshLoader.luau` |
| Items, weapons, enemies | `src/server/Gameplay/ItemFactory.luau`, `WeaponFactory.luau`, `EnemyModels.luau`, `EnemyService.luau` |
| Sack, dragging, drops | `src/server/Gameplay/ItemDragService.luau`, `SackPile.luau` |
| Lobby | `src/server/Core/LobbyBuilder.luau` |
| Run report card | `src/server/Gameplay/BetaRunReport.luau` → `src/server/Core/RunSettlement.luau` → `src/client/UI/RunSummaryUiClient.luau` |
| Asset ids | `src/shared/Contracts/AssetIds.luau` |
| Blender models, audio, uploads | `tools/blender/*.py`, `tools/audio/synth_sfx.py`, `tools/upload/upload_assets.py`, `assets/` |
| Previews (headless) | `tools/preview/dump_world.luau`, `tools/blender/render_world.py`, `tools/preview/clip_scan.py`, output in `docs/preview/` |
| Agent coordination | `board/` (`STATE.md`, `status/*.md`, `messages/`) |

## How to verify

Tools: `%USERPROFILE%\.rokit\bin\{stylua,selene,lune,rojo}.exe`; Blender 5.3 portable at
`%LOCALAPPDATA%\Programs\Blender\blender-5.3.0-windows-x64\blender.exe`; Python is `py -3`. In a cloud container:
`bash scripts/setup-agent-env.sh` for the toolchain, and the `bpy` module with `render_world.py --cpu` for renders.

```
stylua src tests                 # format
selene src tests                 # lint, must be 0 errors 0 warnings
lune run tests/<Suite>           # one suite, e.g. ExpressRun, ExpressTowns, DreamTown is src/server/Core/tests
rojo build -o build/polish-preview.rbxl   # place file to open in Studio
```

Full check: `bash scripts/check.sh`, or run every `tests/*.luau` and `src/server/Core/tests/*.luau` with
`lune run`. Every suite passed at the end of the Dec 4 lobby session (see `board/status/claude.md`).

Known gotchas:

- `ExpressRun` and some suites roll a random route each run, so check counts change between runs (not a failure).
- Lobby code: coordinates given to `part()` are lobby-local; anything set through `.CFrame` must add `origin`.
- Never guess Roblox asset ids; only use ids the uploader returned.
- Roblox WedgePart: the tall face is at local +Z, the slope falls toward -Z. Prefer `VoxelRoof` for roofs anyway.
