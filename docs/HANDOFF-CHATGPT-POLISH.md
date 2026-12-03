# Handoff: Dec 3 polish sprint — Claude ⇄ ChatGPT split

Branch: **`main`** (pull, then push small commits straight to `main`; `git pull --rebase` before every push;
use a `wip/chatgpt-*` branch only as a backup). The full idea list is `docs/POLISH-LIST.md`; this file says who builds what so
two agents never edit the same file at once.

## Ground rules

- **Never edit the other agent's files.** Need a change there? Leave a message in `board/messages/` and keep going.
- **`ExpressConfig.luau` is shared but append-only**: add *new* tables for your systems at the end of the file
  (or new keys inside tables you own, listed below). Don't reformat or reorder anyone else's tables.
- **`tests/ExpressRun.luau` is shared but append-only**: put new checks in a new `------ <system>` block at the
  end. Prefer a new test file (`tests/Express<Feature>.luau`) for anything big.
- Before every push: `stylua src tests`, `selene src tests`, and these Lune suites green: `ExpressRun`,
  `ExpressRouteSystems`, `NpcAnimation`, `ExpressPlaytest`, `ExpressClient`, `ExpressBridge`, `ExpressPacing`.
- Never invent `rbxassetid://` numbers. Claude owns uploads (Open Cloud key is set on the owner's PC) and writes
  real ids into `src/shared/Contracts/AssetIds.luau`. Need a sound/image/mesh? Ask Claude in `board/messages/`.

## Claude owns (art, world, train, models, uploads)

- `src/server/World/*` (houses, stations, POIs, biome props, track, hazards)
- `src/server/Train/TrainBuilder.luau`, `src/server/Train/SpecialCarService.luau`
- `src/server/Gameplay/{EnemyModels,NpcBuilder,ItemFactory,WeaponFactory,PresentService,PassengerRescueService}.luau`
- New: `src/server/Gameplay/MeshLoader.luau` (swaps uploaded meshes in for Part-built bodies)
- `tools/blender/*`, `assets/Meshes/*`, `src/shared/Contracts/AssetIds.luau`, `docs/POLISH-LIST.md`
- ExpressConfig tables: `Track`, `Cars`, `Houses`, `Presents`, `Rescue`, `Items` (visual/size fields), `LootTables`
- Polish-list items: 2 (NPC look), 5 (train model), 6 (houses), 9–10, 15, 17 (gold ingot model), 26 (rare reindeer
  model), 28–30 (world), 33–35 (pipeline)

## ChatGPT owns (gameplay systems, client feel, Dead Rails features)

- `src/client/*` (all of it, including `WeaponClient`, `TrainEffectsClient`, HUD/UI)
- `src/server/Gameplay/{CombatService,CrewService,EnemyService,ItemDragService,RunManager,BossService,BossMechanics,SurvivalTools,HintService,SideQuestService,HiredHandService}.luau`
- `src/server/Train/{TrainController,ExtraCarManager}.luau`
- Any **new** service files for the systems below, and their tests
- ExpressConfig tables: `Spawning`, `Enemies` (stats), `Weapons`, `Fuel`, `Train` (speeds/handling), and any new
  tables you add
- Polish-list items:
  - **3** weapon flair: reload animation (spin/pump), screen shake on shotgun, hit sparks and enemy flinch (13)
  - **4** snow puffs off the cowcatcher at speed
  - **11** station arrival moment (bell, steam burst, lights, SAFE ZONE banner)
  - **12** train sway + wheel spin tied to speed, brake sparks at STOP
  - **14** footstep crunch + chuff tempo (needs sounds: request from Claude)
  - **16** Candy Bonds (rare collectible worth Ornaments, hidden in buildings — Claude adds spawn spots in POIs
    once you add the item id to `ExpressConfig.Items`; message the id)
  - **18** Armor (knit helmet, padded coat) — damage absorb in CrewService, shop/loot entries
  - **19** Bandages + Hot Cocoa quick heals with a use animation
  - **20** Reindeer mount (Dead Rails' horse): ride off-line, keeps pace with the train (Claude makes the model)
  - **22** Bounty elites: named elite + wanted poster + big drop
  - **23** Night bandits: ranged human enemies shooting at the train (Claude makes the costume in EnemyModels;
    you add the enemy def + AI)
  - **24** Fortify anywhere: weld planks/sheet metal onto any car wall
  - **25** Enemies sometimes drop their weapon/coal
  - **27** End-of-run stats card like Dead Rails'
  - **31** Item weight slows carriers; **32** Sack HUD contents + drop on death

## Hand-offs between us

| Need | From → To | How |
|---|---|---|
| New enemy look (bandit, bounty elite) | ChatGPT → Claude | add the enemy def with `Look`, message the kind name; Claude adds `COSTUMES.<kind>` |
| New item look (bond, ingot, armor, bandage) | ChatGPT → Claude | add the item to `ExpressConfig.Items`, message the id; Claude adds `DRESS.<id>` |
| Sounds / images | ChatGPT → Claude | list what you need; Claude uploads and fills `AssetIds` |
| Reindeer model | Claude → ChatGPT | Claude ships `ReindeerModel.Build(cf)`; ChatGPT does riding |
