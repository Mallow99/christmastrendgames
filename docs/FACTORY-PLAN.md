# Roblox Game Factory & Portfolio Plan (2026–2027)

Last updated: Dec 1, 2026.

> **Goal:** Maximize profit per owner hour using an AI-driven **reusable core + sequential high-craft shots on goal**—then go all-in with weekly live-ops the moment one title catches algorithmic traction.

---

## 1. Executive Summary & Core Thesis

| Question | Answer | Why (2026 Data) |
|---|---|---|
| **Separate Git repo for the shared base?** | **Yes — 1 clean GitHub Template Repo** (`roblox-factory-base`), cloned into a separate repo per game. | This repo already carries dead weight from two pivots (see [`default.project.json`](../default.project.json) ignoring 12 legacy paths). A clean template keeps AI agents fast and prevents cross-game bugs. |
| **Grab an open-source tycoon boilerplate?** | **No — don't use classic dropper/button kits.** | Classic button-stepping tycoons have weak D7/D28 retention and get demoted as clones. Public kits rarely use strict Luau, `ProfileStore` session locking, or idempotent `ProcessReceipt`. A better walkable plot/shop engine already exists on `archive/old-game`. |
| **Why the Barber Empire pivot burned us?** | **Wrapper vs. Toy misdiagnosis.** | Trackers showed "Barber Empire / Bakery / Warnetopia" and labeled the wave "shop tycoon." In reality, *Barber Empire*'s viral hook was **cutting real hair strand-by-strand + ruining haircuts + filming viral before/after clips**—the shop was just the progression wrapper. |
| **How to maximize profit with volume?** | **1 reusable Core + 2 Genre Starters + strict 30-min Trend Gate + 14-day Keep-or-Kill.** | Speed + learning cycles beat slow bets (WonderWorks cut 90→13 devs and 16 wk→5–8 wk launches and beat their prior 6 years combined), *provided* every launch has a real hook that clears Roblox's **16+ Beta gate** and **28-day algorithm**. |

---

## 2. Research Backing (2026 Platform Reality)

### 2.1 How Roblox Discovery Actually Works Now
* **28-Day Value Scoring (Jun–Aug 2026):** Roblox shifted Home recommendations from short-term spikes to **28-day value**: Qualified Play-Through Rate (qPTR), D1/D7/D28 retention, playtime (up to a "session value" cap—not infinite AFK), fair purchase value (conversion + ARPPU), and **Intentional Co-Play** (playing with friends).
* **Anti-Slop / Anti-Clone Penalty:** Duplicated place metadata, misleading thumbnails, and pure clones receive reduced Home exposure.
* **The 16+ Cold-Start Gate:** Every new experience starts locked to **16+ age-checked players** until it reaches **100 unique highly engaged age-checked plays within 60 days** plus a safety evaluation to unlock Kids & Select (ages 5–15).
* **Older-Audience Payout Bonus:** Standard DevEx is **$0.0038/Robux**, while spending by age-verified US 18+ players pays **$0.0054/Robux (+42%)** in eligible experiences. Building with enough gameplay substance to hold 16+ players both clears the gate faster *and* earns more per Robux.

### 2.2 Real Benchmarks
From the **GameAnalytics 2026 Roblox Benchmark Report** (Sep 2026, covering established titles ≥1M MAU) and [`docs/RESEARCH.md`](RESEARCH.md):

| Metric | Median (≥1M MAU games) | Top 5% / Top 1% | Takeaway for Your Factory |
|---|---:|---:|---|
| **Session Length** | 9.8 min | 16.6 min (p95) / 21.1 min (p99) | Aim for **12–16 min** via tight near-term goals, not bloated 2-hour maps. |
| **D1 Retention** | 10.3% | 22.2% (p99) | D1 mostly measures **thumbnail truthfulness + first 60 seconds**. |
| **D7 / D30 Retention** | 1.6% / 0.5% | 9.1% / 4.7% (p99) | D7+ requires **progression + co-play + weekly news/updates**. |
| **Payer Concentration** | Modest median | Top 1% of payers spend **$86.36** (>4× p95) | Always include a **cheap entry pass (29–49 R$)** for conversion *plus* **high-tier passes / repeatable products (199–999 R$)** for whales. |
| **Revenue vs. CCU** | ~$500/mo @ 105–400 CCU | ~$5,000/mo @ 1,050–4,000 CCU | ~60% of launches earn <$250/mo; hitting **one** 1,000+ CCU winner pays for a dozen misses. |

### 2.3 Why Classic Button Tycoons Lag Behind Modern Hybrids
| Archetype | 2026 Performance | Why It Works (or Fails) |
|---|---|---|
| **Classic Button/Dropper Tycoon** *(step on green pad → wait for conveyor)* | **Weak / Saturated** | Fails the "No-Rewards Test." Almost zero clippable moments, low D7 retention, and high clone penalty. |
| **Hands-On Job / Shop Empire** *(Barber Empire 47.3K peak, Build a Bakery 24K, Warnetopia 16.6K, Restaurant Tycoon 3 ~$90.5K/mo est.)* | **Strong** | Pairs a **tactile physical toy** (cutting hair, baking, managing PCs) with a shop upgrade chassis, co-op, and offline workers. |
| **Collectible-as-Generator + Social Twist** *(Grow a Garden 22.3M, Steal a Brainrot 25M+, Steal An Egg 282K)* | **Explosive peaks, fast fade (16–61%/mo decay)** | Tiny verb set + plot income + offline growth + social chaos (stealing, showing off, admin events). |
| **Co-op Survival / Extraction Run** *(99 Nights in the Forest 1M+ sustained CCU, Dead Rails)* | **Strongest retention + older audience** | High intentional co-play, huge YouTube/TikTok clipability (jump scares + base/train builds), strong class/revive monetization, naturally fits 16+. |

---

## 3. Anti-Misdiagnosis Protocol (Never Get Burned by a Fad Again)

### Postmortem: What Actually Happened With *Barber Empire*
* **What trackers showed:** *Barber Empire* (47K), *Build a Bakery* (24K), *Warnetopia* (16K), *Run a Christmas Tree Lot* (11K) all trending in the same week.
* **The wrong diagnosis:** *"Shop tycoons are trending — let's build a gift-wrapping counter tycoon."*
* **The actual reality (from *Barber Empire*'s live loop & viral clips):**
  * **The Toy (why players clicked & filmed):** *"Cut REAL hair, strand by strand"* — players deliberately giving NPCs terrible fades (*"THIS GAME MADE ME LOSE ALL MY HAIR"*), plus an in-game "film & post your before/after cut to go viral" mechanic.
  * **The Wrapper (why players stayed 14+ min & bought 18 passes):** Corner shop → salon expansion, hired barbers earning offline, special glowing customers, co-op cutting.

> **The Golden Rule of Trend Diagnosis:** Every viral Roblox hit is **`[One Clippable Toy]`** bolted onto **`[One Proven Progression Wrapper]`**. Trackers only show you the wrapper. If you copy the wrapper without building a real toy, you get a boring game.

### The Mandatory 30-Minute Gate (Before Any Agent Writes Code)
No new game gets greenlit until all **5 checks** pass and are written in a 1-page Game Brief:

1. **Watch 5 Real Clips (10 min):** Pull the top 5 recent TikTok/YouTube videos of the trending hit(s). Write down *exactly what is on screen in the first 10 seconds* that made people laugh, gasp, or click. **That** is the real fad.
2. **Play the Top Competitor for 15 Minutes (Owner Gate):** Note the literal inputs in minute 1, minute 5, and what they sell first. Never trust an AI summary of a game it hasn't played.
3. **Separate the Toy from the Wrapper:**
   * *Wrapper* = which of your two reusable starters handles saves/economy/progression.
   * *Toy* = the 1 physical/interactive verb that passes the **No-Rewards Test** (*"Would someone mess with this for 5 minutes with money turned off?"*).
4. **3-Shape Thumbnail & 1-Sentence Premise Test:**
   * Formula: **`Familiar Verb + Recognizable Object + One Surprising Consequence`** (e.g., *"Cut real hair — or ruin it — to go viral"*, *"Keep a haunted train fueled while rescuing passengers who might be Mimics"*).
   * If you cannot sketch the icon/thumbnail in **3 big silhouettes** (Player + Object + Consequence) before opening Studio, kill or simplify the idea.
5. **16+ Gate & Copy-Risk Check:**
   * Can this hold 16+ players long enough to earn 100 engaged plays?
   * Does it have a distinct twist (not a straight reskin of a 105-clone wave where the original holds 92% of players)?

---

## 4. Git & Technical Architecture: The 3-Layer Factory

**Create a separate GitHub repository for the shared base**, right *after* the **North Pole Express** Studio playtest confirms the core services work cleanly in a live Roblox server.

### Why Separate Repos Beat a Monorepo or Submodules
* **Why not keep extending `christmastrendgames`?** It already mixes three iterations (`GiftShop`, walkable `Shop`, and `North Pole Express`). Every new game branched off it drags dead configs and misleads AI agents.
* **Why a GitHub Template Repo instead of Git Submodules / Private Wally?** Submodules and private registries constantly break cloud AI agents and Rojo builds. A **GitHub Template Repository** gives one-click clean repos (`Use this template`), zero submodule headaches, and clean CI per game.

```mermaid
flowchart TD
    Base["Repo 0: roblox-factory-base\n(GitHub Template Repo)\nCore Services + Mobile UIKit + CI + Agent Docs"]
    Base -->|"Use Template + Starter A"| G1["Game Repo: Co-op Run / Survival\n(e.g., Haunted Convoy, Space Salvage)"]
    Base -->|"Use Template + Starter B"| G2["Game Repo: Hybrid Plot / Job Sim\n(e.g., Tactile Shop, Collect & Defend)"]
    G1 -.->|"Backport live bugfixes & UI polish"| Base
    G2 -.->|"Backport live bugfixes & UI polish"| Base
    G1 -->|"If 100+ CCU & climbing at Day 14"| Live["Go All-In: Weekly Updates + Group/Discord"]
    G2 -->|"If <50 CCU & flat at Day 14"| Park["Park Cleanly → Ship Next Shot"]
```

### Layer 1: `roblox-factory-base` (Extract Once From Existing Code)
Everything below is already written in this repo—it just needs to be pulled out cleanly with zero Christmas/Express references:

| Module | Source in Current Repo | What It Gives Every New Game on Day 0 |
|---|---|---|
| **Persistence** | [`src/server/Core/DataService.luau`](../src/server/Core/DataService.luau) + [`ProfileSchema.luau`](../src/server/Core/ProfileSchema.luau) | `ProfileStore` 1.0.3 session locking, schema versioning, failed-load protection, `BindToClose`. |
| **Monetization** | [`MonetizationService.luau`](../src/server/Core/MonetizationService.luau) + [`PassEntitlement.luau`](../src/server/Core/PassEntitlement.luau) + [`GiftService.luau`](../src/server/Core/GiftService.luau) | Single idempotent `ProcessReceipt`, centralized placeholder offer config, gifting, policy-safe fixed-price setup. |
| **Retention & Social Hooks** | [`DailyRewardService.luau`](../src/server/Core/DailyRewardService.luau), [`CodeService.luau`](../src/server/Core/CodeService.luau), [`GroupBonusService.luau`](../src/server/Core/GroupBonusService.luau), [`LeaderboardService.luau`](../src/server/Core/LeaderboardService.luau), [`QuestService.luau`](../src/server/Core/QuestService.luau) | Daily streaks, creator/Discord codes, group perk (+10% currency), native leaderboards, quests + add **playtime gifts** & **post-first-reward favorite/invite prompts**. |
| **Security & Analytics** | [`RateLimiter.luau`](../src/server/Core/RateLimiter.luau) + monotonic funnel helper | Remote rate limiting with visible rejection feedback + `AnalyticsService` onboarding funnel (`join → action → reward → upgrade → return`). |
| **Client UI & Art Contracts** | [`src/shared/AssetRegistry.luau`](../src/shared/AssetRegistry.luau), [`Theme.luau`](../src/shared/Config/Theme.luau), [`HudLayout.luau`](../src/shared/Utils/HudLayout.luau), [`Ui.luau`](../src/client/UI/Ui.luau) | Replaceable-art contract + mobile-first UI kit (**add:** FredokaOne/stroked buttons, press squish tween, tweened counters, 1 `UIScale` per HUD cluster, manual `ScrollingFrame` canvas). |
| **DevOps & AI Tooling** | [`scripts/check.sh`](../scripts/check.sh), [`scripts/setup-agent-env.sh`](../scripts/setup-agent-env.sh), [`scripts/export-wiki.luau`](../scripts/export-wiki.luau) | One-command Selene + StyLua + strict `luau-lsp` + Rojo build + Lune headless tests + Wiki/Trello data export. |

### Layer 2: Two Reusable Genre Starters (Inside `templates/` or Branches)
Instead of hunting sketchy open-source kits, maintain **two clean genre starters** built on Layer 1:

1. **Starter A — Co-op Run / Survival (`starter-coop-run`)** *(extracted from North Pole Express)*
   * **Includes:** Lobby + Boarding Pads (`PartyService`), run lifecycle (`RunManager` / `RunSettlement`), modular enemy/boss framework, weapons/tools, loot pickup & drag, revives, classes/loadouts, run summary card.
   * **Spawns:** Route/vehicle survival, wave/night base survival (*99 Nights* style), co-op horror/extraction, boss rush, heist/escape games.
2. **Starter B — Hybrid Plot / Empire Sim (`starter-plot-sim`)** *(extracted from `archive/old-game` + lightweight generator module)*
   * **Includes:** Per-player plot claiming & cleanup, walkable interactable stations, unlock/upgrade pads & computer shop, offline earnings (server timestamp + single atomic claim), NPC customer/visitor AI, hired workers, co-op plot helper, collectible/generator slots + index.
   * **Spawns:** Tactile job/shop empires (*Barber/Bakery/Cafe* style), idle-grow/hatch plots (*Grow a X*, *Catch & Place*), steal/defend bases, modern interactive tycoons.

### Layer 3: The Unique Game (Only What You Build Fresh Each Time)
* **The Core Toy** (1 tactile, funny, or tense interaction built *first* in greybox and tested on mobile).
* **Data tables** (items/classes/enemies/upgrades/balance simulated headless before UI).
* **Distinct visual palette, lighting, sound set, and 3–5 truthful thumbnails.**

---

## 5. The Execution Loop: Ship Fast, Measure Hard, Double Down on Winners

### Phase 0 — Right Now (Finish Your First Real Shot)
**Do not build `roblox-factory-base` before launching North Pole Express.** Shipping one game end-to-end (Studio test → Creator Hub passes → thumbnails → 16+ Beta → real players) will uncover 5–10 real live issues you want fixed *before* freezing your template.

1. Run the [`docs/PLAYTEST.md`](PLAYTEST.md) Studio + phone-emulator + friends pass on **North Pole Express**.
2. Replace placeholder audio IDs, set Creator Hub pass/product IDs (include one cheap **29–49 R$** entry pass), upload 1 icon + 3–5 distinct thumbnails.
3. Open **16+ Beta** immediately to start the 100-play clock.

### Phase 1 — Launch & 14-Day Decision Window (Repeatable for Every Game)
* **Days 1–7 (16+ Beta & Bottleneck Fix):**
  * Recruit initial 16+ players (4–6 short clips of the best toy/chaos moments + 2–3 communities with Share Links).
  * Do **not** swap thumbnails before Day 7 (wait for real qPTR data).
  * Fix *only* the #1 drop-off in strict order: `Few Impressions → Reach` · `Impressions, Low Joins → Icon/Thumbnails` · `Fast Bounce → First 60s / Mobile HUD / Bugs` · `1 Run, No Return → Next-Goal Hook / First Unlock`.
* **Days 8–14 (Keep-or-Kill Scorecard):**

| Signal at Day 14 (of real traffic) | Decision | Action |
|---|---|---|
| **100+ avg CCU** OR **clear upward trend** + D1 ≥12–15% + real pass sales | **GO ALL-IN** | Shift to weekly updates (new event/zone/class/banner), open Discord/Group loop, support organic creators, optimize pass ladder. |
| **30–100 CCU**, good session length (≥12 min) & D1, low impressions | **1 MORE WEEK** | Test a fresh batch of 3–5 thumbnails + 1 focused content/hook update; re-evaluate Day 21. |
| **<50 CCU & flat/declining** after 1 fix pass | **PARK CLEANLY** | Backport any base fixes into `roblox-factory-base`, write a 10-line postmortem, and launch the next shot. |

### Phase 2 — The 2-Week Shot Cadence (Once the Factory Is Extracted)
Once `roblox-factory-base` + Starters A & B are clean, each new bet follows a strict **10–14 day AI-assisted sprint**:

| Days | Focus | Owner Time | Gate to Proceed |
|---|---|---:|---|
| **Day 1** | **Trend Diagnosis & 1-Page Brief** (5 clips + 15-min play + Toy vs Wrapper + 3-shape thumbnail) | ~45 min | Passes all 5 Anti-Misdiagnosis checks. |
| **Days 2–4** | **Toy-Only Greybox** (agents build *only* the core toy on Starter A or B) | ~30 min | Owner plays 5 min in Studio: **passes the No-Rewards Test** on mobile emulation. If boring, kill on Day 4 (cost: <2 hrs). |
| **Days 5–8** | **Progression, Economy Sim, & Mobile Polish** (headless pacing sim, audio, VFX juice, first-60s reward, zero early popups) | ~1 hr | `check.sh` green; new player hits first reward <60s & first upgrade <2 min uncoached. |
| **Days 9–10** | **Packaging & Soft Launch** (Creator Hub IDs, 1 icon + 3–5 thumbnails, maturity form, 2-player Studio pass → publish 16+ Beta) | ~1.5 hrs | Zero save loss, clean mobile layout, funnel logging live. |
| **Days 11–24** | **14-Day Live Test** (while agents prep the next candidate's brief/base improvements only if needed) | ~2 hrs/wk | Apply Keep-or-Kill scorecard above. |

---

## 6. Sources & References

* **GameAnalytics** — *2026 Roblox Benchmark Report* (Sep 2026): median D1 10.3% / D7 1.6% / D30 0.5%, median session 9.8 min (p95 16.6 / p99 21.1), top 1% payer spend $86.36.
* **Deconstructor of Fun** — *How to Build a Real Business on Roblox in 2026* (Apr 2026): WonderWorks studio velocity shift, 2026 Home ranking signals (qPTR, D1/D7, capped playtime value, conversion/ARPPU, intentional co-play), community moat.
* **Roblox Official / Repo Research** — [`docs/RESEARCH.md`](RESEARCH.md) & [`docs/PLAN.md`](PLAN.md): DevEx rates ($0.0038 / $0.0054 US 18+), Kids & Select 100-play / 60-day gate, June/Aug 2026 28-day recommendation shift, 105-clone decay data.
* **Live Case Studies** — *Barber Empire* Roblox listing & gameplay clips (Nov 2026), *99 Nights in the Forest* & *Dead Rails* breakdowns (Max Power Gaming), plus `Claudestuff` quick-hit playbook research (`00_MASTER_Quick_Hit_Playbook.md`, `N1`, `N3`, `N4`, `D2`, `C1`).
