# PACING

Simulated milestone times for the December Gift Shop, from `tests/GiftShopPacing.luau`. The simulator plays the **real loop** (through the test harness and the production loop runtime), so these numbers move whenever `Tuning`, the recipes, the rotations or the loop change. Regenerate the table with:

```bash
lune run tests/GiftShopPacing --report
```

`bash scripts/check.sh` runs the same script and fails if a typical player misses the first-minute targets in `Tuning.Targets` (first payout 20 s, Stock Rack 60 s, teddy 90 s) or doesn't reach New Season within an hour.

## Results (Nov 29, 2026, current Tuning)

Time 0 is the first ticket on screen (loading and spawn time are not included). Times are minutes:seconds.

| Player | First payout | Stock Rack | Teddy done | Bench | Express | Apprentice | New Season | Orders |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Fast | 0:04 | 0:11 | 0:15 | 0:31 | 1:08 | 2:29 | 7:07 | 126 |
| Typical | 0:06 | 0:17 | 0:23 | 0:46 | 1:41 | 3:42 | 10:40 | 126 |
| Slow | 0:10 | 0:28 | 0:38 | 1:20 | 2:55 | 6:26 | 18:05 | 126 |
| Fast + Rush | 0:04 | 0:11 | 0:15 | 0:35 | 1:02 | 2:23 | 6:59 | 119 |
| Typical + Rush | 0:06 | 0:17 | 0:23 | 0:51 | 1:32 | 3:32 | 10:29 | 119 |
| Slow + Rush | 0:10 | 0:28 | 0:38 | 1:24 | 2:35 | 6:10 | 17:45 | 119 |

## The player model

| Profile | Seconds per normal ticket | Tutorial ticket | Extra on the teddy | Wrong first try | Fix a wrong wrap | Buy an affordable fixture |
|---|---:|---:|---:|---:|---:|---:|
| Fast | 2.5 | 4 | 1 | 5% | 1.5 | 1.5 |
| Typical | 4 | 6 | 2 | 10% | 2.5 | 3 |
| Slow | 7 | 10 | 3 | 20% | 4 | 6 |

Each wrap also waits for the wrap animation (0.9 s, 0.7 s with the Bench). The "+ Rush" rows play one Rush right after the teddy. The player stays active, so the Apprentice idles (it only works for idle players), and no passes are owned. Real first-time players on phones will be slower than these profiles in the first minute; use the Dec 18 phone test for that.

## What it says

- **The first minute has lots of slack.** Even the slow profile is paid by 0:10, buys the Rack by 0:28 and finishes the teddy by 0:38, against targets of 20, 60 and 90 seconds.
- **New Season comes early for a typical player.** About 10.7 minutes against the ~15 minute target (fast about 7, slow about 18). Most of it is the 2,000 base Coins after the Apprentice: a typical player earns roughly 1,000 base Coins every 3.5 minutes in that stretch.
- **Rush neither speeds up nor slows the climb** (Rush pays base only at about the same rate as orders), so it's a pure fun choice, as intended.

## What each purchase does (typical player)

Same typical player, owning a pass (or 20 Extra Tips charges) from the start. With Auto-wrap on, basic tickets complete themselves every 3 s while the player handles tutorial, teddy and first-appearance tickets and buys fixtures.

| Typical player owning | Bench | Express | Apprentice | New Season | Orders |
|---|---:|---:|---:|---:|---:|
| Typical + 2x Cash | 0:32 | 0:58 | 2:02 | 8:56 | 105 |
| Typical + Master Wrapper | 0:41 | 1:27 | 3:04 | 10:00 | 118 |
| Typical + Extra Tips 20 | 0:37 | 1:08 | 2:40 | 9:34 | 113 |
| Typical + Auto-wrap | 0:41 | 1:15 | 2:32 | 6:47 | 124 |
| Typical + 2x Cash + Auto-wrap | 0:32 | 0:48 | 1:29 | 5:44 | 103 |
| Typical + every pass + Tips | 0:27 | 0:45 | 1:23 | 5:38 | 101 |

- **Auto-wrap is the strongest progression item and the cheapest pass (79 Robux).** It cuts New Season from 10:40 to about 6:47, because its ~3 s pace beats a typical player's ~5 s per ticket, and it keeps running while the player only shops. Consider whether that's the intended value for the price, or whether Auto-wrap should run at a slower pace than a human (for example 5 s) so it's convenience rather than speed.
- **2x Cash speeds the fixtures, not the New Season bar** (the bar counts base Coins), so its effect shrinks late: 8:56.
- **Master Wrapper and Extra Tips are mild** (10:00 and 9:34), which fits their prices.
- **Everything together reaches New Season in under 6 minutes.** New Season is one-time, so payers finish the December loop fast; Rush, mastery and the showcase have to carry their next sessions.

## Rush difficulty (first Rush right after the teddy)

Same profiles, Rush tickets at 80% of their normal decision time, with their wrong-wrap rates:

| Player | 60 s (current) | 40 s | 30 s | 25 s |
|---|---|---|---|---|
| Fast | 6 of 6 in 16.5 s | 6 of 6 | 6 of 6 | 6 of 6 |
| Typical | 6 of 6 in 23.7 s | 6 of 6 | 6 of 6 | 6 of 6 |
| Slow | 6 of 6 in 46.1 s | 5 of 6 | 3 of 6 (no first clear) | 2 of 6 |

- **At 60 seconds every profile clears 6 of 6 on its first try,** so the first-clear bonus and the Silver Bow are effectively guaranteed, and the "score to beat" is only the time. The DESIGN.md Route A ledger assumed about 4 correct on a first Rush; real first-time players on phones may be slower than these profiles, so 60 s may still be right for the very first run.
- **Shortening the timer mostly punishes slow players,** because six tickets is a short set: typical players still clear 6 of 6 at 25 s.
- Options (owner decides): keep 60 s and let the time tie-break be the challenge; go to ~40 s so the Silver Bow needs a decent pace; or keep the first set gentle and make the later Rush sets (already in the January backlog) longer, such as 10 to 12 tickets in 60 s, so 6 of 6 there is an achievement.

## Suggestion (owner decides, not applied)

To land a typical player near 15 minutes, raise `Tuning.NewSeason.BaseCoinsRequired` from 2,000 to about **3,200**. Simulated at 3,200: typical 14:43, fast 9:48, slow 25:06 (50 more orders each). Alternatively keep 2,000 and accept a shorter first loop, which may suit a 16+ beta where returning matters more than session length. Change the value in `Tuning`, rerun the report, and update this table.

## With the store economy on (tycoon phase 1, flag off by default)

`lune run tests/GiftShopPacing --report` also plays each profile with `FeatureFlags.StoreEconomy` on. The simulated player refills empty shelves, reorders low lines it can afford, and rings up supply customers, each tap costing a reaction.

| Player | First payout | Stock Rack | Bench | Express | Apprentice | New Season | Orders |
|---|---:|---:|---:|---:|---:|---:|---:|
| Fast + economy | 0:04 | 0:11 | 0:32 | 1:04 | 3:23 | 9:36 | 140 |
| Typical + economy | 0:06 | 0:17 | 0:48 | 1:38 | 5:20 | 15:43 | 140 |
| Slow + economy | 0:10 | 0:28 | 1:26 | 3:01 | 11:02 | 30:03 | 144 |

(With the star rating on. The simulated player serves quickly, so it keeps a high rating and earns its tips.)

- **The first minutes barely move.** The store opens pre-stocked, so the first payout, the Rack and the Bench land within seconds of today's times. The Dec 18 bar is unaffected.
- **The middle slows down.** Each gift now costs its supplier price plus a box, paper and ribbon, so the Apprentice comes about 1½ minutes later for a typical player.
- **New Season moves from 10:40 to 15:43** for a typical player, on the design's 15-minute target. With the economy, the 2,000-Coin bar may already be right and needs no raise.
- The slow player's 30 minutes is the number to watch. Lowering supplier costs in `src/shared/Config/Store.luau` is the lever.

## With the in-game year on (tycoon phase 2)

The report also plays each profile with `TycoonYear` on for an hour. At each Tax Day the simulated player buys the next big upgrade if that still leaves next year's quota covered, then opens the season.

| Player | Year | Tax Day at | Bucks on hand | Quota | Result |
|---|---:|---:|---:|---:|---|
| Fast | 1 / 2 / 3 | 18:28 / 36:42 / 55:02 | 2,631 / 4,536 / 7,809 | 200 / 300 / 450 | paid |
| Typical | 1 / 2 / 3 | 18:54 / 37:29 / 55:56 | 1,560 / 3,371 / 3,696 | 200 / 300 / 450 | paid |
| Slow | 1 / 2 / 3 | 16:20 / 32:17 / 48:19 | 612 / 452 / 1,141 | 200 / 300 / 450 | paid |

- **First tuning went bankrupt every year for the slow player.** With a 300 quota and a two-week warning, they bought every glowing upgrade (the 600-Buck Apprentice minutes before Tax Day) and reached it with 150–260 Bucks. They went bankrupt and repeated year one forever: the young-player trap.
- **Fix (the owner's softening):** year one's quota went to 200, the warning to three weeks, and an upgrade can't take the player below the quota while the warning shows. Restocks and reorders stay open. Now everyone pays years one to three, and the quota only starts to bite later.


## The walkable shop's run (Nov 29, `prototypes/shop/Sim.luau`)

A bot plays the production Shop loop through the real Runtime. It wraps the customer at the counter (fetching the right roll first), restocks low shelves, carries in deliveries, orders stock and supplies, adds product lines and hires staff. Each action costs the profile's walk and wrap seconds. Run `lune run prototypes/shop/Sim`.

| Profile | Walk / wrap | Bankrupt in (5 seeds) |
|---|---|---|
| Quick | 3 s / 1 s | year 3 to 5 (with the wrapper serving from the line) |
| Average | 5 s / 2 s | year 3 (3 of 5), year 2 (2 of 5) |
| Slow | 8 s / 4 s | year 2 (all) |

(With golden customers, Black Friday, the Christmas Eve rush and customer types. Before them: quick year 3, average and slow year 2. Kids' patience was eased from 0.75 to 0.9 so even slow players get through year one.)

**What it says:**
- Matches the bible's "the first run usually fails around year 2–3". Everyone pays off the opening loan. A typical player usually reaches year 3, slow players fail in year 2, and fast players reach year 4, so skill shows.
- **One change came out of it:** customers used to arrive at a pace set only by the rating, so quick and average bots ended identically (skill didn't matter, and upgrades didn't grow the business). Now each gift line beyond the opening two brings 25% more customers (`Config/Shop.Customers.LineBoost`), so product lines are worth buying and wrapping speed is what limits a shop.
- **Not modelled yet:** permanent unlocks (they should push each profile a year further) and the bible's credit line. The credit line is also the fix for the cash squeeze right after a big payment, when there's little left to buy stock.

**Warehouses (second pass).**

The first pass showed warehouses didn't pay for themselves:
- Customers, not stock, limit sales, so a warehouse only saved supplier cost on 40 units (~280 a year against a 1,500 buy or a 575-a-year installment).
- Production was paid up front, eating the cash needed for stock.

Two changes:
- What the warehouses make is now **billed on Payment Day** (`Run.Bill`), not paid when the season opens.
- **Each warehouse draws 50% more customers** (`Config/Shop.Run.WarehouseDraw`, "made in Holly Lane").

With the bot borrowing for the first warehouse after year one:
- `quick+buys` reaches year 3 on every seed and falls 40 Bucks short of it on seed 7 (2,105 against 2,145).
- `average+buys` mostly ends in year 2, because the installment lands while income is still small.

So buying on a loan is now roughly break-even for good players, not a trap. Past that, one player's wrapping speed caps income (about 100 customers a season), which is what staff and the Legacy unlocks are for. The hired wrapper now also serves the second customer in line (once they've waited `Staff.Wrapper.Seconds`) while the player works the counter. That's the first step past the one-pair-of-hands cap: quick players with a wrapper reach year 3 to 5. Still open for a later pass: a second wrap spot.

### First minute and the 2x Bucks pass (Nov 30, Claude)

**The Dec 18 phone bar** (paid within 60 s, first new product within 90 s). The sim now reports `FirstSaleSeconds` and `FirstUpgradeSeconds` per seed and **exits non-zero if any profile misses half of either target** (the bot has no start screen, loan letter or learning time, so it must clear them with room to spare). Following the tutorial banner (the first new line right after the first sale, even with a customer waiting):

| Profile | First sale | First new product (Oversized Teddy) |
|---|---|---|
| Quick | 14 s | 18 s |
| Average | 17 s | 24 s |
| Slow | 22 s | 34 s |

Two bot changes came with it:
- The bot used to buy the teddy line with the opening loan **before** any sale (0.3 s). That trivially met the metric, but no tutorial-following player does it.
- The slow bot never left the counter to buy it at all (626 s or never). A slow player who ignores the banner gets swamped, so the banner matters.

With the new order, `quick+buys` now ends in year 2–3 (it was 3–4).

**2x Bucks** (Config/Offers `DoubleCash`): first bankruptcy with the pass owned (one-off run with `OwnsPass` forced on; details and options in `docs/OFFERS-PROPOSAL.md`):

| Profile | No pass | 1.25x | 1.5x | 2x |
|---|---|---|---|---|
| Quick | 3–5 | 5–6 | 6–7 | never (8-year cap) |
| Average | 2–3 | 3–4 | 4–5 | 6–7 |
| Slow | 2 | 2–3 | 2–3 | 3–4 |
