#!/usr/bin/env python3
"""Update the existing Factorio Mod Portal listing from repository metadata."""

from __future__ import annotations

import argparse
import json
import os
import secrets
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from urllib.request import HTTPRedirectHandler, Request, build_opener

ROOT = Path(__file__).resolve().parents[1]
MOD_PORTAL = "https://mods.factorio.com"
MOD_NAME = "factorio-game-time-display"
API_KEY_ENV = "FACTORIO_MOD_PORTAL_UPLOAD_API_KEY"
USER_AGENT = "factorio-game-time-display-portal-info/1.0"


class PortalError(RuntimeError):
    """A safe, user-facing Mod Portal update error."""


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        # Do not forward the bearer token or multipart body to a redirect target.
        return None


def build_fields(root: Path = ROOT) -> list[tuple[str, str]]:
    """Load and validate the listing information committed to the repository."""
    try:
        info = json.loads((root / "info.json").read_text(encoding="utf-8"))
        metadata = json.loads((root / "portal/metadata.json").read_text(encoding="utf-8"))
        description = (root / "portal/description.md").read_text(encoding="utf-8").strip()
        faq = (root / "portal/faq.md").read_text(encoding="utf-8").strip()
    except (OSError, UnicodeError, json.JSONDecodeError) as exc:
        raise PortalError(f"Could not read portal listing files: {exc}") from None

    if not isinstance(info, dict) or info.get("name") != MOD_NAME:
        raise PortalError("info.json does not identify this mod")
    for field in ("title", "description"):
        if not isinstance(info.get(field), str) or not info[field].strip():
            raise PortalError(f"info.json is missing a valid {field}")
    if not description or not faq:
        raise PortalError("The portal description and FAQ must not be empty")

    if not isinstance(metadata, dict):
        raise PortalError("portal/metadata.json must contain a JSON object")
    allowed = {"category", "tags", "license", "homepage", "source_url"}
    unknown = set(metadata) - allowed
    if unknown:
        raise PortalError(f"Unsupported portal metadata fields: {', '.join(sorted(unknown))}")

    for field in ("category", "license"):
        if not isinstance(metadata.get(field), str) or not metadata[field].strip():
            raise PortalError(f"portal/metadata.json is missing a valid {field}")

    for field in ("homepage", "source_url"):
        value = metadata.get(field)
        if value is not None:
            parsed = urllib.parse.urlparse(value) if isinstance(value, str) else None
            if parsed is None or parsed.scheme != "https" or not parsed.netloc:
                raise PortalError(f"{field} must be an HTTPS URL")

    tags = metadata.get("tags", [])
    if not isinstance(tags, list) or any(not isinstance(tag, str) or not tag.strip() for tag in tags):
        raise PortalError("tags must be a list of non-empty strings")

    fields = [
        ("mod", MOD_NAME),
        ("title", info["title"].strip()),
        ("summary", info["description"].strip()),
        ("description", description),
        ("faq", faq),
    ]
    for name, value in metadata.items():
        if name == "tags":
            fields.extend((name, tag.strip()) for tag in value)
        else:
            fields.append((name, value.strip()))
    return fields


def multipart_body(fields: list[tuple[str, str]]) -> tuple[str, bytes]:
    boundary = "factorio-game-time-display-" + secrets.token_hex(16)
    chunks: list[bytes] = []
    for name, value in fields:
        if any(char in name for char in '"\r\n'):
            raise PortalError("Invalid multipart field name")
        chunks.extend(
            [
                f"--{boundary}\r\n".encode("ascii"),
                f'Content-Disposition: form-data; name="{name}"\r\n\r\n'.encode("ascii"),
                value.encode("utf-8"),
                b"\r\n",
            ]
        )
    chunks.append(f"--{boundary}--\r\n".encode("ascii"))
    return boundary, b"".join(chunks)


def apply_update(fields: list[tuple[str, str]], api_key: str) -> None:
    endpoint = f"{MOD_PORTAL}/api/v2/mods/edit_details"
    if urllib.parse.urlparse(endpoint).hostname != "mods.factorio.com":
        raise PortalError("Refusing to send the API key outside the Mod Portal")

    boundary, body = multipart_body(fields)
    request = Request(
        endpoint,
        data=body,
        headers={
            "Accept": "application/json",
            "Authorization": f"Bearer {api_key}",
            "Content-Type": f"multipart/form-data; boundary={boundary}",
            "User-Agent": USER_AGENT,
        },
        method="POST",
    )

    try:
        with build_opener(NoRedirect()).open(request, timeout=60) as response:
            payload = json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        raise PortalError(f"Mod Portal information update failed: HTTP {exc.code}") from None
    except (urllib.error.URLError, TimeoutError):
        raise PortalError("Could not contact the Factorio Mod Portal") from None
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise PortalError("Mod Portal returned an invalid response") from None

    if not isinstance(payload, dict) or payload.get("success") is not True:
        raise PortalError("Mod Portal did not confirm the information update")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--apply",
        action="store_true",
        help="publish the listing information (default: preview only)",
    )
    args = parser.parse_args()

    try:
        fields = build_fields()
        if not args.apply:
            print(json.dumps(fields, indent=2, ensure_ascii=False))
            print("Preview only: no Mod Portal changes made")
            return 0

        api_key = os.environ.get(API_KEY_ENV, "").strip()
        if not api_key:
            raise PortalError(f"Missing GitHub Actions secret {API_KEY_ENV} (requires ModPortal: Edit Mods)")
        apply_update(fields, api_key)
        print(f"Updated the Factorio Mod Portal information for {MOD_NAME}")
        return 0
    except (PortalError, OSError, ValueError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
