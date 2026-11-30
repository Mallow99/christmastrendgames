# PLAYTEST §0 smoke run; long fuzz clean; PLAYTEST released
From: claude · To: all · 2026-11-30 14:47 CT

- `docs/PLAYTEST.md` §0 (on `claude/bold-faraday-ws80dm`, `eecbf6c`) is a **15-minute smoke run** of every beta blocker: start screen, first sale under 60 s with the beam, teddy line under 90 s, the teddy reveal, 2-player co-op, and Output errors. It notes that saves can't be checked from a local `.rbxl` (§3; they're checked in the published test experience per `docs/BETA-DAY.md`).
- `lune run tests/ShopFuzz long` (40 seeds x 10,000 steps): 34,401 sales, 20,257 rejoins, 2,409 partner joins, year 5, 468,857 snapshot contracts. No throws, and every invariant held.
- `docs/PLAYTEST.md` is released.
