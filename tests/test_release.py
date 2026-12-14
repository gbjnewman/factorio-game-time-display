#!/usr/bin/env python3
"""Tests for manual release validation and publication safeguards."""

from __future__ import annotations

import hashlib
import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from publish_mod import (  # noqa: E402
    CHANGELOG_SEPARATOR,
    extract_release_notes,
    find_existing_release,
    parse_version,
    portal_upload_is_current,
    validate_package,
)


MOD_NAME = "factorio-game-time-display"
RELEASE_INFO = json.loads((ROOT / "info.json").read_text(encoding="utf-8"))
VERSION = RELEASE_INFO["version"]
MAJOR, MINOR, PATCH = (int(part) for part in VERSION.split("."))
NEXT_VERSION = f"{MAJOR}.{MINOR}.{PATCH + 1}"
MISMATCH_VERSION = "0.0.1" if VERSION != "0.0.1" else "0.0.2"


def make_package(directory: Path, changelog_version: str = VERSION) -> Path:
    folder = f"{MOD_NAME}_{VERSION}"
    package = directory / f"{folder}.zip"
    info = {
        "name": MOD_NAME,
        "version": VERSION,
        "factorio_version": "2.1",
    }
    changelog = (
        f"{CHANGELOG_SEPARATOR}\n"
        f"Version: {changelog_version}\n"
        "Date: 14. 12. 2026\n"
        "  Features:\n"
        "    - Add an example feature.\n"
    )
    with zipfile.ZipFile(package, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr(f"{folder}/info.json", json.dumps(info))
        archive.writestr(f"{folder}/changelog.txt", changelog)
    return package


class VersionTests(unittest.TestCase):
    def test_parses_three_part_version(self) -> None:
        self.assertEqual(parse_version("1.2.3"), (1, 2, 3))

    def test_rejects_invalid_version(self) -> None:
        for value in ("1.2", "1.2.3-beta", "01.2.3", "one.two.three"):
            with self.subTest(value=value), self.assertRaises(RuntimeError):
                parse_version(value)


class PortalIdempotencyTests(unittest.TestCase):
    def test_matching_portal_release_is_skipped(self) -> None:
        releases = [{"version": VERSION, "sha1": "abcdef"}]
        self.assertTrue(find_existing_release(releases, VERSION, "ABCDEF"))

    def test_existing_version_with_different_zip_is_rejected(self) -> None:
        releases = [{"version": VERSION, "sha1": "abcdef"}]
        with self.assertRaisesRegex(RuntimeError, "does not match this build"):
            find_existing_release(releases, VERSION, "123456")

    def test_missing_version_is_not_treated_as_uploaded(self) -> None:
        self.assertFalse(find_existing_release([], VERSION, "abcdef"))

    @patch("publish_mod.fetch_portal_releases")
    def test_identical_existing_release_is_idempotent(self, fetch_releases) -> None:
        fetch_releases.return_value = [{"version": VERSION, "sha1": "abcdef"}]
        with patch("builtins.print"):
            self.assertTrue(portal_upload_is_current(VERSION, "ABCDEF"))

    @patch("publish_mod.fetch_portal_releases")
    def test_older_candidate_is_rejected(self, fetch_releases) -> None:
        fetch_releases.return_value = [{"version": NEXT_VERSION, "sha1": "newer"}]
        with self.assertRaisesRegex(RuntimeError, "not newer than the latest"):
            portal_upload_is_current(VERSION, "abcdef")

    @patch("publish_mod.fetch_portal_releases")
    def test_newer_candidate_can_be_published(self, fetch_releases) -> None:
        fetch_releases.return_value = [{"version": VERSION, "sha1": "previous"}]
        self.assertFalse(portal_upload_is_current(NEXT_VERSION, "candidate"))


class ReleasePackageTests(unittest.TestCase):
    def test_release_zip_metadata_and_changelog_are_validated(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            package = make_package(Path(temporary))
            info, sha1 = validate_package(package)
            self.assertEqual(info["version"], VERSION)
            self.assertEqual(sha1, hashlib.sha1(package.read_bytes()).hexdigest())

    def test_changelog_version_must_match_package(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            package = make_package(Path(temporary), changelog_version=MISMATCH_VERSION)
            with self.assertRaisesRegex(RuntimeError, "newest changelog section"):
                validate_package(package)

    def test_release_notes_use_only_the_current_changelog_section(self) -> None:
        changelog = (
            f"{CHANGELOG_SEPARATOR}\n"
            f"Version: {VERSION}\n"
            "Date: 14. 12. 2026\n"
            "  Features:\n"
            "    - Add a feature.\n"
            f"{CHANGELOG_SEPARATOR}\n"
            "Version: 0.1.0\n"
            "  Major Features:\n"
            "    - Initial release.\n"
        )
        notes = extract_release_notes(changelog, VERSION)
        self.assertIn(f"## Game Time Display {VERSION}", notes)
        self.assertIn("- Add a feature.", notes)
        self.assertNotIn("Initial release.", notes)


if __name__ == "__main__":
    unittest.main()
