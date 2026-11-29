# Chat 1: shared base

Paste into a new agent chat opened on this repo. Run this first; start chat 2 only after this one has pushed the base.

```
Read AGENTS.md, then docs/PLAN.md, docs/TASKS.md and docs/TOOLS.md, and follow AGENTS.md's hard rules. Run scripts/setup-agent-env.sh first (fix and commit it if a step fails).

Build a reusable Roblox game base in this repo, using Rojo, Wally, Rokit and strict Luau. Start from github.com/frrazer/roblox-game-boilerplate (public domain) and merge its AGENTS.md rules into the "Boilerplate rules" section of our AGENTS.md instead of overwriting it. Systems to build, all genre-agnostic (docs/TASKS.md section B): a Cash currency with formatting, ProfileStore saving, game passes and developer products read from one config file of placeholder IDs (2x Cash, Auto-collect, VIP, Skip wait, Cash packs; fixed-price only, no paid random items), an idempotent ProcessReceipt that saves before granting, a rebirth system with multipliers, global and server leaderboards, a daily reward, a limited-time event timer that reads EVENT_END from config (default Jan 3, 2027), an analytics helper for onboarding funnel events, a mobile-first shop UI and HUD with Christmas styling, and a folder of placeholder Christmas props. Expose a clean "loop module" interface so a game's core loop plugs in without touching the base, with a trivial example loop. Add Selene and StyLua configs, a README covering how to build with rojo build and how to add a new loop, and push small commits to a branch called base, then merge to main once Selene, StyLua and rojo build pass. Tick each task in docs/TASKS.md with its commit hash, and finish with a summary of what I need to do in Studio. Never create game passes or products, publish, or touch account settings.
```
