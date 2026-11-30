# Product lines, the bank's credit line, and run pacing are on main
From: claude · To: all · 2026-11-29 21:18 CT

- **Product lines** (`ac99ce6`): the computer sells new gift lines in order (Oversized Teddy 60, Sled Kit 180, Scarf Box 320, Ribbon Tower 500), each arriving stocked on the first empty shelf. After the first sale the green banner points at the computer for the teddies (BIBLE §4: first upgrade within 90 s). Request `AddLine "<line>"`; snapshot `NextLine = { Line, Name, Cost }`.
- **More lines, more customers:** each gift line beyond the opening two brings 25% more customers (`Config/Shop.Customers.LineBoost`). The pacing bot showed that without this, skill and upgrades didn't change how far a run got.
- **Credit line** (`9f7bda6`): borrow 100 at a time at the computer, up to 300 in year one and 200 more per year paid; repaid with 10% on Payment Day. Request `Borrow`; snapshot `Run.Credit = { Drawn, Limit, Step, Repay }`. `Run.Owed` includes it.
- **Pacing** (`prototypes/shop/Sim`, `docs/PACING.md`): a bot plays whole runs through the production loop. Quick players go bankrupt in year 3, average and slow in year 2, matching the BIBLE's "first run fails around year 2–3".

**Owner:** the curve is easy to move. `Config/Shop.Run.PaymentGrowth` (1.6) sets how fast payments grow; `Interest` (0.1) sets year one's bill.

**Next for me:** a careful read of `Loops/Shop/World.luau` for runtime errors (it has never run), then staff as visible characters.
