# Release procedure

## Publish a mod version

Release preparation is part of normal development work, not a GitHub Actions job.

Before a release is run, the intended changes must already be committed to `main`:

- `info.json` contains the new version.
- The newest section in `changelog.txt` has the same version and a reviewed, player-facing summary.
- `README.md` and the Mod Portal listing sources under `portal/` are updated when the user-facing features or listing information have changed.
- CI has completed successfully for the exact commit on `main`.

The release workflow does not select or increment versions, generate changelog entries, edit files, create branches or open pull requests.

### Run the release

1. Open the repository's **Actions** tab.
2. Select **Release**.
3. Run it against the `main` branch.
4. Enter the exact version already present in `info.json` and the newest `changelog.txt` section.
5. Start the workflow and monitor it to completion.

The workflow checks that the selected version matches both files and that the latest push-triggered **CI** run for the exact `main` commit completed successfully. It then builds the package from that checked-out commit, validates the ZIP and publishes it to the Factorio Mod Portal and GitHub Releases.

The workflow is manual-only. A normal push or merge never publishes a release.

### What the workflow does

1. Checks out the exact `main` commit selected when the workflow was started.
2. Confirms the requested version matches `info.json` and the newest changelog entry.
3. Requires a successful push-triggered CI run for that exact commit.
4. Builds the ZIP with `tools/validate_mod.py` using the repository's `.modfiles` allowlist.
5. `tools/publish_mod.py` validates the ZIP and changelog, checks the Mod Portal's current release history and checksum, uploads the ZIP, and creates the matching GitHub Release and `v<version>` tag using the changelog as release notes.

It does not modify Git, push commits, create release branches, create pull requests, merge anything or dispatch another CI run.

### Publication safeguards

- The requested version must be a three-part version such as `1.2.3`, and must match both committed metadata files.
- CI must have passed for the exact commit being released. A passing pull-request run or a passing run for a different commit is not sufficient.
- The Mod Portal's current release history is checked before upload. An older or conflicting version is rejected.
- If the Mod Portal already contains the same version and identical ZIP checksum, the upload is skipped. If the same version exists with different ZIP bytes, publication stops.
- If the GitHub tag already exists, it must point to the same commit. Existing GitHub Release assets are checksum-checked before a retry is accepted.
- The release action requires the `FACTORIO_MOD_PORTAL_UPLOAD_API_KEY` repository secret with **ModPortal: Upload Mods** permission. GitHub Releases use the workflow's built-in token.

If publication fails, inspect the failed step and the existing Mod Portal/GitHub release state before retrying. Re-run the same version against the same commit after resolving the cause; do not bump the version to work around a partial release.

## Update the existing Mod Portal listing

The listing workflow is `.github/workflows/portal-info.yml`, displayed as **Update Mod Portal Information**.

It reads:

- `info.json` for the mod title and summary.
- `portal/description.md` for the listing description.
- `portal/faq.md` for the FAQ.
- `portal/metadata.json` for category, tags, licence and optional URLs.

To run it:

1. Open **Actions** and select **Update Mod Portal Information**.
2. Run it against `main`.
3. Choose the `apply` input.

The `apply` input defaults to `true`, which applies the listing update. Uncheck it for a preview-only run. The workflow uses the `FACTORIO_MOD_PORTAL_UPLOAD_API_KEY` secret. It does not change the mod version or upload a new mod ZIP.

## Important release rules

- Do not publish without explicit authorisation.
- Do not bypass CI, package, checksum or release-history validation.
- Keep the version in `info.json`, the newest `changelog.txt` section, the Factorio Mod Portal and the GitHub Release aligned.
- Keep player-facing changelog entries concise and describe actual player-visible changes; do not derive them mechanically from commit subjects.
- Treat a failed or interrupted release as a recovery task. Inspect the existing publication state before retrying.
