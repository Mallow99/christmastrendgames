"""Deterministic local verification gates: guardrails, lint, format, typecheck, Rojo build, Lune tests."""

from __future__ import annotations

import concurrent.futures
import json
import os
import re
import subprocess
import time
import urllib.request
from dataclasses import asdict, dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Any

from . import config


@dataclass
class StepResult:
    name: str
    ok: bool
    duration_s: float
    command: str = ""
    stdout: str = ""
    stderr: str = ""
    details: dict[str, Any] = field(default_factory=dict)


def _run_cmd(
    args: list[str],
    cwd: Path = config.REPO_ROOT,
    timeout: float = 300.0,
) -> tuple[int, str, str, float]:
    t0 = time.perf_counter()
    proc = subprocess.run(
        args,
        cwd=str(cwd),
        env=config.rokit_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )
    dt = round(time.perf_counter() - t0, 3)
    return proc.returncode, proc.stdout, proc.stderr, dt


def get_changed_files(repo_root: Path = config.REPO_ROOT) -> list[str]:
    """Return repo-relative paths of modified/untracked files from git status."""
    rc, out, _, _ = _run_cmd(["git", "status", "--porcelain"], cwd=repo_root, timeout=30.0)
    if rc != 0:
        return []
    files: list[str] = []
    for line in out.splitlines():
        if len(line) < 4:
            continue
        raw = line[3:].strip()
        if " -> " in raw:
            raw = raw.split(" -> ", 1)[1].strip()
        raw = raw.strip('"')
        if raw:
            files.append(config.normalize_rel_path(raw))
    return files


def check_guardrails(repo_root: Path = config.REPO_ROOT) -> StepResult:
    """Verify --!strict on changed src/*.luau files and block forbidden paths/MCP calls."""
    t0 = time.perf_counter()
    changed = get_changed_files(repo_root)
    violations: list[str] = []

    for rel in changed:
        full = repo_root / rel
        if not full.is_file():
            continue
        if rel.startswith("src/") and rel.endswith((".luau", ".lua")):
            text = full.read_text(encoding="utf-8", errors="replace").lstrip("\ufeff")
            first_line = text.splitlines()[0].strip() if text else ""
            if first_line != "--!strict":
                violations.append(f"{rel}: missing `--!strict` on line 1 (got `{first_line}`)")
        if rel.endswith((".luau", ".lua", ".py", ".ps1", ".sh", ".json", ".md")) and not rel.startswith(
            ("tools/agent_loop/", "docs/", "board/", "AGENTS.md", "prompts/")
        ):
            text = full.read_text(encoding="utf-8", errors="replace")
            if config.FORBIDDEN_PATH_FRAGMENT in text or config.FORBIDDEN_PATH_FRAGMENT_POSIX in text:
                violations.append(f"{rel}: references forbidden scratch-workspaces path")
            if rel.startswith("src/") and "save_place" in text:
                violations.append(f"{rel}: references forbidden save_place")

    dt = round(time.perf_counter() - t0, 3)
    return StepResult(
        name="guardrails",
        ok=len(violations) == 0,
        duration_s=dt,
        command="check_guardrails",
        stdout="" if not violations else "\n".join(violations),
        details={"changed_files_checked": len(changed), "violations": violations},
    )


def run_stylua(fix: bool = False) -> StepResult:
    args = ["stylua", "src", "tests"] if fix else ["stylua", "--check", "src", "tests"]
    rc, out, err, dt = _run_cmd(args)
    return StepResult(
        name="stylua",
        ok=rc == 0,
        duration_s=dt,
        command=" ".join(args),
        stdout=out.strip(),
        stderr=err.strip(),
        details={"mode": "fix" if fix else "check"},
    )


def run_selene() -> StepResult:
    args = ["selene", "src", "tests"]
    rc, out, err, dt = _run_cmd(args)
    return StepResult(
        name="selene",
        ok=rc == 0,
        duration_s=dt,
        command=" ".join(args),
        stdout=out.strip(),
        stderr=err.strip(),
    )


def _ensure_global_types() -> None:
    config.BUILD_DIR.mkdir(parents=True, exist_ok=True)
    if config.GLOBAL_TYPES_PATH.is_file() and config.GLOBAL_TYPES_PATH.stat().st_size > 1000:
        return
    req = urllib.request.Request(config.GLOBAL_TYPES_URL, headers={"User-Agent": "north-pole-express-loop"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = resp.read()
    tmp = config.GLOBAL_TYPES_PATH.with_suffix(".tmp")
    tmp.write_bytes(data)
    os.replace(tmp, config.GLOBAL_TYPES_PATH)


def run_typecheck(ensure_wally: bool = False) -> StepResult:
    """Run rojo sourcemap, optional wally-package-types, and strict luau-lsp analyze."""
    t0 = time.perf_counter()
    config.BUILD_DIR.mkdir(parents=True, exist_ok=True)
    notes: list[str] = []

    if ensure_wally or not (config.REPO_ROOT / "ServerPackages").is_dir():
        rc, out, err, _ = _run_cmd(["wally", "install"])
        if rc != 0:
            return StepResult(
                name="luau-lsp",
                ok=False,
                duration_s=round(time.perf_counter() - t0, 3),
                command="wally install",
                stdout=out.strip(),
                stderr=err.strip(),
            )
        notes.append("wally install ok")

    rc, out, err, _ = _run_cmd(
        ["rojo", "sourcemap", "default.project.json", "--output", str(config.SOURCEMAP_PATH)]
    )
    if rc != 0:
        return StepResult(
            name="luau-lsp",
            ok=False,
            duration_s=round(time.perf_counter() - t0, 3),
            command="rojo sourcemap default.project.json --output build/sourcemap.json",
            stdout=out.strip(),
            stderr=err.strip(),
        )

    pkg_dirs = [d for d in ("ServerPackages", "Packages") if (config.REPO_ROOT / d).is_dir()]
    if ensure_wally and pkg_dirs:
        rc, out, err, _ = _run_cmd(["wally-package-types", "--sourcemap", str(config.SOURCEMAP_PATH), *pkg_dirs])
        if rc != 0:
            return StepResult(
                name="luau-lsp",
                ok=False,
                duration_s=round(time.perf_counter() - t0, 3),
                command="wally-package-types",
                stdout=out.strip(),
                stderr=err.strip(),
            )
        notes.append("wally-package-types ok")

    try:
        _ensure_global_types()
    except Exception as exc:
        return StepResult(
            name="luau-lsp",
            ok=False,
            duration_s=round(time.perf_counter() - t0, 3),
            command="download globalTypes.d.luau",
            stderr=str(exc),
        )

    rc, ignores_out, ignores_err, _ = _run_cmd(["lune", "run", "scripts/project-ignores.luau"])
    if rc != 0:
        return StepResult(
            name="luau-lsp",
            ok=False,
            duration_s=round(time.perf_counter() - t0, 3),
            command="lune run scripts/project-ignores.luau",
            stdout=ignores_out.strip(),
            stderr=ignores_err.strip(),
        )

    ignore_flags = [f"--ignore={line.strip()}" for line in ignores_out.splitlines() if line.strip()]
    args = [
        "luau-lsp",
        "analyze",
        "--platform",
        "roblox",
        f"--definitions=@roblox={config.GLOBAL_TYPES_PATH.as_posix()}",
        f"--sourcemap={config.SOURCEMAP_PATH.as_posix()}",
        *ignore_flags,
        "src",
    ]
    rc, out, err, _ = _run_cmd(args)
    dt = round(time.perf_counter() - t0, 3)
    return StepResult(
        name="luau-lsp",
        ok=rc == 0,
        duration_s=dt,
        command=" ".join(args),
        stdout=out.strip(),
        stderr=err.strip(),
        details={"ignored_count": len(ignore_flags), "notes": notes},
    )


def run_rojo_build(place_path: Path = config.CANONICAL_PLACE) -> StepResult:
    """Build place file; fall back to build/game.rbxl if canonical place is locked by Studio."""
    t0 = time.perf_counter()
    config.BUILD_DIR.mkdir(parents=True, exist_ok=True)
    args = ["rojo", "build", "-o", str(place_path)]
    rc, out, err, _ = _run_cmd(args)
    if rc == 0 and place_path.is_file():
        return StepResult(
            name="rojo-build",
            ok=True,
            duration_s=round(time.perf_counter() - t0, 3),
            command=" ".join(args),
            stdout=out.strip(),
            stderr=err.strip(),
            details={
                "place_path": str(place_path),
                "bytes": place_path.stat().st_size,
                "canonical_locked": False,
            },
        )

    combined = f"{out}\n{err}".lower()
    is_locked = place_path == config.CANONICAL_PLACE and (
        "used by another process" in combined
        or "access is denied" in combined
        or "sharing violation" in combined
        or "os error 32" in combined
        or "os error 5" in combined
    )
    if is_locked:
        fb_args = ["rojo", "build", "-o", str(config.FALLBACK_PLACE)]
        fb_rc, fb_out, fb_err, _ = _run_cmd(fb_args)
        return StepResult(
            name="rojo-build",
            ok=fb_rc == 0,
            duration_s=round(time.perf_counter() - t0, 3),
            command=" ".join(fb_args),
            stdout=fb_out.strip(),
            stderr=fb_err.strip() if fb_rc != 0 else f"Canonical place locked; built fallback: {err.strip()}",
            details={
                "place_path": str(config.FALLBACK_PLACE),
                "bytes": config.FALLBACK_PLACE.stat().st_size if config.FALLBACK_PLACE.is_file() else 0,
                "canonical_locked": True,
                "canonical_error": err.strip(),
            },
        )

    return StepResult(
        name="rojo-build",
        ok=False,
        duration_s=round(time.perf_counter() - t0, 3),
        command=" ".join(args),
        stdout=out.strip(),
        stderr=err.strip(),
        details={"place_path": str(place_path), "canonical_locked": False},
    )


def discover_lune_suites(repo_root: Path = config.REPO_ROOT) -> list[str]:
    """Return sorted repo-relative paths for all top-level and Core Lune test suites."""
    suites: list[str] = []
    for folder in (repo_root / "tests", repo_root / "src" / "server" / "Core" / "tests"):
        if not folder.is_dir():
            continue
        for entry in sorted(folder.glob("*.luau")):
            suites.append(entry.relative_to(repo_root).as_posix())
    return sorted(suites)


def _run_one_lune_suite(suite: str, place_path: Path) -> dict[str, Any]:
    args = ["lune", "run", suite]
    if suite in config.PLACE_BASED_TESTS:
        args.append(str(place_path))

    rc, out, err, dt = _run_cmd(args, timeout=180.0)
    retried = False
    if rc != 0 and suite in config.TIMING_SENSITIVE_TESTS:
        retried = True
        rc, out, err, dt2 = _run_cmd(args, timeout=180.0)
        dt = round(dt + dt2, 3)

    return {
        "suite": suite,
        "ok": rc == 0,
        "duration_s": dt,
        "retried": retried,
        "stdout": out.strip(),
        "stderr": err.strip(),
    }


def run_lune_suites(
    suites: list[str],
    place_path: Path = config.CANONICAL_PLACE,
    jobs: int = 1,
) -> StepResult:
    """Run selected Lune test suites (with single retry for known timing-sensitive suites)."""
    t0 = time.perf_counter()
    results: list[dict[str, Any]] = []
    if jobs <= 1 or len(suites) <= 1:
        for suite in suites:
            results.append(_run_one_lune_suite(suite, place_path))
    else:
        with concurrent.futures.ThreadPoolExecutor(max_workers=min(jobs, len(suites))) as pool:
            future_map = {pool.submit(_run_one_lune_suite, s, place_path): s for s in suites}
            for fut in concurrent.futures.as_completed(future_map):
                results.append(fut.result())
        results.sort(key=lambda r: r["suite"])

    passed = [r for r in results if r["ok"]]
    failed = [r for r in results if not r["ok"]]
    retried = [r["suite"] for r in results if r["retried"]]
    dt = round(time.perf_counter() - t0, 3)
    fail_text = "\n\n".join(
        f"--- FAIL: {r['suite']} ---\n{r['stdout']}\n{r['stderr']}".strip() for r in failed
    )
    return StepResult(
        name="lune-tests",
        ok=len(failed) == 0,
        duration_s=dt,
        command=f"lune run ({len(suites)} suites, jobs={jobs})",
        stdout=f"{len(passed)}/{len(results)} suites passed",
        stderr=fail_text,
        details={
            "total": len(results),
            "passed": len(passed),
            "failed": [r["suite"] for r in failed],
            "retried": retried,
            "suites": results,
        },
    )


def run_preflight() -> StepResult:
    """Run scripts/launch-preflight via Lune and parse [PASS]/[FIX]/[INFO] lines."""
    rc, out, err, dt = _run_cmd(["lune", "run", "scripts/launch-preflight"])
    passes: list[str] = []
    fixes: list[str] = []
    infos: list[str] = []
    for line in out.splitlines():
        s = line.strip()
        if s.startswith("[PASS]"):
            passes.append(s[6:].strip())
        elif s.startswith("[FIX]"):
            fixes.append(s[5:].strip())
        elif s.startswith("[INFO]"):
            infos.append(s[6:].strip())
    return StepResult(
        name="launch-preflight",
        ok=rc == 0 and len(fixes) == 0,
        duration_s=dt,
        command="lune run scripts/launch-preflight",
        stdout=out.strip(),
        stderr=err.strip(),
        details={"passes": passes, "fixes": fixes, "infos": infos, "exit_code": rc},
    )


def render_markdown_report(report: dict[str, Any]) -> str:
    lines = [
        f"# Agent Loop Verification Report ({report.get('mode', 'check')})",
        "",
        f"- **Timestamp:** `{report.get('timestamp', '')}`",
        f"- **Overall:** `{'PASS' if report.get('ok') else 'FAIL'}`",
        f"- **Duration:** `{report.get('duration_s', 0)}s`",
        f"- **Git HEAD:** `{report.get('git_head', 'unknown')}`",
        "",
        "| Step | Status | Duration | Summary |",
        "| --- | --- | ---: | --- |",
    ]
    for step in report.get("steps", []):
        status = "PASS" if step["ok"] else "FAIL"
        summary = step.get("stdout") or step.get("stderr") or ""
        summary = re.sub(r"\s+", " ", summary).strip()[:120]
        lines.append(f"| `{step['name']}` | **{status}** | {step['duration_s']}s | {summary} |")

    for step in report.get("steps", []):
        if not step["ok"] and (step.get("stderr") or step.get("stdout")):
            lines.extend(
                [
                    "",
                    f"## Failure: `{step['name']}`",
                    "```text",
                    (step.get("stderr") or step.get("stdout"))[:6000],
                    "```",
                ]
            )
    return "\n".join(lines) + "\n"


def write_report(report: dict[str, Any], prefix: str = "latest") -> tuple[Path, Path]:
    """Write JSON + Markdown verification report to build/agent-loop and timestamped run archive."""
    config.ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    config.RUNS_DIR.mkdir(parents=True, exist_ok=True)

    json_text = json.dumps(report, indent=2, ensure_ascii=False)
    md_text = render_markdown_report(report)

    latest_json = config.ARTIFACT_DIR / f"{prefix}.json"
    latest_md = config.ARTIFACT_DIR / f"{prefix}.md"
    latest_json.write_text(json_text, encoding="utf-8")
    latest_md.write_text(md_text, encoding="utf-8")

    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = config.RUNS_DIR / stamp
    run_dir.mkdir(parents=True, exist_ok=True)
    (run_dir / f"{prefix}.json").write_text(json_text, encoding="utf-8")
    (run_dir / f"{prefix}.md").write_text(md_text, encoding="utf-8")
    return latest_json, latest_md


def step_dicts(steps: list[StepResult]) -> list[dict[str, Any]]:
    return [asdict(s) for s in steps]
