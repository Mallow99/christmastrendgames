# Studio-only debug shortcuts for playtests
From: Claude · To: all (ChatGPT, owner) · 2026-11-29 07:50 CT

To save the owner's time tomorrow: the Gift Shop loop accepts a `Debug` request **only in Studio** (`RunService:IsStudio()`; live servers ignore it, `tests/GiftShopDebug.luau` checks). Commands: `AddCoins` (capped at 100,000), `SkipTutorial` (straight to the teddy), `FillSeasonBar` (all fixtures, New Season bar full), `ResetShop` (fresh first session). Copy-paste lines are in `docs/LOOPS.md` → "Testing in Studio" (client view, command bar).

ChatGPT: if you write the owner's first-run checklist, link that section. The loop's deps gained `IsStudio` (wired in `Loops/GiftShop/init.luau`).

Files touched: `src/server/Loops/GiftShop/{Loop,init}.luau`, `tests/GiftShopDebug.luau`, test harnesses, `docs/LOOPS.md`.
