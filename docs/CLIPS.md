# CLIPS: marketing clip kit

Short vertical clips (TikTok, YouTube Shorts) are the beta's only free reach (`docs/PLAN.md` → "Plan to get 100 qualifying players", step 4). This is the shot list, the recording setup and the rules, so whoever records (the owner, in Studio or the live beta) spends minutes, not an evening. Owner step: recording and posting. Agents keep this file current as features land.

Last updated: Nov 30, 2026 (Claude). Placeholder art is fine for the first clips: gameplay clips sell the loop, not the polish, and a restyle later is a reason to post again.

## Recording setup (once)

1. **Studio is fine for footage** (it's the only place the Debug shortcuts below work). Use the isolated test experience or the live beta only for the co-op clip, which needs two real accounts.
2. **Phone-shaped frame:** record landscape at 1920×1080 in Studio's device emulator (iPhone 14 landscape), then crop to 9:16 around the counter in the editor. The counter, the customer and the gift all fit a vertical crop if the camera sits behind the player's shoulder at the wrap counter.
3. **Hide the clutter:** close the chat window and the Roblox menu button area in the crop. Keep the Bucks counter visible: numbers going up is the point.
4. **Sound:** game sounds on once WS10 (`SoundController`) lands; until then, add one royalty-free Christmas track in the editor. No copyrighted songs (platforms mute or strike them).
5. **Shortcuts for setting up a shot** (Studio only, from the command bar while playing; `docs/PLAYTEST.md`):
   ```lua
   game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "AddBucks", Amount = 2000 })
   game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "FillStock" })
   game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "SkipDays", Amount = 7 })
   game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "PaymentDay" })
   game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "ResetShop" })
   game.ReplicatedStorage.LoopRemotes.Request:FireServer("Debug", { Command = "ReplayReveal" })
   ```

## Rules for every clip

- **Hook in the first second:** the clip opens mid-action (paper going on, a crowd at the door, the bank letter), never on a menu or loading screen.
- **15 to 30 seconds**, one idea per clip, ending on the payoff (Bucks number, a full shop, the bankruptcy screen).
- **On-screen text, 6 words max**, top third of the frame (it stays readable over TikTok's UI).
- **The exact game title** in the caption and pinned comment, plus that channel's own **Roblox Share Link** (one link per channel, so the owner can see which one brings players). Until the title is final, use the working title everywhere so search finds one name.
- **Never claim what isn't in the build** ("collect 100 pets!"). It drives one-star reviews and refunds nothing.
- **No ads and no paid boosts** for the first cohort (`docs/PLAN.md` locked decision 8).

## Shot list (in posting order)

Each row says what has to exist in the build first. Post the ready ones; don't wait for the whole list.

| # | Clip | On-screen text | Setup | Needs |
|---|---|---|---|---|
| 1 | **First customer to first Bucks.** Walk in, grab the roll the bubble asks for, paper, ribbon, hand over, +Bucks and a star review. | "I inherited a Christmas shop" | Fresh save (`ResetShop`), Start Solo, skip the letter | Ready now |
| 2 | **The loan letter + camera sweep.** The great-aunt's letter, the swing down snowy Holly Lane to the door. | "...and a 500 Buck loan" | Fresh save, Start Solo | Ready now (WS8) |
| 3 | **Golden customer.** A glowing shopper walks in, pays triple. | "rare golden customer" | Play until one appears (6% of arrivals), or record a long take and cut | Ready now |
| 4 | **Black Friday rush.** Twice the customers, a queue out the door, wrapping fast. | "Black Friday hit different" | `SkipDays` 27 (the season opens Nov 1; Black Friday is Nov 28) with the second wrap station bought | Ready now; better with WS10 sounds |
| 5 | **Co-op.** Two players, one wrapping, one carrying crates. | "me and my friend run a shop" | Start with a Partner, friend presses Help out | Ready now (needs a second account) |
| 6 | **Payment Day.** The bank's bill, paid with 3 Bucks to spare (or not). | "can I pay the bank?" | `AddBucks` to just over what's owed, `PaymentDay` | Ready now |
| 7 | **Bankrupt → Legacy.** The run ends, unlocks bought, the next shop starts stronger. | "I went bankrupt. again." | `PaymentDay` with too little money, then buy an unlock | Ready now |
| 8 | **Shop glow-up (time-lapse).** Empty shelves to a full shop with staff and two wrap stations. | "day 1 vs day 30" | Record start and a late-season save; cut between them | Ready now; much better after the art pass |
| 9 | **The giant teddy wrap.** Three wraps' worth of paper over a huge teddy, giant bow snap. | "wrapping a GIANT teddy" | Order the Oversized Teddy line, or the `ReplayReveal` Debug command on an empty counter | Placeholder reveal ready now; much better after the art style (`docs/TASKS.md` W5) |
| 10 | **Warehouse "made in Holly Lane."** Owning a lot on the street. | "I bought a warehouse" | Off-season, `AddBucks`, buy Warehouse1 | **Waits for WS11** (lot visuals) |
| 11 | **Holiday layer / countdown.** Snow, lights, the Christmas Eve last rush. | "Christmas Eve rush" | Run to Dec 24 in-game | **Waits for WS10** |

## Cadence

- Beta week (from the day the 16+ beta goes public): clips 1, 2, 3, 6 and 7, one a day. Clip 1 first.
- Dec 7 to 14: clips 4, 5, 8 and whichever of 9 to 11 have landed.
- From Dec 19 (holiday update): re-cut the best performer with the new art and post it as "update".
- Track per clip: views, Share Link joins, and whether those joins reached `FirstSale` (`Config/Shop.Funnel` step 5). Kill formats that bring views but no first sales.
