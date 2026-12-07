"""Main CLI entrypoint for the North Pole Express closed-loop agent harness."""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Any

from . import checks, config, queue, studio_qa, studio_sync
from .studio_mcp import StudioMcpClient


def _configure_stdio() -> None:
    for stream in (sys.stdout, sys.stderr):
        reconf = getattr(stream, "reconfigure", None)
        if callable(reconf):
            reconf(encoding="utf-8", errors="replace")


def _git_head() -> str:
    proc = subprocess.run(
        ["git", "rev-parse", "--short", "HEAD"],
        cwd=str(config.REPO_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    return proc.stdout.strip() if proc.returncode == 0 else "unknown"


def _git_branch() -> str:
    proc = subprocess.run(
        ["git", "rev-parse", "--abbrev-ref", "HEAD"],
        cwd=str(config.REPO_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    return proc.stdout.strip() if proc.returncode == 0 else "unknown"


def _print_step(step: checks.StepResult) -> None:
    tag = "PASS" if step.ok else "FAIL"
    summary = step.stdout.splitlines()[0] if step.stdout else ""
    print(f"[{tag}] {step.name:<12} ({step.duration_s:.2f}s) {summary}".rstrip(), flush=True)
    if not step.ok:
        detail = step.stderr or step.stdout
        if detail:
            for line in detail.splitlines()[:25]:
                print(f"       {line}", flush=True)


def run_check_gate(
    mode: str = "fast",
    fix: bool = False,
    no_build: bool = False,
    jobs: int = 1,
    suites_override: list[str] | None = None,
    ensure_wally: bool = False,
) -> tuple[bool, dict[str, Any]]:
    t0 = time.perf_counter()
    steps: list[checks.StepResult] = []

    def record(step: checks.StepResult) -> checks.StepResult:
        steps.append(step)
        _print_step(step)
        return step

    record(checks.check_guardrails())
    record(checks.run_stylua(fix=fix))
    record(checks.run_selene())

    if mode == "full":
        record(checks.run_typecheck(ensure_wally=ensure_wally))

    place_for_tests = config.CANONICAL_PLACE
    if not no_build:
        build_step = record(checks.run_rojo_build(config.CANONICAL_PLACE))
        built_path = build_step.details.get("place_path")
        if built_path:
            place_for_tests = Path(built_path)

    all_suites = checks.discover_lune_suites()
    if suites_override:
        selected = [config.normalize_rel_path(s) for s in suites_override]
    elif mode == "full":
        selected = all_suites
    else:
        changed = checks.get_changed_files()
        selected = config.select_affected_suites(changed, all_suites)

    record(checks.run_lune_suites(selected, place_path=place_for_tests, jobs=jobs))

    ok = all(s.ok for s in steps)
    report = {
        "mode": mode,
        "timestamp": datetime.now().astimezone().isoformat(timespec="seconds"),
        "duration_s": round(time.perf_counter() - t0, 3),
        "git_head": _git_head(),
        "ok": ok,
        "steps": checks.step_dicts(steps),
    }
    json_path, md_path = checks.write_report(report, prefix="latest")
    print(f"\nReport: {md_path.relative_to(config.REPO_ROOT)} ({'PASS' if ok else 'FAIL'})")
    return ok, report


def cmd_status(_args: argparse.Namespace) -> int:
    changed = checks.get_changed_files()
    nxt = queue.next_task()
    tasks = queue.list_tasks()
    counts = {s: sum(1 for t in tasks if t.get("status") == s) for s in ("pending", "in_progress", "done", "blocked")}
    print(f"Repo:   {config.REPO_ROOT}")
    print(f"Git:    {_git_branch()} @ {_git_head()} ({len(changed)} modified/untracked)")
    print(
        f"Queue:  pending={counts['pending']} in_progress={counts['in_progress']} "
        f"done={counts['done']} blocked={counts['blocked']}"
    )
    if nxt:
        print(f"Next:   [{nxt['priority']}] {nxt['id']} - {nxt['title']}")

    latest_json = config.ARTIFACT_DIR / "latest.json"
    if latest_json.is_file():
        rep = json.loads(latest_json.read_text(encoding="utf-8"))
        print(
            f"Check:  {'PASS' if rep.get('ok') else 'FAIL'} ({rep.get('mode')}) "
            f"@ {rep.get('timestamp')} ({rep.get('duration_s')}s)"
        )
    else:
        print("Check:  none recorded yet")

    latest_qa = config.ARTIFACT_DIR / "latest-qa.json"
    if latest_qa.is_file():
        qa = json.loads(latest_qa.read_text(encoding="utf-8"))
        print(
            f"QA:     {'PASS' if qa.get('ok') else 'FAIL'} ({qa.get('suite')}) "
            f"@ {qa.get('timestamp')} ({qa.get('duration_s')}s)"
        )
    else:
        print("QA:     none recorded yet")

    try:
        with StudioMcpClient() as client:
            studio = client.find_canonical_studio()
            print(
                f"Studio: CONNECTED {studio.get('name')} | mode={studio.get('mode')} | id={studio.get('id')}"
            )
    except Exception as exc:
        print(f"Studio: UNAVAILABLE ({exc})")
    return 0


def cmd_check(args: argparse.Namespace) -> int:
    mode = "full" if args.full else "fast"
    ok, _ = run_check_gate(
        mode=mode,
        fix=args.fix,
        no_build=args.no_build,
        jobs=args.jobs,
        suites_override=args.suite,
        ensure_wally=args.ensure_wally,
    )
    return 0 if ok else 1


def cmd_studio_status(_args: argparse.Namespace) -> int:
    with StudioMcpClient() as client:
        studio = client.find_canonical_studio()
        studio_id = studio["id"]
        print(f"Studio: {studio.get('name')} (id={studio_id}, mode={studio.get('mode')})")
        print(studio.get("state", ""))
        if studio.get("mode") == "Edit":
            sync_info = studio_sync.check_or_sync(client, studio_id, apply=False)
            print(
                f"Sync check: {sync_info['in_sync_count']}/{sync_info['total_checked']} in sync, "
                f"{len(sync_info['drifted'])} drifted, {len(sync_info['missing_in_studio'])} missing"
            )
            for item in sync_info["drifted"]:
                print(f"  DRIFT: {item['file']} ({item['studio_len']} -> {item['disk_len']} bytes)")
        else:
            print("Sync check skipped while Studio is in Play mode (run studio-sync --dry-run --stop-play).")
    return 0


def cmd_studio_sync(args: argparse.Namespace) -> int:
    with StudioMcpClient() as client:
        studio = client.find_canonical_studio()
        info = studio_sync.check_or_sync(
            client,
            studio["id"],
            files=args.files or None,
            apply=not args.dry_run,
            stop_play=args.stop_play,
        )
    print(json.dumps(info, indent=2, ensure_ascii=False))
    if info["errors"]:
        return 1
    if args.dry_run and info["drifted"]:
        return 1
    return 0


def cmd_studio_lease(args: argparse.Namespace) -> int:
    if args.action == "take":
        try:
            lease = config.take_studio_lease(args.holder, args.minutes, args.note)
        except RuntimeError as exc:
            print(f"[BLOCKED] {exc}")
            return 1
        until = datetime.fromtimestamp(lease["until"]).strftime("%H:%M")
        print(f"[OK] Studio leased to {lease['holder']} until {until}")
        return 0
    if args.action == "release":
        released = config.release_studio_lease(args.holder)
        print("[OK] lease released" if released else f"[SKIP] {args.holder} holds no lease")
        return 0
    lease = config.read_studio_lease()
    if not lease:
        print("Studio is free (no active lease)")
    else:
        until = datetime.fromtimestamp(lease["until"]).strftime("%H:%M")
        print(f"Studio leased by {lease.get('holder')} until {until}: {lease.get('note') or 'no note'}")
    return 0


def cmd_studio_qa(args: argparse.Namespace) -> int:
    report = studio_qa.run_studio_qa(
        suite=args.suite,
        sync=args.sync,
        capture_screenshots=not args.no_screenshots,
    )
    print(
        f"[{'PASS' if report['ok'] else 'FAIL'}] studio-qa ({report['suite']}) "
        f"in {report['duration_s']}s | console_errors={(report.get('console') or {}).get('error_count', '?')}"
    )
    if report.get("screenshots"):
        for shot in report["screenshots"]:
            print(f"  screenshot {shot['id']}: {shot.get('path')} ({shot.get('bytes', 0)} bytes)")
    if report.get("error"):
        print(f"  error: {report['error']}")
    return 0 if report["ok"] else 1


def cmd_verify(args: argparse.Namespace) -> int:
    mode = "full" if args.full else "fast"
    ok, _ = run_check_gate(
        mode=mode,
        fix=args.fix,
        no_build=args.no_build,
        jobs=args.jobs,
    )
    if not ok:
        return 1
    if args.qa != "none":
        qa_rep = studio_qa.run_studio_qa(suite=args.qa, sync=args.sync, capture_screenshots=True)
        print(
            f"[{'PASS' if qa_rep['ok'] else 'FAIL'}] studio-qa ({qa_rep['suite']}) "
            f"in {qa_rep['duration_s']}s | console_errors={(qa_rep.get('console') or {}).get('error_count', '?')}"
        )
        if qa_rep.get("error"):
            print(f"  error: {qa_rep['error']}")
        return 0 if qa_rep["ok"] else 1
    return 0


def cmd_preflight(args: argparse.Namespace) -> int:
    step = checks.run_preflight()
    print(step.stdout)
    if args.strict and not step.ok:
        return 1
    return 0


def cmd_queue(args: argparse.Namespace) -> int:
    action = args.queue_action
    if action == "list":
        tasks = queue.list_tasks(status=args.status)
        for t in tasks:
            owner_tag = " [OWNER]" if t.get("owner_only") else ""
            print(f"[{t['priority']}] {t['id']:<14} {t['status']:<11} {t['title']}{owner_tag}")
        return 0
    if action == "next":
        nxt = queue.next_task(include_owner_only=args.include_owner)
        if not nxt:
            print("No eligible pending tasks.")
            return 1
        print(json.dumps(nxt, indent=2, ensure_ascii=False))
        return 0
    if action == "add":
        task = queue.add_task(
            task_id=args.id,
            title=args.title,
            priority=args.priority,
            files=args.files or [],
            qa_suite=args.qa,
            acceptance=args.acceptance or "",
            owner_only=args.owner_only,
        )
        print(json.dumps(task, indent=2, ensure_ascii=False))
        return 0
    if action in {"start", "done", "block"}:
        status_map = {"start": "in_progress", "done": "done", "block": "blocked"}
        task = queue.set_status(args.id, status_map[action], notes=args.notes, commit=args.commit)
        print(json.dumps(task, indent=2, ensure_ascii=False))
        return 0
    return 1


def cmd_serve(_args: argparse.Namespace) -> int:
    print("Starting rojo serve on 127.0.0.1:34873 (Ctrl+C to stop)...")
    proc = subprocess.run(
        ["rojo", "serve", "default.project.json", "--address", "127.0.0.1"],
        cwd=str(config.REPO_ROOT),
        env=config.rokit_env(),
    )
    return proc.returncode


def _snapshot_luau_mtimes() -> dict[Path, float]:
    mtimes: dict[Path, float] = {}
    for folder in (config.REPO_ROOT / "src", config.REPO_ROOT / "tests"):
        if not folder.is_dir():
            continue
        for p in folder.rglob("*.luau"):
            mtimes[p] = p.stat().st_mtime
    return mtimes


def cmd_watch(args: argparse.Namespace) -> int:
    print(f"Watching src/ and tests/ every {args.interval}s (sync={args.sync}). Ctrl+C to stop.")
    prev = _snapshot_luau_mtimes()
    try:
        while True:
            time.sleep(args.interval)
            curr = _snapshot_luau_mtimes()
            changed = [
                config.normalize_rel_path(str(p))
                for p, mtime in curr.items()
                if p not in prev or prev[p] != mtime
            ]
            prev = curr
            if not changed:
                continue
            print(f"\n[{datetime.now().strftime('%H:%M:%S')}] Changed: {', '.join(changed[:5])}")
            ok, _ = run_check_gate(mode="fast", no_build=True)
            if ok and args.sync:
                try:
                    with StudioMcpClient() as client:
                        studio = client.find_canonical_studio()
                        if studio.get("mode") == "Edit":
                            src_only = [f for f in changed if f.startswith("src/")]
                            if src_only:
                                info = studio_sync.check_or_sync(client, studio["id"], files=src_only, apply=True)
                                print(f"Synced to Studio: {len(info['patched'])} script(s)")
                        else:
                            print("Studio is in Play mode; skipped auto-sync.")
                except Exception as exc:
                    print(f"Studio sync skipped: {exc}")
    except KeyboardInterrupt:
        print("\nWatcher stopped.")
        return 0


def _build_autopilot_prompt(
    task: dict[str, Any],
    iteration: int,
    max_iters: int,
    last_failure: str,
) -> Path:
    config.ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    prompt_path = config.ARTIFACT_DIR / "current-prompt.md"
    files_list = "\n".join(f"- `{f}`" for f in (task.get("files") or [])) or "- (check `docs/` for target files)"
    lines = [
        f"# Autonomous Task Iteration {iteration}/{max_iters}",
        "",
        f"## Task: `{task['id']}` — {task['title']}",
        f"- **Priority:** `{task['priority']}`",
        f"- **Required QA Suite:** `{task.get('qa_suite', 'smoke')}`",
        f"- **Acceptance Criteria:** {task.get('acceptance') or 'See task title & referenced docs.'}",
        "",
        "## Target Files",
        files_list,
        "",
        "## Mandatory Rules",
        "- Read `AGENTS.md` first. Every `.luau` file under `src/` must start with `--!strict`.",
        "- NEVER touch `C:\\Users\\poyob\\AppData\\Roaming\\Claude\\scratch-workspaces\\`.",
        "- NEVER call `save_place`, create passes/products, or publish.",
        "- Run `.\\scripts\\loop.ps1 check --fast` while iterating.",
    ]
    if last_failure:
        lines.extend(["", "## Previous Iteration Failure (Fix This)", "```text", last_failure[:4000], "```"])

    prompt_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return prompt_path


def cmd_autopilot(args: argparse.Namespace) -> int:
    task = queue.get_task(args.task) if args.task else queue.next_task()
    if not task:
        print("No eligible pending task found in board/queue.json.")
        return 1
    if task.get("owner_only"):
        print(f"Task {task['id']} is marked owner_only; refusing autonomous execution.")
        return 1

    if args.dry_run:
        prompt_path = _build_autopilot_prompt(task, 1, args.max_iters, "")
        print(f"[DRY RUN] Task: {task['id']} - {task['title']}")
        print(f"[DRY RUN] Prompt written to: {prompt_path}")
        print(f"[DRY RUN] Agent cmd: {args.agent_cmd}")
        print(f"[DRY RUN] QA suite: {args.qa or task.get('qa_suite', 'smoke')} | max_iters={args.max_iters}")
        return 0

    queue.set_status(task["id"], "in_progress", notes="Started via autopilot")
    qa_suite = args.qa or task.get("qa_suite", "smoke")
    history: list[dict[str, Any]] = []
    last_failure = ""

    for iteration in range(1, args.max_iters + 1):
        prompt_path = _build_autopilot_prompt(task, iteration, args.max_iters, last_failure)
        cmd_str = args.agent_cmd.replace("{prompt_file}", str(prompt_path))
        print(f"\n=== Autopilot Iteration {iteration}/{args.max_iters}: {task['id']} ===")
        proc = subprocess.run(
            cmd_str,
            cwd=str(config.REPO_ROOT),
            env=config.rokit_env(),
            shell=True,
            input=None if "{prompt_file}" in args.agent_cmd else prompt_path.read_text(encoding="utf-8"),
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if proc.returncode != 0:
            last_failure = f"Agent command exited with code {proc.returncode}"
            history.append({"iteration": iteration, "ok": False, "stage": "agent_cmd", "error": last_failure})
            continue

        fast_ok, fast_rep = run_check_gate(mode="fast")
        if not fast_ok:
            last_failure = (config.ARTIFACT_DIR / "latest.md").read_text(encoding="utf-8")
            history.append({"iteration": iteration, "ok": False, "stage": "check_fast", "report": fast_rep})
            continue

        full_ok, full_rep = run_check_gate(mode="full")
        if not full_ok:
            last_failure = (config.ARTIFACT_DIR / "latest.md").read_text(encoding="utf-8")
            history.append({"iteration": iteration, "ok": False, "stage": "check_full", "report": full_rep})
            continue

        if qa_suite != "none":
            qa_rep = studio_qa.run_studio_qa(suite=qa_suite, sync=True, capture_screenshots=True)
            if not qa_rep.get("ok"):
                last_failure = (config.ARTIFACT_DIR / "latest-qa.md").read_text(encoding="utf-8")
                history.append({"iteration": iteration, "ok": False, "stage": f"studio_qa:{qa_suite}", "qa": qa_rep})
                continue

        commit_hash = ""
        if args.auto_commit:
            subprocess.run(["git", "add", "-A"], cwd=str(config.REPO_ROOT), check=False)
            commit_msg = f"{task['id']}: {task['title']}"
            cproc = subprocess.run(["git", "commit", "-m", commit_msg], cwd=str(config.REPO_ROOT), check=False)
            if cproc.returncode == 0:
                commit_hash = _git_head()

        queue.set_status(
            task["id"],
            "done",
            notes=f"Completed in {iteration} autopilot iteration(s)",
            commit=commit_hash,
        )
        history.append({"iteration": iteration, "ok": True, "commit": commit_hash})
        (config.ARTIFACT_DIR / "autopilot-log.json").write_text(
            json.dumps(history, indent=2, ensure_ascii=False), encoding="utf-8"
        )
        print(f"\nAutopilot COMPLETED {task['id']} on iteration {iteration}.")
        return 0

    (config.ARTIFACT_DIR / "autopilot-log.json").write_text(
        json.dumps(history, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    queue.set_status(task["id"], "blocked", notes=f"Exhausted {args.max_iters} autopilot iterations")
    print(f"\nAutopilot STOPPED after {args.max_iters} iterations without passing. See build/agent-loop/latest*.md")
    return 1


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="loop", description="North Pole Express closed-loop agent harness")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("status", help="Show repo, queue, verification, and Studio status")

    p_check = sub.add_parser("check", help="Run static checks, Rojo build, and Lune suites")
    p_check.add_argument("--fast", action="store_true", help="Run guardrails + format + lint + affected suites (default)")
    p_check.add_argument("--full", action="store_true", help="Run full gate including luau-lsp and all 85 Lune suites")
    p_check.add_argument("--fix", action="store_true", help="Auto-format with stylua instead of --check")
    p_check.add_argument("--no-build", action="store_true", help="Skip rojo build")
    p_check.add_argument("--ensure-wally", action="store_true", help="Run wally install and wally-package-types")
    p_check.add_argument("--jobs", type=int, default=1, help="Parallel Lune suite workers (default 1)")
    p_check.add_argument("--suite", nargs="*", help="Explicit Lune suite path(s) to run")

    sub.add_parser("studio-status", help="Inspect connected Roblox Studio and script sync state")

    p_sync = sub.add_parser("studio-sync", help="Check or live-sync scripts into Studio Edit DataModel")
    p_sync.add_argument("--dry-run", action="store_true", help="Report drifted scripts without writing")
    p_sync.add_argument("--stop-play", action="store_true", help="Stop Play mode if needed before syncing")
    p_sync.add_argument("files", nargs="*", help="Optional subset of repo-relative files to sync")

    p_lease = sub.add_parser(
        "studio-lease", help="Show, take or release the shared Studio lease (studio-qa/sync skip while it is held)"
    )
    p_lease.add_argument("action", choices=("show", "take", "release"))
    p_lease.add_argument("--holder", default=os.environ.get("AGENT_NAME", "agent"), help="Who holds the lease")
    p_lease.add_argument("--minutes", type=float, default=120, help="Lease length (max 240)")
    p_lease.add_argument("--note", default="", help="What the holder is doing in Studio")

    p_qa = sub.add_parser("studio-qa", help="Run live Roblox Studio Play Solo QA suite")
    p_qa.add_argument("--suite", choices=("smoke", "depot", "full", "mobile"), default="smoke")
    p_qa.add_argument("--sync", action="store_true", help="Sync drifted scripts into Studio before Play Solo")
    p_qa.add_argument("--no-screenshots", action="store_true", help="Skip screen_capture calls")

    p_verify = sub.add_parser("verify", help="Run check gate + optional live Studio sync & QA")
    p_verify.add_argument("--fast", action="store_true")
    p_verify.add_argument("--full", action="store_true")
    p_verify.add_argument("--qa", choices=("smoke", "depot", "full", "mobile", "none"), default="smoke")
    p_verify.add_argument("--sync", action="store_true", help="Sync scripts before Studio QA")
    p_verify.add_argument("--fix", action="store_true")
    p_verify.add_argument("--no-build", action="store_true")
    p_verify.add_argument("--jobs", type=int, default=1)

    p_pre = sub.add_parser("preflight", help="Run scripts/launch-preflight")
    p_pre.add_argument("--strict", action="store_true", help="Exit 1 if any [FIX] items remain")

    p_q = sub.add_parser("queue", help="Manage board/queue.json")
    q_sub = p_q.add_subparsers(dest="queue_action", required=True)
    p_ql = q_sub.add_parser("list")
    p_ql.add_argument("--status", choices=("pending", "in_progress", "done", "blocked"))
    p_qn = q_sub.add_parser("next")
    p_qn.add_argument("--include-owner", action="store_true")
    p_qa_add = q_sub.add_parser("add")
    p_qa_add.add_argument("--id", required=True)
    p_qa_add.add_argument("--title", required=True)
    p_qa_add.add_argument("--priority", default="P1", choices=("P0", "P1", "P2", "P3"))
    p_qa_add.add_argument("--qa", default="smoke")
    p_qa_add.add_argument("--acceptance", default="")
    p_qa_add.add_argument("--owner-only", action="store_true")
    p_qa_add.add_argument("--files", nargs="*")
    for act in ("start", "done", "block"):
        p_act = q_sub.add_parser(act)
        p_act.add_argument("id")
        p_act.add_argument("--notes")
        p_act.add_argument("--commit")

    sub.add_parser("serve", help="Run rojo serve on 127.0.0.1:34873")

    p_watch = sub.add_parser("watch", help="Watch src/ and tests/ and run fast checks (+ optional sync)")
    p_watch.add_argument("--sync", action="store_true", help="Auto-sync changed src/ files to Studio Edit mode")
    p_watch.add_argument("--interval", type=float, default=1.5)

    p_auto = sub.add_parser("autopilot", help="Run bounded autonomous agent loop against board/queue.json")
    p_auto.add_argument("--agent-cmd", required=True, help="CLI command to execute each iteration ({prompt_file} supported)")
    p_auto.add_argument("--task", help="Specific task ID (defaults to next eligible task)")
    p_auto.add_argument("--max-iters", type=int, default=5)
    p_auto.add_argument("--qa", choices=("smoke", "depot", "full", "mobile", "none"))
    p_auto.add_argument("--auto-commit", action="store_true", help="Commit passing work to main automatically")
    p_auto.add_argument("--dry-run", action="store_true", help="Generate prompt and print plan without running agent")

    return parser


def main(argv: list[str] | None = None) -> int:
    _configure_stdio()
    parser = build_parser()
    args = parser.parse_args(argv)
    handlers = {
        "status": cmd_status,
        "check": cmd_check,
        "studio-status": cmd_studio_status,
        "studio-sync": cmd_studio_sync,
        "studio-qa": cmd_studio_qa,
        "verify": cmd_verify,
        "preflight": cmd_preflight,
        "queue": cmd_queue,
        "serve": cmd_serve,
        "watch": cmd_watch,
        "autopilot": cmd_autopilot,
        "studio-lease": cmd_studio_lease,
    }
    return handlers[args.command](args)


if __name__ == "__main__":
    raise SystemExit(main())
