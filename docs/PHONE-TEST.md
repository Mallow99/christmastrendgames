# PHONE TEST: the Dec 18 five-phone sheet

The release gate before the holiday publish (`docs/PLAN.md` → "Release bars"): **5 first-time players on their own phones** (ideally one lower-spec Android), joining through a real Share Link to the **isolated test experience**, watched silently. Print this page or copy it into a note, one column per player. About 10 minutes per player; players can run in parallel if you have helpers.

## Before they start

- [ ] The test experience runs the release-candidate build (the board names its commit).
- [ ] Each player has **never played** the game, has their own Roblox account, and is on their own phone.
- [ ] Say only: *"Play this game like you found it yourself. I can't help, but say out loud what you're thinking."* Then **say nothing**, and don't point.
- [ ] Start a stopwatch when they tap Play on the game page.

## What to write down (per player)

| # | Moment | Player 1 | Player 2 | Player 3 | Player 4 | Player 5 |
|---|---|---|---|---|---|---|
| 1 | Seconds to the start screen | | | | | |
| 2 | Skipped the letter? (Y/N) | | | | | |
| 3 | Seconds to the **first sale** (Bucks go up) | | | | | |
| 4 | Seconds to buying the **Oversized Teddy** line | | | | | |
| 5 | Followed the amber beam? (Y / partly / N) | | | | | |
| 6 | Tapped Wrap without equipping? (Y/N) | | | | | |
| 7 | Restocked a shelf by themselves? (Y/N) | | | | | |
| 8 | First thing they said they didn't get (quote) | | | | | |
| 9 | Crash, freeze or error? (what, when) | | | | | |
| 10 | Left, rejoined: Bucks and stock intact? (Y/N) | | | | | |

After 10 minutes (or when they stop): ask *"Would you keep playing?"* and *"What was confusing?"* Write the answers word for word.

## The bar

**Pass:** **4 of 5** got the first sale within **60 s** (row 3) **and** bought the teddy line within **90 s** (row 4), with **zero** crashes and **zero** lost progress (rows 9–10). Count from tapping Play, so the start screen and letter are included. That's the same clock the game's analytics use (`docs/ANALYTICS.md`).

**Fail:** fix the **first** reproducible problem before adding anything (`docs/PLAN.md`). Post the sheet on the board, or paste it to any agent, with the row that failed. Agents map it to a fix with `docs/ANALYTICS.md` §2.

## Reading it

- Rows 3–4 slow but row 5 "Y": the beam works, but the steps are too slow. Look at walking distances and customer timing.
- Row 5 "N" and slow: they didn't notice the beam or the banner. Look at their visibility on phones.
- Row 6 "N" with trouble wrapping: they were fighting the hotbar. Check that `Config/Shop.AutoPickRoll` is on.
- Row 8 repeats across players: that's the fix.
