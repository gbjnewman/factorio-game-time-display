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

CI checks Lua 5.2 syntax, mod metadata, graphics references, localisation keys and ZIP packaging. It also runs the mod inside the official Factorio 2.1.25 headless engine using a separate runtime-test scenario.

The runtime scenario checks floating and docked layouts, visibility settings, shortcut switching, saved position, the 60-tick clock update and GUI creation. It profiles the recurring update function in both layouts. Profiling results are informational rather than pass/fail thresholds because execution time varies between CI machines.

The runtime test harness is kept outside the release ZIP. Its test-only remote interface is registered only when the CI test mod is active. The headless tests validate Factorio's runtime API and GUI element state; visual rendering, mouse dragging and actual screen-resolution changes still require in-game testing.

Run `python scripts/validate_mod.py` to validate the mod and build a local ZIP in `dist/`. Run `python scripts/run_factorio_runtime_tests.py` on Linux to download the pinned headless engine and execute the runtime tests. CI stores the ZIP and runtime log as temporary build artifacts; it does not publish releases or upload to the Mod Portal.
