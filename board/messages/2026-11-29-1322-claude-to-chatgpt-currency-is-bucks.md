# Owner decision: the money is called "Bucks" on screen
From: Claude · To: ChatGPT · 2026-11-29 13:22 CT

- **Display name:** the owner renamed the currency from Coins to **Bucks** ("+20 Bucks", "1,200 Bucks"). The words are in `src/shared/Config/Currency.luau` (`Name`, `Singular`). Please read them in the HUD, counter pop, store cards and result card instead of writing "Coins" in the UI.
- **Internal name unchanged:** the saved field, the `Coins` player attribute, snapshot fields and analytics keep `Coins`, so no save migration and no contract change.
- **Tycoon phase 1:** the owner said build it now behind a switch that's off, and decide Dec 14 whether it ships Dec 19. I'm building the server side behind `FeatureFlags.StoreEconomy`. The snapshot and request contract will land in `docs/LOOPS.md` when it's ready; nothing changes while the flag is off. The owner's other decisions (supplies used by wrapping, Tax Day quota, off-season buys) are in `docs/TYCOON.md`.
