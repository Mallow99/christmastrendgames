"""Configuration, path constants, and changed-file suite selection."""

from __future__ import annotations

import os
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
CANONICAL_PLACE = Path(r"C:\Users\poyob\Documents\NorthPoleExpress.rbxl")
FALLBACK_PLACE = REPO_ROOT / "build" / "game.rbxl"
BUILD_DIR = REPO_ROOT / "build"
ARTIFACT_DIR = BUILD_DIR / "agent-loop"
RUNS_DIR = ARTIFACT_DIR / "runs"
SOURCEMAP_PATH = BUILD_DIR / "sourcemap.json"
GLOBAL_TYPES_PATH = BUILD_DIR / "globalTypes.d.luau"
GLOBAL_TYPES_URL = (
    "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.70.1/scripts/globalTypes.d.luau"
)
QUEUE_PATH = REPO_ROOT / "board" / "queue.json"
STATE_PATH = REPO_ROOT / "board" / "STATE.md"
STUDIO_MCP_BAT = Path(os.environ.get("LOCALAPPDATA", "")) / "Roblox" / "mcp.bat"
FORBIDDEN_PATH_FRAGMENT = "Claude\\scratch-workspaces"
FORBIDDEN_PATH_FRAGMENT_POSIX = "Claude/scratch-workspaces"

# Studio lease: one Studio window is shared by every agent on this PC. Whoever is driving it by hand (a long
# playtest, a manual QA pass) takes the lease; automated studio-qa and studio-sync skip Studio while someone
# else holds it, instead of starting and stopping Play under them. Leases expire on their own.
STUDIO_LEASE_PATH = BUILD_DIR / "studio-lease.json"
STUDIO_LEASE_MAX_MINUTES = 240


def read_studio_lease(now: float | None = None, path: Path | None = None) -> dict | None:
    """The active Studio lease, or None when there is none, it expired, or the file is unreadable."""
    import json
    import time

    lease_path = path or STUDIO_LEASE_PATH
    try:
        lease = json.loads(lease_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(lease, dict) or not isinstance(lease.get("until"), (int, float)):
        return None
    if lease["until"] <= (time.time() if now is None else now):
        return None
    return lease


def take_studio_lease(
    holder: str, minutes: float, note: str = "", now: float | None = None, path: Path | None = None
) -> dict:
    """Claim Studio for `holder` for up to STUDIO_LEASE_MAX_MINUTES. Refuses while someone else holds it."""
    import json
    import time

    current = read_studio_lease(now, path)
    if current and current.get("holder") != holder:
        raise RuntimeError(f"Studio is leased by {current.get('holder')} ({current.get('note', '')})")
    stamp = time.time() if now is None else now
    lease = {
        "holder": holder,
        "note": note,
        "since": stamp,
        "until": stamp + 60 * max(1.0, min(minutes, STUDIO_LEASE_MAX_MINUTES)),
    }
    lease_path = path or STUDIO_LEASE_PATH
    lease_path.parent.mkdir(parents=True, exist_ok=True)
    lease_path.write_text(json.dumps(lease, indent=2), encoding="utf-8")
    return lease


def release_studio_lease(holder: str, path: Path | None = None, now: float | None = None) -> bool:
    """Release `holder`'s lease. Returns False if the lease belongs to someone else (or there is none)."""
    lease_path = path or STUDIO_LEASE_PATH
    current = read_studio_lease(now, lease_path)
    if not current or current.get("holder") != holder:
        return False
    lease_path.unlink(missing_ok=True)
    return True


def studio_holder() -> str:
    """Who this process is when it takes or checks the Studio lease (`AGENT_NAME`, as `loop studio-lease` uses)."""
    return os.environ.get("AGENT_NAME", "agent")


def studio_lease_block(holder: str | None = None, now: float | None = None, path: Path | None = None) -> str | None:
    """A reason to keep off Studio, if another holder has the lease; None when Studio is free for `holder`.

    With no holder, every lease blocks; callers acting for this agent pass `studio_holder()`.
    """
    lease = read_studio_lease(now, path)
    if not lease or (holder is not None and lease.get("holder") == holder):
        return None
    return f"Studio is leased by {lease.get('holder')} ({lease.get('note') or 'no note'}); skipping so their session is not interrupted"

PLACE_BASED_TESTS: frozenset[str] = frozenset(
    {
        "tests/Assets.luau",
        "tests/RequirePaths.luau",
        "tests/ShopKit.luau",
        "tests/Storefront.luau",
    }
)

TIMING_SENSITIVE_TESTS: frozenset[str] = frozenset(
    {
        "tests/ExpressRun.luau",
        "tests/ExpressRouteSystems.luau",
    }
)

FAST_CORE_SUITES: tuple[str, ...] = (
    "tests/ExpressClientStartupOrder.luau",
    "tests/ExpressPhysicsDepot.luau",
    "tests/ExpressLaunchAudit.luau",
    "src/server/Core/tests/DreamTown.luau",
)

AREA_SUITE_MAP: tuple[tuple[str, tuple[str, ...]], ...] = (
    (
        "src/client/",
        (
            "tests/ExpressClient.luau",
            "tests/ExpressClientStartupOrder.luau",
            "tests/ExpressMobileHud.luau",
            "tests/HudLayout.luau",
            "tests/HudAvailability.luau",
        ),
    ),
    (
        "src/first/",
        (
            "tests/ExpressReservedServers.luau",
            "tests/ExpressClientStartupOrder.luau",
        ),
    ),
    (
        "src/server/Train/",
        (
            "tests/ExpressMeshBodies.luau",
            "tests/ExpressPhysicsDepot.luau",
            "tests/ExpressReindeerAndFeel.luau",
            "tests/ExpressRun.luau",
        ),
    ),
    (
        "src/server/Gameplay/MeshLoader.luau",
        (
            "tests/ExpressMeshBodies.luau",
            "tests/ExpressPhysicsDepot.luau",
        ),
    ),
    (
        "src/server/Gameplay/DebugCommands.luau",
        ("tests/DevCommands.luau",),
    ),
    (
        "src/server/Gameplay/ShopShelfService.luau",
        ("tests/ExpressShopShelf.luau",),
    ),
    (
        "src/server/Gameplay/ItemDragService.luau",
        ("tests/ExpressPhysicsDepot.luau", "tests/ExpressRun.luau"),
    ),
    (
        "src/server/Gameplay/BankVaultService.luau",
        ("tests/ExpressBankVault.luau",),
    ),
    (
        "src/server/Gameplay/FinalSiegeService.luau",
        ("tests/ExpressFinalSiege.luau",),
    ),
    (
        "src/server/Gameplay/LightningStormService.luau",
        ("tests/ExpressStormAndDefenses.luau",),
    ),
    (
        "src/server/Gameplay/DerailmentService.luau",
        ("tests/ExpressDerailment.luau",),
    ),
    (
        "src/server/Gameplay/",
        (
            "tests/ExpressRun.luau",
            "tests/ExpressPhysicsDepot.luau",
            "tests/ExpressStarterGuide.luau",
            "tests/ExpressLaunchAudit.luau",
        ),
    ),
    (
        "src/server/World/",
        (
            "tests/ExpressRoute.luau",
            "tests/ExpressRouteSystems.luau",
            "tests/ExpressStations.luau",
            "tests/ExpressTowns.luau",
            "tests/ExpressCrossings.luau",
            "tests/ExpressPacing.luau",
        ),
    ),
    (
        "src/server/Core/",
        (
            "src/server/Core/tests/DreamTown.luau",
            "src/server/Core/tests/CommerceStress.luau",
            "tests/ExpressReservedServers.luau",
            "tests/ExpressPlaytest.luau",
            "tests/DataProfile.luau",
            "tests/Commerce.luau",
        ),
    ),
    (
        "src/shared/Contracts/",
        (
            "tests/Config.luau",
            "tests/BetaContent.luau",
            "tests/ExpressLaunchAudit.luau",
            "tests/ExpressClient.luau",
            "tests/ExpressRun.luau",
            "tests/ExpressReservedServers.luau",
        ),
    ),
    (
        "src/shared/",
        (
            "tests/Config.luau",
            "tests/ExpressClient.luau",
            "tests/ExpressMobileHud.luau",
        ),
    ),
    (
        "assets/",
        (
            "tests/Assets.luau",
            "tests/ExpressMeshBodies.luau",
            "tests/ExpressAurora.luau",
        ),
    ),
)


def rokit_env(base_env: dict[str, str] | None = None) -> dict[str, str]:
    """Return environment with %USERPROFILE%\\.rokit\\bin prepended to PATH."""
    env = dict(os.environ if base_env is None else base_env)
    rokit_bin = Path(env.get("USERPROFILE", str(Path.home()))) / ".rokit" / "bin"
    current_path = env.get("PATH", "")
    rokit_str = str(rokit_bin)
    parts = [p for p in current_path.split(os.pathsep) if p]
    if rokit_str not in parts:
        env["PATH"] = f"{rokit_str}{os.pathsep}{current_path}" if current_path else rokit_str
    env.setdefault("PYTHONUTF8", "1")
    return env


def normalize_rel_path(path_str: str) -> str:
    """Normalize a path string to forward-slash repo-relative form."""
    normalized = path_str.strip().replace("\\", "/")
    repo_prefix = REPO_ROOT.as_posix().rstrip("/") + "/"
    if normalized.lower().startswith(repo_prefix.lower()):
        normalized = normalized[len(repo_prefix) :]
    if normalized.startswith("./"):
        normalized = normalized[2:]
    return normalized


def select_affected_suites(changed_files: list[str], all_suites: list[str]) -> list[str]:
    """Select relevant Lune test suites for changed files, always including FAST_CORE_SUITES."""
    available = set(all_suites)
    selected: set[str] = {s for s in FAST_CORE_SUITES if s in available}

    for raw_path in changed_files:
        rel = normalize_rel_path(raw_path)
        if not rel:
            continue
        if rel in available:
            selected.add(rel)
            continue
        if rel == "default.project.json":
            selected.update(s for s in ("tests/RequirePaths.luau", "tests/Assets.luau") if s in available)
            continue
        for prefix, mapped_suites in AREA_SUITE_MAP:
            if rel == prefix or rel.startswith(prefix):
                for suite in mapped_suites:
                    if suite in available:
                        selected.add(suite)

    return sorted(selected)
