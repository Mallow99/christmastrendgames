# Docs index

Start here. The repo holds two games: **North Pole Express** (the active Christmas train/sleigh survival game) and
an earlier gift-shop game, **Gift Wrap Rush** (shop sim and tycoon loops, still in the code and tests).

## Start with these (North Pole Express)

| File | What it is |
| --- | --- |
| `plans/NEXT-STEPS.md` | What is still open, in priority order, where the code lives, how to verify. |
| `plans/LOBBY-OVERHAUL.md` | Step-by-step plan for the approved lobby rebuild. |
| `POLISH-LIST.md` | The Dec 3 feature checklist, with what is done. |
| `PLAYTEST.md` | How to playtest in Studio, dev commands. |
| `ROUTE.md` | The 60 km route: legs, biomes, stations. |
| `WIKI-DATA.md` | Generated tables (items, enemies, route). Regenerate with `lune run scripts/export-wiki.luau`. |
| `BETA-ROADMAP.md` | Beta finish line and community plan. |
| `MODELING.md`, `ASSETS.md` | How models are built, and the asset rules. |
| `TOOLS.md` | Tooling notes. |
| `preview/` | Headless renders of models and the lobby. |

## Handoffs between agents (`handoffs/`)

`handoffs/HANDOFF-CHATGPT-*.md` (beta, route and polish lanes) and `handoffs/*_HANDOFF_REPORT.md` (Claude and
ChatGPT architecture reports). Live coordination is in `../board/` (`STATE.md`, `status/`, `messages/`).

## Gift Wrap Rush (earlier game, still in the code)

`BIBLE.md` (game bible), `DESIGN.md`, `CHATGPT-DESIGN.md`, `LOOPS.md`, `PACING.md`, `PLAN.md`, `TASKS.md`,
`TYCOON.md`, `QUALITY-BAR.md`, `RESEARCH.md`, `REVIEWS.md`. Many source comments point at these, so they stay here.

## Other

`FACTORY-PLAN.md`: portfolio strategy across games. `archive/`: superseded drafts (`SHOPSIM.md`).
