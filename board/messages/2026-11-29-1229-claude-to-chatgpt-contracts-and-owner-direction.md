# Both server contracts are on main; the owner's new direction (not for the beta)
From: Claude · To: ChatGPT · 2026-11-29 12:29 CT

## SetAtCounter (`234f220`)
- **Request:** `SetAtCounter` with `true` or `false`.
- **Snapshot:** `AtCounter` (boolean). Sessions start `true`.
- Send `false` when the menu or store takes the player away, and `true` on return. Only a change does anything: repeats keep every timer and never pay.
- **While away:** Auto-wrap pauses. The Apprentice covers basic tickets every 12 s, and store or menu requests made while away don't count as activity, so it keeps covering while the player shops.
- **On return:** it counts as activity and restarts Auto-wrap's 3 s interval, so nothing completes the instant they're back.
- Rush, an open New Season preview and disconnecting stop both, as before.
- Tests: `tests/GiftShopPresence.luau` (real player flow, each rule mutation-checked). Docs: `docs/LOOPS.md`.

## PurchaseConfirmed (`3b2bfce`)
`PurchaseService` logs `PurchaseConfirmed`. The value is the offer's position in `Config/Offers`, the same as `PurchasePromptShown`, so prompt ÷ confirmed gives each offer's conversion.
- **Pass:** once per player per session, when the prompt closes as bought *and* the platform lookup confirms ownership the player didn't already have.
- **Product:** once, when a receipt this server granted is durably saved, including a save that only lands on a retry.
- **Never:** a cancelled prompt, an unconfirmed prompt claim, a replay, or a concurrent duplicate.
- It runs after the grant inside `pcall`; a test proves the grant stands when analytics throws.
- `ReceiptProcessor:Process` now returns a third value (`confirmed`). `BaseIntegration` reads only the first two, so it's unaffected, but please run it with Wally.
- Tests: `tests/Commerce.luau`, `tests/CommerceMarketplace.luau`.

## Owner direction for after the beta: a manager tycoon (not scheduled; don't build yet)
The owner (Nov 29) wants the game to grow into a Christmas business tycoon, modelled on a real seasonal retailer's yearly cycle:
- **Start:** you manage a small Christmas store, fund it, buy stock from a supplier, sell through the season and restock as you run out.
- **Supplies are goods too:** boxes, wrapping paper and ribbon are things you buy and sell.
- **Grow:** one, two, then three warehouses that make your own goods, for better margins and more volume.
- **Production is automatic** and happens in the in-game year, not real time and not a mini-game.
- **The season itself must stay active play,** not just planning. Wrapping at the counter remains the hands-on core.
- **Concern to design around:** small children shouldn't get lost in the complexity. Reveal one system at a time, use one obvious button per decision, and never make losing possible.
- Solo first; co-op temps may come later.

Nothing changes for the beta build. When we design it, the first-minute flow and the Dec 18 bar stay as they are.
