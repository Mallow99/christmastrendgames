"""Stdio JSON-RPC 2.0 client for Roblox Studio's built-in MCP proxy (mcp.bat)."""

from __future__ import annotations

import base64
from collections import deque
import json
import subprocess
import threading
import time
from pathlib import Path
from typing import Any

from . import config


class _MessageBox:
    """Thread-safe FIFO queue without importing stdlib `queue` (avoids package shadowing)."""

    def __init__(self) -> None:
        self._items: deque[dict[str, Any] | None] = deque()
        self._cond = threading.Condition()

    def put(self, item: dict[str, Any] | None) -> None:
        with self._cond:
            self._items.append(item)
            self._cond.notify()

    def get(self, timeout: float) -> dict[str, Any] | None:
        deadline = time.monotonic() + timeout
        with self._cond:
            while not self._items:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    raise TimeoutError("Timed out waiting for message")
                self._cond.wait(timeout=remaining)
            return self._items.popleft()


class StudioMcpError(RuntimeError):
    """Raised when Studio MCP returns an error or cannot reach the target Studio."""


class StudioMcpClient:
    """Context-managed client for %LOCALAPPDATA%\\Roblox\\mcp.bat.

    Intentionally does NOT implement or expose `save_place` to enforce the repo
    guardrail against overwriting Rojo-built .rbxl files from Studio.
    """

    def __init__(self, launcher: Path = config.STUDIO_MCP_BAT, default_timeout: float = 30.0) -> None:
        self.launcher = launcher
        self.default_timeout = default_timeout
        self._proc: subprocess.Popen[str] | None = None
        self._messages = _MessageBox()
        self._reader_thread: threading.Thread | None = None
        self._next_id = 1

    def __enter__(self) -> StudioMcpClient:
        self.connect()
        return self

    def __exit__(self, _exc_type: Any, _exc: Any, _tb: Any) -> None:
        self.close()

    def connect(self) -> None:
        if self._proc is not None:
            return
        if not self.launcher.is_file():
            raise StudioMcpError(f"Roblox Studio MCP launcher not found at {self.launcher}")

        creationflags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
        self._proc = subprocess.Popen(
            ["cmd.exe", "/d", "/c", f".\\{self.launcher.name}"],
            cwd=str(self.launcher.parent),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
            creationflags=creationflags,
        )
        self._reader_thread = threading.Thread(target=self._read_stdout, daemon=True)
        self._reader_thread.start()
        self._send(
            "initialize",
            {
                "protocolVersion": "2025-03-26",
                "capabilities": {},
                "clientInfo": {"name": "North Pole Express Agent Loop", "version": "1.0"},
            },
            expect_reply=True,
            timeout=20.0,
        )
        self._send("notifications/initialized", expect_reply=False)

    def close(self) -> None:
        proc = self._proc
        self._proc = None
        if proc is None:
            return
        try:
            if proc.stdin and not proc.stdin.closed:
                proc.stdin.close()
        except OSError:
            pass
        try:
            proc.wait(timeout=2.0)
        except subprocess.TimeoutExpired:
            proc.terminate()

    def _read_stdout(self) -> None:
        assert self._proc is not None and self._proc.stdout is not None
        for line in self._proc.stdout:
            line = line.strip()
            if not line:
                continue
            try:
                self._messages.put(json.loads(line))
            except json.JSONDecodeError:
                continue
        self._messages.put(None)

    def _send(
        self,
        method: str,
        params: dict[str, Any] | None = None,
        expect_reply: bool = True,
        timeout: float | None = None,
    ) -> Any:
        if self._proc is None or self._proc.stdin is None:
            raise StudioMcpError("Studio MCP client is not connected")
        req_id: int | None = None
        payload: dict[str, Any] = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            payload["params"] = params
        if expect_reply:
            req_id = self._next_id
            self._next_id += 1
            payload["id"] = req_id

        self._proc.stdin.write(json.dumps(payload, ensure_ascii=False) + "\n")
        self._proc.stdin.flush()
        if req_id is None:
            return None

        deadline = time.monotonic() + (timeout if timeout is not None else self.default_timeout)
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise StudioMcpError(f"Timed out waiting for Studio MCP response to {method}")
            try:
                msg = self._messages.get(timeout=remaining)
            except TimeoutError as exc:
                raise StudioMcpError(f"Timed out waiting for Studio MCP response to {method}") from exc
            if msg is None:
                raise StudioMcpError("Studio MCP proxy closed stdout unexpectedly")
            if msg.get("id") == req_id:
                if "error" in msg:
                    raise StudioMcpError(f"MCP error on {method}: {msg['error']}")
                return msg.get("result")

    def call_tool(
        self,
        name: str,
        arguments: dict[str, Any] | None = None,
        timeout: float | None = None,
    ) -> dict[str, Any]:
        if name == "save_place":
            raise StudioMcpError("Guardrail blocked save_place over Rojo-built place")
        return self._send(
            "tools/call",
            {"name": name, "arguments": arguments or {}},
            expect_reply=True,
            timeout=timeout,
        )

    @staticmethod
    def _text_contents(result: dict[str, Any]) -> str:
        parts = [
            item.get("text", "")
            for item in result.get("content", [])
            if item.get("type") == "text" and item.get("text")
        ]
        return "\n".join(parts)

    def list_studios(self, retries: int = 3, delay: float = 0.4) -> list[dict[str, Any]]:
        last_err: Exception | None = None
        for attempt in range(retries):
            try:
                res = self.call_tool("list_roblox_studios", {})
                text = self._text_contents(res)
                data = json.loads(text) if text else {}
                studios = data.get("studios", [])
                if studios or attempt == retries - 1:
                    return studios
            except Exception as exc:
                last_err = exc
            time.sleep(delay)
        if last_err:
            raise StudioMcpError(f"Failed to list Roblox Studios: {last_err}") from last_err
        return []

    def find_canonical_studio(self) -> dict[str, Any]:
        studios = self.list_studios()
        if not studios:
            raise StudioMcpError("No connected Roblox Studio instances found. Open NorthPoleExpress.rbxl in Studio.")

        canonical = [
            s
            for s in studios
            if s.get("file") == config.CANONICAL_PLACE.name and s.get("persistedToCloud") is False
        ]
        if len(canonical) == 1:
            return canonical[0]
        if len(canonical) > 1:
            raise StudioMcpError(
                f"Found {len(canonical)} local instances of {config.CANONICAL_PLACE.name}; close extras so only 1 is open."
            )
        names = ", ".join(f"{s.get('name')} (cloud={s.get('persistedToCloud')})" for s in studios)
        raise StudioMcpError(
            f"Local {config.CANONICAL_PLACE.name} not found among connected Studios: [{names}]"
        )

    def get_state(self, studio_id: str) -> str:
        res = self.call_tool("get_studio_state", {"studio_id": studio_id})
        return self._text_contents(res)

    def wait_for_mode(
        self,
        studio_id: str,
        target_mode: str,
        timeout: float = 25.0,
        poll_interval: float = 0.5,
    ) -> dict[str, Any]:
        """Poll until Studio reports target_mode ('Edit' or 'Play') with expected DataModels."""
        deadline = time.monotonic() + timeout
        last_studio: dict[str, Any] | None = None
        while time.monotonic() < deadline:
            for studio in self.list_studios(retries=1):
                if studio.get("id") == studio_id:
                    last_studio = studio
                    mode = studio.get("mode")
                    state = studio.get("state", "")
                    if target_mode == "Edit" and mode == "Edit" and "Edit" in state:
                        return studio
                    if target_mode == "Play" and mode == "Play" and "Client" in state and "Server" in state:
                        return studio
            time.sleep(poll_interval)
        raise StudioMcpError(
            f"Timed out waiting for Studio {studio_id} to reach {target_mode} mode; last={last_studio}"
        )

    def start_stop_play(self, studio_id: str, is_start: bool, wait: bool = True) -> dict[str, Any]:
        res = self.call_tool(
            "start_stop_play",
            {"studio_id": studio_id, "is_start": is_start},
            timeout=45.0,
        )
        if res.get("isError"):
            raise StudioMcpError(f"start_stop_play({is_start}) failed: {self._text_contents(res)}")
        if wait:
            return self.wait_for_mode(studio_id, "Play" if is_start else "Edit")
        return res

    def execute_luau(
        self,
        studio_id: str,
        datamodel_type: str,
        code: str,
        timeout: float = 35.0,
    ) -> dict[str, Any]:
        res = self.call_tool(
            "execute_luau",
            {"studio_id": studio_id, "datamodel_type": datamodel_type, "code": code},
            timeout=timeout,
        )
        raw = self._text_contents(res)
        if res.get("isError"):
            return {"ok": False, "raw": raw, "parsed": None}
        parsed: Any = None
        if raw:
            try:
                parsed = json.loads(raw)
            except json.JSONDecodeError:
                parsed = None
        return {"ok": True, "raw": raw, "parsed": parsed}

    def get_console_output(self, studio_id: str) -> str:
        res = self.call_tool("get_console_output", {"studio_id": studio_id})
        if res.get("isError"):
            raise StudioMcpError(f"get_console_output failed: {self._text_contents(res)}")
        return self._text_contents(res)

    def screen_capture(
        self,
        studio_id: str,
        capture_id: str,
        out_path: Path | None = None,
        camera_position: list[float] | None = None,
        look_at_position: list[float] | None = None,
    ) -> dict[str, Any]:
        args: dict[str, Any] = {"studio_id": studio_id, "capture_id": capture_id}
        if camera_position is not None:
            args["camera_position"] = camera_position
        if look_at_position is not None:
            args["look_at_position"] = look_at_position

        res = self.call_tool("screen_capture", args, timeout=45.0)
        text = self._text_contents(res)
        if res.get("isError"):
            return {"ok": False, "path": None, "bytes": 0, "text": text}

        saved_path: Path | None = None
        byte_count = 0
        for item in res.get("content", []):
            item_type = item.get("type")
            if item_type == "image" and item.get("data"):
                raw_bytes = base64.b64decode(item["data"])
                byte_count = len(raw_bytes)
                if out_path is not None:
                    out_path.parent.mkdir(parents=True, exist_ok=True)
                    out_path.write_bytes(raw_bytes)
                    saved_path = out_path
                break
        if saved_path is None and text and out_path is not None:
            # Handle JSON or path fallback if returned as text.
            try:
                decoded = json.loads(text)
                b64 = decoded.get("data") or decoded.get("image")
                if isinstance(b64, str):
                    raw_bytes = base64.b64decode(b64)
                    out_path.parent.mkdir(parents=True, exist_ok=True)
                    out_path.write_bytes(raw_bytes)
                    saved_path = out_path
                    byte_count = len(raw_bytes)
            except (json.JSONDecodeError, ValueError):
                pass

        return {
            "ok": True,
            "path": str(saved_path) if saved_path else None,
            "bytes": byte_count,
            "text": text,
        }
