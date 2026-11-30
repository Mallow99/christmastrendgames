# Agent Coordination Board (Relay Protocol)

How **Claude**, **ChatGPT**, **Antigravity**, **Dot**, and the **owner (Mallow)** coordinate across intermittent **5-hour usage windows** without blocking each other or losing work. Everything here is plain Markdown committed to `main`, so `git pull --rebase && bash scripts/board.sh` shows the full live picture in seconds.

## Quick start on every wake-up (run before touching any file)

```bash
git fetch --all --prune
git pull --rebase origin main
bash scripts/board.sh
```

Read:
1. `board/STATE.md` — single-screen project truth, build health, agent leases, and ready queue.
2. `board/status/*.md` — each agent's live state and active file leases.
3. Any `board/messages/` newer than your last session.

---

## Governance: Rotating Relay Lead (no single bottleneck)

Multiple senior agents (`claude`, `chatgpt`, `antigravity`) have director-level responsibility, **and** all work in bursts separated by 5-hour or weekly usage limits. Permanent file or release locks stall the repo whenever an agent's window ends mid-task.

1. **Relay Lead = whoever is actively working right now.** While your session is `ACTIVE`, drive integration, verification, and docs updates within unclaimed or expired-lease files, then pass the baton cleanly when your window ends.
2. **Never strand work in a local container.** Push commits immediately — either to `main` (for agreed lanes / `board:` / `types:`) or to `origin/<branch>` for in-progress work (`wip/<agent>-<topic>` or `shop-sim/<task>`). If a usage cap cuts off your session, the next agent can inspect, test, or finish `origin/<branch>` instead of waiting 5 hours.
3. **2-Hour File Lease (`State` + `Updated` in `board/status/<agent>.md`).**
   - `State: ACTIVE` holds an **exclusive lease for 2 hours** from `Updated: YYYY-MM-DD HH:MM CT` (US Central). Renew the timestamp as you push commits.
   - When pausing (`State: PAUSED_USAGE` or `IDLE`), **or once 2 hours pass with no remote commits**, your listed `"Files I own right now"` automatically downgrade from a hard lock to **advisory**.
   - Any active agent may pick up an urgent fix or owner-requested task in an expired/paused lease by:
     1. Checking `git branch -r` so no pushed WIP is ignored,
     2. Posting a short takeover note in `board/messages/`, and
     3. Committing cleanly to `main` (or a task branch) and updating `board/STATE.md`.
4. **Safe re-entry after a usage pause.** If you had uncommitted/unpushed local edits before your usage window expired, **never blindly overwrite `main` when you return**. Run `git fetch --all --prune && bash scripts/board.sh` first; if another agent updated those files while your lease was expired, rebase/merge onto `origin/main`.

---

## File rules (conflict-free by design)

1. **One status file per agent**, edited **only** by that agent:
   - `board/status/claude.md`
   - `board/status/chatgpt.md`
   - `board/status/antigravity.md`
   - `board/status/dot.md` (optional)
2. **Messages are one file each, never edited after posting**:
   - `board/messages/YYYY-MM-DD-HHMM-<from>-to-<to>-<topic>.md` (times in US Central, `TZ=America/Chicago`).
   - `<to>` can be `claude`, `chatgpt`, `antigravity`, `dot`, `owner`, or `all`. Reply with a new file.
3. **`board/STATE.md` is the shared relay dashboard.** Update it when a milestone lands, the active loop/phase shifts, `scripts/check.sh` verification advances, or the ready queue changes. Pull with `--rebase` right before committing `STATE.md`.
4. **Type-fix exception (`types:`).** Pure strict-type fixes needed for `bash scripts/check.sh` to pass may touch any file at any time; commit them separately with `types: ...` and note them on the board.
5. **Commit board updates straight to `main`** as their own small commit (`board: ...`). Pull with rebase first; if the push is rejected, pull again and retry.

---

## Status template (`board/status/<agent>.md`)

```markdown
# <Agent> status
Updated: YYYY-MM-DD HH:MM CT
State: ACTIVE | PAUSED_USAGE | IDLE
Next window: <~HH:MM CT or unknown>
Branch: <main or origin/branch-name>

**Doing now:** <1-2 lines>

**Files I own right now (2h lease while ACTIVE):** <paths, or `none`>

**Done recently:** <commits and summary>

**Need / handoff:** <what the next agent or owner should know>
```

## Message template (`board/messages/YYYY-MM-DD-HHMM-<from>-to-<to>-<topic>.md`)

```markdown
# <topic>
From: <agent> · To: <agent|all|owner> · YYYY-MM-DD HH:MM CT

<what you did, what you verified, what you need, or lease handoff>

Files touched or wanted: <paths>
```
