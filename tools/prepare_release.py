#!/usr/bin/env python3
"""Prepare a Factorio release by updating info.json and generating changelog.txt."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from collections import defaultdict
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[1]
VERSION_PATTERN = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")
CHANGELOG_SEPARATOR = "-" * 99
RELEASE_BASELINE_PATH = ROOT / "release-baseline.json"
INFO_PATH = ROOT / "info.json"
CHANGELOG_PATH = ROOT / "changelog.txt"

CATEGORY_ORDER = (
    "Major Features",
    "Features",
    "Bugfixes",
    "Optimizations",
    "Changes",
    "Modding",
    "Info",
)

# Only changes to the shipped mod belong in the player-facing changelog.
RELEASE_PATHS = (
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


def fail(message: str) -> None:
    raise RuntimeError(message)


def git(*arguments: str) -> str:
    result = subprocess.run(
        ["git", *arguments],
        cwd=ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if result.returncode != 0:
        fail(
            "Git command failed: git "
            + " ".join(arguments)
            + "\n"
            + result.stderr.strip()
        )
    return result.stdout.strip()


def parse_version(value: str) -> tuple[int, int, int]:
    match = VERSION_PATTERN.fullmatch(value)
    if not match:
        fail(f"Invalid Factorio mod version: {value!r}")
    version = tuple(int(part) for part in match.groups())
    if version == (0, 0, 0) or any(part > 65535 for part in version):
        fail(f"Version is outside Factorio's supported range: {value}")
    return version


def version_text(version: tuple[int, int, int]) -> str:
    return ".".join(str(part) for part in version)


def bump_version(version: str, bump: str) -> str:
    major, minor, patch = parse_version(version)

    if bump == "patch":
        patch += 1
    elif bump == "minor":
        minor += 1
        patch = 0
    elif bump == "major":
        major += 1
        minor = 0
        patch = 0
    else:
        fail(f"Unsupported version bump: {bump}")

    if max(major, minor, patch) > 65535:
        fail("Version component exceeds Factorio's maximum value of 65535")

    return version_text((major, minor, patch))


def select_release_version(
    current_version: str,
    last_release_version: str,
    bump: str,
) -> str:
    current = parse_version(current_version)
    last_release = parse_version(last_release_version)

    if bump == "auto":
        if current > last_release:
            return current_version
        if current == last_release:
            return bump_version(current_version, "patch")
        fail(
            f"info.json version {current_version} is older than the latest "
            f"release {last_release_version}"
        )

    target = bump_version(current_version, bump)
    if parse_version(target) <= last_release:
        fail(
            f"Requested version {target} would not be newer than the latest "
            f"release {last_release_version}"
        )
    return target


def resolve_last_release() -> tuple[str, str]:
    tagged_releases: list[tuple[tuple[int, int, int], str, str]] = []

    for tag in git("tag", "--list", "v[0-9]*").splitlines():
        match = re.fullmatch(r"v(\d+\.\d+\.\d+)", tag)
        if not match:
            continue
        version = match.group(1)
        tagged_releases.append((parse_version(version), version, tag))

    if tagged_releases:
        _, version, tag = max(tagged_releases, key=lambda item: item[0])
        tagged_info = json.loads(git("show", f"{tag}:info.json"))
        if tagged_info.get("version") != version:
            fail(
                f"Release tag {tag} does not match its info.json version "
                f"({tagged_info.get('version')!r})"
            )
        return version, tag

    try:
        baseline = json.loads(RELEASE_BASELINE_PATH.read_text(encoding="utf-8"))
        version = baseline["version"]
        commit = baseline["commit"]
    except (OSError, json.JSONDecodeError, KeyError, TypeError) as error:
        fail(f"Cannot read initial release baseline: {error}")

    parse_version(version)
    git("cat-file", "-e", f"{commit}^{{commit}}")
    baseline_info = json.loads(git("show", f"{commit}:info.json"))
    if baseline_info.get("version") != version:
        fail(
            "Initial release baseline does not match its historical info.json: "
            f"expected {version}, got {baseline_info.get('version')!r}"
        )

    ancestor = subprocess.run(
        ["git", "merge-base", "--is-ancestor", commit, "HEAD"],
        cwd=ROOT,
        check=False,
    )
    if ancestor.returncode != 0:
        fail("Initial release baseline is not an ancestor of the current branch")

    return version, commit


def classify_subject(subject: str) -> tuple[str, str]:
    conventional = re.match(
        r"^(feat|feature|fix|bugfix|perf|docs|ci|test|build|chore|refactor)"
        r"(?:\([^)]*\))?!?:\s*(.+)$",
        subject,
        flags=re.IGNORECASE,
    )

    if conventional:
        kind = conventional.group(1).lower()
        description = conventional.group(2).strip()
        category = {
            "feat": "Features",
            "feature": "Features",
            "fix": "Bugfixes",
            "bugfix": "Bugfixes",
            "perf": "Optimizations",
            "docs": "Info",
            "ci": "Changes",
            "test": "Changes",
            "build": "Changes",
            "chore": "Changes",
            "refactor": "Changes",
        }[kind]
    else:
        description = subject.strip()
        lowered = description.lower()
        first_word = description.split(maxsplit=1)[0].lower() if description else ""
        technical_change_markers = (
            "ci ",
            "test",
            "runtime",
            "workflow",
            "packag",
            "validat",
            "localisation",
            "localization",
            "changelog",
            "release automation",
            "readme",
            "build",
        )
        if any(marker in lowered for marker in technical_change_markers):
            category = "Changes"
        elif first_word in {"add", "implement", "introduce", "support", "enable"}:
            category = "Features"
        elif first_word in {
            "fix", "fixed", "prevent", "correct", "resolve", "repair", "remove"
        }:
            category = "Bugfixes" if first_word != "remove" else "Changes"
        elif first_word in {"optimise", "optimize", "improve-performance"}:
            category = "Optimizations"
        elif first_word in {"document", "update-readme"}:
            category = "Info"
        else:
            category = "Changes"

    if not description:
        fail(f"Cannot create a changelog entry from commit subject: {subject!r}")

    description = description[0].upper() + description[1:]
    if description[-1] not in ".!?":
        description += "."

    return category, description


def generate_changelog_section(
    version: str,
    subjects: list[str],
    release_date: str | None = None,
) -> str:
    if not subjects:
        fail("No commits were found since the previous release")

    grouped: dict[str, list[str]] = defaultdict(list)
    seen: set[tuple[str, str]] = set()

    for subject in subjects:
        subject = subject.strip()
        if not subject:
            continue
        if subject.lower().startswith(("release v", "bump version")):
            continue

        category, description = classify_subject(subject)
        item = (category, description)
        if item not in seen:
            grouped[category].append(description)
            seen.add(item)

    if not grouped:
        fail("No release-worthy commit messages were found")

    if release_date is None:
        release_date = datetime.now(
            ZoneInfo("Australia/Melbourne")
        ).strftime("%d. %m. %Y")

    lines = [
        CHANGELOG_SEPARATOR,
        f"Version: {version}",
        f"Date: {release_date}",
    ]

    for category in CATEGORY_ORDER:
        entries = grouped.get(category)
        if not entries:
            continue
        lines.append("")
        lines.append(f"  {category}:")
        lines.extend(f"    - {entry}" for entry in entries)

    return "\n".join(lines) + "\n"


def get_commit_subjects(last_release_ref: str) -> list[str]:
    output = git(
        "log",
        "--no-merges",
        "--format=%s",
        f"{last_release_ref}..HEAD",
        "--",
        *RELEASE_PATHS,
    )
    return [line for line in output.splitlines() if line.strip()]


def detect_existing_release_state(
    current_version: str,
    last_release_version: str,
    changelog: str,
    current_tag_exists: bool,
    resume_completed: bool = False,
) -> str | None:
    first_section = re.search(
        r"(?m)^Version: (\d+\.\d+\.\d+)$",
        changelog,
    )
    if not first_section or first_section.group(1) != current_version:
        return None

    current = parse_version(current_version)
    last_release = parse_version(last_release_version)

    if resume_completed and current_tag_exists and current == last_release:
        return "already-published"

    if not current_tag_exists and current > last_release:
        return "pending"

    return None


def prepare(
    bump: str,
    resume_completed: bool = False,
) -> tuple[str, str, str, str]:
    info = json.loads(INFO_PATH.read_text(encoding="utf-8"))
    current_version = info.get("version")
    parse_version(current_version)

    last_release_version, last_release_ref = resolve_last_release()
    old_changelog = CHANGELOG_PATH.read_text(encoding="utf-8")
    current_tag_exists = bool(git("tag", "--list", f"v{current_version}"))
    existing_state = detect_existing_release_state(
        current_version,
        last_release_version,
        old_changelog,
        current_tag_exists,
        resume_completed,
    )
    if existing_state in {"already-published", "pending"}:
        return (
            current_version,
            f"release/v{current_version}",
            last_release_version,
            existing_state,
        )

    target_version = select_release_version(
        current_version,
        last_release_version,
        bump,
    )

    existing_tags = git("tag", "--list", f"v{target_version}")
    if existing_tags:
        fail(f"Release tag v{target_version} already exists")

    subjects = get_commit_subjects(last_release_ref)
    section = generate_changelog_section(target_version, subjects)

    if re.search(
        rf"(?m)^Version: {re.escape(target_version)}$",
        old_changelog,
    ):
        fail(f"changelog.txt already contains version {target_version}")

    info["version"] = target_version
    INFO_PATH.write_text(
        json.dumps(info, indent=4, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    CHANGELOG_PATH.write_text(
        section.rstrip() + "\n" + old_changelog.lstrip(),
        encoding="utf-8",
    )

    return target_version, f"release/v{target_version}", last_release_version, "prepared"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--bump",
        choices=("auto", "patch", "minor", "major"),
        default="auto",
    )
    parser.add_argument(
        "--resume-completed",
        action="store_true",
        help="treat a completed release as a successful retry instead of starting the next release",
    )
    args = parser.parse_args()

    try:
        version, branch, last_release_version, state = prepare(
            args.bump,
            resume_completed=args.resume_completed,
        )
    except (OSError, json.JSONDecodeError, RuntimeError, ValueError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 1

    output = (
        f"version={version}\n"
        f"branch={branch}\n"
        f"last_release_version={last_release_version}\n"
        f"state={state}\n"
    )
    github_output = os.environ.get("GITHUB_OUTPUT")
    if github_output:
        with open(github_output, "a", encoding="utf-8") as stream:
            stream.write(output)
    else:
        print(output, end="")

    print(
        f"Release state: {state} (version {version}).",
        file=sys.stderr,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
