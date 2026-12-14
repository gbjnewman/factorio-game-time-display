#!/usr/bin/env python3
"""Validate and package the Factorio Game Time Display mod using only Python's stdlib."""

from __future__ import annotations

import argparse
import json
import re
import sys
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
EXPECTED_MOD_NAME = "factorio-game-time-display"
VERSION_PATTERN = re.compile(r"^\d+\.\d+\.\d+$")
LOCALISATION_PATTERN = re.compile(
    r'\{\s*["\']([A-Za-z0-9_-]+)\.([A-Za-z0-9_-]+)["\']\s*\}'
)
ASSET_PATTERN = re.compile(
    r'__factorio-game-time-display__/([^"\']+)'
)

REQUIRED_FILES = (
    "info.json",
    "control.lua",
    "runtime/constants.lua",
    "runtime/state.lua",
    "runtime/gui.lua",
    "runtime/events.lua",
    "runtime/test_interface.lua",
    "data.lua",
    "settings.lua",
    "LICENSE",
    "thumbnail.png",
    "changelog.txt",
    "locale/en/default.cfg",
    "graphics/shortcut/clock-24.png",
    "graphics/shortcut/clock-56.png",
)


def fail(message: str) -> None:
    raise ValueError(message)


def read_info() -> dict:
    path = ROOT / "info.json"
    try:
        info = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"Cannot read info.json: {error}")

    for field in ("name", "version", "title", "author", "factorio_version", "dependencies"):
        if field not in info:
            fail(f"info.json is missing required field: {field}")

    if info["name"] != EXPECTED_MOD_NAME:
        fail(f"Unexpected mod name: {info['name']!r}")

    if not isinstance(info["version"], str) or not VERSION_PATTERN.fullmatch(info["version"]):
        fail(f"Invalid mod version: {info['version']!r}")

    if info["factorio_version"] != "2.1":
        fail(f"Expected Factorio 2.1 compatibility, got {info['factorio_version']!r}")

    if not isinstance(info["dependencies"], list) or "base >= 2.1.2" not in info["dependencies"]:
        fail('Expected dependency "base >= 2.1.2" in info.json')

    return info


def check_required_files() -> None:
    missing = [name for name in REQUIRED_FILES if not (ROOT / name).is_file()]
    if missing:
        fail("Required mod files are missing: " + ", ".join(missing))


def read_package_patterns() -> list[tuple[bool, str]]:
    """Read required and optional repository-relative patterns from .modfiles."""
    manifest_path = ROOT / ".modfiles"
    try:
        lines = manifest_path.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeError) as error:
        fail(f"Cannot read .modfiles: {error}")

    patterns: list[tuple[bool, str]] = []
    seen: set[str] = set()
    for line_number, raw_line in enumerate(lines, 1):
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue

        optional = line.startswith("?")
        pattern = line[1:].strip() if optional else line
        path = PurePosixPath(pattern)
        if (
            not pattern
            or path.is_absolute()
            or ".." in path.parts
            or "\\" in pattern
        ):
            fail(f"Unsafe or empty .modfiles pattern on line {line_number}: {raw_line!r}")
        if pattern in seen:
            fail(f"Duplicate .modfiles pattern on line {line_number}: {pattern}")
        seen.add(pattern)
        patterns.append((optional, pattern))

    if not patterns:
        fail(".modfiles contains no file patterns")

    return patterns


def resolve_package_files() -> list[Path]:
    """Resolve the .modfiles allowlist, rejecting missing required and unsafe paths."""
    root = ROOT.resolve()
    selected: set[Path] = set()

    for optional, pattern in read_package_patterns():
        try:
            matches = sorted(root.glob(pattern))
        except (OSError, ValueError) as error:
            fail(f"Invalid .modfiles pattern {pattern!r}: {error}")

        matched_files: list[Path] = []
        for path in matches:
            if path.is_symlink():
                fail(f"Symbolic links are not allowed in the package: {path.relative_to(root)}")
            if not path.is_file():
                continue
            try:
                path.resolve().relative_to(root)
            except ValueError:
                fail(f"Package path escapes the repository: {path}")
            matched_files.append(path)

        if not matched_files and not optional:
            fail(f".modfiles pattern matched no files: {pattern}")
        selected.update(matched_files)

    missing = [name for name in REQUIRED_FILES if root / name not in selected]
    if missing:
        fail("Package manifest omits required mod files: " + ", ".join(missing))

    return sorted(selected, key=lambda path: path.relative_to(root).as_posix())


def packaged_lua_files() -> list[Path]:
    return [path for path in resolve_package_files() if path.suffix == ".lua"]


def check_assets() -> list[str]:
    lua_files = packaged_lua_files()
    if not lua_files:
        fail("No packaged Lua source files found")

    references: set[str] = set()
    for lua_file in lua_files:
        source = lua_file.read_text(encoding="utf-8")
        references.update(ASSET_PATTERN.findall(source))

    missing = sorted(
        reference for reference in references
        if not (ROOT / reference).is_file()
    )
    if missing:
        fail("Lua references missing mod assets: " + ", ".join(missing))

    return sorted(references)


def read_localisation_keys() -> set[tuple[str, str]]:
    locale_dir = ROOT / "locale"
    locale_files = sorted(locale_dir.rglob("*.cfg"))
    if not locale_files:
        fail("No locale .cfg files found")

    keys: set[tuple[str, str]] = set()
    for path in locale_files:
        section: str | None = None
        for line_number, raw_line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            line = raw_line.strip()
            if not line or line.startswith(";") or line.startswith("#"):
                continue
            if line.startswith("[") and line.endswith("]"):
                section = line[1:-1]
                continue
            if "=" not in line:
                fail(f"Invalid locale line in {path.relative_to(ROOT)}:{line_number}")
            if section is None:
                fail(f"Locale key appears before a section in {path.relative_to(ROOT)}:{line_number}")
            key = line.split("=", 1)[0].strip()
            if not key:
                fail(f"Empty locale key in {path.relative_to(ROOT)}:{line_number}")
            keys.add((section, key))

    return keys


def check_localisation() -> list[str]:
    locale_keys = read_localisation_keys()
    references: set[tuple[str, str]] = set()

    for lua_file in packaged_lua_files():
        source = lua_file.read_text(encoding="utf-8")
        references.update(LOCALISATION_PATTERN.findall(source))

    settings_source = (ROOT / "settings.lua").read_text(encoding="utf-8")
    setting_names = re.findall(r'\bname\s*=\s*"([^"]+)"', settings_source)
    for setting_name in setting_names:
        references.add(("mod-setting-name", setting_name))
        references.add(("mod-setting-description", setting_name))

    string_setting_blocks = re.findall(
        r'\{\s*type\s*=\s*"string-setting",(.*?)(?=\n\s*\},)',
        settings_source,
        flags=re.DOTALL,
    )
    for block in string_setting_blocks:
        name_match = re.search(r'\bname\s*=\s*"([^"]+)"', block)
        values_match = re.search(r'allowed_values\s*=\s*\{([^}]*)\}', block)
        if not name_match or not values_match:
            fail("A string setting is missing its name or allowed_values")
        setting_name = name_match.group(1)
        allowed_values = re.findall(r'"([^"]+)"', values_match.group(1))
        if not allowed_values:
            fail(f"String setting {setting_name!r} has no allowed values")
        for value in allowed_values:
            locale_key = f"{setting_name}-{value}"
            references.add(("string-mod-setting", locale_key))
            references.add(("string-mod-setting-description", locale_key))

    missing = sorted(references - locale_keys)
    if missing:
        formatted = ", ".join(f"[{section}]{key}" for section, key in missing)
        fail("Lua/settings reference missing localisation keys: " + formatted)

    return [f"[{section}]{key}" for section, key in sorted(references)]


def package_mod(info: dict, output_dir: Path) -> Path:
    archive_name = f"{info['name']}_{info['version']}"
    archive_path = output_dir / f"{archive_name}.zip"
    archive_root = archive_name

    package_files = resolve_package_files()

    output_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive_path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for path in package_files:
            relative_path = path.relative_to(ROOT).as_posix()
            archive_name_in_zip = f"{archive_root}/{relative_path}"
            archive.write(path, archive_name_in_zip)

    with zipfile.ZipFile(archive_path, "r") as archive:
        names = archive.namelist()
        expected_names = {
            f"{archive_root}/{path.relative_to(ROOT).as_posix()}"
            for path in package_files
        }
        actual_names = set(names)
        if len(names) != len(actual_names):
            fail("Package contains duplicate archive paths")
        if actual_names != expected_names:
            missing = sorted(expected_names - actual_names)
            unexpected = sorted(actual_names - expected_names)
            details = []
            if missing:
                details.append("missing: " + ", ".join(missing))
            if unexpected:
                details.append("unexpected: " + ", ".join(unexpected))
            fail("Package contents differ from .modfiles allowlist (" + "; ".join(details) + ")")

        expected_info = f"{archive_root}/info.json"
        packaged_info = json.loads(archive.read(expected_info).decode("utf-8"))
        if packaged_info != info:
            fail("Packaged info.json differs from the source info.json")

        for asset in check_assets():
            if f"{archive_root}/{asset}" not in names:
                fail(f"Package is missing referenced asset: {asset}")

    return archive_path



def check_runtime_cadence() -> None:
    """Guard the clock's recurring work against accidental per-tick execution."""
    source = (ROOT / "runtime/events.lua").read_text(encoding="utf-8")
    entrypoint = (ROOT / "control.lua").read_text(encoding="utf-8")

    every_tick = r"script\.on_event\s*\(\s*defines\.events\.on_tick\b"
    if re.search(every_tick, source) or re.search(every_tick, entrypoint):
        fail("The mod must not register an every-tick handler for its clock")

    required_registrations = (
        ("60-tick clock update", r"script\.on_nth_tick\s*\(\s*60\s*,\s*on_nth_tick_60\s*\)"),
        (
            "hourly position maintenance",
            r"script\.on_nth_tick\s*\(\s*60\s*\*\s*60\s*\*\s*60\s*,\s*on_nth_tick_hour\s*\)",
        ),
    )
    for description, pattern in required_registrations:
        if not re.search(pattern, source):
            fail(f"Missing expected performance cadence: {description}")

    print("PASS: performance cadence (60-tick clock updates, hourly position checks, no every-tick handler)")



def check_changelog(info: dict) -> int:
    path = ROOT / "changelog.txt"
    content = path.read_text(encoding="utf-8")

    if "\t" in content:
        fail("changelog.txt must not contain tabs")
    if any(line.rstrip() != line for line in content.splitlines()):
        fail("changelog.txt contains trailing whitespace")

    lines = content.splitlines()
    separator = "-" * 99
    if not lines or lines[0] != separator:
        fail("changelog.txt must start with exactly 99 dashes")

    sections: list[list[str]] = []
    current: list[str] | None = None
    for line in lines:
        if line == separator:
            if current is not None:
                sections.append(current)
            current = []
        else:
            if current is None:
                fail("changelog.txt contains text before its first version section")
            current.append(line)

    if current is not None:
        sections.append(current)

    versions: list[tuple[int, int, int]] = []
    for section_number, section in enumerate(sections, 1):
        if not section or not section[0].startswith("Version: "):
            fail(f"Changelog section {section_number} is missing its Version line")

        version_text = section[0].removeprefix("Version: ")
        if not VERSION_PATTERN.fullmatch(version_text):
            fail(f"Invalid changelog version in section {section_number}: {version_text!r}")
        version = tuple(int(part) for part in version_text.split("."))
        if version == (0, 0, 0) or any(part > 65535 for part in version):
            fail(f"Changelog version is outside Factorio's supported range: {version_text}")
        if version in versions:
            fail(f"Duplicate changelog version: {version_text}")
        if versions and version >= versions[-1]:
            fail("Changelog version sections must be ordered newest to oldest")
        versions.append(version)

        category_seen = False
        date_seen = False
        for line in section[1:]:
            if not line:
                continue
            if line.startswith("Date: "):
                if date_seen or category_seen or line == "Date: ":
                    fail(f"Invalid Date line in changelog version {version_text}")
                date_seen = True
            elif line.startswith("  ") and not line.startswith("   ") and line.endswith(":"):
                category_seen = True
            elif line.startswith("    - "):
                if not category_seen:
                    fail(f"Changelog entry has no category in version {version_text}")
            elif line.startswith("      ") and not line.startswith("       ") and category_seen:
                continue
            else:
                fail(f"Invalid changelog line in version {version_text}: {line!r}")

    if not versions:
        fail("changelog.txt contains no version sections")
    current_version = tuple(int(part) for part in info["version"].split("."))
    if versions[0] > current_version:
        fail(
            "Newest changelog version is newer than info.json: "
            f"{'.'.join(map(str, versions[0]))} > {info['version']}"
        )

    return len(versions)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--package-dir",
        type=Path,
        default=ROOT / "dist",
        help="directory for the Factorio mod ZIP (default: dist)",
    )
    args = parser.parse_args()

    try:
        info = read_info()
        check_required_files()
        assets = check_assets()
        localisation = check_localisation()
        check_runtime_cadence()
        changelog_versions = check_changelog(info)
        package_path = package_mod(info, args.package_dir.resolve())
    except (OSError, ValueError, zipfile.BadZipFile) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 1

    try:
        display_path = package_path.relative_to(ROOT)
    except ValueError:
        display_path = package_path

    print(f"PASS: metadata ({info['name']} {info['version']}, Factorio {info['factorio_version']})")
    print(f"PASS: required mod files and {len(assets)} referenced asset(s)")
    print(f"PASS: {len(localisation)} referenced localisation key(s)")
    print(f"PASS: changelog ({changelog_versions} version section(s))")
    print(f"PASS: package structure ({display_path})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
