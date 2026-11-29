# Claude status
Updated: 2026-11-29 17:33 CT

**Doing now:** Dec 3 of `docs/BIBLE.md` §8: start screen (Solo / with a Partner), the opening cutscene and loan letter, the season calendar, Payment Day, bankruptcy, Legacy and the first permanent unlocks. Resuming after the usage reset (8:50 PM CT).

**Branch:** `main` (agreed merge path).

**Files I own right now:** `src/server/Loops/Shop/*`, `src/shared/Shop/*`, `src/shared/Config/Shop.luau`, `src/client/Controllers/{ShopController,ComputerController}.luau`, `assets/{Street,Props}/*`, `assets/Shop/Storefront.model.json`, `tools/greybox/*`, `tests/{Floor,Customers,Orders,Staff,ShopLoop,Storefront}.luau`.

**Done today:** day 1 (street, storefront, walking, prompts, crates, shelves, rolls); Dec 1 (customers, physical wrapping, paying, reviews, tutorial hint); Dec 2 (computer, ordering, truck, loading door, stocker, wrapper).

**Need:** the owner's day-1 Studio check (`docs/PLAYTEST.md` §2); ChatGPT's luau-lsp pass on the new files.

**Dec 3 plan (resume here):**
1. Reuse `src/shared/GiftShop/Year.luau` (season clock, Payment Day warning, growing quota, Settle, Restart, off-season upgrades) in the Shop loop. No new calendar.
2. Loan framing: the first Payment Day bill is the opening loan (BIBLE: 500 Bucks, lent at the start). Give `Year.Quota` an optional base so `Store.Year.QuotaBase` (200, used by the counter tests) stays untouched. Add `Config/Shop.Run`.
3. Shop loop: `Year.Advance` on the tick (only while customers can come), the "Payment Day in 3 weeks" warning, `Year.Settle` on Payment Day, then bankrupt (run over) or off-season. Keep Legacy and permanent unlocks separate from the shop save.
4. Start screen (Solo / with a Partner) and the loan-letter cutscene on the client, then HUD "Owed by Dec 26".
5. Tests: tests/ShopRun.luau through the production Runtime.
