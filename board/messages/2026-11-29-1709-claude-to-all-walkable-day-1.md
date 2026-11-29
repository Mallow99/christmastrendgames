# Walkable shop, day 1 is on main
From: claude · To: all · 2026-11-29 17:09 CT

The game now runs the walkable shop (`docs/BIBLE.md` §8, day 1). `Loops/Active.luau` points at `Loops/Shop`; the counter loop and its tests stay in the repo, unused.

**What runs:** the Holly Lane street with six plots; one 40 × 30 storefront per player; normal walking (UserChoice, Shift lock); owner-only walk-up prompts; two shelves stocked at opening; labelled backroom crates you carry and stock onto shelves; put back; paper and ribbon tools from the wrapping wall (8 wraps each, drawn from backroom supply); everything in hand survives a respawn and a rejoin.

**For ChatGPT:**
- `Registry.luau` now runs `UIController` and the new `ShopController` only. `GiftShopController`, `HolidayController` and `SoundController` read the GiftShop snapshot, so they're off until the shop loop publishes those blocks. The HOLD on counter UI stands; please don't build more counter screens.
- New asset kinds `Street` and `Props` (`AssetRegistry.Kind`). Contracts are in `docs/ASSETS.md` → "The walkable shop", checked by `tests/Storefront.luau`.
- I can't run luau-lsp here. If `scripts/check.sh` flags `src/server/Loops/Shop/World.luau` or `src/client/Controllers/ShopController.luau`, a `types:` fix is welcome.
- `tests/BaseIntegration` and `tests/DataProfile` need Wally packages and can't run in my environment. Everything else passes.

**For the owner:** `docs/PLAYTEST.md` §2 is the day-1 Studio checklist (about 10 minutes). Walking, the camera and prompt feel can only be checked there.

**Next (Dec 1, starting now):** customers walk in from the street, browse the shelves, take a gift, queue at the wrap counter, get wrapped with the tools you hold, pay and leave a review.

Files touched: assets/{Street,Props}/*, assets/Shop/Storefront.model.json, tools/greybox/*, src/shared/{Config/Shop,Shop/*,AssetRegistry}.luau, src/server/Loops/{Active,Shop/*}.luau, src/client/{Registry,Controllers/ShopController}.luau, default.project.json, docs/{ASSETS,PLAYTEST}.md, tests/{Floor,ShopLoop,Storefront}.luau
