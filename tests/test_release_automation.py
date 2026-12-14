#!/usr/bin/env python3
"""Unit tests for deterministic Factorio release preparation and publishing logic."""

from __future__ import annotations

import hashlib
import json
import sys
import tempfile
import unittest
import zipfile
from unittest.mock import patch
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from prepare_release import (  # noqa: E402
    CHANGELOG_SEPARATOR,
    RELEASE_PATHS,
    bump_version,
    detect_existing_release_state,
    generate_changelog_section,
    get_commit_subjects,
    select_release_version,
)
from publish_mod import (  # noqa: E402
    extract_release_notes,
    find_existing_release,
    validate_package,
    validate_portal_release_state,
)


class VersionTests(unittest.TestCase):
    def test_patch_bump(self) -> None:
        self.assertEqual(bump_version("0.2.8", "patch"), "0.2.9")

    def test_minor_bump(self) -> None:
        self.assertEqual(bump_version("0.2.8", "minor"), "0.3.0")

    def test_major_bump(self) -> None:
        self.assertEqual(bump_version("0.2.8", "major"), "1.0.0")

    def test_auto_uses_existing_unreleased_version(self) -> None:
        self.assertEqual(
            select_release_version("0.2.8", "0.1.0", "auto"),
            "0.2.8",
        )

    def test_auto_increments_after_current_version_was_released(self) -> None:
        self.assertEqual(
            select_release_version("0.2.8", "0.2.8", "auto"),
            "0.2.9",
        )

    def test_auto_rejects_repository_behind_release(self) -> None:
        with self.assertRaises(RuntimeError):
            select_release_version("0.1.0", "0.2.8", "auto")




class ChangelogSourceTests(unittest.TestCase):
    @patch("prepare_release.git")
    def test_changelog_only_uses_shipped_mod_files(self, git_mock) -> None:
        shipped_paths = (
            "control.lua",
            "data.lua",
            "data-updates.lua",
            "data-final-fixes.lua",
            "settings.lua",
            "settings-updates.lua",
            "settings-final-fixes.lua",
            "runtime/",
            "info.json",
            "graphics/",
            "locale/",
            "migrations/",
            "thumbnail.png",
        )
        development_paths = (
            ".github/",
            "docs/",
            "tools/",
            "tests/",
            "portal/",
            "release-baseline.json",
            "README.md",
            "AGENTS.md",
            "TODO.md",
        )
        for path in shipped_paths:
            self.assertIn(path, RELEASE_PATHS)
        for path in development_paths:
            self.assertNotIn(path, RELEASE_PATHS)
        self.assertNotIn("constants.lua", RELEASE_PATHS)
        git_mock.return_value = "Implement docked clock display"
        self.assertEqual(
            get_commit_subjects("v0.1.0"),
            ["Implement docked clock display"],
        )
        git_mock.assert_called_once_with(
            "log",
            "--no-merges",
            "--format=%s",
            "v0.1.0..HEAD",
            "--",
            *RELEASE_PATHS,
        )


class PendingReleaseTests(unittest.TestCase):
    def test_merged_but_unpublished_release_is_resumed(self) -> None:
        changelog = (
            f"{CHANGELOG_SEPARATOR}\n"
            "Version: 0.2.8\n"
            "Date: 03. 12. 2026\n"
        )
        self.assertEqual(
            detect_existing_release_state(
                "0.2.8",
                "0.1.0",
                changelog,
                current_tag_exists=False,
            ),
            "pending",
        )

    def test_completed_release_is_not_bumped_on_workflow_retry(self) -> None:
        changelog = (
            f"{CHANGELOG_SEPARATOR}\n"
            "Version: 0.2.8\n"
            "Date: 03. 12. 2026\n"
        )
        self.assertEqual(
            detect_existing_release_state(
                "0.2.8",
                "0.2.8",
                changelog,
                current_tag_exists=True,
                resume_completed=True,
            ),
            "already-published",
        )

    def test_unmerged_release_branch_is_not_mistaken_for_pending_main_release(self) -> None:
        changelog = (
            f"{CHANGELOG_SEPARATOR}\n"
            "Version: 0.1.0\n"
        )
        self.assertIsNone(
            detect_existing_release_state(
                "0.2.8",
                "0.1.0",
                changelog,
                current_tag_exists=False,
            )
        )


class ChangelogTests(unittest.TestCase):
    def test_generated_section_uses_factorio_format(self) -> None:
        result = generate_changelog_section(
            "0.2.8",
            [
                "Implement configurable floating and docked game-time display",
                "Fix a GUI initialisation error",
                "Add Factorio headless runtime tests",
            ],
            release_date="03. 12. 2026",
        )

        self.assertTrue(result.startswith(CHANGELOG_SEPARATOR + "\n"))
        self.assertIn("Version: 0.2.8", result)
        self.assertIn(
            "  Features:\n    - Implement configurable floating and docked game-time display.",
            result,
        )
        self.assertIn(
            "  Bugfixes:\n    - Fix a GUI initialisation error.",
            result,
        )
        self.assertIn(
            "  Changes:\n    - Add Factorio headless runtime tests.",
            result,
        )

    def test_duplicate_commit_subjects_are_deduplicated(self) -> None:
        result = generate_changelog_section(
            "0.2.8",
            ["Add release automation", "Add release automation"],
            release_date="03. 12. 2026",
        )
        self.assertEqual(result.count("- Add release automation."), 1)


class PortalIdempotencyTests(unittest.TestCase):
    def test_matching_portal_release_is_skipped(self) -> None:
        releases = [{"version": "0.2.8", "sha1": "abcdef"}]
        self.assertTrue(find_existing_release(releases, "0.2.8", "ABCDEF"))

    def test_existing_version_with_different_zip_is_rejected(self) -> None:
        releases = [{"version": "0.2.8", "sha1": "abcdef"}]
        with self.assertRaises(RuntimeError):
            find_existing_release(releases, "0.2.8", "123456")

    def test_missing_version_is_not_treated_as_uploaded(self) -> None:
        self.assertFalse(find_existing_release([], "0.2.8", "abcdef"))


class ReleasePackageTests(unittest.TestCase):
    def test_release_zip_metadata_and_changelog_are_validated(self) -> None:
        version = "0.2.8"
        root = f"factorio-game-time-display_{version}"
        info = {
            "name": "factorio-game-time-display",
            "version": version,
            "factorio_version": "2.1",
        }
        changelog = (
            "---------------------------------------------------------------------------------------------------\n"
            f"Version: {version}\n"
            "Date: 03. 12. 2026\n"
            "  Features:\n"
            "    - Add an example feature.\n"
        )

        with tempfile.TemporaryDirectory() as temporary:
            package = Path(temporary) / f"{root}.zip"
            with zipfile.ZipFile(package, "w", zipfile.ZIP_DEFLATED) as archive:
                archive.writestr(f"{root}/info.json", json.dumps(info))
                archive.writestr(f"{root}/changelog.txt", changelog)

            packaged_info, sha1 = validate_package(package)
            self.assertEqual(packaged_info["version"], version)
            self.assertEqual(sha1, hashlib.sha1(package.read_bytes()).hexdigest())

    def test_release_notes_are_extracted_from_current_version(self) -> None:
        changelog = (
            "---------------------------------------------------------------------------------------------------\n"
            "Version: 0.2.8\n"
            "Date: 03. 12. 2026\n"
            "  Features:\n"
            "    - Add a feature.\n"
            "---------------------------------------------------------------------------------------------------\n"
            "Version: 0.1.0\n"
            "  Major Features:\n"
            "    - Initial release.\n"
        )
        notes = extract_release_notes(changelog, "0.2.8")
        self.assertIn("## Game Time Display 0.2.8", notes)
        self.assertIn("- Add a feature.", notes)
        self.assertNotIn("Initial release.", notes)



class PortalReleaseStateTests(unittest.TestCase):
    def test_candidate_must_follow_the_recorded_portal_baseline(self) -> None:
        validate_portal_release_state(
            [{"version": "0.1.0"}],
            "0.2.8",
            "0.1.0",
        )

    def test_portal_and_github_baselines_must_match(self) -> None:
        with self.assertRaises(RuntimeError):
            validate_portal_release_state(
                [{"version": "0.2.0"}],
                "0.2.8",
                "0.1.0",
            )

    def test_existing_candidate_version_is_rejected(self) -> None:
        with self.assertRaises(RuntimeError):
            validate_portal_release_state(
                [{"version": "0.1.0"}, {"version": "0.2.8"}],
                "0.2.8",
                "0.1.0",
            )

    def test_empty_portal_release_history_is_rejected(self) -> None:
        with self.assertRaises(RuntimeError):
            validate_portal_release_state([], "0.2.8", "0.1.0")


    def test_matching_existing_candidate_is_allowed_for_safe_retry(self) -> None:
        releases = [
            {"version": "0.1.0", "sha1": "previous"},
            {"version": "0.2.8", "sha1": "abcdef"},
        ]
        validate_portal_release_state(
            releases,
            "0.2.8",
            "0.1.0",
            candidate_sha1="ABCDEF",
        )

    def test_existing_candidate_with_different_zip_is_rejected(self) -> None:
        releases = [
            {"version": "0.1.0", "sha1": "previous"},
            {"version": "0.2.8", "sha1": "abcdef"},
        ]
        with self.assertRaises(RuntimeError):
            validate_portal_release_state(
                releases,
                "0.2.8",
                "0.1.0",
                candidate_sha1="123456",
            )



if __name__ == "__main__":
    unittest.main()
