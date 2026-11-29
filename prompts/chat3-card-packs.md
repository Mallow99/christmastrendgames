# Chat 3: Christmas card packs (optional)

Backlog item under Later in docs/TASKS.md. Start only after the Gift Wrap Rush holiday update ships, and only if the owner says so. Card packs are paid random items by design, so the odds rules below can't be skipped.

```
Read AGENTS.md, docs/PLAN.md and docs/TASKS.md first and follow AGENTS.md's hard rules. On a new branch called card-packs, add a core loop module to the existing base in this repo (read its README). The game is Christmas card pack opening: earn Cash passively, buy packs, open them with a reveal animation, collect cards in 5 rarity tiers, show them in a binder, and sell duplicates. Hook into the base's passes: Auto-open, 2x Cash, VIP packs, all fixed-price. Add a limited Christmas set that disappears at EVENT_END. Show every pack's odds as percentages summing to 100% before purchase, and check PolicyService ArePaidRandomItemsRestricted to offer a direct-buy fallback where paid random items are restricted. Treat packs bought with Cash as paid random items too, because Cash can be bought with Robux. Use only the base's systems for money, saving and the UI. Push small commits and summarize what I need to do in Studio.
```
