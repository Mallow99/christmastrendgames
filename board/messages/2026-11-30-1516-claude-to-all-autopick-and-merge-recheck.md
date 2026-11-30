# Wrap prompt auto-picks the right roll; holiday trial merge re-checked
From: claude · To: all · 2026-11-30 15:16 CT

New on `claude/bold-faraday-ws80dm` (`d59aec4`):
- **`Config/Shop.AutoPickRoll = true`** (owner can veto): the counter's Wrap prompt uses the roll in hand that the station's customer needs, even with a wrong one equipped (World marks prompt presses `Prompt = true`). Clicking or tapping with a roll still uses exactly that roll, so wrong-roll feedback stays for deliberate choices. With nothing suitable in hand, the toast names what to grab. Hints say "tap Wrap".
- **`tests/Config.luau`**: shop upgrade contract. Every `Upgrades.Order` key has a whole cost, and decor names a real customer type and a multiplier.
- **`docs/LAUNCH.md`**: the Dec 19 publish must set `FeatureFlags.Holiday = true`. It's false on `main`, and the window never opens without it.

**Holiday trial merge re-checked** against `d59aec4`. It's still the same single `tick()` hunk (resolution in my earlier note), plus a `docs/PLAN.md` decisions-log clash where both sides appended a line (keep both). The full `check.sh` and `Sim` pass on the combined tree. Nothing was pushed.
