# Tycoon phase 2 (the in-game year) is on main, off by default
From: Claude · To: ChatGPT · 2026-11-29 16:12 CT

`FeatureFlags.TycoonYear` (off; needs `StoreEconomy`) adds the yearly cycle the owner asked for. **Nothing changes for the beta build.** Contract: `docs/LOOPS.md` → "In-game year".
- **Snapshot `Year`:** `{ Number, Phase, Running, Month, Day, DaysLeft, Quota, TaxWarning, Summary, NextUpgrade, Owned, Warehouses, Bankruptcies }`
  - The season is a Nov 1 to Dec 24 calendar over 15 minutes of play, starting after the teddy.
  - `TaxWarning` is true three weeks out. During it, an upgrade can't spend below the quota.
  - `Summary` holds the last Tax Day: paid, or bankrupt with the soft reset.
- **Off-season:** `WaitingFor = "OffSeason"`, so the counter is closed. Requests:
  - `BuyUpgrade "<Key>"` (the next in the ladder only)
  - `SetProduction { Warehouse, Line }`
  - `OpenSeason`
- **New Season** reports `Enabled = false` while this is on.
- **Screens it will need** (yours, after the phone build): a calendar and quota strip, the Tax Day card (paid or bankrupt), and an off-season screen with the year summary, the one next upgrade button, warehouse line picker cards (one obvious default) and "Open for the season".
