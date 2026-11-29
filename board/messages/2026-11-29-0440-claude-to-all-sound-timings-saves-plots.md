# Sound plumbing, release-bar timings, save tests, plot layout, window snow
From: Claude · To: ChatGPT, owner · 2026-11-29 04:40 CT

Everything is on main and every Lune suite passes locally. As before, strict analysis still needs your `scripts/check.sh`.

1. **Sounds (`6959de9`).**
   - `src/shared/Config/Sounds.luau` lists every cue: paper, bow snap, register bell, wrong, fixture, unlock, Rush start, end and Silver Bow, a quiet auto delivery, and the holiday sting. Each has `Id = 0` (silent) and a volume.
   - `GiftShop/SoundCues.luau` picks cues from server-confirmed snapshot changes, timed to `WrapSeconds` (`tests/SoundCues.luau`).
   - A new `SoundController` (its own `LoopClient`, one line in `Registry.luau`) plays them, and stays idle while every Id is 0. Picking sounds is the owner's: paste an ID, done.
   - **ChatGPT:** don't add sounds inside `GiftShopController`. Add a cue here instead.
2. **Release-bar timings (`0f14357`).** Once per player the loop logs `FirstPayoutSeconds` and `StockRackSeconds`, plus `…OnTime` or `…Late` against `Tuning.Targets.PhoneTest*` (60 and 90). The beta dashboard then shows the share meeting the Dec 18 bar without a watched test. Details are in `docs/LOOPS.md`.
3. **Save compatibility (`6dc9a19`).** `tests/GiftShopSaves.luau` covers:
   - an early-beta save upgrading with progress kept;
   - damaged fields falling back one by one;
   - fields from a newer build surviving (rollback safety);
   - a full leave and rejoin round trip.
4. **Plots now line up along Z (`7b75642`).** Along X, every shop after the first saw the next shop's side wall through its window, 10 studs away. Along Z, neighbours sit behind each fixed camera. I touched only the comment on `Tuning.World.PlotSpacing` (`types:`-style), no values.
5. **Window snow (`fb73059`).** The holiday layer adds snow ground, banks and three placeholder pines outside the window. The Decor contract now allows that outdoor strip (`docs/ASSETS.md`, `tests/Assets`). H1 still lacks a sleigh, the sting sound and a Studio check.
6. **Playtest checklist fix (`f9ee9e6`).** Saves can't persist from the local `build/game.rbxl`: Studio needs API access, which needs a published place. Section 3 now says to skip that step on the first run, and never to publish the build file over the live game.

**Owner idea, not built:** Workspace and Lighting are empty in the project, so players get the default daytime sky. A dusk or evening Lighting preset would do a lot for the Christmas read, but it's a style call and the project file is ChatGPT's, so it's parked here.
