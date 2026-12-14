# Development

## Requirements

- Factorio 2.1.2 or later for the declared `base >= 2.1.2` dependency and Factorio 2.1 compatibility target.
- Lua 5.2 tooling for syntax validation. Use `luac5.2`, not a newer Lua compiler as the only check.
- Python 3.10 or newer for the development and release utilities.
- Git for normal repository work.
- A Linux environment for the headless integration runner. CI uses `ubuntu-latest`; the runner downloads the Linux 64-bit Factorio headless archive and extracts it with `tar`.

The headless runner downloads the pinned official Factorio 2.1.25 archive and verifies its SHA-256 checksum before running it. Network access is required for the first download.

## Repository layout

- Factorio entry points and metadata are at the repository root.
- `graphics/` and `locale/` contain player-facing assets and localisation selected for the package by `.modfiles`.
- `.modfiles` is the authoritative allowlist for files included in the published Factorio ZIP. Required patterns must match at least one file; prefix a pattern with `?` when it is optional. It includes the current root game files, the required `runtime/constants.lua`, `runtime/state.lua`, `runtime/gui.lua`, `runtime/events.lua` and `runtime/test_interface.lua` modules, graphics, locale `.cfg` files, optional Factorio migration scripts and optional additional `runtime/**/*.lua` modules. Development files such as `tools/`, `tests/`, `docs/`, `.github/` and `portal/` are excluded by omission.
- `portal/` contains the Mod Portal listing source.
- `runtime/` contains shipped runtime Lua modules. `runtime/constants.lua` exports shared identifiers and layout values; `runtime/state.lua` owns persistent player state and per-player display-setting access; `runtime/gui.lua` owns clock formatting, GUI lifecycle and position handling; `runtime/events.lua` owns production event handlers and registrations; `runtime/test_interface.lua` owns CI-only test helpers and is loaded only when the dedicated test mod is active.
- `tools/` contains development-only Python utilities and the Windows development-link setup script.
- `tests/test_*.py` contains Python unit tests.
- `tests/factorio-game-time-display-tests/` is a separate Factorio test mod and scenario.
- `tests/README.md` explains both test layers, their commands and the headless runner's isolated work-directory requirements.
- `.github/workflows/` contains CI, the manual release workflow and the separate manual Mod Portal listing workflow.

## Local checks

Run commands from the repository root.

### 1. Check Lua 5.2 syntax

On Linux or WSL:

```bash
find . -type f -name '*.lua' -not -path './.git/*' -print0 | xargs -0 -r -n 1 luac5.2 -p
```

This checks the production mod and the test scenario. It does not prove that Factorio API calls or prototypes behave correctly.

### 2. Run Python unit tests

```bash
python3 -m unittest discover -s tests -p 'test_*.py' -v
```

These tests cover package-manifest boundaries, manual release validation and publication safeguards, Mod Portal listing-field construction and the production clock's scheduled cadence. They do not replace the in-engine runtime tests. See [the test guide](../tests/README.md) for the full distinction.

### 3. Validate and package the mod

```bash
python3 tools/validate_mod.py --package-dir dist
```

The validator checks `info.json`, required files, the `.modfiles` manifest, packaged Lua asset references, localisation references, the production clock's update cadence in `runtime/events.lua` and `changelog.txt`. The manifest is used to select the package contents, and the validator compares the completed ZIP's exact file set with that selection. It then writes the ZIP to `dist/`, using the mod name and version from `info.json`.

Inspect the generated archive when changing packaging, assets or files required by Factorio. The ZIP should have one top-level directory named `factorio-game-time-display_<version>`.

### 4. Run Factorio headless integration tests

Run this after the package has been built:

```bash
python3 tools/run_factorio_runtime_tests.py
```

The runner installs the validated ZIP into an isolated temporary Factorio mods directory, adds the test mod from `tests/factorio-game-time-display-tests/`, downloads the pinned Factorio 2.1.25 headless Linux build, verifies its SHA-256 checksum and runs the `runtime-tests` scenario.

The runner deletes and recreates its dedicated work directory before execution. By default this is `factorio-game-time-display-runtime-tests` under the system temporary directory. If setting `FACTORIO_TEST_WORKDIR`, use a dedicated directory with that exact final directory name; never point it at the repository, home directory or any directory containing unrelated files. CI sets this variable to a dedicated runner temporary path.

The scenario checks new-player initialisation, returning-player reinitialisation, floating and docked displays, settings, shortcut state, saved position, right-click reset, resolution-change repositioning, legacy layout migration during a configuration change, visibility changes, the 60-tick clock update and update-timer profiling. See [the test guide](../tests/README.md) for the complete test-layer overview. The runner writes the Factorio log inside its work directory.

## In-game development

On Windows, `tools/setup-dev-link.bat` creates a directory junction from `%USERPROFILE%\factorio-dev\mods\factorio-game-time-display` to the repository checkout. It expects a Factorio development installation at `%USERPROFILE%\factorio-dev`, including its executable and mods directory. It refuses to overwrite an existing destination.

When testing a change in game, check the affected behaviour and, where relevant:

- Switch between floating and docked layouts using both the setting and shortcut.
- Drag the floating clock, verify screen-edge positioning and right-click to reset.
- Hide and restore the clock without losing the selected layout.
- Change the default X/Y position settings.
- Change display resolution and verify the floating position is retained sensibly.
- Save and reload a game to check persistent state.

Use Factorio's log and the first meaningful error when diagnosing failures. A successful syntax check alone is not evidence that runtime behaviour is correct.

## CI

The `CI` workflow runs on pushes to `main` and `dev`, pull requests targeting `main`, and manual dispatch. Its validation job:

1. Parses all workflow YAML files and checks embedded Bash commands.
2. Checks all Lua files with Lua 5.2.
3. Runs the Python unit tests.
4. Validates metadata, assets, localisation, runtime cadence and changelog, then builds the mod ZIP.
5. Runs the Factorio headless runtime scenario.
6. Uploads the runtime log and validated ZIP as workflow artifacts.

The release-publisher package validation step is additionally enabled for a manually dispatched CI run from `main` or a `release/*` branch. CI does not publish a Mod Portal release.
