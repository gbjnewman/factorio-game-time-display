# Architecture

## Factorio load stages

Factorio loads recognised entry-point files from the mod root. Keep those files in place; nested directories are for modules loaded explicitly by the root entry points.

| Stage | Entry point in this mod | Responsibility |
|---|---|---|
| Metadata | `info.json` | Mod identity, version, Factorio compatibility and dependencies |
| Settings | `settings.lua` | Declare the per-player runtime settings |
| Prototype/data | `data.lua` | Register the shortcut prototype and its icons |
| Runtime | `control.lua` | Compose the runtime modules and delegate event registration to `runtime/events.lua` |

This mod does not currently need separate settings-update, data-update, data-final-fixes, prototype, compatibility or migration directories.

## Current source layout

- `control.lua` is the Factorio runtime composition entry point. It loads the runtime modules and calls `runtime/events.lua` to register production handlers.
- `runtime/events.lua` owns production event handlers and registrations, including explicit `on_init` and `on_configuration_changed` callbacks. It delegates state and GUI work to `runtime/state.lua` and `runtime/gui.lua`.
- `runtime/test_interface.lua` owns the CI-only `game-time-display-test` remote interface and its helpers. `control.lua` requires and registers it only when `factorio-game-time-display-tests` is active.
- `runtime/constants.lua` returns a table containing the GUI element names, shortcut name, setting names, legacy GUI names and screen-edge snap margin. The runtime modules consume these values through local bindings; the module introduces no globals.
- `runtime/state.lua` owns the `storage.ptplus` player-state table, display-setting reads/writes, saved floating positions and the legacy display-mode migration. Its interface returns copies of saved positions rather than exposing the stored tables.
- `runtime/gui.lua` owns clock caption formatting, floating/docked GUI creation and removal, shortcut visual state, position save/reset, edge snapping and resolution-change repositioning. Its sizing helper is local to the module.
- `settings.lua` declares four `runtime-per-user` settings:
  - `game-time-display-mode`: `floating` or `docked`.
  - `game-time-display-enabled`: show or hide the clock independently of its selected layout.
  - `game-time-display-x` and `game-time-display-y`: initial and reset position for the floating clock.
- `data.lua` registers the `game-time-display-toggle` shortcut, using the 24px and 56px icons under `graphics/shortcut/`.
- `locale/en/default.cfg` contains setting names and descriptions, shortcut text, and floating/docked tooltips.
- `portal/` contains the Mod Portal description, FAQ and metadata used by the listing-information workflow.
- `tools/` contains development-only Python utilities for validation/package creation, headless runtime tests, release preparation/publication and Mod Portal listing updates, plus the Windows development-link setup script.
- `tests/` contains Python unit tests and a separate Factorio test mod with a runtime scenario.
- `.github/workflows/` contains CI, the manual release workflow and the separate manual Mod Portal listing workflow.

## Runtime behaviour

The clock displays elapsed game time derived from `game.tick`, converting ticks at 60 ticks per second. It displays minutes and seconds until the elapsed time reaches an hour, then includes hours.

The player selects one of two layouts:

- **Floating:** a frame is created under `player.gui.screen`. Its label is the drag target. The player can drag it and right-click the label to reset its position to the configured X/Y settings. The position is constrained to the screen edges.
- **Docked:** a text button is created in Factorio's shared top-left mod GUI button flow using `mod-gui`. It displays the current elapsed time. The floating frame is removed.

The shortcut-bar button and the Display mode setting both switch between layouts. The shortcut's toggled state reflects the selected layout; shortcut availability is controlled separately by the player. The Show game time display setting hides or restores the clock without changing the selected layout.

The clock caption refreshes every 60 game ticks. Floating-window edge maintenance runs once per in-game hour. The production mod does not register an every-tick clock handler.

## Persistent player state and compatibility

Runtime state is stored in Factorio 2.x's `storage` table under `storage.ptplus`, keyed by player name. `runtime/state.lua` owns access to this table and the per-player display settings; `control.lua` uses its small interface rather than manipulating stored player-state tables directly.

The per-player state retains the existing `loc1` and `loc2` fields, which store recent floating-window positions. Keeping the previous location allows the resolution-change handler to scale the position from the old display resolution to the new one and provides a fallback for Factorio's GUI location buffering. The module returns copies when callers read either position, so GUI code cannot mutate saved state accidentally.

The current display layout is stored in the `game-time-display-mode` runtime-per-user setting. Older releases stored it in `player_state.mode`; `runtime/state.lua` migrates a valid legacy value into the setting and clears the old field when `on_configuration_changed` runs. The GUI is then rebuilt while retaining the saved floating position. The storage namespace, player-name keys, `loc1`/`loc2` fields and setting names are unchanged.

`on_init` initializes the state table for a new save and creates the UI for players already present. Player-created and player-joined events also initialise the player's UI.

Do not rename the `storage.ptplus` namespace, player-state keys, setting names, GUI element names or shortcut name casually. Existing saves and Factorio's GUI/prototype references depend on these identifiers. Any change requires an explicit compatibility plan and tests.

## Event and update model

The production runtime registers handlers for:

- `on_lua_shortcut` — switch the selected layout.
- `on_gui_click` — handle the floating clock's right-click position reset.
- `on_gui_location_changed` — keep the floating clock within the screen bounds.
- `on_player_display_resolution_changed` — scale the saved floating position to the new resolution.
- `on_player_created` and `on_player_joined_game` — initialise or rebuild the player's UI.
- `on_runtime_mod_setting_changed` — handle this mod's `runtime-per-user` settings only; ignore global, unrelated and playerless events before accessing `game.players`, then apply display visibility/layout or configured position changes.
- `on_configuration_changed` — migrate the legacy layout field and rebuild UI.

The registrations live in `runtime/events.lua`. Two scheduled callbacks handle recurring work: the clock refresh uses `script.on_nth_tick(60, ...)`; floating-window maintenance uses `script.on_nth_tick(60 * 60 * 60, ...)`. `control.lua` remains the Factorio-loaded composition entry point and calls `Events.register()`. The cadence validator reads `runtime/events.lua`, the module that owns these registrations.

## Headless test integration

The production entry point requires `runtime/test_interface.lua` and registers the remote interface `game-time-display-test` only when `factorio-game-time-display-tests` is present in `script.active_mods`. Without that test mod, the test module is not loaded and normal gameplay has no test interface or profiler calls.

The test mod is under `tests/factorio-game-time-display-tests/`. Its `runtime-tests` scenario drives the test interface to check initialisation, returning-player reinitialisation, floating/docked switching, position persistence, right-click reset, resolution-change repositioning, legacy layout migration during a configuration change, shortcut behaviour, hiding/showing, the 60-tick clock update and update-timer profiling.

The test scenario has its own `on_tick` handler to coordinate assertions. This does not change the production mod's scheduled update model. The Python unit tests and headless scenario have separate purposes; see [the test guide](../tests/README.md) for their commands and boundaries.

## Published package

The `.modfiles` manifest is the authoritative allowlist for the published ZIP. Required patterns must match at least one file; prefixing a pattern with `?` makes it optional. The manifest includes the current Factorio root files, the required `runtime/constants.lua`, `runtime/state.lua`, `runtime/gui.lua`, `runtime/events.lua` and `runtime/test_interface.lua` modules, `LICENSE`, `thumbnail.png`, all graphics, locale `.cfg` files, optional future Factorio stage entry points, optional `migrations/**/*.lua` scripts and optional additional `runtime/**/*.lua` modules.

The manifest deliberately excludes development-only content, including `tools/`, `tests/`, `docs/`, `.github/`, `portal/`, `README.md`, `AGENTS.md` and repository configuration files.

`tools/validate_mod.py` resolves the manifest, confirms all required game files are selected, and builds the ZIP with one top-level directory named `<mod-name>_<version>`. It also checks metadata, referenced assets, localisation, runtime cadence and changelog structure. Before returning success, it compares the archive's exact file set against the resolved manifest, so an omitted or unexpected file fails validation.
