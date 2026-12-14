# Game Time Display

Displays elapsed in-game time as a movable clock or as a button in Factorio's top-left mod GUI area.

## Features

- Display the clock in a movable window or dock it in the top-left mod GUI button area.
- Drag the floating clock to move it. Right-click it to reset its position.
- Switch between Floating and Docked using the shortcut-bar button or the **Display mode** setting.
- Show or hide the clock independently of its selected layout.
- Remembers the selected layout and floating position.
- Updates the displayed time once per second of game time.

## Settings

- **Show game time display** — show or hide the clock without changing its selected layout.
- **Display mode** — choose Floating or Docked.
- **Default x position** and **Default y position** — set the floating clock's starting and reset position.

## Repository layout

- `.github/workflows/` — CI, release publication and Mod Portal listing workflows.
- `graphics/` and `locale/` — player-facing assets and text shipped with the mod.
- `portal/` — source content for the Mod Portal listing.
- `.modfiles` — explicit allowlist of files shipped in the Factorio ZIP.
- `tools/` — development, validation, packaging and release utilities.
- `tests/` — Python unit tests and a separate Factorio headless runtime test mod; see [the test guide](tests/README.md) for how the two layers differ.
- `control.lua`, `data.lua`, `settings.lua` — Factorio root entry points; `runtime/` — modules for constants, persistent player state, clock GUI presentation, event handling and the conditionally loaded CI test interface.

Factorio-recognised entry points remain at the repository root. See [the architecture guide](docs/architecture.md) for the current implementation and save-compatibility details.

## Development

Development requirements and commands are documented in [docs/development.md](docs/development.md).

The main local checks are:

```bash
find . -type f -name '*.lua' -not -path './.git/*' -print0 | xargs -0 -r -n 1 luac5.2 -p
python3 -m unittest discover -s tests -p 'test_*.py' -v
python3 tools/validate_mod.py --package-dir dist
python3 tools/run_factorio_runtime_tests.py
```

The `.modfiles` manifest defines the published ZIP contents; development scripts, tests, documentation, GitHub workflows and Mod Portal source files are excluded. The validator checks that the ZIP matches the manifest exactly. The headless runtime runner downloads the pinned official Factorio 2.1.25 Linux build, verifies its checksum and runs the mod's dedicated test scenario. Run it after building the package.

## CI and releases

Pull requests targeting `main` and pushes to `main` or `dev` run CI. CI validates workflows and Lua syntax, runs Python tests, validates and packages the mod, runs Factorio headless runtime tests, and uploads the test log and package as artifacts.

Publishing is not triggered by a normal push. The two manual workflows are separate:

- **Release** — manually publishes the version already committed in `info.json` and `changelog.txt`. It requires successful CI for that exact `main` commit, rebuilds and validates the package, then publishes to the Factorio Mod Portal and creates the matching GitHub Release.
- **Update Mod Portal Information** — previews or applies changes to the existing listing description, FAQ and metadata without publishing a new mod version.

Read [docs/release.md](docs/release.md) before running either workflow. Both require the configured `FACTORIO_MOD_PORTAL_UPLOAD_API_KEY` secret for operations that contact the Mod Portal.

## Credits

Based on [Playtime+](https://github.com/mazmot-is/factorio-mod-playtime-plus) by Mazmot, which was based on [Playtime](https://mods.factorio.com/mod/playtime) by thuejk.

This is an independently maintained fork and is not affiliated with or endorsed by the original authors.

## Licence

MIT. See [LICENSE](LICENSE).
