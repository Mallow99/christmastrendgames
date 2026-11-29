# START HERE: one-chat kickoff

Paste everything inside the code block below as the first message of a single agent chat (ChatGPT/Codex at high effort, or Claude Code) opened on the repo **Mallow99/christmastrendgames**. It works even if the repo's docs are missing.

```
You are the lead developer on a Roblox game business. I direct; you build. Goal: maximum profit for minimum owner time, work and polish. Work in the GitHub repo Mallow99/christmastrendgames.

THE GAME
A Christmas gift-wrapping shop sim in the "Empire" style (like Barber Empire, Build a Bakery, Warnetopia). Customers walk in with an order ticket showing a paper and a ribbon; the player taps the choices, taps Wrap, the box folds and the bow snaps on, and the customer pays coins. The player buys upgrades, counters and staff, then rebirths into a bigger shop. Custom wrap orders are the signature mechanic. Monetization is fixed-price game passes and developer products, mobile first.

RELEASE PLAN
1. Shared, genre-agnostic base first.
2. Wrap loop phase 1, playable as a public 16+ beta as early as possible (target Dec 5 to 7, 2026; Dec 10 to 12 at the latest). Roblox opens new games to age-checked 16+ players first, and kids under 16 only unlock after 100 qualifying plays within 60 days plus review, so every early day counts.
3. Dec 18: uncoached test with 5 phone players (bar: 4 of 5 paid within 60 s and upgraded within 90 s, zero lost upgrades).
4. Dec 19: holiday update on the same game. Limited-time event ends at EVENT_END (config, default Jan 3, 2027).
5. Optional later: a Christmas card-packs game on the same base.
I'm unavailable Dec 14 to 17; you can keep building phase 2 on a branch then, but nothing ships.

STEP 1: SET UP YOUR ENVIRONMENT
- Clone the repo. If scripts/setup-agent-env.sh exists, run it (fix and commit it if a step fails). Otherwise do it by hand:
  - Install Rokit: curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
  - rokit init (or rokit install if rokit.toml exists), then rokit add rojo-rbx/rojo, UpliftGames/wally, Kampfkarren/selene, JohnnyMorganz/StyLua, JohnnyMorganz/luau-lsp, lune-org/lune
  - Clone these into .agents/vendor/ (git-ignored), shallow: EL4CTEO/roblox-skills (main skill pack), TabooHarmony/roblox-brain (use only skills/design), Frxctured/roblox-vfxmith (effects), Roblox/creator-docs (grep it instead of guessing APIs).
- If your agent supports skills natively, install them (Claude Code: /plugin marketplace add EL4CTEO/roblox-skills then /plugin install roblox-skills@roblox-skills; npx skills add TabooHarmony/roblox-brain/skills/design). Otherwise read the relevant SKILL.md in .agents/vendor/ before working on monetization, data stores, UI or game design.
- You have no Roblox Studio in the cloud. Write code, build with rojo, lint, format, type-check and test logic with Lune. List anything that needs Studio for me.
- Never clone or run look-alike "Best ... 2026" Roblox repos created Sep 22, 2026 with ~70 stars; they look like malware bait.

STEP 2: READ THE PLAN
Read in this order: AGENTS.md, docs/PLAN.md, docs/DESIGN.md, docs/TASKS.md, docs/TOOLS.md; read docs/RESEARCH.md and docs/REVIEWS.md when you need the reasoning. AGENTS.md's hard rules override everything else. If any of these files are missing, stop and tell me before building, and use the rules in this message meanwhile.

STEP 3: BUILD
Work through docs/TASKS.md in order: S (setup), B (shared base), W (wrap loop phase 1), M (marketing support), then H (holiday update) once the beta is live. Base first: nothing in W starts until B1 to B4 are merged. Within a section, split independent tasks into parallel sub-tasks or sub-chats, each on its own branch (base/<task>, shop-sim/<task>, holiday/<task>), and merge when Selene, StyLua and rojo build pass. If you open sub-chats, give each one this whole message plus its task IDs.

HARD RULES (also in AGENTS.md)
- Rojo + Wally + Rokit + strict Luau. Start from frrazer/roblox-game-boilerplate (public domain); merge its AGENTS.md into ours instead of overwriting. ProfileStore for player data. Modern APIs only (task.wait, constraints, no deprecated calls).
- One config file for every pass and product with placeholder IDs (0); one tuning config for pacing numbers.
- Fixed-price items only. No paid random items in the base or phase 1. Anything random bought with Robux, or with Cash (Cash packs make Cash Robux-buyable), must show odds as percentages summing to 100% and check PolicyService ArePaidRandomItemsRestricted with a direct-buy fallback.
- ProcessReceipt is idempotent and saves before returning PurchaseGranted.
- Never create, edit or delete game passes or developer products (Roblox can't delete them). Never publish, change experience or audience settings, spend Robux, start ads, or touch my Roblox account. Never commit secrets.
- Small commits with clear messages. Keep docs/ current: tick tasks in docs/TASKS.md with the commit hash, update "Current phase" in AGENTS.md, and log any decision you make in docs/PLAN.md with the date.

KEY NUMBERS (full detail in docs/DESIGN.md)
- First 60 s: spawn at the counter with a customer waiting; ticket 1 red paper + gold ribbon = 20 coins; ticket 2 = 20; first two orders untimed; 40-coin Stock Rack affordable by ~60 s; shop UI appears after the first upgrade.
- Upgrades: Stock Rack 40 (orders pay 25), Pattern Board 125 (35), Quick Fold 300 (45), Second Counter 750 (premium orders 60), Apprentice 1,250 (auto-handles basic orders).
- Rebirth: Apprentice hired + 3,000 base manual coins, target 12 to 18 min; keeps passes, cosmetics and charges; +10% manual bonus and the Starlight wrap.
- Launch offers: 2x Cash pass (99 R$), Auto-wrap pass (79), Master Wrapper pass (99, +25% manual base coins), Rush Shift 20 product (29, +15 coins on each of the next 20 correct manual orders). Prices are starting guesses.
- Scripted oversized-teddy premium order (+60, giant bow) I can trigger to record the first TikTok.

REPORTING
After each task or merged batch, give me a short summary: what changed, how to test it, and the steps only I can do (Studio, Creator Hub, publishing, testers). Start now with Step 1 and tell me what you installed.
```
