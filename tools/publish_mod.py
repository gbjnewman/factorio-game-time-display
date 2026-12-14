#!/usr/bin/env python3
"""Publish a validated Factorio mod ZIP to the Mod Portal and GitHub Releases."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import secrets
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

MOD_PORTAL = "https://mods.factorio.com"
MOD_NAME = "factorio-game-time-display"
VERSION_PATTERN = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")
CHANGELOG_SEPARATOR = "-" * 99
USER_AGENT = "factorio-game-time-display-release-automation/1.0"


def fail(message: str) -> None:
    raise RuntimeError(message)


def parse_version(value: str) -> tuple[int, int, int]:
    match = VERSION_PATTERN.fullmatch(value)
    if not match:
        fail(f"Invalid release version: {value!r}")
    return tuple(int(part) for part in match.groups())


def http_response(
    url: str,
    data: bytes | None = None,
    headers: dict[str, str] | None = None,
) -> bytes:
    request_headers = {"User-Agent": USER_AGENT}
    if headers:
        request_headers.update(headers)

    request = urllib.request.Request(
        url,
        data=data,
        headers=request_headers,
        method="POST" if data is not None else "GET",
    )

    try:
        with urllib.request.urlopen(request, timeout=90) as response:
            return response.read()
    except urllib.error.HTTPError as error:
        body = error.read().decode("utf-8", errors="replace")
        safe_url = url.split("?", 1)[0]
        fail(f"HTTP {error.code} from {safe_url}: {body[:2000]}")
    except urllib.error.URLError as error:
        safe_url = url.split("?", 1)[0]
        fail(f"Network error contacting {safe_url}: {error.reason}")


def multipart_body(
    fields: dict[str, str],
    file_field: tuple[str, Path] | None = None,
) -> tuple[str, bytes]:
    boundary = "----factorio-game-time-display-" + secrets.token_hex(16)
    chunks: list[bytes] = []

    for name, value in fields.items():
        chunks.extend(
            [
                f"--{boundary}\r\n".encode(),
                f'Content-Disposition: form-data; name="{name}"\r\n\r\n'.encode(),
                value.encode("utf-8"),
                b"\r\n",
            ]
        )

    if file_field is not None:
        field_name, path = file_field
        filename = path.name.replace('"', "")
        chunks.extend(
            [
                f"--{boundary}\r\n".encode(),
                (
                    f'Content-Disposition: form-data; name="{field_name}"; '
                    f'filename="{filename}"\r\n'
                ).encode(),
                b"Content-Type: application/zip\r\n\r\n",
                path.read_bytes(),
                b"\r\n",
            ]
        )

    chunks.append(f"--{boundary}--\r\n".encode())
    return boundary, b"".join(chunks)


def post_multipart_json(
    url: str,
    fields: dict[str, str],
    api_key: str | None = None,
    file_field: tuple[str, Path] | None = None,
) -> dict:
    boundary, body = multipart_body(fields, file_field)
    headers = {"Content-Type": f"multipart/form-data; boundary={boundary}"}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    response = http_response(url, body, headers)
    try:
        payload = json.loads(response.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        safe_url = url.split("?", 1)[0]
        fail(f"Mod Portal returned invalid JSON from {safe_url}: {error}")

    if not isinstance(payload, dict):
        safe_url = url.split("?", 1)[0]
        fail(f"Mod Portal returned an unexpected response from {safe_url}")
    return payload


def fetch_portal_releases() -> list[dict]:
    url = f"{MOD_PORTAL}/api/mods/{urllib.parse.quote(MOD_NAME)}/full"
    response = http_response(url)
    try:
        payload = json.loads(response.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        fail(f"Could not parse the Mod Portal release list: {error}")

    releases = payload.get("releases") if isinstance(payload, dict) else None
    if not isinstance(releases, list):
        fail("Mod Portal did not return a release list; refusing to upload blindly")
    return releases


def find_existing_release(
    releases: list[dict],
    version: str,
    sha1: str,
) -> bool:
    for release in releases:
        if release.get("version") != version:
            continue
        portal_sha1 = str(release.get("sha1", "")).lower()
        if portal_sha1 != sha1.lower():
            fail(
                f"Mod Portal already has version {version}, but its SHA-1 does "
                "not match this build. Refusing to overwrite an existing release."
            )
        return True
    return False



def validate_portal_release_state(
    releases: list[dict],
    candidate_version: str,
    expected_latest_version: str,
    candidate_sha1: str | None = None,
) -> None:
    candidate = parse_version(candidate_version)
    expected_latest = parse_version(expected_latest_version)
    if candidate <= expected_latest:
        fail(
            f"Candidate version {candidate_version} must be newer than the "
            f"recorded release baseline {expected_latest_version}"
        )

    published_versions = [
        parse_version(str(release["version"]))
        for release in releases
        if isinstance(release, dict) and release.get("version")
    ]
    if not published_versions:
        fail("Mod Portal returned no published versions; refusing to prepare a release")

    portal_latest = max(published_versions)
    candidate_exists = any(
        release.get("version") == candidate_version
        for release in releases
        if isinstance(release, dict)
    )

    if candidate_exists:
        if candidate_sha1 and portal_latest == candidate and find_existing_release(
            releases,
            candidate_version,
            candidate_sha1,
        ):
            print(
                f"PASS: Mod Portal already contains version {candidate_version} "
                "with the exact candidate ZIP; publication can safely resume"
            )
            return
        fail(
            f"Mod Portal already contains version {candidate_version}, but it "
            "cannot be verified as this exact release package"
        )

    if portal_latest != expected_latest:
        fail(
            "GitHub's previous release baseline and the Mod Portal are out of sync: "
            f"GitHub expects {expected_latest_version}, but the portal's latest is "
            f"{'.'.join(map(str, portal_latest))}. Reconcile the release history first."
        )

    if candidate <= portal_latest:
        fail(
            f"Candidate version {candidate_version} is not newer than the "
            f"Mod Portal's latest release {expected_latest_version}"
        )


def check_portal_release_state(
    candidate_version: str,
    expected_latest_version: str,
    package_dir: Path,
) -> None:
    packages = sorted(package_dir.glob(f"{MOD_NAME}_*.zip"))
    if len(packages) != 1:
        fail(
            f"Expected exactly one {MOD_NAME} release ZIP in {package_dir}, "
            f"found {len(packages)}"
        )

    info, sha1 = validate_package(packages[0])
    if info["version"] != candidate_version:
        fail(
            f"Release package version {info['version']} does not match "
            f"candidate version {candidate_version}"
        )

    validate_portal_release_state(
        fetch_portal_releases(),
        candidate_version,
        expected_latest_version,
        candidate_sha1=sha1,
    )
    print(
        "PASS: candidate version and ZIP checksum match the Mod Portal release state"
    )

def validate_package(package_path: Path) -> tuple[dict, str]:
    if not package_path.is_file():
        fail(f"Release ZIP does not exist: {package_path}")

    try:
        with zipfile.ZipFile(package_path) as archive:
            bad_file = archive.testzip()
            if bad_file:
                fail(f"Release ZIP contains a corrupt member: {bad_file}")

            expected_root = f"{MOD_NAME}_"
            info_members = [
                name for name in archive.namelist()
                if name.endswith("/info.json")
                and name.split("/", 1)[0].startswith(expected_root)
            ]
            if len(info_members) != 1:
                fail("Release ZIP must contain exactly one mod-root info.json")

            info = json.loads(archive.read(info_members[0]).decode("utf-8"))
            if not isinstance(info, dict) or info.get("name") != MOD_NAME:
                fail("Release ZIP contains invalid or unexpected mod metadata")
            version = info.get("version")
            if not isinstance(version, str):
                fail("Release ZIP info.json is missing a string version")
            parse_version(version)

            expected_folder = f"{MOD_NAME}_{version}"
            if info_members[0] != f"{expected_folder}/info.json":
                fail("Release ZIP folder name does not match info.json version")
            if package_path.name != f"{expected_folder}.zip":
                fail("Release ZIP filename does not match info.json version")

            source_info_path = Path("info.json")
            if source_info_path.is_file():
                source_info = json.loads(source_info_path.read_text(encoding="utf-8"))
                if source_info.get("name") != MOD_NAME or source_info.get("version") != version:
                    fail("Release ZIP metadata does not match the checked-out release commit")

            changelog_member = f"{expected_folder}/changelog.txt"
            if changelog_member not in archive.namelist():
                fail("Release ZIP is missing changelog.txt")

            changelog = archive.read(changelog_member).decode("utf-8")
            first_version = re.search(
                r"(?m)^Version: (\d+\.\d+\.\d+)$",
                changelog,
            )
            if not first_version or first_version.group(1) != version:
                fail("The newest changelog section does not match info.json")

    except (OSError, zipfile.BadZipFile, UnicodeDecodeError, json.JSONDecodeError) as error:
        fail(f"Cannot validate release ZIP: {error}")

    return info, hashlib.sha1(package_path.read_bytes()).hexdigest()


def upload_to_portal(package_path: Path, api_key: str) -> None:
    init_response = post_multipart_json(
        f"{MOD_PORTAL}/api/v2/mods/releases/init_upload",
        {"mod": MOD_NAME},
        api_key=api_key,
    )

    upload_url = init_response.get("upload_url")
    if not isinstance(upload_url, str) or not upload_url.startswith("https://"):
        error = init_response.get("error", "Unknown")
        message = init_response.get("message", "No details were returned")
        fail(
            "Mod Portal init_upload did not return a valid HTTPS upload URL: "
            f"{error}: {message}"
        )

    finish_response = post_multipart_json(
        upload_url,
        {},
        file_field=("file", package_path),
    )
    if finish_response.get("success") is not True:
        fail(
            "Mod Portal rejected the release upload: "
            + json.dumps(finish_response)
        )

    print("PASS: Mod Portal accepted the release upload")


def portal_upload_is_current(version: str, sha1: str) -> bool:
    releases = fetch_portal_releases()
    if find_existing_release(releases, version, sha1):
        print(f"PASS: Mod Portal already contains matching version {version}; upload skipped")
        return True

    published_versions = [
        parse_version(str(release["version"]))
        for release in releases
        if isinstance(release, dict) and release.get("version")
    ]
    if published_versions and parse_version(version) <= max(published_versions):
        fail(
            f"Version {version} is not newer than the latest Mod Portal release; "
            "refusing to publish out of order"
        )
    return False


def extract_release_notes(changelog: str, version: str) -> str:
    lines = changelog.splitlines()
    if not lines or lines[0] != CHANGELOG_SEPARATOR:
        fail("changelog.txt does not start with the Factorio version separator")

    section: list[str] = []
    for line in lines[1:]:
        if line == CHANGELOG_SEPARATOR:
            break
        section.append(line)

    if not section or f"Version: {version}" not in section:
        fail(f"Could not find the {version} changelog section")

    notes: list[str] = [f"## Game Time Display {version}"]
    for line in section:
        if line.startswith("Date: "):
            notes.append(f"**Date:** {line.removeprefix('Date: ')}")
        elif line.startswith("  ") and line.endswith(":"):
            notes.extend(["", f"### {line.strip()[:-1]}"])
        elif line.startswith("    - "):
            notes.append(f"- {line[6:]}")
        elif line.startswith("      "):
            notes.append(f"  {line.strip()}")

    notes.extend(
        [
            "",
            f"[Factorio Mod Portal]({MOD_PORTAL}/mod/{MOD_NAME})",
        ]
    )
    return "\n".join(notes).strip() + "\n"


def run_gh(arguments: list[str], check: bool = True) -> subprocess.CompletedProcess:
    result = subprocess.run(
        ["gh", *arguments],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if check and result.returncode != 0:
        fail(
            "GitHub CLI command failed: gh "
            + " ".join(arguments)
            + "\n"
            + result.stderr.strip()
        )
    return result


def get_tag_commit(repository: str, tag: str) -> str | None:
    result = run_gh(
        ["api", f"repos/{repository}/git/ref/tags/{tag}"],
        check=False,
    )
    if result.returncode != 0:
        return None

    reference = json.loads(result.stdout)
    obj = reference["object"]
    while obj["type"] == "tag":
        tag_object = run_gh(
            ["api", f"repos/{repository}/git/tags/{obj['sha']}"]
        )
        obj = json.loads(tag_object.stdout)["object"]
    return obj["sha"] if obj["type"] == "commit" else None


def verify_existing_asset(
    tag: str,
    asset_name: str,
    expected_sha256: str,
) -> bool:
    result = run_gh(
        ["release", "view", tag, "--json", "assets"],
        check=False,
    )
    if result.returncode != 0:
        return False

    release = json.loads(result.stdout)
    assets = release.get("assets", [])
    asset = next((item for item in assets if item.get("name") == asset_name), None)
    if asset is None:
        return False

    digest = asset.get("digest")
    if digest:
        if digest != f"sha256:{expected_sha256}":
            fail(f"GitHub Release asset {asset_name} has a different SHA-256")
        return True

    with tempfile.TemporaryDirectory(prefix="gtd-release-asset-") as temporary:
        run_gh(
            [
                "release",
                "download",
                tag,
                "--pattern",
                asset_name,
                "--dir",
                temporary,
            ]
        )
        downloaded = Path(temporary) / asset_name
        actual = hashlib.sha256(downloaded.read_bytes()).hexdigest()
        if actual != expected_sha256:
            fail(f"GitHub Release asset {asset_name} has a different SHA-256")
    return True


def create_github_release(
    package_path: Path,
    version: str,
    changelog: str,
) -> None:
    repository = os.environ.get("GITHUB_REPOSITORY")
    commit_sha = os.environ.get("RELEASE_COMMIT_SHA") or os.environ.get("GITHUB_SHA")
    if not repository or not commit_sha:
        fail("GITHUB_REPOSITORY and GITHUB_SHA must be set by GitHub Actions")
    if not os.environ.get("GH_TOKEN"):
        fail("GH_TOKEN is required to create the GitHub Release")

    tag = f"v{version}"
    notes = extract_release_notes(changelog, version)
    notes_path = package_path.parent / "github-release-notes.md"
    notes_path.write_text(notes, encoding="utf-8")
    expected_sha256 = hashlib.sha256(package_path.read_bytes()).hexdigest()

    existing_release = run_gh(
        ["release", "view", tag, "--json", "assets"],
        check=False,
    )

    tag_commit = get_tag_commit(repository, tag)
    if tag_commit and tag_commit != commit_sha:
        fail(
            f"Git tag {tag} points to {tag_commit}, not the release commit "
            f"{commit_sha}. Refusing to move or overwrite the tag."
        )
    if existing_release.returncode == 0 and tag_commit is None:
        fail(f"GitHub Release {tag} exists but its Git tag cannot be resolved")

    if existing_release.returncode == 0:
        if verify_existing_asset(tag, package_path.name, expected_sha256):
            print(f"PASS: GitHub Release {tag} already has the matching ZIP")
            return

        run_gh(["release", "upload", tag, str(package_path)])
        print(f"PASS: uploaded ZIP to existing GitHub Release {tag}")
        return

    arguments = [
        "release",
        "create",
        tag,
        str(package_path),
        "--title",
        f"Game Time Display {version}",
        "--notes-file",
        str(notes_path),
    ]
    if tag_commit:
        arguments.append("--verify-tag")
    else:
        arguments.extend(["--target", commit_sha])

    run_gh(arguments)
    print(f"PASS: created GitHub Release {tag}")


def read_changelog_from_package(package_path: Path, version: str) -> str:
    with zipfile.ZipFile(package_path) as archive:
        member = f"{MOD_NAME}_{version}/changelog.txt"
        try:
            return archive.read(member).decode("utf-8")
        except KeyError:
            fail("Release ZIP is missing changelog.txt")



def check_portal_credentials() -> None:
    api_key = os.environ.get("FACTORIO_MOD_PORTAL_UPLOAD_API_KEY", "").strip()
    if not api_key:
        fail(
            "Missing GitHub Actions secret FACTORIO_MOD_PORTAL_UPLOAD_API_KEY "
            "(requires the ModPortal: Upload Mods permission)"
        )

    response = post_multipart_json(
        f"{MOD_PORTAL}/api/v2/mods/releases/init_upload",
        {"mod": MOD_NAME},
        api_key=api_key,
    )
    upload_url = response.get("upload_url")
    if not isinstance(upload_url, str) or not upload_url.startswith("https://"):
        error = response.get("error", "Unknown")
        message = response.get("message", "No details were returned")
        fail(
            "Mod Portal rejected the upload credential or mod target: "
            f"{error}: {message}"
        )

    # init_upload only creates a temporary upload session. No ZIP is uploaded
    # and no release is published during this credential check.
    print("PASS: Mod Portal accepted the API key for this existing mod")


def publish(package_path: Path) -> None:
    api_key = os.environ.get("FACTORIO_MOD_PORTAL_UPLOAD_API_KEY", "").strip()
    if not api_key:
        fail(
            "Missing GitHub Actions secret FACTORIO_MOD_PORTAL_UPLOAD_API_KEY "
            "(requires the ModPortal: Upload Mods permission)"
        )

    info, sha1 = validate_package(package_path)
    version = info["version"]
    changelog = read_changelog_from_package(package_path, version)

    if not portal_upload_is_current(version, sha1):
        upload_to_portal(package_path, api_key)

        # The upload response is authoritative. Poll the public listing so a
        # later retry can safely detect the release by its exact ZIP checksum.
        for attempt in range(12):
            time.sleep(5)
            try:
                releases = fetch_portal_releases()
                if find_existing_release(releases, version, sha1):
                    print("PASS: Mod Portal release is visible with the expected SHA-1")
                    break
            except RuntimeError as error:
                if attempt == 11:
                    print(f"WARNING: upload succeeded, but portal verification failed: {error}")
        else:
            print(
                "WARNING: upload was accepted, but the public release listing "
                "has not updated yet. A retry will check the release checksum."
            )

    create_github_release(package_path, version, changelog)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--package-dir",
        type=Path,
        default=Path("dist"),
        help="directory containing the validated release ZIP",
    )
    parser.add_argument(
        "--validate-only",
        action="store_true",
        help="validate the release ZIP and changelog without contacting either publishing service",
    )
    parser.add_argument(
        "--check-credentials",
        action="store_true",
        help="verify the Mod Portal upload key without uploading a release",
    )
    parser.add_argument(
        "--check-release-state",
        action="store_true",
        help="verify the candidate version against the latest Mod Portal release",
    )
    parser.add_argument("--version", help="candidate version for --check-release-state")
    parser.add_argument(
        "--expected-latest-version",
        help="latest version recorded by the previous GitHub release tag",
    )
    args = parser.parse_args()

    try:
        if args.check_credentials:
            check_portal_credentials()
        if args.check_release_state:
            if not args.version or not args.expected_latest_version:
                fail("--check-release-state requires --version and --expected-latest-version")
            check_portal_release_state(
                args.version,
                args.expected_latest_version,
                args.package_dir.resolve(),
            )
        if args.check_credentials or args.check_release_state:
            return 0

        package_dir = args.package_dir.resolve()
        packages = sorted(package_dir.glob(f"{MOD_NAME}_*.zip"))
        if len(packages) != 1:
            fail(
                f"Expected exactly one {MOD_NAME} release ZIP in {package_dir}, "
                f"found {len(packages)}"
            )
        if args.validate_only:
            info, sha1 = validate_package(packages[0])
            changelog = read_changelog_from_package(packages[0], info["version"])
            extract_release_notes(changelog, info["version"])
            sha256 = hashlib.sha256(packages[0].read_bytes()).hexdigest()
            print(
                f"PASS: release package {info['version']} "
                f"(SHA-1 {sha1}, SHA-256 {sha256})"
            )
        else:
            publish(packages[0])
    except (OSError, RuntimeError, ValueError, zipfile.BadZipFile) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
