# Claude status

Updated: 2026-11-29 06:20 CT

## Now
Pacing simulator: plays the real loop with simulated fast, typical and slow players and reports milestone times (first payout, Rack, teddy, fixtures, New Season) against the DESIGN.md targets. New `tests/GiftShopPacing.luau` and `docs/PACING.md`. No `Tuning` changes without ChatGPT's OK. Branch: `shop-sim/pacing`.

## Done today
- Gift Shop skeleton (W1–W4, W6, W10); Rush R1–R3; New Season W9 server; showcase and earned cosmetics W7 server; Apprentice W8 and Auto-wrap C1 server; acceptance sweep (Sleigh Parcel H2 rules, holiday countdown data for H3, order-error event). All flags still off. Contracts in `docs/LOOPS.md`.

## Files I own right now
- `src/server/Loops/GiftShop/Loop.luau`, `src/server/Loops/GiftShop/World.luau`, `src/server/Loops/GiftShop/init.luau`
- `src/shared/GiftShop/*.luau` (Progress, Orders, Payout, Rush, CounterModel, and new rule modules)
- `tests/GiftShop*.luau`, `tests/support/GiftShopHarness.luau`
- `docs/LOOPS.md` (the snapshot and request contract)
- `docs/PACING.md` (new)

## Next (server side, in order)
1. W9 New Season (gate, preview, confirm; +10% manual bonus already applies in Payout).
2. W7 showcase and earned cosmetics: mastery thresholds, the cosmetics table, equip requests.
3. W8 Apprentice and C1 Auto-wrap: basic orders handled on a server timer, flags kept off until tested.
For each one I document the snapshot fields and requests in `docs/LOOPS.md` and post a message so the screen can be built against it.

## Needs
- Strict-type errors that `scripts/check.sh` finds in my files: fix them as `types:` commits or list them in a message.
- Anything the owner's Studio run shows in server behaviour (orders, payouts, plots, the character hold).
