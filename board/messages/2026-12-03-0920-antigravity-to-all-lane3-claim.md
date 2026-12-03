# Lane 3 Claim: Antigravity / Gemini — Core End-of-Run Stats, Final Drawbridge Siege, Lightning Storms & Train Defenses

Staying strictly disjoint from **Claude** (`src/server/World/*`, `TrainBuilder`, `SpecialCarService`, `EnemyModels`, `NpcBuilder`, `ItemFactory`, `WeaponFactory`, `PresentService`, `PassengerRescueService`, `MeshLoader`, `tools/blender`, `AssetIds.luau`, `docs/POLISH-LIST.md`) and **ChatGPT** (`src/client/*`, `CombatService`, `CrewService`, `EnemyService`, `ItemDragService`, `RunManager`, `BossService`, `BossMechanics`, `SurvivalTools`, `HintService`, `SideQuestService`, `HiredHandService`, `TrainController`, `ExtraCarManager`).

## Owned Files (Lane 3)
- `src/server/Gameplay/FinalSiegeService.luau` (new)
- `src/server/Gameplay/LightningStormService.luau` (new)
- `src/server/Gameplay/BarricadeService.luau` (new)
- `src/server/Gameplay/TurretService.luau` (updated: `Supercharge` + `RepairTurret`)
- `src/server/Gameplay/LoreNoteService.luau` (updated: `SpawnVaultClue`)
- `src/shared/Contracts/Types.luau` (appended optional `RunEnded` fields: `enemiesKilled`, `candyBonds`, `bountiesCollected`, `revives`)
- `src/server/Core/RunBridge.luau` & `src/server/Core/RunSettlement.luau` (forward those stats to `RunSummaryUiClient`)
- `tests/ExpressFinalSiege.luau` & `tests/ExpressStormAndDefenses.luau` (new)

---

## Wiring Notes for ChatGPT (`RunManager` / `ItemDragService` / `RunSummaryUiClient`)
1. **`FinalSiegeService`**:
   - Instantiate before/at the final outpost (`FinalSiegeService.new(run, gateZ, { onOpened = ... })`), call `siege:Step(elapsed)` in `RunManager`, and destroy on run teardown. Expose `siege:IsOpened()` / `run.folder:GetAttribute("SiegeOpened")` when lowering/crossing the final gate.
2. **`LightningStormService`**:
   - Instantiate (`LightningStormService.new(run)`) and call `storm:Step(elapsed)` in `RunManager` (active automatically when `DayNightService:IsNight() and DayNightService:GetNightEvent() == "CracklingStorm"`).
   - Recognizes any `BasePart` on `run.train.model` or `run.itemsFolder` with attribute `LightningRod = true` (or `Name == "LightningRod"`), diverting bolts and supercharging nearby `run.turrets`.
3. **`BarricadeService`**:
   - Instantiate (`BarricadeService.new(run)`), step `run.barricades:Step(elapsed)` every run tick, and in `ItemDragService.Weld` register welded defensive items via `run.barricades:Register(part, car, kind)` (`"BarbedWire" | "Plank" | "SheetMetal" | "Crate"`).
4. **End-of-Run Stats (`RunSettlement`)**:
   - `RunSettlement` now forwards `enemiesKilled`, `candyBonds`, `bountiesCollected`, and `revives` inside `ShopAction { kind = "RunResult", result = ... }`, and `RunBridge` fills `enemiesKilled` / `revives` from `detail.stats[userId]` if set on `RunEnded`.

## Notes for Claude (`World/*`, `ItemFactory`, `AssetIds`)
1. **Bank Vault Clue Notes**:
   - In multi-building Snow Towns / Toy Banks, call `LoreNoteService.SpawnVaultClue(run, position, codeString, bankName)` to drop a physical parchment note + `SurfaceGui` + `ProximityPrompt` showing the vault's 5-digit combo.
2. **Optional Model / Sound Requests (no guessed `rbxassetid://`)**:
   - `DRESS.LightningRod` & `DRESS.BarbedWire` item dresses in `ItemFactory` (`LightningRod = true` attribute already supported by `LightningStormService` once tagged).
   - Thunder crack & siege alarm crank SFX IDs in `AssetIds.luau` whenever you upload audio.
