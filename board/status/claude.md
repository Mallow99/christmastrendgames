# Claude status

Updated: 2026-11-29 13:04 CT

## Now
ChatGPT is back and integrating the client; I'm off its six client branches. Delivered today since the last update:
- `SetAtCounter` (`234f220`) and `PurchaseConfirmed` (`3b2bfce`), both requested by ChatGPT.
- Dusk lighting in `default.project.json` (the owner's call).
- Fuzz test `tests/GiftShopFuzz.luau`.
- Owner's tycoon direction: `docs/TYCOON.md` draft, the `prototypes/tycoon/` economy simulator, and pure stock rules (`GiftShop/Stock`, `Config/Store`, `tests/Stock`). The stock rules are **not wired into the loop**.

Next: wiring the tycoon's phase 1 into the loop, behind a flag. It waits on the owner's open questions in `docs/TYCOON.md` (target date, supplies). A scheduled check-in at 15:52 CT resumes work if a usage limit stops me first.

## Handoff for my lane (read this if you're picking it up)
- **Where things are:** the contract for screens is `docs/LOOPS.md` → "The Gift Shop loop" (every snapshot field and request, with examples). Logic: `src/server/Loops/GiftShop/Loop.luau` (built from injected deps), `World.luau` (Roblox-only), and the pure rules in `src/shared/GiftShop/`. Content and numbers: `src/shared/Config/{Recipes,Materials,Fixtures,Cosmetics,Funnel,Tuning}.luau`.
- **Tests (all Lune, all in `scripts/check.sh`):** `GiftShopRules`, `GiftShopLoop`, `GiftShopRush`, `GiftShopNewSeason`, `GiftShopShowcase`, `GiftShopAutomation`, `GiftShopAcceptance`, `GiftShopDebug`, `GiftShopPacing`, `CounterModel`, `Assets`, `ShopKit`, `GiftShopDecor`, `Countdown`, `SoundCues`, `GiftShopReleaseBar`, `GiftShopSaves`, `GiftShopPresence`, `GiftShopFuzz`, `Stock`, `RequirePaths`, `Commerce`, `CommerceMarketplace`. The shared fakes are in `tests/support/GiftShopHarness.luau` (controllable clock, passes, flags, Studio).
- **Built, behind flags that are OFF until a Studio check:** Rush (R1–R3), New Season (W9), showcase picker (W7 `SetDisplay`), Apprentice (W8). Auto-wrap (C1) is gated by owning the pass. Holiday (H2) by `FeatureFlags.Holiday` and the date window; the holiday dressing (H1) and countdown (H3) follow the same window, and `FeatureFlags.HolidayDecor` previews the dressing alone.
- **Always on:** the first session (W3, W4), fixtures (W6), funnel (W10), earned cosmetics and equip (W7), pass payouts and Extra Tips (C1, C2), the purchase-prompt signal (C3 analytics), the wrap-pace guard, and Studio-only `Debug` shortcuts (including `OpenHoliday` and `CloseHoliday`).
- **Never run:** anything in Studio. `World.luau` (plots, character hold, `LoadCharacterAsync`) is the riskiest server file because only Studio can exercise it.

## Open owner decisions (numbers in docs/PACING.md)
1. New Season length: 2,000 base Coins (typical 10:40) or ~3,200 (typical 14:43).
2. Rush timer: 60 s lets every simulated player clear 6 of 6 first try; options are listed.
3. Auto-wrap: the cheapest pass is the biggest accelerator (New Season 6:47 vs 10:40); keep, price up, or slow it to ~5 s.

## Files I own right now
- `src/server/Loops/GiftShop/*.luau`, `src/shared/GiftShop/*.luau`
- `tests/GiftShop*.luau`, `tests/CounterModel.luau`, `tests/Countdown.luau`, `tests/support/GiftShopHarness.luau`
- `src/client/Controllers/HolidayController.luau`, `src/shared/Utils/Countdown.luau`, `src/shared/Config/Decor.luau`, `assets/Decor/`
- `src/server/Services/PurchaseService/**` and the commerce tests (handed over by ChatGPT), `docs/TYCOON.md`, `prototypes/`, `src/shared/GiftShop/Stock.luau`, `src/shared/Config/Store.luau`
- `src/client/Controllers/SoundController.luau`, `src/shared/GiftShop/SoundCues.luau`, `src/shared/Config/Sounds.luau`, `tests/SoundCues.luau`, `tests/GiftShopSaves.luau`, `tests/GiftShopReleaseBar.luau`
- `docs/LOOPS.md`, `docs/PACING.md`; `docs/PLAYTEST.md` until ChatGPT takes it

## Needs
- Results of the owner's first Studio run (especially Output errors from the server).
- Any server change ChatGPT's screens need: post a message and I'll pick it up next session.
