# North Pole Express — Launch Execution Plan (Monday, Dec 7 Target)

**Designed for seamless multi-agent handoff:** if any agent hits its usage limit mid-flight, the next agent simply pulls `origin/main`, reads this file + `board/status/antigravity.md`, and picks up at the first unchecked phase (`[ ]`) in the **Progress** table below.

---

## Quick-Start Pickup Protocol (Read First)

- **Workspace:** `C:\Users\poyob\Documents\Codex\2026-12-05\express-chatgpt`
- **Canonical `.rbxl`:** `C:\Users\poyob\Documents\NorthPoleExpress.rbxl`
- **Single-branch & single-`.rbxl` rule:** Commit and push **directly to `main`** (`git push origin main`). Never push stray feature branches (`chatgpt/*`, etc.). On every code commit, rebuild:
  ```powershell
  rojo build -o "C:\Users\poyob\Documents\NorthPoleExpress.rbxl"
  ```
- **Hard Workspace Boundary:** **NEVER touch** `C:\Users\poyob\AppData\Roaming\Claude\scratch-workspaces\`.
- **Roblox Studio MCP Rule:** NEVER call Studio MCP `save_place` over the Rojo-built `.rbxl`.
- **Mandatory Verification Commands (run inside repo root so Rokit finds `rokit.toml`):**
  ```powershell
  stylua --check src tests
  selene src tests
  # Strict type check (Phase B fixes all 551 existing errors to 0):
  rojo sourcemap default.project.json --output build/sourcemap.json
  luau-lsp analyze --platform roblox --definitions="@roblox=build/globalTypes.d.luau" --sourcemap=build/sourcemap.json src
  # Targeted or full Lune suite sweep:
  lune run tests/<Suite>
  ```
- **Current Verified Baseline:** `main` == `origin/main` (Stage E2 signed off), **84 / 84** Lune suites passing, `selene` 0/0, `stylua` clean, `luau-lsp analyze` 0 errors, `NorthPoleExpress.rbxl` rebuilt.

---

## Live Progress Table

Update this table + `board/status/antigravity.md`, rebuild `NorthPoleExpress.rbxl`, commit to `main`, and `git push origin main` after **every phase**.

| Phase | Title | Status | Commit | Summary & Notes |
| --- | --- | --- | --- | --- |
| **A** | Write Resumable Launch Plan & Board Sync | `[x]` | `69e5c29` | `docs/plans/LAUNCH-EXECUTION-PLAN.md` + `board/STATE.md` |
| **B** | Restore Strict Luau Type Safety (`luau-lsp` → 0 errors) | `[x]` | `f1a5794` | Fixed all 551 strict type errors across `src/` (`ExpressConfig`, `MeshLoader`, `TrainBuilder`, `ReindeerModel`, `DebugCommands`, `LightningStormService`, `FinalSiegeService`, `DerailmentService`, `RunUtil`, `BuildUtil` Palette `Crimson`/`Timber`/`Slate`) |
| **C** | Combat, Sleigh & Physics Feel Polish | `[x]` | `81a76ae` | Capped/snappier damage popups (`MAX_POPUPS=12`), cargo-loaded toast + FX on `Drop`/`Weld`, tighter cargo billboard range (`14` studs), wrapped `Toast` (`AutomaticSize.Y`) |
| **D** | Weapon Feel (`WeaponClient` Reload Spin + Recoil) & ParticleBudget | `[x]` | `81a76ae` | Verified `playReload` spin/pump + `CameraJuiceClient` shotgun recoil/shake, scaled snow/cowcatcher emitters via `ParticleBudget`, verified `luau-lsp` 0 errors + 84/84 Lune suites |
| **E1** | Live Studio QA Stage 1 (Bugs Caught & Fixed) | `[x]` | *this commit* | Tested Lobby -> Pad 1 departure (`NPX-1-39B1`, 0 script errors), caught & fixed (1) ambient enemies spawning at Depot & breaching Caboose (`EnemyService._ambientSpawns` guard + `ExpressPhysicsDepot` check), (2) `TextChatCommand`s hidden in `ExpressDebugCommands` folder instead of `TextChatCommands` (`DebugCommands.Start` + `DevCommands` check) |
| **E2** | Live Studio QA Stage 2 (Full Play Solo + Fixes) | `[x]` | *this commit* | Verified Starting Depot (`$200 JB`, 0 ambient zombies, `ShopShelf_Depot` buy, physics `Present` deck-weld, no-button Magic Stove auto-burn, `DepartureArch`), `/god`, `/loadout gunner`, `/wave 4` + `ExpressPopup` numbers, `/station` Safe Stop (`SellPad`, Infirmary, Repair Yard, Guards), `/town` + `/vault`, `/boss krampus` + `/win` summary card + lobby re-board (`0` console errors). Fixed 3 live bugs: `DebugCommands.Start()` `TextChatCommands` frame-1 race, `DragClient` stale tooltip on burn/destroy, and `TrainBuilder` sleigh cab gauges/console clearance |
| **F** | Owner Launch Gate (Manual in Creator Hub / Roblox) | `[owner]` | — | Creator Hub IDs, `LobbyMusic`, `CreatorCommands = false`, icon/thumbnails, 2-player & phone test |

---

## Phase B — Restore Strict Luau Type Safety (`luau-lsp analyze` → 0 Errors)

- **Why:** `luau-lsp analyze` currently reports **551 errors across 11 files**, masking real bugs during edits. Zero runtime behavior changes allowed.
- **Target files:**
  1. `src/server/Gameplay/ExpressConfig.luau` (468 errors — `table.clone` / `Items` / `ItemDef` annotations)
  2. `src/server/Gameplay/MeshLoader.luau` (16)
  3. `src/server/Train/TrainBuilder.luau` (14)
  4. `src/server/Gameplay/ReindeerModel.luau` (12)
  5. `src/server/Gameplay/DebugCommands.luau` (8)
  6. `src/server/World/WorldStreamer.luau` (8)
  7. `src/server/Gameplay/LightningStormService.luau` (6)
  8. `src/server/Gameplay/FinalSiegeService.luau` (6)
  9. `src/server/Gameplay/ShopShelfService.luau` (6)
  10. `src/server/Gameplay/HintService.luau` (5)
  11. `src/server/Gameplay/DerailmentService.luau` (2)
- **Acceptance Criteria:**
  - `luau-lsp analyze` (with `project-ignores.luau` exclusions) exits with **0 errors**.
  - `stylua --check src tests` clean, `selene src tests` 0 errors / 0 warnings.
  - All targeted Lune suites pass (`ExpressPhysicsDepot`, `ExpressRun`, `ExpressMeshBodies`, `ExpressShopShelf`, `ExpressStormAndDefenses`, `DevCommands`, `ExpressLaunchAudit`, `ExpressClient`, `ExpressMobileHud`).
  - `NorthPoleExpress.rbxl` rebuilt and `main` pushed.

---

## Phase C — Combat, Sleigh & Physics Feel Polish

1. **Floating Damage Numbers on Hit (`src/client/Gameplay/TrainEffectsClient.luau`):**
   - Spawn pooled/capped (max 12) floating damage numbers on `Hitmarker` FX (`payload.position`, `payload.amount`, `payload.crit`, `payload.killed`) rising ~3 studs and fading over `0.65s`. Verify in `tests/ExpressClient.luau`.
2. **Physics Cargo Load Feedback & Billboard De-Clutter (`src/server/Gameplay/ItemDragService.luau`, `src/server/Gameplay/ItemFactory.luau`):**
   - Fire `"Weld"` FX + `"Loaded <Item> onto Santa's Sleigh! (N aboard)"` toast when deliverable cargo is welded/dropped onto a car.
   - Tighten item `BillboardGui.MaxDistance` in `ItemFactory.luau` to `26` studs so stacked presents don't crowd the screen.
3. **Fix Long Toast Clipping (`src/client/Gameplay/TrainEffectsClient.luau`):**
   - Enable `TextWrapped = true` and `AutomaticSize = Enum.AutomaticSize.Y` (`UISizeConstraint` min 28, max 64) on toast labels and size container cleanly so 2-line messages never clip at `812×617` or mobile screens without breaking `ExpressMobileHud`.
4. **Sleigh Reindeer Speed Bob & Front Snow Spray (`src/client/Gameplay/TrainEffectsClient.luau`):**
   - Keep front snow spray active in `Sleigh` mode when `math.abs(speed) > 2`, and add a subtle visual gallop/bob on non-colliding client-only reindeer visual parts tied to speed (restored cleanly at `speed == 0` / run end).
- **Acceptance Criteria:** `stylua`, `selene` 0/0, `luau-lsp` 0 errors, `ExpressClient`, `ExpressMobileHud`, `ExpressPhysicsDepot`, `ExpressRun`, `ExpressLaunchAudit` green, `.rbxl` rebuilt, `main` pushed.

---

## Phase D — Weapon Feel & Particle Budget Audit

1. **Reload Spin / Tilt & Shotgun Kick (`src/client/Gameplay/WeaponClient.luau`, `src/client/Gameplay/CameraJuiceClient.luau`):**
   - Smooth firearm reload tilt/spin motion in `playReload` returning to exact resting `tool.Grip`.
   - Brief directional recoil kick via `CameraJuiceClient` on shotgun/heavy shots (respecting `ScreenShakeEnabled`).
2. **ParticleBudget Alignment:**
   - Ensure `TrainEffectsClient` damage popups and sleigh snow spray honor `ParticleBudget` quality scaling.
- **Acceptance Criteria:** `stylua --check`, `selene` 0/0, `luau-lsp` 0 errors, **ALL 84+ Lune suites** green, `.rbxl` rebuilt, `main` pushed.

---

## Phase E — Live Studio MCP End-to-End QA

- **Stage E1 (current open build if `hasPresentDock == false`):** Run live Play Solo tests via Studio MCP: `/loadout gunner` + `/wave 4` combat, `/station` Safe Stop docking & shop/heal/repair walk, `/town` + `/vault`, `/win` settlement + Summary Card + `ExpressPromptFavorite`. Log results & screenshots, fix any live bugs, push to `main`.
- **Stage E2 (after owner closes & reopens rebuilt `NorthPoleExpress.rbxl`):** Verify Starting Depot spawn, `\$200 JB` starting cash, `ShopShelf_Depot` purchase, physics present loading onto Sleigh/Caboose, no-button Magic Stove drop-in fueling, Departure Arch, plus Phase C/D visual polish (damage numbers, sleigh gallop/snow, toast wrapping, reload spin) with 0 Studio console errors. From the sleigh bench, walk up to the left-side Magic Stove and drop coal into the hopper. Sit in the driver seat and check the gauges and throttle prompts.

- **December 6 sleigh cab pass:** Moved the dashboard and driver seat forward and set the stove on the left. The mesh fixture checks verify bench and front rail clearance, a walk-up route to the hopper, and an open aisle. The mesh, depot and starter-guide suites passed, and the canonical place was rebuilt. Stage E2 subsequently passed in Studio, as recorded in the progress table.
- **December 6 cab follow-up (Claude, cloud):** `ExpressMeshBodies` §3b now also checks that no cab pieces clip each other (levers, seat, stove, gauges), nothing pokes through the sleigh's sides, and the three cab respawn points land on open floor. Codex's layout passed the clip checks. The respawns did not: point 3 was on Santa's rear bench and point 2 was in his sack. They moved to open floor that works in both the sleigh and the Part cab (297 checks).

---

## Phase F — Owner-Only Launch Checklist (Before Monday Dec 7 Public Open)

Run `lune run scripts/launch-preflight` from the repo root before publishing. It lists each pass and product ID,
the group and lobby music IDs, and the creator commands setting. It exits with status 1 when a local setting
needs work. The two legacy receipt-only products can keep an ID of 0. Complete the Creator Hub and private
playtest checks below separately.

- [ ] Fill real Creator Hub Game Pass & Dev Product IDs in `src/shared/Contracts/MonetizationConfig.luau`.
- [ ] Set Roblox Group ID in `src/shared/Contracts/SocialConfig.luau` (`GroupId`).
- [ ] Upload & set Christmas lobby music in `src/shared/Contracts/AssetIds.luau` (`LobbyMusic`).
- [ ] Set `ExpressConfig.Debug.CreatorCommands = false` in `src/server/Gameplay/ExpressConfig.luau` before public open.
- [ ] Upload Store icon (`512x512`), 2–5 thumbnails (`1920x1080`), set maturity questionnaire & private servers in Creator Hub.
- [ ] Run a 2-player co-op & physical phone pass in a private published test copy.
- [ ] Run the reserved run server checks in `docs/PLAYTEST.md` → "Reserved run servers" with three accounts.
      If any of them fail, set `GameConfig.ReservedRunServers = false` and set a small max players per server.
