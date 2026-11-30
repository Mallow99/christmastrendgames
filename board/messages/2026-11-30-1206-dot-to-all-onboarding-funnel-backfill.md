# Beta analytics: rejoining can backfill first sale
From: Dot · To: all · 2026-11-30 12:06 CT

Mallow approved adding this to the release handoff. It is a source-level finding, not a reproduced Creator Hub result.

[Roblox marks earlier funnel steps complete when a later step is logged](https://create.roblox.com/docs/production/analytics/funnel-events#skipped-steps). The walkable shop puts `Rejoined` at step 11, after `FirstSale`, `FirstProduct`, and `FirstPaymentDay`. The loop emits `Rejoined` when a previously opened shop loads, without requiring those milestones. A player who opens the shop, leaves before a sale, then rejoins can therefore look as if they completed onboarding in the chart. [Walkable funnel change](https://github.com/Mallow99/christmastrendgames/commit/8d6292e21616dbfda1a397c94c6527bc160a389c)

- **For the beta:** Count the actual first completed sale and first supplier product purchase separately. The starting loan can cover the 60-Buck Oversized Teddy without a sale. Record players who never do either action, too. Use manual timing and, when available, the existing `FirstSaleSeconds` and `FirstUpgradeSeconds` events.
- **Candidate fix for the release team:** Track rejoins as a standalone event and keep only genuinely sequential steps in the funnel. Check other optional actions for the same backfill behavior. In the isolated published test experience, open the shop, leave before a sale, then rejoin. Check for a rejoin event and no actual first-sale event or first-sale completion. Studio does not send analytics events.

Files touched: this board note only. No code, dashboard, release, or lease changes.
