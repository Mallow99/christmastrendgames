"""Live Roblox Studio Play Solo & Mobile QA runner via Studio MCP."""

from __future__ import annotations

import json
import re
import time
from datetime import datetime
from pathlib import Path
from typing import Any

from . import config, studio_sync
from .studio_mcp import StudioMcpClient, StudioMcpError

BENIGN_CONSOLE_SUBSTRINGS = (
    "[profilestore]: roblox api services unavailable",
    "studio test purchase granted",
)

ERROR_PATTERNS = (
    re.compile(r"stack begin", re.IGNORECASE),
    re.compile(r"^\s*script '[^']+',\s*line\s+\d+", re.IGNORECASE),
    re.compile(r"attempt to ", re.IGNORECASE),
    re.compile(r"is not a valid member of", re.IGNORECASE),
    re.compile(r"infinite yield possible", re.IGNORECASE),
    re.compile(r"requested module experienced an error", re.IGNORECASE),
    re.compile(r"syntax error", re.IGNORECASE),
    re.compile(r"\berror:\s", re.IGNORECASE),
)

WARNING_PATTERNS = (
    re.compile(r"\[north pole express\].*warn", re.IGNORECASE),
    re.compile(r"^\s*warning:", re.IGNORECASE),
)


def classify_console_output(raw: str, baseline_lines: list[str] | None = None) -> dict[str, Any]:
    """Classify Roblox Studio console output, optionally ignoring pre-existing baseline prefix."""
    lines = [line.rstrip() for line in raw.splitlines()]
    if baseline_lines:
        prefix = 0
        limit = min(len(lines), len(baseline_lines))
        while prefix < limit and lines[prefix] == baseline_lines[prefix]:
            prefix += 1
        lines = lines[prefix:]

    errors: list[str] = []
    warnings: list[str] = []
    for line in lines:
        stripped = line.strip()
        if not stripped:
            continue
        low = stripped.lower()
        if any(benign in low for benign in BENIGN_CONSOLE_SUBSTRINGS):
            continue
        if any(pat.search(stripped) for pat in ERROR_PATTERNS):
            errors.append(stripped)
        elif any(pat.search(stripped) for pat in WARNING_PATTERNS):
            warnings.append(stripped)

    return {
        "ok": len(errors) == 0,
        "error_count": len(errors),
        "warning_count": len(warnings),
        "errors": errors,
        "warnings": warnings,
        "new_line_count": len([l for l in lines if l.strip()]),
        "raw_new": "\n".join(lines).strip(),
    }


def _luau_assert(
    client: StudioMcpClient,
    studio_id: str,
    datamodel: str,
    code: str,
    timeout: float = 35.0,
) -> dict[str, Any]:
    res = client.execute_luau(studio_id, datamodel, code, timeout=timeout)
    if not res["ok"]:
        raise StudioMcpError(f"{datamodel} Luau execution failed: {res['raw']}")
    parsed = res["parsed"]
    if not isinstance(parsed, dict):
        raise StudioMcpError(f"{datamodel} Luau returned non-JSON: {res['raw']}")
    if not parsed.get("ok"):
        raise StudioMcpError(f"{datamodel} QA check failed: {json.dumps(parsed, ensure_ascii=False)}")
    return parsed


def _run_smoke(
    client: StudioMcpClient,
    studio_id: str,
    shot_dir: Path | None,
    screenshots: list[dict[str, Any]],
    prefix: str = "01_lobby",
) -> dict[str, Any]:
    server_check = _luau_assert(
        client,
        studio_id,
        "Server",
        """
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local deadline = os.clock() + 18
local player = Players:GetPlayers()[1]
while os.clock() < deadline do
	player = Players:GetPlayers()[1]
	if workspace:GetAttribute("ExpressServerMode") ~= nil
		and player
		and player:GetAttribute("ExpressDataReady") == true
		and player.Character ~= nil
		and workspace:FindFirstChild("Midnight Dream Town") ~= nil then
		break
	end
	task.wait(0.2)
end
local mode = workspace:GetAttribute("ExpressServerMode")
local ready = player and player:GetAttribute("ExpressDataReady") == true
local hasChar = player and player.Character ~= nil
local hasLobby = workspace:FindFirstChild("Midnight Dream Town") ~= nil
local ok = (mode == "Lobby") and (player ~= nil) and ready and hasChar and hasLobby
return HttpService:JSONEncode({
	ok = ok,
	mode = mode,
	player = player and player.Name or nil,
	dataReady = ready,
	hasCharacter = hasChar,
	hasLobby = hasLobby,
})
""",
    )

    client_check = _luau_assert(
        client,
        studio_id,
        "Client",
        """
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local p = Players.LocalPlayer
local pGui = p and p:WaitForChild("PlayerGui", 10)
local pScripts = p and p:WaitForChild("PlayerScripts", 10)
local uiFolder = pScripts and pScripts:WaitForChild("UI", 10)
local gameplayFolder = pScripts and pScripts:WaitForChild("Gameplay", 10)
local bootstrap = uiFolder and uiFolder:WaitForChild("MainUiBootstrap", 10)
local expressClient = gameplayFolder and gameplayFolder:WaitForChild("ExpressClient", 10)
local deadline = os.clock() + 15
while os.clock() < deadline do
	if bootstrap
		and bootstrap:GetAttribute("Ready") == true
		and expressClient
		and expressClient:GetAttribute("Ready") == true
		and pGui
		and pGui:FindFirstChild("NorthPoleExpress") ~= nil then
		break
	end
	task.wait(0.2)
end
local ready = bootstrap and bootstrap:GetAttribute("Ready") == true
local gameplayReady = expressClient and expressClient:GetAttribute("Ready") == true
local gui = pGui and pGui:FindFirstChild("NorthPoleExpress")
local hasLobbyMenu = gui ~= nil and gui:FindFirstChild("LobbyMenu") ~= nil
local hasRunDashboard = gui ~= nil and gui:FindFirstChild("RunDashboard") ~= nil
local musicGroup = SoundService:FindFirstChild("Music")
local ok = (ready == true)
	and (gameplayReady == true)
	and (gui ~= nil)
	and hasLobbyMenu
	and hasRunDashboard
	and (musicGroup ~= nil and musicGroup:IsA("SoundGroup"))
return HttpService:JSONEncode({
	ok = ok,
	mainUiReady = ready,
	gameplayClientReady = gameplayReady,
	hasGui = gui ~= nil,
	hasLobbyMenu = hasLobbyMenu,
	hasRunDashboard = hasRunDashboard,
	hasMusicGroup = musicGroup ~= nil and musicGroup:IsA("SoundGroup"),
})
""",
    )

    if shot_dir is not None:
        cap = client.screen_capture(studio_id, prefix, shot_dir / f"{prefix}.png")
        screenshots.append({"id": prefix, **cap})

    return {"server": server_check, "client": client_check}


def _run_depot(
    client: StudioMcpClient,
    studio_id: str,
    shot_dir: Path | None,
    screenshots: list[dict[str, Any]],
) -> dict[str, Any]:
    _luau_assert(
        client,
        studio_id,
        "Client",
        """
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local partyAction = ReplicatedStorage:WaitForChild("Remotes", 10):WaitForChild("PartyAction", 10)
partyAction:FireServer({ action = "Create", size = 1, difficulty = "Normal", friendsOnly = false })
task.wait(0.4)
partyAction:FireServer({ action = "Depart" })
return HttpService:JSONEncode({ ok = true, sent = true })
""",
    )

    depot = _luau_assert(
        client,
        studio_id,
        "Server",
        """
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local player = Players:GetPlayers()[1]
if not player then
	return HttpService:JSONEncode({ ok = false, reason = "no player" })
end

local deadline = os.clock() + 30
local runId = player:GetAttribute("ExpressRunId")
local runsFolder = workspace:FindFirstChild("ExpressRuns")
local runFolder = if type(runId) == "string" and runsFolder then runsFolder:FindFirstChild(runId) else nil
while os.clock() < deadline do
	runId = player:GetAttribute("ExpressRunId")
	runsFolder = workspace:FindFirstChild("ExpressRuns")
	runFolder = if type(runId) == "string" and runsFolder then runsFolder:FindFirstChild(runId) else nil
	if runFolder and runFolder:FindFirstChild("DepotPlatform", true) and runFolder:FindFirstChild("Locomotive", true) then
		break
	end
	task.wait(0.25)
end
task.wait(0.5)

local function has(name)
	return runFolder ~= nil and runFolder:FindFirstChild(name, true) ~= nil
end

local furnaceMouth = runFolder and runFolder:FindFirstChild("FurnaceMouth", true)
local stokePrompt = furnaceMouth and furnaceMouth:FindFirstChild("StokePrompt")
local jingleBucks = runFolder and runFolder:GetAttribute("JingleBucks")
local enemiesFolder = runFolder and runFolder:FindFirstChild("Enemies")
local enemyCount = if enemiesFolder then #enemiesFolder:GetChildren() else 0

local checks = {
	hasRunFolder = runFolder ~= nil,
	hasLocomotive = has("Locomotive"),
	-- Owners of the Armored Caboose pass get a car named ArmoredCaboose instead.
	hasCaboose = has("Caboose") or has("ArmoredCaboose"),
	hasDepotPlatform = has("DepotPlatform"),
	hasPresentDock = has("PresentDock"),
	hasCoalBin = has("CoalBin"),
	hasDepotShelf = has("ShopShelf_Depot"),
	hasDepartureArch = has("DepartureArch"),
	hasFurnaceMouth = furnaceMouth ~= nil,
	noStokePrompt = stokePrompt == nil,
	startingBucksOk = jingleBucks == 200,
	zeroDepotEnemies = enemyCount == 0,
}

local ok = true
for _, v in pairs(checks) do
	if not v then
		ok = false
	end
end

return HttpService:JSONEncode({
	ok = ok,
	runId = runId,
	jingleBucks = jingleBucks,
	enemyCount = enemyCount,
	checks = checks,
})
""",
        timeout=45.0,
    )

    if shot_dir is not None:
        cap = client.screen_capture(studio_id, "02_depot", shot_dir / "02_depot.png")
        screenshots.append({"id": "02_depot", **cap})

    return depot


def _exec_debug_cmd(client: StudioMcpClient, studio_id: str, cmd: str) -> str:
    res = _luau_assert(
        client,
        studio_id,
        "Client",
        f"""
local HttpService = game:GetService("HttpService")
local TextChatService = game:GetService("TextChatService")
local channels = TextChatService:WaitForChild("TextChannels", 10)
local general = channels and channels:WaitForChild("RBXGeneral", 10)
if not general or not general:IsA("TextChannel") then
	return HttpService:JSONEncode({{ ok = false, reason = "RBXGeneral channel unavailable" }})
end
general:SendAsync({studio_sync.lua_long_string(cmd)})
task.wait(0.35)
return HttpService:JSONEncode({{ ok = true, sent = {studio_sync.lua_long_string(cmd)} }})
""",
    )
    return str(res.get("sent") or "")


def _run_full_progression(
    client: StudioMcpClient,
    studio_id: str,
    shot_dir: Path | None,
    screenshots: list[dict[str, Any]],
) -> dict[str, Any]:
    steps: dict[str, Any] = {}
    steps["god"] = _exec_debug_cmd(client, studio_id, "/god")
    steps["loadout"] = _exec_debug_cmd(client, studio_id, "/loadout gunner")

    steps["wave"] = _exec_debug_cmd(client, studio_id, "/wave 4")
    time.sleep(1.5)
    if shot_dir is not None:
        screenshots.append({"id": "03_combat", **client.screen_capture(studio_id, "03_combat", shot_dir / "03_combat.png")})

    steps["station"] = _exec_debug_cmd(client, studio_id, "/station")
    time.sleep(1.5)
    station_check = _luau_assert(
        client,
        studio_id,
        "Server",
        """
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local p = Players:GetPlayers()[1]
local runId = p and p:GetAttribute("ExpressRunId")
local rf = runId and workspace:FindFirstChild("ExpressRuns") and workspace.ExpressRuns:FindFirstChild(runId)
local hasSell = rf ~= nil and rf:FindFirstChild("SellPad", true) ~= nil
return HttpService:JSONEncode({ ok = hasSell, hasSellPad = hasSell })
""",
    )
    steps["station_check"] = station_check
    if shot_dir is not None:
        screenshots.append({"id": "04_station", **client.screen_capture(studio_id, "04_station", shot_dir / "04_station.png")})

    steps["town"] = _exec_debug_cmd(client, studio_id, "/town")
    time.sleep(1.5)
    if shot_dir is not None:
        screenshots.append({"id": "05_town", **client.screen_capture(studio_id, "05_town", shot_dir / "05_town.png")})

    steps["boss"] = _exec_debug_cmd(client, studio_id, "/boss krampus")
    time.sleep(1.5)
    if shot_dir is not None:
        screenshots.append({"id": "06_boss", **client.screen_capture(studio_id, "06_boss", shot_dir / "06_boss.png")})

    steps["win"] = _exec_debug_cmd(client, studio_id, "/win")
    lobby_return = _luau_assert(
        client,
        studio_id,
        "Server",
        """
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local p = Players:GetPlayers()[1]
local deadline = os.clock() + 12
while os.clock() < deadline do
	if p and p:GetAttribute("ExpressRunId") == nil then
		break
	end
	task.wait(0.25)
end
local returned = p ~= nil and p:GetAttribute("ExpressRunId") == nil
return HttpService:JSONEncode({ ok = returned, returnedToLobby = returned })
""",
        timeout=25.0,
    )
    steps["lobby_return"] = lobby_return
    time.sleep(0.6)
    if shot_dir is not None:
        screenshots.append({"id": "07_summary", **client.screen_capture(studio_id, "07_summary", shot_dir / "07_summary.png")})
    return steps


def _pick_latest_iphone_lua() -> str:
    return """
local HttpService = game:GetService("HttpService")
local svc = game:GetService("StudioDeviceSimulatorService")
local devices = svc:GetDeviceListAsync()
local bestId, bestName, bestScore = nil, nil, -1
for _, id in ipairs(devices) do
	local ok, info = pcall(function() return svc:GetDeviceInfoAsync(id) end)
	if ok and info and type(info.Name) == "string" and string.find(string.lower(info.Name), "iphone", 1, true) then
		local num = tonumber(string.match(info.Name, "(%d+)")) or 0
		local score = num * 10 + (string.find(info.Name, "Pro", 1, true) and 1 or 0)
		if score > bestScore then
			bestScore = score
			bestId = id
			bestName = info.Name
		end
	end
end
if not bestId then
	return HttpService:JSONEncode({ ok = false, reason = "no iPhone device found" })
end
svc:SetDeviceAsync(bestId)
task.wait(0.25)
pcall(function()
	svc:SetOrientationAsync(Enum.ScreenOrientation.LandscapeLeft)
end)
task.wait(0.25)
return HttpService:JSONEncode({ ok = true, deviceId = bestId, deviceName = bestName })
"""


def run_studio_qa(
    suite: str = "smoke",
    sync: bool = False,
    capture_screenshots: bool = True,
) -> dict[str, Any]:
    """Run live Studio Play Solo QA suite and return structured results."""
    t0 = time.perf_counter()
    if suite not in {"smoke", "depot", "full", "mobile"}:
        raise ValueError(f"Unknown Studio QA suite '{suite}'")

    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = config.RUNS_DIR / stamp
    shot_dir = (run_dir / "screenshots") if capture_screenshots else None
    screenshots: list[dict[str, Any]] = []

    report: dict[str, Any] = {
        "suite": suite,
        "timestamp": datetime.now().astimezone().isoformat(timespec="seconds"),
        "ok": False,
        "studio": None,
        "sync": None,
        "device": None,
        "checks": {},
        "console": None,
        "screenshots": screenshots,
        "error": None,
    }

    blocked = config.studio_lease_block(config.studio_holder())
    if blocked:
        # Someone is driving Studio by hand: don't start or stop Play under them.
        report["error"] = blocked
        report["skipped"] = True
        report["duration_s"] = round(time.perf_counter() - t0, 3)
        return report

    with StudioMcpClient() as client:
        studio = client.find_canonical_studio()
        studio_id = studio["id"]
        report["studio"] = {"id": studio_id, "name": studio.get("name"), "initial_mode": studio.get("mode")}

        # Ensure clean Edit starting state so Play Solo boots fresh.
        if studio.get("mode") != "Edit":
            client.start_stop_play(studio_id, is_start=False, wait=True)

        if sync:
            report["sync"] = studio_sync.check_or_sync(client, studio_id, apply=True, stop_play=False)

        mobile_active = False
        baseline_console = client.get_console_output(studio_id)
        baseline_lines = [line.rstrip() for line in baseline_console.splitlines()]

        try:
            if suite == "mobile":
                report["device"] = _luau_assert(client, studio_id, "Edit", _pick_latest_iphone_lua())
                mobile_active = True

            client.start_stop_play(studio_id, is_start=True, wait=True)

            if suite == "mobile":
                report["checks"]["mobile_smoke"] = _run_smoke(
                    client, studio_id, shot_dir, screenshots, prefix="mobile_lobby"
                )
            else:
                report["checks"]["smoke"] = _run_smoke(client, studio_id, shot_dir, screenshots)
                if suite in {"depot", "full"}:
                    report["checks"]["depot"] = _run_depot(client, studio_id, shot_dir, screenshots)
                if suite == "full":
                    report["checks"]["full"] = _run_full_progression(client, studio_id, shot_dir, screenshots)

            console_raw = client.get_console_output(studio_id)
            console_summary = classify_console_output(console_raw, baseline_lines=baseline_lines)
            report["console"] = console_summary
            if not console_summary["ok"]:
                raise StudioMcpError(
                    f"Console gate failed with {console_summary['error_count']} error(s): {console_summary['errors'][:5]}"
                )
            report["ok"] = True
        except Exception as exc:
            report["error"] = str(exc)
            if report["console"] is None:
                try:
                    raw = client.get_console_output(studio_id)
                    report["console"] = classify_console_output(raw, baseline_lines=baseline_lines)
                except Exception:
                    pass
        finally:
            try:
                cur_studios = client.list_studios(retries=1)
                cur = next((s for s in cur_studios if s.get("id") == studio_id), None)
                if cur and cur.get("mode") != "Edit":
                    client.start_stop_play(studio_id, is_start=False, wait=True)
            except Exception as stop_exc:
                report["stop_error"] = str(stop_exc)
            if mobile_active:
                try:
                    client.execute_luau(
                        studio_id,
                        "Edit",
                        'pcall(function() game:GetService("StudioDeviceSimulatorService"):StopSimulationAsync() end); return "reset"',
                    )
                except Exception:
                    pass

    report["duration_s"] = round(time.perf_counter() - t0, 3)
    config.ARTIFACT_DIR.mkdir(parents=True, exist_ok=True)
    run_dir.mkdir(parents=True, exist_ok=True)

    json_text = json.dumps(report, indent=2, ensure_ascii=False)
    md_lines = [
        f"# Studio QA Report ({suite})",
        "",
        f"- **Timestamp:** `{report['timestamp']}`",
        f"- **Overall:** `{'PASS' if report['ok'] else 'FAIL'}`",
        f"- **Duration:** `{report['duration_s']}s`",
        f"- **Console Errors:** `{(report.get('console') or {}).get('error_count', 'unknown')}`",
    ]
    if report.get("error"):
        md_lines.extend(["", "## Error", f"`{report['error']}`"])
    if screenshots:
        md_lines.extend(["", "## Screenshots"])
        for shot in screenshots:
            md_lines.append(f"- `{shot['id']}`: `{shot.get('path')}` ({shot.get('bytes', 0)} bytes)")

    md_text = "\n".join(md_lines) + "\n"
    (config.ARTIFACT_DIR / "latest-qa.json").write_text(json_text, encoding="utf-8")
    (config.ARTIFACT_DIR / "latest-qa.md").write_text(md_text, encoding="utf-8")
    (run_dir / "qa.json").write_text(json_text, encoding="utf-8")
    (run_dir / "qa.md").write_text(md_text, encoding="utf-8")
    return report
