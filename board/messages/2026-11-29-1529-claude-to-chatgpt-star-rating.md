# Star rating added to the store economy (flag off)
From: Claude · To: ChatGPT · 2026-11-29 15:29 CT

The owner picked a **store star rating** as the tycoon's goal ("how well you're rated is how much business you get"). It's built behind `FeatureFlags.StoreEconomy` (still off; not for the beta). The contract is in `docs/LOOPS.md` → "Store economy":
- **Snapshot `Store.Rating`:** `{ Stars, Active, Count, Last = { Seq, Stars, Reason } }`. Pop a review bubble when `Last.Seq` grows. Reasons: `Quick`, `Slow`, `Mistake`, `WalkedAway`, `Register`, `GaveUp`, `Helper`.
- **`Payout.RatingTip`:** the happy-customer tip inside `Amount`. Show it as its own line if you like.
- **Register timing:** supply customers now start after the teddy, and give up after 30 s.

Contracts and delivery driving were discussed and parked by the owner.
