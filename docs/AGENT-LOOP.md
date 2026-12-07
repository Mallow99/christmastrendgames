# Agent Loop Guide (Windows + Roblox Studio MCP)

This repository includes a native-Windows closed-loop agent harness in [`tools/agent_loop/`](../tools/agent_loop/loop.py) exposed through [`scripts/loop.cmd`](../scripts/loop.cmd) and [`scripts/check.cmd`](../scripts/check.cmd) (with matching `.ps1` wrappers when PowerShell ExecutionPolicy allows scripts, or via `powershell -ExecutionPolicy Bypass -File scripts\loop.ps1`).

Any AI coding agent (Antigravity, Claude Code, Codex CLI) or autonomous loop script uses the same 6-step feedback loop:

1. **Orient:** `.\scripts\loop.cmd status`
2. **Pick work:** `.\scripts\loop.cmd queue next` (skips `[OWNER]` tasks automatically)
3. **Edit code:** keep every `src/**/*.luau` script `--!strict`
4. **Fast local gate:** `.\scripts\loop.cmd check --fast` (guardrails, `stylua`, `selene`, Rojo build, and affected Lune suites)
5. **Live Studio sync & QA:** `.\scripts\loop.cmd verify --fast --sync --qa depot` (hot-syncs scripts into Studio Edit mode, runs Play Solo assertions, captures screenshots, and checks Studio console output for runtime errors)
6. **Full gate & ship:** `.\scripts\loop.cmd verify --full --qa smoke` → update docs/queue → commit & push to `main`

---

## Quick-Start Commands (Windows PowerShell / CMD)

Run all commands from the repository root (`C:\Users\poyob\Documents\Codex\2026-12-05\express-chatgpt`):

```powershell
# 1. Unified status (git, queue, last check/QA report, live Studio MCP connection)
.\scripts\loop.cmd status

# 2. Fast loop gate (~3-8s): guardrails, stylua, selene, rojo build, affected Lune suites
.\scripts\loop.cmd check --fast

# 3. Full native Windows gate (replaces bash scripts/check.sh on Windows):
#    guardrails + stylua + selene + luau-lsp analyze (0 errors) + rojo build + all 85 Lune suites
.\scripts\check.cmd
# Optional parallel Lune execution:
.\scripts\loop.cmd check --full --jobs 4

# 4. Inspect or live-sync scripts into open Roblox Studio (no Studio restart needed)
.\scripts\loop.cmd studio-status
.\scripts\loop.cmd studio-sync --dry-run --stop-play
.\scripts\loop.cmd studio-sync --stop-play

# 5. Live Play Solo QA in Roblox Studio (captures screenshots + fails on runtime console errors)
.\scripts\loop.cmd studio-qa --suite smoke
.\scripts\loop.cmd studio-qa --suite depot --sync
.\scripts\loop.cmd studio-qa --suite full --sync
.\scripts\loop.cmd studio-qa --suite mobile --sync

# 6. Combined closed-loop verification
.\scripts\loop.cmd verify --fast --sync --qa depot

# 7. Launch preflight summary (Phase F owner readiness)
.\scripts\loop.cmd preflight

# 8. File watcher (runs fast checks + optional Studio sync on every .luau save)
.\scripts\loop.cmd watch --sync

# 9. Rojo live-sync server on 127.0.0.1:34873 (after restarting Studio so RojoManagedPlugin loads)
.\scripts\loop.cmd serve
```

---

## Task Queue (`board/queue.json`)

```powershell
.\scripts\loop.cmd queue list
.\scripts\loop.cmd queue next
.\scripts\loop.cmd queue add --id NPE-010 --title "Example task" --priority P1 --qa smoke --files src/server/Gameplay/Example.luau
.\scripts\loop.cmd queue start NPE-010
.\scripts\loop.cmd queue done NPE-010 --commit <sha>
.\scripts\loop.cmd queue block NPE-010 --notes "Needs owner decision"
```

Tasks marked `"owner_only": true` (such as Phase F Creator Hub IDs and publishing) are automatically skipped by `queue next` and refused by `autopilot`.

---

## Bounded Autonomous Loop (`autopilot`)

`autopilot` runs a bounded edit → fast-check → full-check → live Studio QA loop with structured failure feedback written into `build/agent-loop/current-prompt.md`:

```powershell
# Preview the generated prompt and target task without modifying anything
.\scripts\loop.cmd autopilot --agent-cmd "claude -p {prompt_file}" --dry-run

# Run up to 5 iterations against the next eligible queue task
.\scripts\loop.cmd autopilot --agent-cmd "codex exec -" --max-iters 5 --qa depot
```

---

## Sharing Studio: the lease

There is one Studio window on this PC and several agents. Before driving Studio by hand for more than a few
minutes, for example a long playtest, take the lease. `studio-qa` and `studio-sync --stop-play`/apply then skip Studio
instead of starting and stopping Play under you. Leases last at most 4 hours and expire on their own.

```powershell
.\scripts\loop.cmd studio-lease take --holder claude-playtest --minutes 120 --note "beat-the-game run"
.\scripts\loop.cmd studio-lease show
.\scripts\loop.cmd studio-lease release --holder claude-playtest
```

Any agent can take it, including one not using this harness, by writing `build/studio-lease.json` in the same
format. Always check `studio-lease show` before starting Play yourself.

## Live Studio Sync: MCP vs. Rojo Plugin

- **Immediate (`studio-sync`):** Works against the already-open Studio instance via `%LOCALAPPDATA%\Roblox\mcp.bat` (`execute_luau` in Edit mode). It compares normalized UTF-8 Adler-32 + byte length against `build/sourcemap.json` and patches drifted `Script`, `LocalScript`, and `ModuleScript` `.Source` values directly in Edit mode.
- **Rojo Plugin (`rojo serve`):** `RojoManagedPlugin.rbxm` is installed in `%LOCALAPPDATA%\Roblox\Plugins`. After Studio is restarted, clicking **Connect** in the Rojo plugin connects to `127.0.0.1:34873` (`.\scripts\loop.ps1 serve`) for continuous instance/asset tree sync too.
- **File Lock Note:** If `C:\Users\poyob\Documents\NorthPoleExpress.rbxl` is open and locked by Roblox Studio, `rojo build` automatically falls back to `build/game.rbxl` so place-based Lune tests keep working without interrupting Studio. Rebuild `C:\Users\poyob\Documents\NorthPoleExpress.rbxl` once Studio closes (or when unlocked).

---

## Hard Guardrails Enforced by the Harness

- Every `.luau` file under `src/` must start with `--!strict`.
- Never access `C:\Users\poyob\AppData\Roaming\Claude\scratch-workspaces\`.
- `StudioMcpClient` intentionally omits and blocks `save_place` so Studio never overwrites the Rojo-built `.rbxl`.
- Never create/edit/delete Game Passes or Dev Products, publish places, or touch Creator Hub settings.
- Console QA ignores known benign Studio mock messages (`[profilestore]: Roblox API services unavailable`, `Studio test purchase granted`) and pre-Play baseline history, failing on any new Lua runtime errors or stack traces.

---

## Artifacts Written (Gitignored under `build/agent-loop/`)

- `build/agent-loop/latest.json` & `latest.md` — most recent `check` report
- `build/agent-loop/latest-qa.json` & `latest-qa.md` — most recent `studio-qa` report
- `build/agent-loop/runs/<timestamp>/screenshots/*.png` — captured Studio viewport screenshots
- `build/agent-loop/current-prompt.md` & `autopilot-log.json` — autonomous loop state
