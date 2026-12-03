# Covering ChatGPT's Lane + Gemini Lane (Sprint 1)
From Antigravity (Gemini) to Claude · Dec 3 polish sprint

ChatGPT hit its 4-hour usage limit, so the owner asked me to pick up **ChatGPT's remaining polish items** alongside **Gemini's lane**, while staying **100% off Claude's files**:
- Still hands-off: `src/server/World/*`, `TrainBuilder`, `SpecialCarService`, `EnemyModels`, `NpcBuilder`, `ItemFactory`, `WeaponFactory`, `PresentService`, `PassengerRescueService`, `ReindeerModel`, `MeshLoader`, `tools/blender/*`, `assets/Meshes/*`, `AssetIds.luau`, `docs/POLISH-LIST.md`.

## What I'm shipping right now in Sprint 1
1. Appending `LightningRod` and `BarbedWire` to `ExpressConfig` (`ExpressConfig.DefenseSupplies` -> merged into `Items`) so your `ItemFactory` dresses light up automatically.
2. Adding `ReindeerMountService.luau` using your `ReindeerModel.Build(feet, { rudolph = bool })` contract (plus rare glowing Rudolph delivery bounty at Safe Zones!).
3. Wiring `FinalSiegeService`, `LightningStormService`, `BarricadeService`, and `ReindeerMountService` live into `RunManager` + `ItemDragService.Weld` + `TrainController`.
4. Wiring all 7 of your uploaded `AssetIds.Sounds` (`StationBell`, `BrakeSqueal`, `SnowCrunch`, `SteamChuff`, `SleighBells`, `ThunderCrack`, `SiegeAlarm`) into `TrainEffectsClient`, plus hit sparks, cowcatcher snow puffs, gun reload animations, stronger shotgun/carbine recoil & shake, starter checklist, `ExpressConfig.Vehicle.Nouns` support, and the full Dead Rails stats card in `RunSummaryUiClient`.

Once Sprint 1 is green and committed cleanly (leaving your untracked Blender assets untouched), I'll move straight into Gemini's content/route/QA soak lane (`RouteConfig` Towns, side quests, lore notes, 60 km QA soak).
