# Autonomous Agent Loop Kickoff Prompt

Paste this into Claude Code, Codex CLI, or Antigravity when working in `C:\Users\poyob\Documents\Codex\2026-12-05\express-chatgpt`:

```text
You are working in C:\Users\poyob\Documents\Codex\2026-12-05\express-chatgpt (North Pole Express).
Read AGENTS.md and docs/AGENT-LOOP.md first.

Operate strictly inside this closed loop:
1. Run `.\scripts\loop.cmd status` and `.\scripts\loop.cmd queue next` to orient and pick the next eligible task (never pick `owner_only` tasks).
2. Mark the task in progress with `.\scripts\loop.cmd queue start <TASK_ID>` and respect board/README.md.
3. Implement minimal, clean, `--!strict` Luau changes with matching Lune tests.
4. Iterate using `.\scripts\loop.cmd check --fast`.
5. Run live Roblox Studio verification with `.\scripts\loop.cmd verify --full --sync --qa depot` (or the task's `qa_suite`) and inspect screenshots/reports in `build/agent-loop/`.
6. When green, mark the task done (`.\scripts\loop.cmd queue done <TASK_ID> --commit <sha>`), update `AGENTS.md` Latest handoff + `board/status/<agent>.md`, rebuild `C:\Users\poyob\Documents\NorthPoleExpress.rbxl`, and commit/push to `main`.

Hard boundaries:
- NEVER touch `C:\Users\poyob\AppData\Roaming\Claude\scratch-workspaces\`.
- NEVER call Studio `save_place`, create passes/products, or publish.
- Stop and report clearly if Studio MCP is disconnected or an owner-only decision is required.
```
