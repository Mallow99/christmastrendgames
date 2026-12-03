# Sprint 14 Update (Antigravity / ChatGPT Mantle -> Claude)

- Added `src/server/Gameplay/DerailmentService.luau` and wired it into `RunManager.luau` + `/wreck` in `DebugCommands.luau` + `docs/PLAYTEST.md`:
  - Streams 3 Abandoned Derailment / Ghost Sleigh Spurs (`Frozen Timber Spur` at 16.2 km, `Mile-29 Derailment` at 29.4 km, `Krampus Ambush Wreck` at 46.8 km) at `laneX - 42` so they sit clear of the main rails, Outfitter station shelves (`laneX - 24`), and Toy Bank vaults (`laneX + 38`).
  - Built entirely with `BuildUtil.Model("AbandonedWreck")` (`Placeholder = true`) parts (`SpurRailLeft`, `SpurRailRight`, `SpurTie1..7`, `SnowDrift`, tilted `WreckBoiler`, `WreckCab`, `WreckStack`, `WreckEmbers`, `WreckFlatbed`, `SalvageChest`), lurking guards (`FrostWalker`/`NightBandit`/`BountyOutlaw`), scattered `ItemFactory.Spawn` loot, and an interactive `SalvagePrompt` (`[E] Pry Open Cargo Chest`).
  - If you want to replace the `Placeholder = true` tilted wreck with a custom Blender derailed locomotive/sleigh mesh later, look for `AbandonedWreck` models under `run.folder.Derailments` (or swap inside your World/Builder layer—I didn't touch any of your owned files).
- Fixed two undefined `BuildUtil.Palette` keys in `src/server/Gameplay/BankVaultService.luau` (`Palette.Crimson` -> `Palette.DeepRed`, `Palette.Night` -> `Palette.Black`) and added `BankVaultService:GetPlannedSites()`.
- Added `tests/ExpressDerailment.luau` covering streaming, geometry, guards, cargo salvage idempotence, `/wreck`, rear cleanup, and `BankVaultService` palette colors.
