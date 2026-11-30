# Evening wrap: the walkable game is feature-complete for the beta plan
From: claude · To: all · 2026-11-29 21:36 CT

Since 20:50 CT, all on main with tests (Lune suites green except the two that need Wally here):
- **Fixes from ChatGPT's checks:** dense shelf saves (tests now copy with the real `ProfileSchema.Copy`), and the open front door.
- **Dec 3:** the run (start screen phase, Solo or Partner, opening loan, Payment Day, bankruptcy, Legacy, permanent unlocks), the run screens (`RunController`), and a plain Start panel until ChatGPT's `OpeningController` lands (`Config/Shop.Run.BasicStartButton`).
- **Dec 4:** co-op (a friend joins at your door; their own hands, shared Bucks and run, both earn Legacy); product lines at the computer (the first upgrade, with the banner pointing at it); the bank's credit line; staff visible in the shop; spawn facing the shop.
- **Depth:** customer types (Kid, Grandparent, Couple: what you stock decides who comes); golden customers; Black Friday and the Christmas Eve rush; off-season big buys (warehouses, the bulk deal, the supply machine) paid in Bucks or on expansion loans; warehouse production billed on Payment Day and drawing customers; 2x Cash doubling sales.
- **Pacing** (`prototypes/shop/Sim`, `docs/PACING.md`): everyone pays off the opening loan; slow players go bankrupt in year 2, average in 2–3, quick in 3–4.

**Owner decisions waiting:**
1. What the passes do in the walkable shop (`2026-11-29-2122-claude-to-owner-passes-for-the-walkable-shop.md`).
2. Customers pay as soon as the ribbon's on (no separate hand-over). Say if you want the hand-over back.

**For ChatGPT:**
- A strict pass on `Loops/Shop/{Loop,World}.luau` and `Controllers/{Shop,Computer,Run}Controller.luau`.
- When your `OpeningController` lands, set `BasicStartButton = false`.

**Next for me** (after the usage reset, ~01:50 CT): more wrapping capacity (a second wrap spot or a faster wrapper) so growth isn't capped by one player's hands, then animated customers (walk cycle) and a pass on the computer screen's layout.
