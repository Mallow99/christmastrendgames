# First Studio playtest checklist

For the owner's first run on the PC (and every run after a big change). About 20 minutes. Nothing here touches the live game or your Roblox account. The client side has never run before this, so **expect some errors**: the most useful thing you can bring back is the red text from Studio's Output window.

## 1. Get the latest build (5 minutes)

In a terminal in the repo folder:

```bash
git pull
```

```bash
bash scripts/setup-agent-env.sh
```

```bash
bash scripts/check.sh
```

`check.sh` should end without errors. It builds `build/game.rbxl`. Open that file in Studio.

In Studio: **Test → Device** and pick a landscape phone (for example iPhone 14 landscape), then press **Play** (F5).

## 2. The first minute (no shortcuts)

Tick each one; note anything that's off.

If the screen still says **Opening your shop…** after about 10 seconds, stop there. The data or loop service didn't start, and the Output window's red text is what we need. A ProfileStore line about API services being unavailable is expected from the local file (see section 3); it isn't the cause on its own.

- [ ] You appear behind the counter of a small shop, the camera is fixed on the counter, and you can't walk or jump.
- [ ] It's dusk outside (new lighting), but the counter is bright and every paper and ribbon colour is easy to tell apart. If it's too dark, say so. The fix is `Lighting` → `Ambient` in `default.project.json`.
- [ ] Coins (top left) read 0; a ticket (left) shows **Boxed Toy** with its paper and ribbon; a green hint says "Tap the Cranberry paper".
- [ ] Tapping a paper and a ribbon shows a see-through wrapped box over the gift; you can change either before Wrap.
- [ ] Choose a **wrong** paper and tap Wrap: the paper bar turns red with a message, nothing is paid, the ticket stays.
- [ ] Fix it and tap Wrap: a short wrap animation, **+20** pops, Coins read 20, the next ticket is **Cookie Tin**.
- [ ] Wrap Cookie Tin: Coins 40. The ticket says to buy the Stock Rack; the **Stock Rack · 40** button sits above Wrap.
- [ ] Buy it: Coins 0, a placeholder rack appears behind you, the **store button** appears (top right), and the next ticket is the **Oversized Teddy**.
- [ ] Wrap the teddy: **+25**, Coins 25. The next ticket is the **Sled Kit** ("New gift!").
- [ ] Tapping fast on Wrap never pays twice.

## 3. Saves

**Skip this on the first run.** `build/game.rbxl` is a local file with no game behind it, so Studio can't reach DataStores. ProfileStore's docs say Studio saves don't persist unless "Studio access to API services" is enabled, and that setting only exists on a published place. From the local file, every Play starts a fresh shop with 0 Coins. That's expected, not a bug.

The save logic itself is covered by Lune tests (`tests/DataProfile.luau`, rejoin cases in the Gift Shop tests). To check saves in Studio later, sync the code into the real place with Rojo and turn on API access there. **Never publish `build/game.rbxl` over the live game.** Studio writes to a separate `PlayerData_Studio` store, so test saves never touch real players' data.

- [ ] (Real place, API access on) Stop, then Play again: Coins, the rack and the next ticket come back as you left them.

## 4. Shortcuts for the rest

In Play mode, switch the view to **Client** (the "Current: Server/Client" toggle at the top), open **View → Command Bar**, and paste one line at a time:

```lua
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "AddCoins", Amount = 1000 })
```

```lua
game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "ResetShop" })
```

The full list (including `SkipTutorial`, `FillSeasonBar` and `OpenHoliday`) is in `docs/LOOPS.md` under "Testing in Studio". The shortcuts only work in Studio.

- [ ] `AddCoins` with 1000: Coins jump, and the next fixture button lights up. Buy the Bench and the Express Counter; their placeholder models appear, and the ticket area shows "Next: …" once Express is owned.
- [ ] `ResetShop`: you're back at a fresh first ticket.

## 5. Features that are switched off (optional, 5 minutes each)

Each one is off in `src/shared/Config/FeatureFlags.luau`. To try one: set it to `true`, save, run `bash scripts/check.sh` again (or re-sync), Play, and **set it back to `false` afterwards**.

- [ ] **Rush:** after the teddy a red **Rush · 60 s** button appears. Six tickets on a timer; the result card shows correct deliveries, best, and the first-clear bonus.
- [ ] **NewSeason** (also needs **Apprentice**): paste the `FillSeasonBar` shortcut; the New Season screen should show what resets and what's kept. (This screen may not exist yet; ChatGPT is building it.)
- [ ] **Apprentice:** own it (`FillSeasonBar` does), then don't touch anything for 12+ seconds: basic orders complete on their own about every 12 seconds.
- [ ] **Holiday** (no flag needed: paste the `OpenHoliday` shortcut from `docs/LOOPS.md`): a green **Holiday event · ends in …** badge at the top centre, the holiday dressing in the shop, and after the Rack a **Sleigh Parcel** ticket with a red **Limited** badge.
- [ ] **HolidayDecor:** the shop gets a garland with bulbs over the sign, a wreath on the door, lights around the window and snow on the sill. No Sleigh Parcel orders appear (those need the holiday window).

Auto-wrap and the other passes can't be tested until the passes exist in Creator Hub (their IDs are still 0).

## 6. What to send back

Post a message in the repo's `board/messages/` folder (for example `2026-11-30-1900-owner-to-all-first-playtest.md`), or just tell either agent:

1. Which boxes failed, and what you saw instead.
2. Any **red text in the Output window** (copy it exactly).
3. One phone-size screenshot of the counter with a ticket up.
4. Anything confusing within the first 30 seconds: that's the part the Dec 18 test judges.
