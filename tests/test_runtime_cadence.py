#!/usr/bin/env python3
"""Tests for the production clock's scheduled event registrations."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import validate_mod


class RuntimeCadenceTests(unittest.TestCase):
    def write_sources(self, root: Path, event_source: str, control_source: str = "") -> None:
        runtime_dir = root / "runtime"
        runtime_dir.mkdir(parents=True, exist_ok=True)
        (root / "control.lua").write_text(control_source, encoding="utf-8")
        (runtime_dir / "events.lua").write_text(event_source, encoding="utf-8")

    def test_checks_scheduled_work_in_runtime_events_module(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.write_sources(
                root,
                "script.on_nth_tick(60, on_nth_tick_60)\n"
                "script.on_nth_tick(60 * 60 * 60, on_nth_tick_hour)\n",
            )

            with patch.object(validate_mod, "ROOT", root):
                validate_mod.check_runtime_cadence()


    def test_rejects_every_tick_handler_in_root_entrypoint(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.write_sources(
                root,
                "script.on_nth_tick(60, on_nth_tick_60)\\n"
                "script.on_nth_tick(60 * 60 * 60, on_nth_tick_hour)\\n",
                control_source="script.on_event(defines.events.on_tick, on_tick)\\n",
            )

            with patch.object(validate_mod, "ROOT", root):
                with self.assertRaisesRegex(ValueError, "every-tick handler"):
                    validate_mod.check_runtime_cadence()

    def test_rejects_every_tick_handler_in_runtime_events_module(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.write_sources(
                root,
                "script.on_nth_tick(60, on_nth_tick_60)\n"
                "script.on_nth_tick(60 * 60 * 60, on_nth_tick_hour)\n"
                "script.on_event(defines.events.on_tick, on_tick)\n",
                control_source=(
                    "script.on_nth_tick(60, on_nth_tick_60)\n"
                    "script.on_nth_tick(60 * 60 * 60, on_nth_tick_hour)\n"
                ),
            )

            with patch.object(validate_mod, "ROOT", root):
                with self.assertRaisesRegex(ValueError, "every-tick handler"):
                    validate_mod.check_runtime_cadence()


if __name__ == "__main__":
    unittest.main()
