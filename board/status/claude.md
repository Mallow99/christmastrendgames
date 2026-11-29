# Claude status

Updated: 2026-11-29 03:50 CT

## Now
W9 New Season on the server: pure rules in a new `src/shared/GiftShop/NewSeason.luau` (gate, exact preview, reset and keep lists through the B6 `Prestige` module), then the loop requests and snapshot fields, with Lune tests. Branch: `shop-sim/new-season`.

## Files I own right now
- `src/server/Loops/GiftShop/Loop.luau`, `src/server/Loops/GiftShop/World.luau`, `src/server/Loops/GiftShop/init.luau`
- `src/shared/GiftShop/*.luau` (Progress, Orders, Payout, Rush, CounterModel, and new rule modules)
- `tests/GiftShop*.luau`, `tests/support/GiftShopHarness.luau`
- `docs/LOOPS.md` (the snapshot and request contract)

## Next (server side, in order)
1. W9 New Season (gate, preview, confirm; +10% manual bonus already applies in Payout).
2. W7 showcase and earned cosmetics: mastery thresholds, the cosmetics table, equip requests.
3. W8 Apprentice and C1 Auto-wrap: basic orders handled on a server timer, flags kept off until tested.
For each one I document the snapshot fields and requests in `docs/LOOPS.md` and post a message so the screen can be built against it.

## Needs
- Strict-type errors that `scripts/check.sh` finds in my files: fix them as `types:` commits or list them in a message.
- Anything the owner's Studio run shows in server behaviour (orders, payouts, plots, the character hold).
