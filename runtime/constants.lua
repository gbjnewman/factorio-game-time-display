-- Shared runtime identifiers and layout values.
-- Keep these names stable: GUI, shortcut and setting identifiers are compatibility contracts.
return {
    -- Floating clock GUI element names.
    GUI_FRAME_NAME = "factorio-game-time-display-frame",
    GUI_LABEL_NAME = "factorio-game-time-display-label",

    -- Read-only time button in Factorio's shared top-left mod GUI button flow.
    -- It exists only while the clock is docked.
    GUI_MODE_BUTTON_NAME = "factorio-game-time-display-mode-button",

    -- Shortcut bar button used to switch between floating and docked layouts.
    SHORTCUT_NAME = "game-time-display-toggle",

    -- Per-player settings controlling clock visibility and layout.
    DISPLAY_ENABLED_SETTING = "game-time-display-enabled",
    DISPLAY_MODE_SETTING = "game-time-display-mode",
    DISPLAY_X_SETTING = "game-time-display-x",
    DISPLAY_Y_SETTING = "game-time-display-y",

    -- Legacy GUI names from previous versions; removed during configuration migration.
    LEGACY_GUI_BUTTON_NAME = "factorio-game-time-display-button",
    LEGACY_GUI_TOGGLE_BUTTON_NAME = "factorio-game-time-display-toggle-button",

    -- Distance from screen edges at which the floating clock snaps into place.
    GUI_SNAP_MARGIN = 15
}
