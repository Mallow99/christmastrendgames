"""Unit tests for the North Pole Express closed-loop agent harness."""

from __future__ import annotations

import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from tools.agent_loop import checks, config, queue, studio_qa, studio_sync


class AgentLoopUnitTests(unittest.TestCase):
    def test_select_affected_suites_maps_areas_and_keeps_core(self) -> None:
        all_suites = [
            "tests/ExpressClient.luau",
            "tests/ExpressClientStartupOrder.luau",
            "tests/ExpressMobileHud.luau",
            "tests/ExpressPhysicsDepot.luau",
            "tests/ExpressLaunchAudit.luau",
            "tests/ExpressMeshBodies.luau",
            "tests/ExpressTowns.luau",
            "tests/DevCommands.luau",
            "src/server/Core/tests/DreamTown.luau",
        ]
        selected_client = config.select_affected_suites(["src/client/UI/HudClient.luau"], all_suites)
        self.assertIn("tests/ExpressClient.luau", selected_client)
        self.assertIn("tests/ExpressMobileHud.luau", selected_client)
        self.assertIn("tests/ExpressPhysicsDepot.luau", selected_client)
        self.assertNotIn("tests/ExpressTowns.luau", selected_client)

        selected_cmd = config.select_affected_suites(["src/server/Gameplay/DebugCommands.luau"], all_suites)
        self.assertIn("tests/DevCommands.luau", selected_cmd)

    def test_console_classifier_ignores_benign_and_baseline_catches_errors(self) -> None:
        baseline = [
            "[profilestore]: Roblox API services unavailable - data will not be saved",
            "AssistantCommand:7: attempt to index nil with 'train'",
        ]
        raw_clean = "\n".join(
            [
                *baseline,
                "[profilestore]: Roblox API services unavailable - data will not be saved",
                "Studio test purchase granted",
            ]
        )
        res_clean = studio_qa.classify_console_output(raw_clean, baseline_lines=baseline)
        self.assertTrue(res_clean["ok"])
        self.assertEqual(res_clean["error_count"], 0)

        raw_err = "\n".join(
            [
                *baseline,
                "Players.Mallow978.PlayerScripts.UI.HudClient:42: attempt to index nil with 'Text'",
                "Stack Begin",
            ]
        )
        res_err = studio_qa.classify_console_output(raw_err, baseline_lines=baseline)
        self.assertFalse(res_err["ok"])
        self.assertGreaterEqual(res_err["error_count"], 2)

    def test_guardrails_checks_strict_on_temp_repo(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "src" / "client").mkdir(parents=True)
            bad = root / "src" / "client" / "Bad.luau"
            bad.write_text("local x = 1\nreturn x\n", encoding="utf-8")

            orig_get_changed = checks.get_changed_files
            try:
                checks.get_changed_files = lambda _repo=root: ["src/client/Bad.luau"]  # type: ignore[assignment]
                res_bad = checks.check_guardrails(root)
                self.assertFalse(res_bad.ok)
                self.assertIn("--!strict", res_bad.stdout)

                bad.write_text("--!strict\nlocal x = 1\nreturn x\n", encoding="utf-8")
                res_ok = checks.check_guardrails(root)
                self.assertTrue(res_ok.ok)
            finally:
                checks.get_changed_files = orig_get_changed

    def test_queue_lifecycle_filters_owner_only_and_deps(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            qpath = Path(tmp) / "queue.json"
            queue.add_task("T-OWNER", "Owner task", priority="P0", owner_only=True, path=qpath)
            queue.add_task("T-1", "First task", priority="P2", path=qpath)
            queue.add_task("T-2", "Dependent task", priority="P1", depends_on=["T-1"], path=qpath)

            nxt = queue.next_task(path=qpath)
            self.assertIsNotNone(nxt)
            assert nxt is not None
            self.assertEqual(nxt["id"], "T-1")

            queue.set_status("T-1", "done", commit="abc1234", path=qpath)
            nxt2 = queue.next_task(path=qpath)
            self.assertIsNotNone(nxt2)
            assert nxt2 is not None
            self.assertEqual(nxt2["id"], "T-2")

    def test_studio_sync_parses_sourcemap_and_long_strings(self) -> None:
        self.assertTrue(config.SOURCEMAP_PATH.is_file(), "build/sourcemap.json should exist")
        sourcemap = json.loads(config.SOURCEMAP_PATH.read_text(encoding="utf-8"))
        mapped = studio_sync.collect_mapped_scripts(sourcemap)
        files = {m.file_path: m for m in mapped}
        self.assertIn("src/server/Core/MainBootstrap.server.luau", files)
        self.assertEqual(
            files["src/server/Core/MainBootstrap.server.luau"].dm_path,
            ("ServerScriptService", "Server", "Core", "MainBootstrap"),
        )
        self.assertIn("src/client/UI/SettingsUiClient.luau", files)
        self.assertEqual(
            files["src/client/UI/SettingsUiClient.luau"].dm_path,
            ("StarterPlayer", "StarterPlayerScripts", "UI", "SettingsUiClient"),
        )

        tricky = "local a = [[hello]]\nlocal b = [=[world]=]\n"
        lit = studio_sync.lua_long_string(tricky)
        self.assertTrue(lit.startswith("[==[") and lit.endswith("]==]"))

    def test_studio_lease_blocks_other_agents_until_it_expires(self) -> None:
        # Playtest, Dec 6: studio-qa started and stopped Play every few seconds under a long manual playtest.
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "studio-lease.json"
            self.assertIsNone(config.studio_lease_block("codex", now=1000, path=path))
            config.take_studio_lease("claude-playtest", 30, "beat the game", now=1000, path=path)
            reason = config.studio_lease_block("codex", now=1000 + 60, path=path)
            self.assertIsNotNone(reason)
            self.assertIn("claude-playtest", reason or "")
            self.assertIsNone(config.studio_lease_block("claude-playtest", now=1060, path=path))
            with self.assertRaises(RuntimeError):
                config.take_studio_lease("codex", 10, now=1060, path=path)
            # Leases expire on their own, so a crashed agent never locks Studio for good.
            self.assertIsNone(config.studio_lease_block("codex", now=1000 + 31 * 60, path=path))
            # Lengths are capped.
            capped = config.take_studio_lease("codex", 10_000, now=5000, path=path)
            self.assertEqual(capped["until"], 5000 + 60 * config.STUDIO_LEASE_MAX_MINUTES)
            self.assertFalse(config.release_studio_lease("claude-playtest", path=path, now=5000))
            self.assertTrue(config.release_studio_lease("codex", path=path, now=5000))

    def test_studio_holder_lets_the_lease_holder_through(self) -> None:
        # Dec 7: studio-qa and studio-sync checked the lease with no holder, so they refused even the holder.
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "studio-lease.json"
            with mock.patch.dict(os.environ, {"AGENT_NAME": "claude-qa"}):
                self.assertEqual(config.studio_holder(), "claude-qa")
                config.take_studio_lease(config.studio_holder(), 30, now=1000, path=path)
                self.assertIsNone(config.studio_lease_block(config.studio_holder(), now=1060, path=path))
                self.assertIsNotNone(config.studio_lease_block(now=1060, path=path))
            with mock.patch.dict(os.environ, {"AGENT_NAME": "codex"}):
                self.assertIsNotNone(config.studio_lease_block(config.studio_holder(), now=1060, path=path))


if __name__ == "__main__":
    unittest.main()
