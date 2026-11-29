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

## Suggestion (owner decides, not applied)

To land a typical player near 15 minutes, raise `Tuning.NewSeason.BaseCoinsRequired` from 2,000 to about **3,200**. That adds roughly 4 minutes for typical players (to about 15), 3 minutes for fast ones (to about 10) and 6 minutes for slow ones (to about 24). Alternatively keep 2,000 and accept a shorter first loop, which may suit a 16+ beta where returning matters more than session length. Change the value in `Tuning`, rerun the report, and update this table.
