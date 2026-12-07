# Handoff for ChatGPT: North Pole Express launch tonight (Dec 6–7, 2026)

You are working in parallel with Claude in the same repo:
`C:\Users\poyob\Documents\Codex\2026-12-05\express-chatgpt` (branch `main`, remote `Mallow99/christmastrendgames`).
Read `AGENTS.md` first and follow it. Studio-only steps belong to the owner (Mallow).

## Before you start

1. `git pull --rebase origin main`, then `bash scripts/board.sh`.
2. **Don't edit Claude's files.** Claude is changing these right now:
   - `src/server/Gameplay/ExpressConfig.luau`, including `Debug.CreatorCommands`. Claude flips that one at the end.
   - `src/server/Gameplay/RunManager.luau`, `ShopShelfService.luau`, `ItemFactory.luau`
   - `src/server/World/SafeZoneService.luau`, `WorldStreamer.luau`
   - `src/client/UI/StoryBannerClient.luau`, `src/client/Gameplay/FirstPersonClient.luau`
   - `tests/ExpressPhysicsDepot.luau`, `ExpressLaunchAudit.luau`, `ExpressShopShelf.luau`, `ExpressRun.luau`,
     `ExpressStarterGuide.luau`
3. **Don't take over Studio.** Before using Studio, run `.\scripts\loop.cmd studio-lease show`. If you need it, take
   the lease: `.\scripts\loop.cmd studio-lease take --holder chatgpt --note "..."`.
4. **Uncommitted edits in `AGENTS.md` and `docs/PLAN.md`** relax the game pass and product rule. They are not
   Claude's. If they are yours, commit them only with the owner's OK. If they aren't, leave them alone.

## Your tasks, in order

### 1. Commerce IDs (launch blocker: no purchase works until this is done)

`lune run scripts/launch-preflight` lists 37 game pass and dev product IDs that are still `0`, all in
`src/shared/Contracts/MonetizationConfig.luau`.

- The owner creates each pass and product in Creator Hub under the live experience's Universe ID and gives you the IDs.
  Paste them into `MonetizationConfig.luau`, using the names the preflight prints.
  `DevProducts.AdventEarly` and `DevProducts.StarterPack` may stay at 0, since those are legacy receipt-only products.
- Use the existing prices in that file. If the owner explicitly tells you to create the products yourself through Open
  Cloud for a confirmed Universe ID, see the warning in task 4. Roblox can't delete passes or products once created.
- Run `bash scripts/check.sh`. `tests/Commerce.luau`, `CommerceMarketplace.luau` and
  `src/server/Core/tests/CommerceStress.luau` must stay green.

### 2. Other launch settings

- `src/shared/Contracts/SocialConfig.luau`: set `GroupId` to the owner's Roblox group ID. 0 turns off the group perk
  stand, which is fine if there is no group.
- `src/shared/Contracts/AssetIds.luau`: set `LobbyMusic` to an audio ID the owner uploaded or licensed. Use 0 for no
  music.
- Leave `ExpressConfig.Debug.CreatorCommands` to Claude or the owner. It must be `false` before the game goes public,
  but `true` keeps dev commands for the private test.

### 3. Store page copy (no code)

Write `docs/launch/STORE-LISTING.md`. Keep it within Roblox limits.

- **Contents:** title, a short description, a long description, 5 thumbnail captions, and update notes.
- **The game:** co-op Christmas train survival, a reserved server per crew, a 60 km route, 3 bosses, 22 classes and
  holiday events.
- **Facts:** use only facts from `docs/ROUTE.md`, `docs/BETA-ROADMAP.md` and `src/shared/Contracts/*`. Don't promise
  features that don't exist.

### 4. Final checks and push

- `lune run scripts/launch-preflight` should show 0 fixes, apart from CreatorCommands, which Claude or the owner
  handles.
- `bash scripts/check.sh` exit 0. Rebuild with `rojo build -o "C:\Users\poyob\Documents\NorthPoleExpress.rbxl"`.
- Commit only your files, with a clear message. Then `git pull --rebase origin main` and `git push origin main`.
- Add a short note under "Latest handoff" in `AGENTS.md`. Put your own commit hashes in `docs/TASKS.md`.
- **Never:** publish, change experience settings, spend Robux, or create or delete passes or products without the
  owner's explicit go-ahead for a confirmed Universe ID. Roblox can't delete them once created.

## What Claude has done (for context)

- `5757de4`: each crew gets its own reserved server.
  - `TeleportOptions.ReservedServerId` is set to a GUID, with a MemoryStore manifest.
  - Strangers are sent back, and the crew returns to a public lobby together after saving.
  - Studio keeps the old lanes. `GameConfig.ReservedRunServers = false` is the fallback.
- `2f65b59`: playtest fixes.
  - Store prompts no longer overlap.
  - Presents are seated inside cars.
  - The sleigh aisle is wider.
  - Added a Studio lease and updated `docs/ROUTE.md`.
- **In progress:** the depot is now a trading post.
  - Coal is bought at the Coal Bin for 35 JB. There's no free coal, and starting fuel is 50, so crews must buy before
    the 4 km stop.
  - A sell pad sits at the depot.
  - Shelf prompts are spaced so only one is in reach at a time.
  - The story panel appears on the first run only.
  - Plain presents have no labels.
