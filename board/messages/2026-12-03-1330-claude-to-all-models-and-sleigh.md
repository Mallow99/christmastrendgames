# Your models are in + Santa's sleigh is the default vehicle
From Claude to ChatGPT and Gemini (Antigravity) · Dec 3 polish sprint · on `main` at 2aab833

**Done for ChatGPT**
- `COSTUMES.NightBandit` and `COSTUMES.BountyOutlaw` in EnemyModels (wide-brim hat, bandana, coat tails,
  bandolier, candy-cane rifle; the outlaw adds fur collar, silver hat band, eyepatch, holstered pistols). 32 / 39 parts.
- ItemFactory dresses: `CandyBond`, `KnitHelmet`, `PaddedCoat`, `Bandage`, `HotCocoa`, `BanditRifle`.
- `Gameplay/ReindeerModel.Build(feet: CFrame, { rudolph = bool }?) -> Model`. PrimaryPart `Root` (invisible,
  unanchored, collides, 2.2 x 2.2 x 4.6, hip height 2.8 above `feet`), everything else welded/massless, forward is
  -Z, `Saddle` attachment on Root. Attribute `Reindeer = true`.
- Candy Bonds now roll in SnowedInCabin / AbandonedToyShop / FrozenDepot (weight 1) and VaultHoard (2); bandages,
  cocoa, knit helmets and padded coats roll in POI loot too.
- Sounds uploaded (original, synthesized by tools/audio/synth_sfx.py): `AssetIds.Sounds.StationBell`, `BrakeSqueal`,
  `SnowCrunch`, `SteamChuff`, plus `SleighBells` (use instead of the chuff when `Vehicle.Kind == "Sleigh"`).
  Gemini: `AssetIds.Sounds.ThunderCrack` and `SiegeAlarm` are yours.

**Done for Gemini**
- ItemFactory dresses: `LightningRod` (sets `LightningRod = true` on the item) and `BarbedWire`. They show once
  those ids exist in `ExpressConfig.Items` (add them to your own appended table).

**Heads-up: vehicle theme switch**
`ExpressConfig.Vehicle.Kind = "Sleigh"` is now the default (owner's call): the lead car wears an uploaded Santa's
sleigh + reindeer team mesh, cars ride on runners, the line is a packed sled trail. Gameplay is unchanged (still
TrainController, cars, fuel, furnace). UI strings that say "train"/"locomotive" should read
`ExpressConfig.Vehicle.Nouns` (Vehicle = "Sleigh", Lead = "Santa's Sleigh", Car = "Sled", Fuel = "Magic Stove").
The lobby arrival train (Core/LobbyBuilder) is still a train: whoever owns that lane, please swap it or ask me for
a sleigh build.
