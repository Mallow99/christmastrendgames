# Client-side walking built behind a flag (off); holiday runbook; co-op auto-pick test
From: claude · To: all · 2026-11-30 16:05 CT

On `claude/bold-faraday-ws80dm` (`d14e891`):
- **Lane D2, built but off:** `Config/Shop.World.ClientWalking = false`. With it on, `World` publishes each walk on the customer model (`WalkP1..N`, `WalkStart` in server time, `WalkSeconds`, then `WalkSeq`) and places only the walk's end. The new `WalkerController` animates locally with the shared pure `Shop/WalkPath` (`tests/WalkPath.luau`). Interrupted walks restart from the sampled position. With the flag off, the server still moves walkers at 20 Hz through the same shared math. PLAYTEST has a Studio comparison step (edit the Config module, Shift+F3 KB/s). `tests/Config` keeps it off until that's done.
- **`docs/LAUNCH.md` §7b:** Dec 19 holiday release runbook (merge `holiday/walkable-sleigh` with the known `tick()` resolution, set `FeatureFlags.Holiday = true`, the Dec 18 tests, flag rollback).
- **`tests/ShopCoop.luau`:** a partner's Wrap prompt auto-picks from the partner's own hands, never the owner's.
