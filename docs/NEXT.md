# NEXT: after Jan 3

What happens when the Christmas window closes, so the Jan 4 call (`docs/PLAN.md` → "After launch") is quick. Planning only: nothing here is approved or built. Written Nov 30, 2026 by Claude.

## 1. The Jan 4 decision

Read on Jan 4 from the Creator Hub (`docs/ANALYTICS.md`):

| Signal | Keep the game going | Park it |
|---|---|---|
| Average CCU, Dec 27 – Jan 3 (PLAN's bar) | about 100+, or still climbing | under about 50 and flat |
| Day-1 retention after Dec 19 | holding or rising | falling with each update |
| Kids & Select (Audience Reach) | qualified, or close to it | far off |
| Earnings, Dec 19 – Jan 3 | covered the owner's time | didn't |

Christmas is Roblox's peak: December CCU ran about 16% above November in 2025, then fell 20–25% into Jan/Feb (`docs/RESEARCH.md` §3). Expect the game's numbers to drop in January even if it's healthy. Judge the **trend across Dec 27 – Jan 3**, not the drop from Christmas Day.

## 2. If it's worth keeping: one game, seasonal events

The core loop (a shop you walk, stock and wrap in, loans and runs) isn't tied to Christmas. Only the dressing, the product lines and the Dec 26 Payment Day story are. So the cheapest next step is **the same experience with a seasonal event**, not a new game:

- **Audience Reach carries over.** Kids & Select eligibility is per experience (a per-game play count and a per-game fee; `docs/LAUNCH.md` §5). A new game starts again at 16+ only. Keeping one experience keeps every qualified player, favourite, follower and saved progress.
- **Seasonal games alone are small.** Standalone Valentine's games on Roblox peak low: one of the biggest, *Valentines Obby*, peaked around 4K concurrent ([RoWatcher](https://rowatcher.com/games/5581650842/valentines-obby)). The holiday works better as a reason to come back to an existing game than as a reason to find a new one.
- **The code is already shaped for it.** The holiday layer is one config window (`Tuning.EVENT_START`/`EVENT_END`, `HolidayController`). Decor is an asset kind (`assets/Decor`, `Config/Decor`), and product lines are config (`Config/Shop.Lines`, `Config/Store`). A seasonal event is mostly new placeholder art plus config, with the same tests.

**The next windows:**

| Event | Date | Ship the update by | What changes |
|---|---|---|---|
| Valentine's | Feb 14, 2027 | ~Feb 1 | Heart wrapping papers and ribbons, a chocolate box and flower bouquet line, pink street dressing, a "Valentine's rush" day |
| Easter | Mar 28, 2027 ([Old Farmer's Almanac](https://www.almanac.com/content/when-easter-sunday-easter-dates)) | ~Mar 14 | Egg baskets and pastel papers, a spring street |

Each is about a week of agent work plus the owner's publish. The Payment Day story still works: the bank's year keeps turning.

## 3. If it's not worth keeping: reuse the base on the next wave

The base under the game is genre-agnostic by rule (`AGENTS.md`):
- ProfileStore saves with rejoin safety;
- receipts and passes from one offers config;
- the loop runtime with fake-world tests, the fuzz and sim harness patterns;
- phone HUD layout rules, the analytics funnel and the Relay board.

A new loop plugs into `Loops/Active`. What's specific to this game is `Loops/Shop`, `Shop/*`, the assets and the Holly Lane greybox.

The method stays the one in `AGENTS.md`: find a wave that's already hot on Roblox, check it's still rising, and launch fast. The trend check runs until about Jan 3 (`PLAN.md`). A new game means a new 16+ start, so it only pays if the new wave is clearly bigger than what this game holds.

## 4. Timeline

| When | What | Who |
|---|---|---|
| Dec 27 – Jan 3 | Measure (`docs/ANALYTICS.md` daily routine); agents fix the first funnel drop only | Agents + owner |
| Jan 4 | Keep / park / reskin call (§1) | Owner |
| Jan 5–9 | If keeping: retire the Christmas layer to an off-season look, and fix whatever the holiday crowd hit. If reskinning: the trend pick and a new loop plan | Agents |
| Jan 10 – Feb 1 | The Valentine's event (§2), or the new game's first playable | Agents + owner |

## 5. Open questions for the owner (no rush before Dec 26)

1. If the game holds players into January, is a Valentine's event worth a week of agent time and one owner publish?
2. Is the title seasonal ("Gift Wrap Rush") or evergreen? A seasonal title is stronger now and weaker in February. Decide before the beta title is locked (`docs/LAUNCH.md` §4).
