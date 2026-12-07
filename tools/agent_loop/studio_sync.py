"""Live script drift detection and hot-sync into Roblox Studio Edit DataModel."""

from __future__ import annotations

import json
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from . import config
from .studio_mcp import StudioMcpClient, StudioMcpError

SCRIPT_CLASSES = frozenset({"Script", "LocalScript", "ModuleScript"})


@dataclass(frozen=True)
class MappedScript:
    file_path: str
    class_name: str
    dm_path: tuple[str, ...]


def normalize_newlines(text: str) -> str:
    return text.replace("\r\n", "\n").replace("\r", "\n")


def adler32_utf8(text: str) -> int:
    """Compute unsigned 32-bit Adler-32 over UTF-8 bytes (exact in both Python & Luau)."""
    s1 = 1
    s2 = 0
    for b in text.encode("utf-8"):
        s1 = (s1 + b) % 65521
        s2 = (s2 + s1) % 65521
    return s2 * 65536 + s1


def lua_long_string(text: str) -> str:
    """Wrap arbitrary text in a Luau long bracket literal guaranteed not to collide."""
    eq = 1
    while f"]{'=' * eq}]" in text or f"[{'=' * eq}[" in text:
        eq += 1
    bar = "=" * eq
    if text.startswith("\n"):
        return f"[{bar}[\n{text}]{bar}]"
    return f"[{bar}[{text}]{bar}]"


def ensure_sourcemap(sourcemap_path: Path = config.SOURCEMAP_PATH) -> dict[str, Any]:
    config.BUILD_DIR.mkdir(parents=True, exist_ok=True)
    proc = subprocess.run(
        ["rojo", "sourcemap", "default.project.json", "--output", str(sourcemap_path)],
        cwd=str(config.REPO_ROOT),
        env=config.rokit_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=60.0,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"rojo sourcemap failed: {proc.stderr or proc.stdout}")
    return json.loads(sourcemap_path.read_text(encoding="utf-8"))


def collect_mapped_scripts(sourcemap: dict[str, Any]) -> list[MappedScript]:
    """Extract all Rojo-mapped .luau/.lua script instances with their DataModel paths."""
    mapped: list[MappedScript] = []

    def walk(node: dict[str, Any], prefix: tuple[str, ...]) -> None:
        class_name = node.get("className", "")
        name = node.get("name", "")
        here = prefix if class_name == "DataModel" else (*prefix, name)
        file_paths = [
            config.normalize_rel_path(p)
            for p in (node.get("filePaths") or [])
            if p.endswith((".luau", ".lua"))
        ]
        if class_name in SCRIPT_CLASSES and len(file_paths) == 1:
            fp = file_paths[0]
            # Skip third-party Wally packages under ServerPackages/Packages.
            if fp.startswith("src/"):
                mapped.append(MappedScript(file_path=fp, class_name=class_name, dm_path=here))
        for child in node.get("children") or []:
            walk(child, here)

    walk(sourcemap, ())
    mapped.sort(key=lambda item: item.file_path)
    return mapped


def _chunked(items: list[Any], size: int) -> list[list[Any]]:
    return [items[i : i + size] for i in range(0, len(items), size)]


def _probe_batch(client: StudioMcpClient, studio_id: str, batch: list[MappedScript]) -> list[dict[str, Any]]:
    payload = [{"file": m.file_path, "path": list(m.dm_path), "className": m.class_name} for m in batch]
    encoded = lua_long_string(json.dumps(payload, ensure_ascii=False))
    code = f"""
local HttpService = game:GetService("HttpService")
local items = HttpService:JSONDecode({encoded})
local function adler32(src)
	local s1 = 1
	local s2 = 0
	for i = 1, #src do
		s1 = (s1 + string.byte(src, i)) % 65521
		s2 = (s2 + s1) % 65521
	end
	return s2 * 65536 + s1
end
local out = {{}}
for _, item in ipairs(items) do
	local cur = game
	for i, seg in ipairs(item.path) do
		if i == 1 then
			local ok, svc = pcall(function() return game:GetService(seg) end)
			cur = (ok and svc) or game:FindFirstChild(seg)
		else
			cur = cur and cur:FindFirstChild(seg)
		end
		if not cur then break end
	end
	if cur and cur:IsA("LuaSourceContainer") then
		local src = string.gsub(string.gsub(cur.Source, "\\r\\n", "\\n"), "\\r", "\\n")
		table.insert(out, {{
			file = item.file,
			found = true,
			className = cur.ClassName,
			len = #src,
			adler = adler32(src),
		}})
	else
		table.insert(out, {{ file = item.file, found = false }})
	end
end
return HttpService:JSONEncode(out)
"""
    res = client.execute_luau(studio_id, "Edit", code, timeout=45.0)
    if not res["ok"] or not isinstance(res["parsed"], list):
        raise StudioMcpError(f"Failed probing Studio scripts: {res['raw']}")
    return res["parsed"]


def _patch_batch(
    client: StudioMcpClient,
    studio_id: str,
    updates: list[tuple[MappedScript, str]],
) -> list[dict[str, Any]]:
    payload = [
        {"file": m.file_path, "path": list(m.dm_path), "source": source}
        for m, source in updates
    ]
    encoded = lua_long_string(json.dumps(payload, ensure_ascii=False))
    code = f"""
local HttpService = game:GetService("HttpService")
local items = HttpService:JSONDecode({encoded})
local out = {{}}
for _, item in ipairs(items) do
	local cur = game
	for i, seg in ipairs(item.path) do
		if i == 1 then
			local ok, svc = pcall(function() return game:GetService(seg) end)
			cur = (ok and svc) or game:FindFirstChild(seg)
		else
			cur = cur and cur:FindFirstChild(seg)
		end
		if not cur then break end
	end
	if cur and cur:IsA("LuaSourceContainer") then
		local ok, err = pcall(function()
			cur.Source = item.source
		end)
		table.insert(out, {{ file = item.file, ok = ok, error = if ok then nil else tostring(err) }})
	else
		table.insert(out, {{ file = item.file, ok = false, error = "instance missing in DataModel" }})
	end
end
return HttpService:JSONEncode(out)
"""
    res = client.execute_luau(studio_id, "Edit", code, timeout=45.0)
    if not res["ok"] or not isinstance(res["parsed"], list):
        raise StudioMcpError(f"Failed patching Studio scripts: {res['raw']}")
    return res["parsed"]


def check_or_sync(
    client: StudioMcpClient,
    studio_id: str,
    files: list[str] | None = None,
    apply: bool = False,
    stop_play: bool = False,
) -> dict[str, Any]:
    """Compare disk scripts against Studio Edit DataModel and optionally live-patch drifted ones."""
    blocked = config.studio_lease_block(config.studio_holder()) if (apply or stop_play) else None
    if blocked:
        # Patching scripts or stopping Play would break someone else's session in progress.
        raise StudioMcpError(blocked)
    studios = client.list_studios()
    current = next((s for s in studios if s.get("id") == studio_id), None)
    if not current:
        raise StudioMcpError(f"Studio {studio_id} is no longer connected")

    initial_mode = current.get("mode", "Unknown")
    if initial_mode != "Edit":
        if not stop_play:
            raise StudioMcpError(
                f"Studio is currently in {initial_mode} mode; re-run with --stop-play to transition to Edit mode before syncing."
            )
        client.start_stop_play(studio_id, is_start=False, wait=True)

    sourcemap = ensure_sourcemap()
    mapped = collect_mapped_scripts(sourcemap)
    if files:
        wanted = {config.normalize_rel_path(f) for f in files}
        mapped = [m for m in mapped if m.file_path in wanted]

    in_sync: list[str] = []
    drifted: list[dict[str, Any]] = []
    missing_in_studio: list[str] = []
    disk_sources: dict[str, str] = {}

    for batch in _chunked(mapped, 40):
        probe_results = _probe_batch(client, studio_id, batch)
        by_file = {r["file"]: r for r in probe_results}
        for item in batch:
            disk_path = config.REPO_ROOT / item.file_path
            if not disk_path.is_file():
                continue
            disk_text = normalize_newlines(disk_path.read_text(encoding="utf-8", errors="replace"))
            disk_len = len(disk_text.encode("utf-8"))
            disk_adler = adler32_utf8(disk_text)
            disk_sources[item.file_path] = disk_text

            info = by_file.get(item.file_path)
            if not info or not info.get("found"):
                missing_in_studio.append(item.file_path)
            elif info.get("len") == disk_len and info.get("adler") == disk_adler:
                in_sync.append(item.file_path)
            else:
                drifted.append(
                    {
                        "file": item.file_path,
                        "dm_path": ".".join(item.dm_path),
                        "disk_len": disk_len,
                        "studio_len": info.get("len"),
                    }
                )

    patched: list[str] = []
    errors: list[dict[str, Any]] = []
    if apply and drifted:
        by_file_map = {m.file_path: m for m in mapped}
        updates = [(by_file_map[d["file"]], disk_sources[d["file"]]) for d in drifted]
        for batch in _chunked(updates, 8):
            patch_results = _patch_batch(client, studio_id, batch)
            for res in patch_results:
                if res.get("ok"):
                    patched.append(res["file"])
                else:
                    errors.append(res)

    return {
        "mode": "apply" if apply else "dry_run",
        "initial_studio_mode": initial_mode,
        "total_checked": len(mapped),
        "in_sync_count": len(in_sync),
        "drifted": drifted,
        "missing_in_studio": missing_in_studio,
        "patched": patched,
        "errors": errors,
    }
