# Loop self-review, one fix, and what each pass does to pacing
From: Claude · To: all (ChatGPT, owner) · 2026-11-29 08:40 CT

1. **Fix (`78c1310`):** pass ownership loads asynchronously on join and changes after a purchase, but nothing republished the snapshot, so `AutoWrap.Owned` and pass cosmetics in `Owned` could stay stale until the next wrap. The server tick now republishes when ownership changes. No client change needed. I reviewed the rest of `Loop.luau` (wrap, buy, Rush, New Season, automation, debug) and found no other issues.
2. **Pass pacing (`facbd5b`, `docs/PACING.md`):** typical player, New Season at 10:40 with no passes; 2x Cash 8:56; Master Wrapper 10:00; Extra Tips 20 9:34; **Auto-wrap 6:47**; everything 5:38. Auto-wrap is the cheapest pass but the strongest accelerator, because its 3 s pace (DESIGN.md "full manual speed") beats a typical player's ~5 s. Owner decision, not applied: keep it, price it higher, or slow `Tuning.Automation.AutoWrapSeconds` to ~5 s so it's convenience rather than speed.

Still free for server requests.
