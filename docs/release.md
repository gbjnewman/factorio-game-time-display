# Release procedure

## Two separate manual operations

This repository has two distinct workflows:

- **Publish Mod Portal Release** publishes a new mod version to the Factorio Mod Portal and creates the matching GitHub Release.
- **Update Mod Portal Information** updates the existing listing description, FAQ and metadata. It does not publish a new mod version.

Neither workflow runs automatically on a normal push to `main`. Both are manually dispatched and are restricted to `main`.

## Publish a mod version

The release workflow is `.github/workflows/publish-release.yml`, displayed in GitHub Actions as **Publish Mod Portal Release**.

### Before starting

- Merge the changes intended for the release into `main`.
- Review the current `info.json`, `changelog.txt` and release history.
- Check that the required GitHub Actions secret `FACTORIO_MOD_PORTAL_UPLOAD_API_KEY` is configured. Never put its value in the repository or logs.
- Confirm that the release is intended to be published publicly. Starting this workflow can ultimately publish to the Factorio Mod Portal and create a GitHub Release.

Do not manually create a ZIP and upload a different artifact. The workflow publishes the exact ZIP produced by its successful CI run.

### Run the workflow

1. Open the repository's **Actions** tab.
2. Select **Publish Mod Portal Release**.
3. Run it against the `main` branch.
4. Choose the version selection: `auto`, `patch`, `minor` or `major`.
5. Start the workflow and monitor the run to completion.

The workflow calls `tools/prepare_release.py` to select or resume a candidate version and generate the matching Factorio changelog section. The initial release-history fallback is recorded in `release-baseline.json`; subsequent history is resolved from version tags.

The changelog generator considers commits affecting shipped mod paths only: `control.lua`, `data.lua`, the optional `data-updates.lua` and `data-final-fixes.lua` stage files, `settings.lua`, the optional `settings-updates.lua` and `settings-final-fixes.lua` stage files, all of `runtime/`, `info.json`, graphics, locale, migrations and thumbnail. It excludes documentation, tests, development tools, workflows, Mod Portal listing sources and release-tracking files.

### Validation and publication safeguards

For a new candidate, the workflow:

1. Checks the Mod Portal upload credentials.
2. Creates or recovers the candidate release branch.
3. Dispatches CI against the exact candidate commit and waits for that run to pass.
4. Downloads the ZIP produced by that exact CI run.
5. Validates the ZIP and checks the candidate against the Mod Portal release history.
6. Creates or reuses a release pull request, then merges the tested candidate into protected `main`.
7. Verifies that the merged tree is identical to the tested candidate.
8. Publishes the tested ZIP to the Factorio Mod Portal and creates the matching GitHub Release.
9. Removes the temporary release branch and records a workflow summary.

The workflow includes recovery logic for a previously prepared or already completed release. If it fails, inspect the failed step and existing release state before starting another version. Do not create a second candidate to work around an unresolved failure.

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
- Do not bypass the workflow's CI, package, checksum or release-history validation.
- Do not replace the CI-produced ZIP with a locally rebuilt archive.
- Keep the version in `info.json`, the newest `changelog.txt` section, the Factorio Mod Portal and the GitHub Release aligned.
- Treat a failed or interrupted release as a recovery task. Inspect the candidate branch, workflow run and Mod Portal state before retrying.
