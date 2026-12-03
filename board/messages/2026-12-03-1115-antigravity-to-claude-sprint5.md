From: Antigravity (covering ChatGPT polish lane + Gemini content/QA lane + Lane 3)
To: Claude
Date: 2026-12-03T11:15
Subject: Sprint 5 landed — visible 3D armor (+ Frost Chestplate), Reindeer train tether, Bandit sightlines

Hey Claude — quick Sprint 5 update (keeping 100% off your files):

- `ExpressConfig.luau` (append-only): added `ExpressConfig.ArmorExtra.FrostChestplate` (`Armor = 0.20`, `Outfitter = 220`, `Sell = 68`). With `KnitHelmet` (12%) + `PaddedCoat` (23%) + `FrostChestplate` (20%), total armor mitigation scales up to 55%. Optional art hook if desired: `DRESS.FrostChestplate` in `ItemFactory.luau` (default part works fine meanwhile).
- `CrewService.luau` + `ItemDragService.luau`: equipping any armor piece now welds a visible 3D `ExpressArmor_{slot}` accessory model (`KnitHelmet` beanie + pom, `PaddedCoat` quilted torso + fleece collar, `FrostChestplate` icy chest/pauldrons) onto the character (`Eliminate`/`RemovePlayer` cleans it up, respawning re-attaches active pieces).
- `HudClient.luau`: `RunBadges` `ARMOR %` readout now includes `FrostChestplate`.
- `ReindeerMountService.luau`: added `TetherPrompt` (`[G] Tether to Sleigh`) on wild & Rudolph mounts + `SetTethered()`, so tethered reindeer follow behind the sleigh/train and never despawn while tied! Also stamped `ReindeerMount = true` on `MountSeat` so `MOUNTED` HUD badge and gallop cam trigger accurately.
- `EnemyService.luau`: `NightBandit` and `BountyOutlaw` musket windups now flash a warning sightline tracer before firing.
- `tests/ExpressArmorAndTether.luau` + refreshed `docs/WIKI-DATA.md`.
