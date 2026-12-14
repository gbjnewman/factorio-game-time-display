# Instructions for AI coding agents

## Start here

Before changing anything, read:

1. `README.md`
2. `docs/architecture.md`
3. `docs/development.md`
4. `docs/release.md`
5. `docs/TODO.md`
6. The relevant source files and current tests

Use the repository as the source of truth. Do not assume that a previous conversation, a generated plan or a stale TODO entry describes the current implementation.

## Project constraints

- This is a Factorio 2.1 mod. Check `info.json` for the actual compatibility target and dependencies; the current dependency is `base >= 2.1.2`.
- Factorio's Lua environment is based on Lua 5.2. Do not introduce syntax or standard-library calls that require a newer Lua version.
- Keep Factorio-recognised entry points such as `info.json`, `control.lua`, `data.lua` and `settings.lua` at the repository root.
- Keep player-facing text in `locale/en/default.cfg`. Do not hardcode UI text in Lua when it should be translated.
- Preserve save compatibility. Runtime state currently lives under `storage.ptplus`, keyed by player name. The saved floating-window position uses `loc1` and `loc2`; configuration-change handling also migrates the legacy `player_state.mode` value into the display-mode setting.
- Treat the existing setting names, shortcut name, GUI element names, storage keys and legacy GUI cleanup as compatibility contracts. Rename or change them only with an explicit, tested migration.
- Shared runtime identifiers and layout values live in `runtime/constants.lua`. Persistent player state and display-setting access live in `runtime/state.lua`; floating/docked clock presentation and GUI lifecycle live in `runtime/gui.lua`; production event handlers and their registrations live in `runtime/events.lua`; the CI-only remote interface lives in `runtime/test_interface.lua` and is loaded only when the dedicated test mod is active. Keep the existing storage namespace, player-name keys, position fields, setting identifiers, GUI names, event coverage and layout behaviour stable. Track any future runtime restructuring or outstanding verification in `docs/TODO.md`.
- The clock refreshes on a 60-tick schedule. Floating-window position maintenance runs hourly. `tools/validate_mod.py` checks the registrations in `runtime/events.lua`; do not introduce per-tick work for the production mod's clock.
- The test scenario has its own `on_tick` handler. That is test-harness code, not a production clock update.
- The remote interface `game-time-display-test` is implemented in `runtime/test_interface.lua` and loaded/registered only when the dedicated `factorio-game-time-display-tests` mod is active. Keep test helpers and profiler hooks out of normal gameplay.
- Keep development tools, tests and documentation out of the published ZIP. The `.modfiles` manifest is the authoritative package allowlist; `tools/validate_mod.py` validates it and builds the ZIP. Developer utilities live under `tools/`.
- Preserve the existing Factorio headless integration tests, custom package validation, manually dispatched release workflow and Mod Portal listing workflow. Release versions and player-facing changelog entries are prepared in `info.json` and `changelog.txt` before the manual workflow is run; the workflow must never edit the repository or create release branches or pull requests.
- Do not publish a Mod Portal release or change repository settings without explicit authorisation.

## Engineering approach

- Prefer the smallest correct change that solves the stated problem.
- Understand the existing design before proposing a new abstraction or moving files.
- Keep responsibilities cohesive. Split a module only when there is a real, understandable responsibility boundary; do not split code to meet an arbitrary file-size target.
- Avoid speculative frameworks, unnecessary dependencies, duplicate configuration and premature generalisation.
- Prefer local variables and explicit module interfaces. Avoid adding globals.
- Consider multiplayer, save/load, configuration changes, GUI element validity and Factorio API restrictions when relevant.
- Do not change gameplay behaviour as part of a structural refactor.
- Do not add tests merely to increase test count. Cover meaningful behaviour and likely regressions.
- Do not weaken, skip or fake a failing check. Report failures and their actual cause.

## Workflow

1. Establish the current repository state and inspect relevant code and tests.
2. State material assumptions and risks before making consequential changes.
3. Make one coherent change at a time.
4. Run focused checks, then the existing CI-equivalent checks when practical.
5. Inspect the final diff and confirm that the published package still contains the intended files.
6. Report exactly what changed, what was tested, what failed and what remains.

Do not claim that CI, Factorio runtime tests or an in-game test passed unless the corresponding result was actually observed.

The template-structure changes are complete; the remaining manual in-game smoke check is tracked in `docs/TODO.md`. For future structural work, record a narrow scope in `docs/TODO.md` and use a separate pull request for each independently reviewable block. Do not begin a dependent block until the current one is merged and its required checks pass.

Do not silently hand work to another agent or service. Keep the user informed about the tools and execution path when that affects responsibility or verification.

## Documentation and TODO

- Update documentation when implementation or established project decisions change.
- Keep `docs/TODO.md` current. Remove completed items; do not leave stale work marked as pending.
- Record durable design decisions and their reasons. Do not document guesses as facts.
- Keep documentation concise and useful to the next maintainer.
