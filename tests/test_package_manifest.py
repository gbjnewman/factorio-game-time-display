#!/usr/bin/env python3
"""Tests for the explicit Factorio package manifest and ZIP boundary."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import validate_mod


def create_fixture(root: Path, include_runtime: bool = True) -> dict:
    info = {
        "name": "factorio-game-time-display",
        "version": "1.0.0",
        "title": "Game Time Display",
        "author": "pybren",
        "factorio_version": "2.1",
        "dependencies": ["base >= 2.1.2"],
    }
    files = {
        "info.json": json.dumps(info),
        "changelog.txt": (
            "-" * 99
            + "\nVersion: 1.0.0\nDate: 14. 12. 2026\n"
            + "  Features:\n    - Package test fixture.\n"
        ),
        "control.lua": (
            "local Events = require(\"runtime.events\")\n"
            "Events.register()\n"
        ),
        "data.lua": "-- data stage\n",
        "settings.lua": "-- settings stage\n",
        "runtime/constants.lua": "return {}\n",
        "runtime/state.lua": "return {}\n",
        "runtime/gui.lua": "return {}\n",
        "runtime/events.lua": (
            "script.on_nth_tick(60, on_nth_tick_60)\n"
            "script.on_nth_tick(60 * 60 * 60, on_nth_tick_hour)\n"
        ),
        "runtime/test_interface.lua": "return {}\n",
        "migrations/example.lua": "-- migration fixture\n",
        "LICENSE": "MIT\n",
        "locale/en/default.cfg": "[mod-setting-name]\nexample=Example\n",
        "graphics/shortcut/clock-24.png": "clock 24",
        "graphics/shortcut/clock-56.png": "clock 56",
        "README.md": "Development documentation\n",
        "AGENTS.md": "Agent instructions\n",
        "TODO.md": "Development TODO\n",
        "docs/architecture.md": "Architecture notes\n",
        "tools/validate_mod.py": "Development script\n",
        "tests/test_package_manifest.py": "Test source\n",
        ".github/workflows/ci.yml": "CI workflow\n",
        "portal/description.md": "Mod Portal listing source\n",
        "release-baseline.json": "{}\n",
    }
    if include_runtime:
        files["runtime/example.lua"] = "return {}\n"

    for relative, content in files.items():
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")

    thumbnail = root / "thumbnail.png"
    thumbnail.write_bytes(b"test thumbnail")

    manifest = root / ".modfiles"
    manifest.write_text(
        "# Test manifest\n"
        "info.json\n"
        "changelog.txt\n"
        "control.lua\n"
        "data.lua\n"
        "settings.lua\n"
        "runtime/constants.lua\n"
        "runtime/state.lua\n"
        "runtime/gui.lua\n"
        "runtime/events.lua\n"
        "runtime/test_interface.lua\n"
        "LICENSE\n"
        "thumbnail.png\n"
        "?runtime/**/*.lua\n"
        "?migrations/**/*.lua\n"
        "locale/**/*.cfg\n"
        "graphics/**/*\n",
        encoding="utf-8",
    )
    return info


class PackageManifestTests(unittest.TestCase):
    def test_zip_contains_exact_allowlist_and_excludes_development_files(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            info = create_fixture(root)
            output_dir = root / "dist"

            with patch.object(validate_mod, "ROOT", root):
                package = validate_mod.package_mod(info, output_dir)

            folder = "factorio-game-time-display_1.0.0"
            expected = {
                f"{folder}/{path}"
                for path in (
                    "info.json",
                    "changelog.txt",
                    "control.lua",
                    "data.lua",
                    "settings.lua",
                    "runtime/constants.lua",
                    "runtime/state.lua",
                    "runtime/gui.lua",
                    "runtime/events.lua",
                    "runtime/test_interface.lua",
                    "LICENSE",
                    "thumbnail.png",
                    "runtime/example.lua",
                    "migrations/example.lua",
                    "locale/en/default.cfg",
                    "graphics/shortcut/clock-24.png",
                    "graphics/shortcut/clock-56.png",
                )
            }
            with zipfile.ZipFile(package) as archive:
                self.assertEqual(set(archive.namelist()), expected)
                self.assertIsNone(archive.testzip())

    def test_runtime_directory_contains_required_modules_without_optional_module(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            create_fixture(root, include_runtime=False)

            with patch.object(validate_mod, "ROOT", root):
                selected = validate_mod.resolve_package_files()

            runtime_files = {
                path.relative_to(root).as_posix()
                for path in selected
                if path.is_relative_to(root / "runtime")
            }
            self.assertEqual(runtime_files, {"runtime/constants.lua", "runtime/state.lua", "runtime/gui.lua", "runtime/events.lua", "runtime/test_interface.lua"})

    def test_required_pattern_must_match_a_file(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            create_fixture(root)
            manifest = root / ".modfiles"
            manifest.write_text(
                manifest.read_text(encoding="utf-8") + "missing-required-file.lua\n",
                encoding="utf-8",
            )

            with patch.object(validate_mod, "ROOT", root):
                with self.assertRaisesRegex(ValueError, "matched no files"):
                    validate_mod.resolve_package_files()

    def test_parent_directory_patterns_are_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            create_fixture(root)
            manifest = root / ".modfiles"
            manifest.write_text(
                manifest.read_text(encoding="utf-8") + "../outside.txt\n",
                encoding="utf-8",
            )

            with patch.object(validate_mod, "ROOT", root):
                with self.assertRaisesRegex(ValueError, "Unsafe or empty"):
                    validate_mod.resolve_package_files()


if __name__ == "__main__":
    unittest.main()
