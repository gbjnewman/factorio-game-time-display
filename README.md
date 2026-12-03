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

GitHub Actions checks Lua syntax, mod metadata, graphics references, localisation keys and the mod ZIP structure on pushes to `dev` or `main`, and on pull requests into `main`.

Run `python scripts/validate_mod.py` to validate the mod and build a local ZIP in `dist/`. CI stores the ZIP as a temporary build artifact; it does not publish releases or upload to the Mod Portal.
