"""Task queue management backed by board/queue.json."""

from __future__ import annotations

import json
import os
from datetime import datetime
from pathlib import Path
from typing import Any

from . import config

PRIORITY_RANK = {"P0": 0, "P1": 1, "P2": 2, "P3": 3}
VALID_STATUSES = {"pending", "in_progress", "done", "blocked"}


def _now_iso() -> str:
    return datetime.now().astimezone().isoformat(timespec="seconds")


def load_queue(path: Path = config.QUEUE_PATH) -> dict[str, Any]:
    if not path.is_file():
        return {"version": 1, "updated": _now_iso(), "tasks": []}
    return json.loads(path.read_text(encoding="utf-8"))


def save_queue(data: dict[str, Any], path: Path = config.QUEUE_PATH) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    data["updated"] = _now_iso()
    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def list_tasks(path: Path = config.QUEUE_PATH, status: str | None = None) -> list[dict[str, Any]]:
    tasks = list(load_queue(path).get("tasks", []))
    if status:
        tasks = [t for t in tasks if t.get("status") == status]
    tasks.sort(key=lambda t: (PRIORITY_RANK.get(t.get("priority", "P2"), 9), t.get("id", "")))
    return tasks


def next_task(path: Path = config.QUEUE_PATH, include_owner_only: bool = False) -> dict[str, Any] | None:
    tasks = list_tasks(path)
    done_ids = {t["id"] for t in tasks if t.get("status") == "done"}
    for task in tasks:
        if task.get("status") != "pending":
            continue
        if not include_owner_only and task.get("owner_only", False):
            continue
        deps = task.get("depends_on") or []
        if all(dep in done_ids for dep in deps):
            return task
    return None


def get_task(task_id: str, path: Path = config.QUEUE_PATH) -> dict[str, Any] | None:
    for task in load_queue(path).get("tasks", []):
        if task.get("id") == task_id:
            return task
    return None


def add_task(
    task_id: str,
    title: str,
    priority: str = "P1",
    files: list[str] | None = None,
    qa_suite: str = "smoke",
    acceptance: str = "",
    owner_only: bool = False,
    depends_on: list[str] | None = None,
    path: Path = config.QUEUE_PATH,
) -> dict[str, Any]:
    data = load_queue(path)
    tasks = data.setdefault("tasks", [])
    if any(t.get("id") == task_id for t in tasks):
        raise ValueError(f"Task '{task_id}' already exists")
    if priority not in PRIORITY_RANK:
        raise ValueError(f"Invalid priority '{priority}'; expected one of {sorted(PRIORITY_RANK)}")
    task = {
        "id": task_id,
        "title": title,
        "priority": priority,
        "status": "pending",
        "owner_only": owner_only,
        "qa_suite": qa_suite,
        "files": files or [],
        "depends_on": depends_on or [],
        "acceptance": acceptance,
        "notes": "",
        "commit": "",
        "updated": _now_iso(),
    }
    tasks.append(task)
    save_queue(data, path)
    return task


def set_status(
    task_id: str,
    status: str,
    notes: str | None = None,
    commit: str | None = None,
    path: Path = config.QUEUE_PATH,
) -> dict[str, Any]:
    if status not in VALID_STATUSES:
        raise ValueError(f"Invalid status '{status}'; expected one of {sorted(VALID_STATUSES)}")
    data = load_queue(path)
    for task in data.get("tasks", []):
        if task.get("id") == task_id:
            task["status"] = status
            task["updated"] = _now_iso()
            if notes is not None:
                task["notes"] = notes
            if commit is not None:
                task["commit"] = commit
            save_queue(data, path)
            return task
    raise KeyError(f"Task '{task_id}' not found")
