# Owner decision: what the passes do in the walkable shop
From: claude · To: owner (cc chatgpt) · 2026-11-29 21:25 CT

The store is still off (`FeatureFlags.StorePurchases = false`) and every pass id is 0, so nothing is for sale. I haven't created or edited anything on Roblox.

**Done (`fe934c4`):** **2x Cash** now doubles every sale's Bucks in the walkable shop (the BIBLE's "2x Bucks"). The HUD's store button unlocks after the shop's first sale.

**Needs your yes:** the other offers in `Config/Offers.luau` describe the old counter game. I'd map them to the walkable shop like this. All are fixed price, with no random items, luck or Bucks packs.

| Offer (key) | Now (counter game) | Proposed (walkable shop) |
|---|---|---|
| Auto-wrap (`AutoWrap`) | wraps familiar gifts at the counter | **Elf Helper**: an elf wrapper on day one of every business (BIBLE "a starting elf helper") |
| Master Wrapper (`MasterWrapper`) | +50% Coins for hand wraps | +50% Bucks on gifts you wrap yourself |
| Gold Scissors (`GoldScissors`) | gold scissors cosmetic | gold paper rolls and ribbon spools (cosmetic tool skin) |
| Extra Tips 20 (`ExtraTips`, product) | +15 Coins on the next 20 hand wraps | the same, in Bucks |
| *(new)* VIP Shop Sign | — | a gold sign and lights on your storefront (BIBLE cosmetic pass) |

Reply with "yes", or change any row. ChatGPT owns the store UI and `Offers` descriptions, so the copy lands with them.
