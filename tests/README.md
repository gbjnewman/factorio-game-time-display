# Tests

This repository has two complementary test layers. CI runs both; neither replaces the other.

## Python unit tests

Run from the repository root:

```bash
python3 -m unittest discover -s tests -p 'test_*.py' -v
```

These tests are fast and do not start Factorio. They cover:

- The `.modfiles` package allowlist and exact ZIP contents.
- Manual release version/changelog validation, package validation and publication safeguards.
- Mod Portal listing-field construction and input validation.
- The production clock's scheduled update cadence.

## Factorio headless integration tests

Run from the repository root after building the mod package:

```bash
python3 tools/validate_mod.py --package-dir dist
python3 tools/run_factorio_runtime_tests.py
```

The runner installs the validated ZIP into an isolated temporary Factorio installation, adds the separate test mod from `tests/factorio-game-time-display-tests/`, and runs its `runtime-tests` scenario in the official Factorio headless engine.

The runner recreates its dedicated work directory and downloads the pinned Factorio 2.1.25 Linux headless build on each execution, then verifies its SHA-256 checksum before running it. A network connection is required. The scenario runs for 300 ticks and exercises the actual game runtime, including:

- New-player initialisation and returning-player reinitialisation.
- Floating and docked clock creation and switching.
- Display settings, shortcut state and safe handling of global, unrelated and playerless runtime-setting events.
- Position persistence, right-click reset and resolution-change repositioning.
- Legacy display-mode migration during configuration change.
- Hide/show behaviour and the 60-tick clock refresh.
- The update-timer performance measurement.

The integration test mod is a separate harness and is not included in the published ZIP. The production mod's `runtime/test_interface.lua` module is packaged because the harness calls it, but the production entry point loads and registers it only while `factorio-game-time-display-tests` is active.

### Work directory safety

The runner deletes and recreates its dedicated work directory before execution. Its default is `factorio-game-time-display-runtime-tests` under the system temporary directory. If setting `FACTORIO_TEST_WORKDIR`, the final directory name must remain exactly `factorio-game-time-display-runtime-tests`. Never point it at the repository, your home directory or a directory containing unrelated files.

## CI

The `CI` workflow additionally validates workflow YAML and embedded shell syntax, checks every Lua file with Lua 5.2, validates metadata/assets/localisation, builds the package, validates the release ZIP, and uploads the runtime log and ZIP as artifacts. CI itself never publishes a release. The separate **Release** workflow is manually dispatched with the version already present in `info.json` and the newest `changelog.txt` section.
