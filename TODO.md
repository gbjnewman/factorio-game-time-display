# TODO — Adopt the Factorio Mod Template Structure

## Objective

Bring this repository into alignment with [factorio-mod-template](https://github.com/gbjnewman/factorio-mod-template) in small, independently reviewable steps.

This is a structural refactor, not a feature change. Preserve the existing mod's behaviour, save compatibility, release automation and Mod Portal integration. Do not replace working project-specific capabilities merely to make the directory tree look identical to the template.

## Execution rules

- Complete **one block at a time**. Each block should be a separate pull request.
- Do not start the next block until the current block is merged and its required checks pass.
- Keep each block narrowly scoped. Avoid combining file moves, behaviour changes and unrelated cleanup.
- Keep Factorio's recognised root entry points (`control.lua`, `data.lua`, `settings.lua`, and any later stage files) at the repository root.
- Preserve the current mod name, setting names, shortcut name, GUI element names, persistent storage shape and legacy-save handling.
- Do not weaken or remove existing CI checks to make a refactor pass. Report genuine failures.
- Update this TODO as blocks are completed; remove stale tasks rather than leaving them marked as pending.
- Do not publish a Mod Portal or GitHub release as part of this refactor.

## Existing project capabilities to preserve

The current repository already has more project-specific infrastructure than the generic template. Retain it unless a separate, evidence-based decision justifies a change.

- **Runtime behaviour:** floating and docked clocks, dragging, position reset and persistence, resolution-change repositioning, show/hide setting, shortcut toggling and legacy GUI cleanup.
- **Save compatibility:** runtime state currently lives under `storage.ptplus`, keyed by player name. Configuration handling migrates the older `player_state.mode` value into the display-mode setting.
- **Runtime integration tests:** `tests/factorio-game-time-display-tests` is a separate Factorio test mod/scenario. The runtime test runner installs the actual headless Factorio engine and exercises the mod.
- **CI:** validates workflow YAML and embedded shell syntax, checks Lua 5.2 syntax, runs Python unit tests, validates metadata/assets/localisation, builds the mod ZIP, runs Factorio headless tests and uploads artifacts.
- **Release automation:** `publish-release.yml` is manually dispatched and prepares/resumes a release, runs CI against the exact candidate, retrieves the tested artifact, merges the tested release and publishes it. Preserve its safeguards.
- **Mod Portal listing:** `portal-info.yml` and `portal/` hold a separate manual listing-update workflow and its source content.
- **Release baseline:** retain `release-baseline.json` and its role in release version checks.
- **Project identity and assets:** retain the MIT licence, attribution, thumbnail, graphics and localisation.

## Audited starting point (before the migration)

The following reflects the repository tree and source inspected before this plan was written:

- `control.lua` is the runtime entry point and currently contains most runtime behaviour, event registration and the test-only remote interface.
- `constants.lua` defines shared values as globals and is loaded by `control.lua`.
- `data.lua` and `settings.lua` are already at the correct Factorio root level.
- Five Python developer utilities currently live in `scripts/`: `prepare_release.py`, `publish_mod.py`, `run_factorio_runtime_tests.py`, `update_mod_portal_info.py` and `validate_mod.py`.
- `setup-dev-link.bat` is also a development utility at the repository root.
- `validate_mod.py` currently owns both project-specific validation and ZIP construction. It checks required files, asset references, localisation, runtime cadence and changelog structure.
- `prepare_release.py` has a `RELEASE_PATHS` list used to decide which source changes belong in player-facing release notes.
- The CI and release workflows contain direct references to the current `scripts/` paths.
- Python tests import utilities from `scripts/`; the headless runner expects the test mod at its current `tests/` path.
- There is not yet an `AGENTS.md`, `TODO.md`, `.modfiles` manifest or project `docs/` directory.

## Migration blocks

### Block 1 — Establish project guidance and documentation

**Status: Complete — merged in [PR #11](https://github.com/gbjnewman/factorio-game-time-display/pull/11).**

- Added project-specific `AGENTS.md` and the architecture, development and release guides.
- Updated the README and extended `.gitignore`.
- Added `.editorconfig`, `.gitattributes`, a pull-request template and Dependabot configuration.
- The documentation-only change passed the full CI workflow, including Factorio headless runtime tests.

### Block 2 — Define the published package boundary

**Status: Complete — merged in [PR #12](https://github.com/gbjnewman/factorio-game-time-display/pull/12).**

**Scope**

- Add the template-style `.modfiles` allowlist.
- Make the existing `validate_mod.py` package builder use or validate against that explicit allowlist.
- Retain its existing project-specific checks for required files, referenced graphics, localisation, runtime cadence and changelog validity.
- Keep the current ZIP filename, top-level directory and metadata contract.
- Add focused tests proving that the package contains the required game files and assets while excluding development files.

**Packaging decisions**

- Include the Factorio root entry points, `LICENSE`, `thumbnail.png`, `changelog.txt`, `graphics/` and `locale/`.
- Allow the future `runtime/` directory in the manifest before runtime modules are moved.
- Keep `tests/`, `docs/`, `tools/`, `.github/`, `portal/`, `release-baseline.json`, `README.md`, `AGENTS.md` and `TODO.md` out of the published mod ZIP.
- Do not add the template's generic `package_mod.py` as a second packager. Preserve one authoritative project-specific validation and packaging path.

**Acceptance**

- The generated ZIP contains exactly the intended mod payload.
- The existing headless test runner can still install and run the packaged mod.
- Existing metadata, asset and localisation validation remains active.

### Block 3 — Move developer utilities into `tools/`

**Status: Complete — merged in [PR #13](https://github.com/gbjnewman/factorio-game-time-display/pull/13); full CI passed, including Factorio headless runtime tests.** The five Python utilities and Windows development-link script are under `tools/`; workflows, tests and documentation use the new paths.

**Scope**

- Move the five Python utilities from `scripts/` into `tools/`.
- Move `setup-dev-link.bat` into `tools/`, adjusting its path handling if necessary so its existing use remains reliable.
- Update every affected workflow command in `.github/workflows/ci.yml`, `portal-info.yml` and `publish-release.yml`.
- Update Python test import paths and any internal script references.
- Update documentation and the package manifest as required.

**Do not**

- Rewrite release logic, change command-line arguments, rename secrets or change workflow triggers.
- Combine the move with unrelated Python cleanup.

**Acceptance**

- All Python unit tests pass.
- Workflow YAML and embedded shell validation pass.
- CI still runs the same validation, packaging and headless runtime checks.
- The manual release and Mod Portal information workflows still reference valid tool paths. Do not trigger a live publication to test them.

### Block 4 — Introduce the runtime module foundation

**Status: Complete — merged in [PR #14](https://github.com/gbjnewman/factorio-game-time-display/pull/14); full CI passed, including Factorio headless runtime tests.**

**Scope**

- Create `runtime/` and move `constants.lua` to `runtime/constants.lua`.
- Replace the current global constant assignments with a returned constants table and consume it through a local `require` in `control.lua`.
- Keep every existing constant value and Factorio prototype/GUI/setting name unchanged.
- Update `.modfiles`, `validate_mod.py` required-file checks and `prepare_release.py` release paths for the new location.

**Acceptance**

- No new globals are introduced for constants.
- Lua 5.2 syntax validation and the complete Factorio headless runtime suite pass.
- The packaged ZIP contains the new runtime module and no obsolete root `constants.lua`.

### Block 5 — Extract persistent player state and setting access

**Status: Complete — merged in [PR #15](https://github.com/gbjnewman/factorio-game-time-display/pull/15); full CI passed, including Factorio headless runtime tests.**

**Scope**

- Move the cohesive player-state and display-setting helpers from `control.lua` into `runtime/state.lua`.
- Give the module a small explicit interface; avoid exposing mutable internals unnecessarily.
- Keep the existing `storage.ptplus` data shape and player-name keys.
- Preserve the configuration-change migration from the legacy `player_state.mode` value into the display-mode setting.
- Keep setting names and default behaviour unchanged.

**Acceptance**

- Existing saves retain their floating/docked selection and saved positions.
- New players and returning players initialise correctly.
- The headless runtime suite passes, including configuration-change coverage where available.
- No storage migration is introduced unless the data shape genuinely needs to change.

### Block 6 — Extract clock and GUI responsibilities

**Status: Complete — merged in [PR #16](https://github.com/gbjnewman/factorio-game-time-display/pull/16); full CI passed, including 59 Factorio headless runtime assertions.**

**Scope**

- Move clock caption/update logic and the floating/docked GUI lifecycle into `runtime/gui.lua`, which owns the shared `mod-gui` dependency and the presentation-specific operations.
- Include GUI creation/destruction, docked button handling, position save/reset, snapping and resolution-change repositioning.
- Make helper functions such as `calc_width` local to the responsible module rather than global.
- Keep `control.lua` focused on composing runtime modules; delegate event registration to `runtime/events.lua`.

**Do not**

- Change layout, dimensions, interaction semantics, update cadence or position-buffering behaviour.
- Split the implementation into one-file-per-function modules.

**Acceptance**

- Floating and docked modes behave exactly as before.
- Dragging, right-click reset, saved position, resolution changes, show/hide and shortcut state are covered by the existing headless suite.
- No every-tick clock update is introduced.

### Block 7 — Separate event handling from the root entry point

**Status: Complete — merged in [PR #17](https://github.com/gbjnewman/factorio-game-time-display/pull/17); full CI passed, including 59 Factorio headless runtime assertions.**

**Scope**

- Move event handlers and their registrations into `runtime/events.lua`.
- Keep root `control.lua` as the Factorio-loaded composition entry point.
- Keep initialisation and configuration-change registration explicit and easy to locate.
- Update `validate_mod.py` so its runtime-cadence guard checks the module that now owns event registration.

**Preserve**

- The 60-tick clock refresh.
- The hourly floating-window position maintenance.
- Existing event coverage for shortcuts, GUI interactions, resolution changes, player creation/joining and runtime setting changes.
- The absence of an every-tick handler.

**Acceptance**

- The cadence validator checks the actual registration location and still rejects an accidental every-tick clock handler.
- The full headless runtime suite passes.
- Root entry points remain in the Factorio-required locations.

### Block 8 — Isolate the test-only remote interface

**Status: CI passed — awaiting merge in [PR #18](https://github.com/gbjnewman/factorio-game-time-display/pull/18).**

**Scope**

- Move the CI-only remote interface and its test helper functions into `runtime/test_interface.lua`.
- Load/register it only when `factorio-game-time-display-tests` is active.
- Preserve the existing remote interface name and method contract used by the scenario.
- Keep profiler/test hooks out of normal gameplay.

**Acceptance**

- The Factorio test scenario still exercises the same behaviours and performance paths.
- Normal gameplay does not register the test interface.
- The complete headless runtime suite passes.

### Block 9 — Reconcile release tracking, CI and final documentation

**Scope**

- Review `prepare_release.py`'s `RELEASE_PATHS` so changes under `runtime/` are included in player-facing release notes and development-only changes are not.
- Review `tools/validate_mod.py`, `.modfiles` and all CI workflow paths for stale references to the old root `constants.lua` path or developer-tool paths.
- Update architecture/development/release documentation to match the final structure.
- Add `tests/README.md` explaining the distinction between Python unit tests and the Factorio headless integration scenario.
- Keep `portal/`, `release-baseline.json`, the Mod Portal workflow and the existing release workflow in their appropriate project-specific locations.
- Remove obsolete files and references only after confirming they are no longer used.

**Final verification**

- Run the complete existing CI workflow, including Factorio headless runtime tests.
- Inspect the generated ZIP and confirm it contains the intended game payload only.
- Confirm the release workflow still validates and publishes the exact CI-produced artifact; do not perform a live release as part of this block.
- Smoke-test floating/docked switching, hiding/showing, position persistence, reset, resolution changes and save/load in game.
- Confirm no setting, storage-key, GUI-name or prototype-name changes were introduced by the refactor.

**Acceptance**

- The repository follows the useful parts of the new template without losing Game Time Display's stronger project-specific capabilities.
- All checks pass and documentation reflects the resulting implementation.
- Mark this migration complete and remove this migration plan's completed checklist items.

## Deliberate non-goals

- Do not create empty `prototypes/` or `compat/` directories merely to match the template. The current mod does not need either structure yet.
- Do not move Factorio's root entry points into a `src/` directory.
- Do not replace the headless Factorio integration suite with syntax-only tests.
- Do not replace the current release automation with a generic release workflow.
- Do not refactor gameplay logic, redesign the GUI or add features during this structural migration.
