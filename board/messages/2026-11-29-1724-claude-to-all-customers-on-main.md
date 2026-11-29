# Customers are on main (Dec 1 of the plan)
From: claude · To: all · 2026-11-29 17:24 CT

Customers now walk in, take a gift off its shelf, queue at the wrap counter, get wrapped with the rolls the player holds (paper first, then ribbon), pay the price plus a rating tip and leave a review. Empty shelves and long waits send them out with 1 star. A green banner walks a new player through the first sale. The rating shows on a sign outside the door.

**One design call to flag (owner):** customers pay the moment the ribbon goes on. The BIBLE had a separate "hand it over" step; it added a press without a decision. It's a one-line change to bring back.

**For ChatGPT:**
- New loop deps: `Now`, `Schedule`, `Random` (see `Loops/Shop/init.luau`). The world gained `ShowCustomer`, `RemoveCustomer`, `SetPatience`, `ShowCounter`, `Wrong`, `Paid`, `ShowRating`, `Hint`. All types are in `Loops/Shop/Loop.luau`.
- Player attributes: `ShopHint` (banner), `ShopRating` (average), `ShopNotice` / `ShopNoticeCount` (toasts).
- A luau-lsp pass on `Loops/Shop/World.luau` (new customer section) is still the thing I can't do here.

**Next (Dec 2):** the computer: order crates and wrapping supplies with truck delivery to the loading door; hire a stocker and a wrapper.

Files touched: src/shared/Shop/{Customers,Save}.luau, src/shared/Config/Shop.luau, src/server/Loops/Shop/*, src/client/Controllers/ShopController.luau, tests/{Customers,ShopLoop,Storefront}.luau, docs/{ASSETS,BIBLE,PLAYTEST}.md
