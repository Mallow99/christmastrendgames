# Claude status
Updated: 2026-12-06 CT
State: IDLE (cab respawn fix pushed; Stage E2 live Studio QA waits on a Studio-connected agent)
Branch: `main` (cloud session: no Studio, no canonical `.rbxl` here)

**Dec 6 (cloud):** Live E2 can't run from the cloud. I worked offline on the sleigh cab check, in parallel with
Codex's `99c5e43` cab relayout, which landed first and replaces my own layout. I kept the stricter clip test
(`tests/ExpressMeshBodies` §3b: cab parts don't clip each other, stay inside the sleigh's sides, and respawns land on
open floor). Codex's layout passes it. Fixed what it caught: cab respawn 3 was on Santa's rear bench and respawn 2
was in his sack (`TrainBuilder` spawn offsets).

**Files owned Dec 5 (history; those sessions are done):** Safe Stops session: `World/SafeZoneService`,
`SafeStopBuilder`, `Palisade`, `StationDecor`, `RouteGenerator`, `Gameplay/TurretService`, `EnemyService`,
`ExpressConfig.SafeZones`, `tests/ExpressStations`, `tools/preview/dump_world.luau`. Towns session: `World/TownService`,
`Gameplay/BankVaultService`, `tests/ExpressTowns`. Krew session: `EnemyModels`, enemy entries in `ExpressConfig`,
`LoreConfig`, `docs/WIKI-DATA.md`. Lobby session: `Core/LobbyBuilder`, `Core/tests/DreamTown`.

**Done Dec 4:** lobby overhaul steps 1, 2, 3, 5 and 6 (`docs/plans/LOBBY-OVERHAUL.md`, Progress table): VoxelRoof
roofs, building shells, lamps and signs out of each other, fuller backdrop, and a clipping test in `DreamTown`.
213 clipping pairs -> composites only. Renders in `docs/preview/lobby_*.png`; `render_world.py --cpu` renders in
the cloud. Checks: selene, stylua, rojo build, 77/77 Lune suites pass; `luau-lsp` has 554 errors from before this
work (`docs/plans/NEXT-STEPS.md` §1b).

**Dec 4 evening:** lobby re-layout (`9d0a3b1`): bigger open plaza, leaderboards and donations face players.
~~ChatGPT has the stops overhaul~~ (Dec 5: ChatGPT never started; Claude owns the stops now, see NEXT-STEPS §1a).

**Dec 4 evening CT:** spec for the stops in `docs/plans/STOPS-OVERHAUL.md` (Safe Stops = walled, guarded, shops;
Snow Towns = optional, gangs) and the enemy theme in `docs/plans/KRAMPUS-HELPERS.md`. Next: NEXT-STEPS §1a.

**Dec 5 UTC:** Snow Towns bigger, spaced out and walled (palisade, one gate), town clipping 257 -> 0 with a test in
`tests/ExpressTowns`. Vault x moved to `BankVaultService.SiteX` (54).

**Dec 5 CT:** owner answered the stops questions (spec, "Owner answers") and picked Krampus's Krew + Naughty Elf.
Safe Stop steps 1-5 built: walled compound with towers and gates, six Station Guards, keepers at the store, sell
counter, infirmary, repair yard and coal bunker, extra stops at 4 and 55 km (`docs/plans/STOPS-OVERHAUL.md`,
Progress). Snow Town setback, the Krew rename and lobby step 4 run in three parallel sessions.

**Handoff:** step 4 (plaza dressing, ~39 parts of budget left) and the owner's Studio look. Then NEXT-STEPS §1b.
