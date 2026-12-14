local MOD_NAME = "factorio-game-time-display"
local TEST_INTERFACE = "game-time-display-test"
local SHORTCUT_NAME = "game-time-display-toggle"

local assertions = 0

local function assert_equal(actual, expected, description)
    if actual ~= expected then
        error(
            description
                .. " (expected "
                .. tostring(expected)
                .. ", got "
                .. tostring(actual)
                .. ")"
        )
    end

    assertions = assertions + 1
    log("[GTD-TEST] PASS: " .. description)
end

local function assert_true(actual, description)
    assert_equal(actual, true, description)
end

local function get_state(player)
    return remote.call(TEST_INTERFACE, "get_state", player.index)
end

local function set_mode(player, mode)
    remote.call(TEST_INTERFACE, "set_display_mode", player.index, mode)
end

local function set_enabled(player, enabled)
    remote.call(TEST_INTERFACE, "set_display_enabled", player.index, enabled)
end

local function run_initial_tests()
    local player = game.get_player(1)
    assert_true(player ~= nil, "test scenario starts with a player")
    assert_true(script.active_mods[MOD_NAME] ~= nil, "Game Time Display is loaded")
    assert_true(remote.interfaces[TEST_INTERFACE] ~= nil, "test-only interface is registered")

    -- Global settings, unrelated settings and per-user changes without an
    -- associated player must be ignored without indexing game.players[nil].
    remote.call(
        TEST_INTERFACE,
        "simulate_runtime_setting_changed",
        "some-other-mod-global-setting",
        "runtime-global"
    )
    remote.call(
        TEST_INTERFACE,
        "simulate_runtime_setting_changed",
        "game-time-display-mode",
        "runtime-global"
    )
    remote.call(
        TEST_INTERFACE,
        "simulate_runtime_setting_changed",
        "game-time-display-mode",
        "runtime-per-user"
    )
    remote.call(
        TEST_INTERFACE,
        "simulate_runtime_setting_changed",
        "some-other-mod-player-setting",
        "runtime-per-user",
        player.index
    )

    local state = get_state(player)
    assert_equal(state.display_mode, "floating", "ignored setting events leave the display mode unchanged")
    assert_equal(state.floating_visible, true, "ignored setting events leave the floating clock visible")
    assert_equal(state.docked_visible, false, "ignored setting events do not create the docked clock")
    assert_equal(state.display_enabled, true, "ignored setting events leave display visibility unchanged")
    assert_equal(state.display_enabled, true, "display is enabled by default")
    assert_equal(state.floating_visible, true, "floating clock is created")
    assert_equal(state.floating_caption, "00:00", "floating clock starts at zero")
    assert_equal(state.floating_drag_target_matches, true, "floating clock retains its drag target")
    assert_equal(state.docked_visible, false, "floating mode has no top-left clock button")
    assert_equal(state.shortcut_toggled, false, "shortcut starts untoggled in floating mode")

    player.set_shortcut_available(SHORTCUT_NAME, false)
    state = get_state(player)
    assert_equal(state.shortcut_available, false, "shortcut availability can be disabled")
    assert_equal(state.floating_visible, true, "disabling shortcut availability does not hide the clock")
    player.set_shortcut_available(SHORTCUT_NAME, true)

    local player_settings = settings.get_player_settings(player)
    local default_x = player_settings["game-time-display-x"].value
    local default_y = player_settings["game-time-display-y"].value

    remote.call(TEST_INTERFACE, "move_floating", player.index, default_x + 123, default_y + 45)
    state = get_state(player)
    assert_equal(state.saved_x, default_x + 123, "floating position is saved after movement")
    assert_equal(state.saved_y, default_y + 45, "floating position saves both coordinates")

    set_mode(player, "docked")
    state = get_state(player)
    assert_equal(state.display_mode, "docked", "mod setting switches to docked mode")
    assert_equal(state.floating_visible, false, "docked mode removes the floating frame")
    assert_equal(state.docked_visible, true, "docked mode creates the top-left clock button")
    assert_equal(state.docked_button_type, "button", "docked clock uses a text button")
    assert_equal(state.docked_button_in_mod_gui, true, "docked clock is in the native mod GUI button flow")
    assert_equal(state.docked_caption, "00:00", "docked clock displays elapsed time")
    assert_equal(state.shortcut_toggled, true, "shortcut is toggled in docked mode")

    set_mode(player, "floating")
    state = get_state(player)
    assert_equal(state.floating_visible, true, "switching back recreates the floating clock")
    assert_equal(state.docked_visible, false, "switching back removes the top-left clock button")
    assert_equal(state.floating_x, default_x + 123, "floating position survives docking")
    assert_equal(state.floating_y, default_y + 45, "floating position survives docking on both axes")

    remote.call(TEST_INTERFACE, "reset_position", player.index)
    state = get_state(player)
    assert_equal(state.saved_x, default_x, "right-click reset restores configured x position")
    assert_equal(state.saved_y, default_y, "right-click reset restores configured y position")

    remote.call(TEST_INTERFACE, "move_floating", player.index, default_x + 123, default_y + 45)
    remote.call(TEST_INTERFACE, "simulate_resolution_change", player.index)
    state = get_state(player)
    local scaled_x = math.floor((default_x + 123) / 2)
    local scaled_y = math.floor((default_y + 45) / 2)
    assert_equal(state.saved_x, scaled_x, "resolution change scales and saves the previous x position")
    assert_equal(state.saved_y, scaled_y, "resolution change scales and saves the previous y position")
    assert_equal(state.floating_x, scaled_x, "resolution change repositions the floating clock horizontally")
    assert_equal(state.floating_y, scaled_y, "resolution change repositions the floating clock vertically")

    remote.call(TEST_INTERFACE, "reset_position", player.index)
    state = get_state(player)
    assert_equal(state.saved_x, default_x, "right-click reset remains available after resolution changes")
    assert_equal(state.saved_y, default_y, "right-click reset restores both axes after resolution changes")

    remote.call(TEST_INTERFACE, "reinitialize_player", player.index)
    state = get_state(player)
    assert_equal(state.floating_x, default_x, "returning player restores saved floating x position")
    assert_equal(state.floating_y, default_y, "returning player restores saved floating y position")

    remote.call(TEST_INTERFACE, "toggle_shortcut", player.index)
    state = get_state(player)
    assert_equal(state.display_mode, "docked", "shortcut handler switches floating to docked")
    assert_equal(state.docked_visible, true, "shortcut handler creates the docked clock")

    remote.call(TEST_INTERFACE, "toggle_shortcut", player.index)
    state = get_state(player)
    assert_equal(state.display_mode, "floating", "shortcut handler switches docked to floating")
    assert_equal(state.floating_visible, true, "shortcut handler restores the floating clock")
    assert_equal(state.docked_visible, false, "shortcut handler removes the docked clock")

    set_mode(player, "docked")
    set_enabled(player, false)
    state = get_state(player)
    assert_equal(state.display_enabled, false, "hide setting disables the display")
    assert_equal(state.display_mode, "docked", "hiding preserves docked mode")
    assert_equal(state.floating_visible, false, "hidden docked mode has no floating frame")
    assert_equal(state.docked_visible, false, "hidden docked mode has no top-left button")
    assert_equal(state.shortcut_toggled, true, "hidden docked mode retains shortcut toggle state")

    set_enabled(player, true)
    state = get_state(player)
    assert_equal(state.docked_visible, true, "show setting restores the docked clock")

    set_mode(player, "floating")
    set_enabled(player, false)
    state = get_state(player)
    assert_equal(state.display_mode, "floating", "hiding preserves floating mode")
    assert_equal(state.floating_visible, false, "hidden floating mode removes the frame")
    assert_equal(state.docked_visible, false, "hidden floating mode has no top-left button")
    assert_equal(state.shortcut_toggled, false, "hidden floating mode retains shortcut toggle state")

    set_enabled(player, true)
    state = get_state(player)
    assert_equal(state.floating_visible, true, "show setting restores the floating clock")

    remote.call(TEST_INTERFACE, "profile_update_timer", player.index, 1000)

    local legacy_mode_cleared = remote.call(
        TEST_INTERFACE,
        "migrate_legacy_mode",
        player.index,
        "docked"
    )
    assert_true(legacy_mode_cleared, "configuration change clears the migrated legacy mode field")

    state = get_state(player)
    assert_equal(state.display_mode, "docked", "configuration change migrates the legacy docked layout")
    assert_equal(state.docked_visible, true, "configuration change rebuilds the docked clock")
    assert_equal(state.saved_x, default_x, "configuration change preserves the saved floating x position")
    assert_equal(state.saved_y, default_y, "configuration change preserves the saved floating y position")

    remote.call(TEST_INTERFACE, "profile_update_timer", player.index, 1000)

    log("[GTD-TEST] Initial runtime checks complete; waiting for the 60-tick update.")
end

local function run_tick_update_tests()
    local player = game.get_player(1)
    local state = get_state(player)

    assert_equal(state.display_mode, "docked", "test finishes the interval in docked mode")
    assert_equal(state.docked_caption, "00:01", "docked clock updates after 60 game ticks")

    set_mode(player, "floating")
    state = get_state(player)
    assert_equal(state.floating_caption, "00:01", "floating clock shows current elapsed time after switching")

    log("[GTD-TEST] PASS: " .. assertions .. " runtime assertions completed")
    script.finish_test(true)
end

script.on_event(defines.events.on_tick, function(event)
    if event.tick == 1 then
        local ok, error_message = pcall(run_initial_tests)
        if not ok then
            log("[GTD-TEST] FAIL: " .. tostring(error_message))
            script.finish_test(false)
        end
    elseif event.tick == 61 then
        local ok, error_message = pcall(run_tick_update_tests)
        if not ok then
            log("[GTD-TEST] FAIL: " .. tostring(error_message))
            script.finish_test(false)
        end
    elseif event.tick == 240 then
        log("[GTD-TEST] FAIL: runtime scenario timed out")
        script.finish_test(false)
    end
end)
