# Game Time Display

[![CI](https://github.com/gbjnewman/factorio-game-time-display/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/gbjnewman/factorio-game-time-display/actions/workflows/ci.yml)

A lightweight elapsed-time display for Factorio 2.1.

## Features

- Displays elapsed in-game time, measured using game ticks.
- Updates once every 60 ticks.
- Choose Floating or Docked in the per-player **Display mode** mod setting.
- The native shortcut-bar icon also switches between Floating and Docked, and stays synchronized with the mod setting.
- The docked time button is display-only; it does not switch modes when clicked.
- The top-left mod GUI button is removed completely while the clock is floating.
- The shortcut's enabled/disabled availability is managed through Factorio's shortcut bar configuration.
- Disabling the shortcut in that configuration does not hide the clock or change its current layout.
- Drag the floating clock to move it.
- Right-click the floating clock to reset its position.
- Remembers the selected layout and floating position.
- Configure the initial floating position through per-player mod settings.

The shortcut's toggle state indicates whether the clock is docked. The clock can be hidden or shown using the **Show game time display** option in the per-player mod settings. Hiding the clock preserves the selected layout and floating position.

## Origins and credits

This mod is based on [Playtime+](https://github.com/mazmot-is/factorio-mod-playtime-plus) by Mazmot.

Playtime+ was based on [Playtime](https://mods.factorio.com/mod/playtime) by thuejk.

This is an independently maintained fork and is not affiliated with or endorsed by the original authors.

## Licence

MIT. See [LICENSE](LICENSE).

## Development

CI checks Lua 5.2 syntax, metadata, assets, localisation, the Factorio changelog format, release-automation unit tests and ZIP packaging. It also runs the mod inside the official Factorio 2.1.25 headless engine using a separate runtime-test scenario.

The runtime scenario checks floating and docked layouts, visibility settings, shortcut switching, saved position, the 60-tick clock update and GUI creation. It profiles the recurring update function in both layouts. Profiling results are informational rather than pass/fail thresholds because execution time varies between CI machines.

The runtime test harness is kept outside the release ZIP. Its test-only remote interface is registered only when the CI test mod is active. The headless tests validate Factorio's runtime API and GUI element state; visual rendering, mouse dragging and actual screen-resolution changes still require in-game testing.

Run python scripts/validate_mod.py to validate the mod and build a local ZIP in dist/. Run python scripts/run_factorio_runtime_tests.py on Linux to download the pinned headless engine and execute the runtime tests.

## Releases

Releases are prepared through **GitHub Actions → Prepare Mod Portal Release**.

1. Run the workflow on main and select **Auto**, **Patch**, **Minor** or **Major**.
2. The workflow updates info.json, generates a Factorio-format changelog.txt from commit subjects since the previous release, validates the resulting release ZIP, and creates a release pull request. Descriptive commit subjects produce useful changelog entries.
3. The exact release commit is tested by CI, including the Factorio headless runtime tests.
4. Merge the release pull request. The main-branch CI run validates the merge commit. A separate publishing workflow then uploads that exact validated ZIP to the Factorio Mod Portal and creates a matching GitHub Release and version tag.

**Auto** publishes an existing untagged info.json version first. Once that version has a release tag, Auto increments the patch number on subsequent releases. Patch, Minor and Major explicitly select the version increment.

The workflow requires a repository Actions secret named **FACTORIO_MOD_PORTAL_UPLOAD_API_KEY**, created at [factorio.com/profile](https://factorio.com/profile) with the **ModPortal: Upload Mods** permission. See the [Mod Upload API documentation](https://wiki.factorio.com/Mod_upload_API). The workflow verifies the key against the Mod Portal and checks that the portal's latest version matches the last GitHub release tag before preparing a release. Missing permissions, duplicate versions or out-of-sync release history are caught before a release PR is created.

The upload is checksum-verified and idempotent: retrying a release with the same version and ZIP is safe; an existing version with different ZIP contents is rejected. Release-list and SHA-1 verification use Factorio's unauthenticated mod-browsing API, which Factorio classifies as internal; if that read API changes, publishing fails closed rather than uploading blindly. Failed validation or runtime tests prevent publication. No manual version edits, changelog edits, ZIP uploads or Mod Portal release creation are part of the normal process.
