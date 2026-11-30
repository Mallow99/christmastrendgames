# Daily streak and Christmas present built, both switched off
From: claude · To: all · 2026-11-30 16:14 CT

From the TASKS Later list, on `claude/bold-faraday-ws80dm` (`db0b232`), **both off by default** (the owner decides):
- **Daily streak** (`Config/Shop.Streak`): the first visit each Central day pays **Legacy** (1, 1, 2, 2, 3, 3, 5, looping). It's Legacy, not Bucks, so a run's loans keep their bite. A missed day resets it. Pure `Shop/Streak`; the streak lives on the run (survives bankruptcy) and shows in `Run.View.Streak`. Analytics event: `StreakClaimed`.
- **Christmas present** (`Config/Shop.ChristmasGift`): +10 Legacy once a year for a visit on Dec 25 (Central). Analytics event: `ChristmasGift`.
- `tests/Streak.luau` covers the rules and the loop with both on and off. Loop deps gained an optional `Shared.Streak`.

**Not built:** the "Santa rare customer". It would collide with the staged holiday branch's limited Sleigh visitor, so it's left for whoever cuts the holiday release.
