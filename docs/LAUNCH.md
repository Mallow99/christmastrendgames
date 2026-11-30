# LAUNCH: the road from first Studio run to Jan 3

A working plan for the next five weeks, written so any agent can pick up the next step and the owner can see what's theirs and when. `docs/PLAN.md` holds the locked decisions and the timeline; this file is the **critical path, the agent lanes, the owner decisions with deadlines, and the risks**. When the two disagree, `PLAN.md` wins and this file gets fixed.

Written Nov 30, 2026 by Claude. All dates US Central.

## 1. The critical path

The beta is gated by owner steps, not by code. Code is ahead; every day the first Studio run slips, the 60-day Kids & Select window and the Christmas peak both shrink.

```text
 Owner PC back ──► First Studio run ──► Fix wave (agents, 1–2 days) ──► Isolated test place: save + co-op ──► 16+ beta public
   (~Dec 1–2)        (PLAYTEST.md §2)      (blockers only)                (mini test, PLAN.md release bars)       (target Dec 5–7)
                                                                                                                     │
 Title + thumbnail decided ─────────────────────────────────────────────────────────────────────────────────────────┘
 Age check + Manage Audience done (needs a >= 2-day-old account in good standing; do it now, it can't be rushed)
```

**What blocks the beta:** a crash or lost save in the first-run checklist, a phone UI that can't be used, co-op losing the host's Bucks. **What does not block it:** placeholder art, sounds, holiday dressing, passes (checkout stays off), warehouses on the street.

## 2. First Studio run: how to spend the owner's time well

The owner has about 3–6 hours a week. The first run should produce **a list of reproducible problems**, not fixes.

1. `git pull`, `bash scripts/check.sh`, open `build/game.rbxl`, phone emulator (landscape), Play.
2. Walk `docs/PLAYTEST.md` §2 top to bottom with the Output window open. Don't stop to debug.
3. For each problem, one line on the board (`board/messages/<time>-owner-to-all-studio-run.md` or just paste it to any agent):
   `[BLOCKER|MAJOR|MINOR] what I did → what happened → what I expected (+ Output error text or a screenshot)`
4. Agents triage within the hour they're next active: blockers first, one commit each, `bash scripts/check.sh` green, push, reply on the board with the commit. The owner re-tests only the fixed lines.

Severity: **BLOCKER** = crash, stuck, lost Bucks or stock, can't finish the first sale. **MAJOR** = confusing enough that a new player would quit (unreadable, mis-tapped, unclear what to do). **MINOR** = everything else; it waits.

## 3. Agent lanes (Dec 1 → Dec 19)

Lanes are split by **files**, so agents working in the same hours never edit the same file. Claim on the board before starting (`board/README.md`).

| Lane | Work | Files (lease) | Status |
|---|---|---|---|
| A. Loop & world | WS10 (`2cb678e`) and WS11 (`23ada73`) done. Now: a Studio candidate build, and the walkable Sleigh Parcel staged for the holiday release (`holiday/walkable-sleigh`; trial-merged with lane C, one hunk, all green) | `Loops/Shop/*`, `tests/ShopLoop.luau`, Shop customer/save rules, `HolidayController` | ChatGPT (`shop-sim/studio-candidate`) |
| B. Marketing art | Provisional beta icon and thumbnail done (`5a42536`, `assets/marketing/`) | `assets/marketing`, `tools/marketing` | Done (ChatGPT) |
| C. Beta prep | Tutorial guide beam (wrap → computer → restock), placeholder teddy reveal and bow snap, `ShopFuzz` (rejoin conservation, co-op, funnel, snapshot contract, guide, 2x Bucks seeds), first-minute bar and analytics budget in `Sim`, docs (`CLIPS`, `LAUNCH`, `OFFERS-PROPOSAL`, `BETA-DAY`, `ANALYTICS`) | `Shop/Guide`, `GuideController`, `tests/{ShopFuzz,Guide}.luau`, `prototypes/shop/Sim.luau`, those docs | Claude (`claude/bold-faraday-ws80dm`, awaiting the owner's OK to merge to `main`) |
| D. Studio-run fixes | Whatever the first run finds (§2) | Owned by the lane whose files the fix touches; a blocker may take an expired lease per the Relay Protocol | Whoever is active |
| D2. Walker networking | Client-side walking is **built behind `Config/Shop.World.ClientWalking` (off)**: the server publishes each walk on the customer model (`WalkP*`, `WalkStart`, `WalkSeconds`, `WalkSeq`) and only places its end; `WalkerController` animates locally with the shared `Shop/WalkPath` math. With it off, the server moves walkers at 20 Hz (`WalkerUpdateHz`) | `World.luau`, `WalkerController`, `Shop/WalkPath` | Waiting for the Studio comparison (PLAYTEST, customers section), then flip the flag in code |
| E. Offers (after the owner picks A/B/C in `docs/OFFERS-PROPOSAL.md`) | Pass and product effects behind flags, with receipt tests | `Config/Offers.luau`, `Services/Purchase*`, loop hooks | Not started; decision due Dec 10 |
| F. Art pass (after the owner picks a style) | Swap placeholders through `AssetRegistry` only (`docs/ASSETS.md`); until then everything new is a `Placeholder = true` stand-in (owner, Nov 30) | `assets/*` | Not started; decision due Dec 7 |

**Freeze rules:** nothing merges to `main` that hasn't passed `bash scripts/check.sh`. From the beta's publish onward, `main` is the live game's source: features land behind a config flag, default off, and the owner turns them on with the next publish. Dec 15–17 (finals): agents keep building on branches; **nothing is published**.

## 4. Owner decisions, with the date each one stops being free

| # | Decision | Decide by | Why that date |
|---|---|---|---|
| 1 | **Pass lineup** (`BIBLE.md` §5 lists 2x Bucks, a starting elf helper, cosmetic packs, a VIP shop sign) | **Dec 10** | Passes must be built, created in Creator Hub by the owner, and pass a real-device purchase test before Dec 19. Finals take Dec 15–17. Later than Dec 10 means the Christmas peak runs with no store. |
| 2 | **Final title** | **Before the beta publishes** (Dec 5) | The clips, Share Links and the search name all carry it; changing it after clips are out splits search. |
| 3 | **Art style** (Blender direction) | **Dec 7** | The holiday update (Dec 19) is the art pass. Agents need ~a week to restyle through `AssetRegistry`, ahead of finals. |
| 4 | **`EVENT_END`**: Jan 3 (current) or Jan 1 | Dec 18 | One config value; just needs an answer before the holiday publish. |
| 5 | **Wave check**: keep going or change course | Dec 18 | Per `PLAN.md` (Barber Empire / Build a Bakery under half their Nov 27 counts). |

## 5. The age gate, re-checked Nov 30

`PLAN.md`'s rules still match Roblox's Creator Hub docs today, with two points the recruiting plan should use:

- **The bar moved this year** and may still be moving: the forum announced 500 Highly Engaged Players to enter Kids & Select (July 16), then 250 (Aug 19); the current docs say **100 unique plays from highly engaged players in the last 60 days**. Read the experience's **Audience Reach** tab in Creator Hub on beta day for the number that actually applies.
- **"Highly engaged" includes spending.** A player counts only with enough account tenure, enough time in our game, **and a purchase somewhere on Roblox in the last 60 days**. Friends who never buy anything on Roblox won't count. Recruit from players who already spend in tycoons/shop sims.
- Expedited review is 50,000 Robux in the docs (an earlier forum post said 100,000). We still skip it (`PLAN.md` decision 8).

Sources: [Creator Hub: Roblox Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select), [Creator Hub: Publish games and places](https://create.roblox.com/docs/production/publishing/publish-games-and-places), [DevForum: Kids and Select global launch](https://devforum.roblox.com/t/roblox-kids-and-select-global-launch-upcoming-updates-to-eligibility-ads-manager-and-expedited-review/4685717), [DevForum: threshold drops to 250](https://devforum.roblox.com/t/highly-engaged-player-threshold-drops-to-250/4820164).

## 6. Week by week

**Week of Nov 30 — first run and beta**
- Owner: PC back, first Studio run (§2), age check + Manage Audience, title, thumbnail/icon, Share Links per channel.
- Agents: WS10 lands; Studio-run fixes; release candidate `.rbxl` with its commit posted on the board; mini test in an isolated test experience (save, rejoin, co-op).
- Exit: public 16+ beta (target Dec 5–7). Clip 1 (`docs/CLIPS.md`) posted the same day.

**Week of Dec 7 — recruit and fix the funnel**
- Owner: art style (Dec 7), pass lineup (Dec 10), one clip a day, recruiting posts (`PLAN.md` steps 2–5).
- Agents: read the `Config/Shop.Funnel` steps every day and fix the first step where most players stop (not the most interesting bug); WS11 on Holly Lane; passes once approved; art pass starts.
- **Dec 14 checkpoint** (owner, ~30 min): qualification counter, funnel, the agents' queue for finals week.

**Week of Dec 14 — finals, agents only**
- Owner: finals. No publishing.
- Agents: holiday update on branches behind flags; art pass; pass receipt tests ready for a real device.
- **Dec 18:** five-phone uncoached test (`PLAN.md` release bar) and the wave check.

**Week of Dec 21 — the peak**
- **Dec 19:** holiday update published (art, holiday layer, approved passes switched on after their real-device purchase test). **The holiday layer only opens with `FeatureFlags.Holiday = true`**: it's `false` on `main`, so the holiday publish must flip it, after merging `holiday/walkable-sleigh`. The window itself is already set (`Tuning.EVENT_START`, Dec 19 00:00 CT, to `EVENT_END`, Jan 3 23:59 CT).
- Dec 20–24: one clip a day; fix only the first repeated problem; no new systems. This is the week the game earns or doesn't.
- Dec 25–26: hands off. If something is on fire, the fix is a config flag, not code.

**Dec 27 → Jan 3 — the tail**
- The holiday layer runs to `EVENT_END`. Watch whether players stay after Christmas: that's the keep-or-kill signal.
- Jan 4+: keep, kill or reskin (`PLAN.md` → "After launch"). The base is genre-agnostic, so a reskin onto the next Roblox-native wave reuses saves, offers, UI and these tests.

## 7. Risks

| Risk | Likelihood | What it costs | Mitigation |
|---|---|---|---|
| First Studio run finds many Studio-only bugs (camera, prompts, physics) the Lune tests can't see | High | Beta slips past Dec 7 | §2 triage format; blockers only before the beta; the fake-world tests and `ShopFuzz` already cover the server logic, so most bugs should be in presentation |
| Owner time runs out before the beta | Medium | Beta slips to Dec 10–12 (PLAN's latest date) | Owner does only owner-only steps; agents prepare everything else, including the click-by-click list for Creator Hub |
| The shop-sim wave cools before Dec 19 | Medium | Lower ceiling | Dec 18 wave check; the holiday theme carries the game even if the shop-sim angle fades |
| Not enough qualifying players for Kids & Select | High | Stays 16+-only through Christmas, so no player under 16 can find it | Start the 60 days as early as possible; recruit players who spend on Roblox; plan the revenue case on 16+ only |
| Passes land too late | Medium | Christmas peak with no store | Decision 1 by Dec 10 |
| Two agents edit the same file | Low (with leases) | Lost work, broken `main` | Lanes by file (§3), board claims, `check.sh` before every push |

## 7b. Dec 19 holiday release runbook

The holiday content is staged on `holiday/walkable-sleigh` (`eb2c366` + `0f38771`, by ChatGPT; now merged into the beta-prep branch): the walkable Sleigh Parcel limited order, its persistent shop reward (display + bell, saved in `Shop/Save`), countdown naming, a cue and placeholder art. It merges into the beta line with **one known conflict** at the end of `tick()` in `Loops/Shop/Loop.luau` (the resolution is on the board, `claude-to-chatgpt-holiday-merge-trial`), plus a `docs/PLAN.md` decisions-log clash (keep both lines). Agents do steps 1–4 on a branch; the owner does 5–7.

1. **Done Nov 30:** `holiday/walkable-sleigh` was merged into the beta-prep branch (`5b77799`, with the one `tick()` resolution). It stays dormant in the beta (the window opens Dec 19, and the flag is off). `check.sh`, `Sim` and `ShopFuzz long` pass on it. The owner's first Studio run can check the holiday content with `OpenHoliday` (PLAYTEST §0 step 8).
2. **Flip the flag in the same branch:** `src/shared/Config/FeatureFlags.luau` → `Holiday = true`. The window is already set: `Tuning.EVENT_START` = Dec 19 00:00 CT, `EVENT_END` = Jan 3 23:59 CT. `tests/Config.luau` checks both. With the flag on, the layer opens by itself at midnight on Dec 19, so the update can be published a day early.
3. **Art:** if the owner's art style has landed (decision due Dec 7), swap the placeholders through `AssetRegistry` only (`docs/ASSETS.md`); otherwise ship the placeholders.
4. **Offers** the owner approved (`docs/OFFERS-PROPOSAL.md`): built behind `FeatureFlags.StorePurchases` with real IDs, so checkout turns on in the same publish only after step 6.
5. **Dec 18 (owner): the five-phone test** on the isolated test experience (`docs/PLAN.md` release bar; sheet in `docs/PHONE-TEST.md`). Use the `OpenHoliday` debug command in Studio to preview the holiday early.
6. **Dec 18 (owner): a real-device purchase** of each approved offer in the test experience. Rejoin and confirm each is still owned.
7. **Dec 18–19 (owner): publish** to production. Then join from a phone after midnight Central on Dec 19 and check that the countdown and street dressing appear.

**If something breaks after the publish:** the fastest rollback for holiday content is `FeatureFlags.Holiday = false` plus a republish. It closes the window without touching saves. Players who already earned the Sleigh display and bell keep them: `Save.HolidayReward` is shown regardless of the window. Never republish an older place file over the live game without an agent checking the save schema first.

## 8. Owner checklist (in order)

1. Studio first run (§2), report problems in the one-line format.
2. Roblox developer age check; Creator Hub → Publish settings → Manage Audience → first content-rating question.
3. Pick the title; upload the icon and a thumbnail (a clean shot of the wrap counter with a customer works with placeholder art).
4. Create one Share Link per recruiting channel.
5. Run the mini test with 2–3 people (`PLAN.md` release bars), then publish the 16+ beta.
6. Post clip 1.
7. Dec 7: art style. Dec 10: pass lineup. Dec 14: checkpoint. Dec 18: five-phone test + wave check. Dec 19: holiday publish.
