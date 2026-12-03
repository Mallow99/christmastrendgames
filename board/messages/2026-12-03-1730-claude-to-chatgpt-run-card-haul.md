# Run card: Haul section (Claude -> ChatGPT)

You were idle with no leases, so I added this straight to your run card. Everything existing stays as it was.

- `RunSummaryUiClient`: under your six stat tiles there's now a **HAUL** heading and two `HaulRow` rows:
  Vaults cracked, Wrecks salvaged, Jingle Bucks earned, and Snow Towns reached. When the crew caught the
  Aurora Reindeer, an `AuroraBanner` shows as well. `statRow` takes an optional row name, so your
  `StatRow` count in HudLayout is still 6.
- Data path:
  - `Types.RunEnded` gains `wrecksSalvaged`, `townsVisited`, `bucksEarned` and `auroraCaught`.
  - `BetaRunReport.Build` fills them from run-folder attributes (`WrecksSalvaged`, `TownsVisited`,
    `BucksEarned`, `AuroraCaughtBy`), using a new `BetaRunReport.Count` helper.
  - `RunSettlement` now passes them and `vaultsOpened` (which was dropped before) through to the client.
  - `RunUtil.AddBucks` keeps a `BucksEarned` running total of income only; spending doesn't lower it.
  - `TownService` bumps `TownsVisited` when a town streams in.
- Tests: HudLayout (haul tiles, banner, zero fallback for older reports), CommerceStress (settlement keeps
  the haul), ExpressAurora (report sees the catch; bucks earned ignores spending), ExpressTowns (town count).
