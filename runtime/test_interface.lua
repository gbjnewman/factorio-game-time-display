local constants = require("runtime.constants")
local State = require("runtime.state")
local GUI = require("runtime.gui")
local Events = require("runtime.events")

local TestInterface = {}

local GUI_FRAME_NAME = constants.GUI_FRAME_NAME
local GUI_LABEL_NAME = constants.GUI_LABEL_NAME
local SHORTCUT_NAME = constants.SHORTCUT_NAME
local DISPLAY_ENABLED_SETTING = constants.DISPLAY_ENABLED_SETTING
local DISPLAY_MODE_SETTING = constants.DISPLAY_MODE_SETTING

local function get_test_player(player_index)
    local player = game.get_player(player_index)
    if not player then
        error("Test player does not exist: " .. tostring(player_index))
    end
    return player
end

local function test_set_display_mode(player_index, mode)
    if mode ~= "floating" and mode ~= "docked" then
        error("Invalid test display mode: " .. tostring(mode))
    end

    local player = get_test_player(player_index)
    State.set_display_mode(player, mode)
    Events.on_runtime_mod_setting_changed({
        player_index = player_index,
        setting = DISPLAY_MODE_SETTING
    })
end

local function test_set_display_enabled(player_index, enabled)
    if type(enabled) ~= "boolean" then
        error("Test display-enabled value must be a boolean")
    end

    local player = get_test_player(player_index)
    State.set_display_enabled(player, enabled)
    Events.on_runtime_mod_setting_changed({
        player_index = player_index,
        setting = DISPLAY_ENABLED_SETTING
    })
end

local function test_migrate_legacy_mode(player_index, mode)
    if mode ~= "floating" and mode ~= "docked" then
        error("Invalid legacy test display mode: " .. tostring(mode))
    end

    local player = get_test_player(player_index)
    State.ensure_player(player)

    -- Seed the old save shape, then run the real configuration-change handler.
    storage.ptplus[player.name].mode = mode
    Events.on_configuration_changed()

    return storage.ptplus[player.name].mode == nil
end

remote.add_interface("game-time-display-test", {
    get_state = function(player_index)
        local player = get_test_player(player_index)
        State.ensure_player(player)
        local gui_state = GUI.get_snapshot(player)

        return {
            display_mode = State.get_display_mode(player),
            display_enabled = State.is_display_enabled(player),
            floating_visible = gui_state.floating_visible,
            floating_caption = gui_state.floating_caption,
            floating_drag_target_matches = gui_state.floating_drag_target_matches,
            floating_x = gui_state.floating_x,
            floating_y = gui_state.floating_y,
            docked_visible = gui_state.docked_visible,
            docked_caption = gui_state.docked_caption,
            docked_button_type = gui_state.docked_button_type,
            docked_button_in_mod_gui = gui_state.docked_button_in_mod_gui,
            shortcut_toggled = player.is_shortcut_toggled(SHORTCUT_NAME),
            shortcut_available = player.is_shortcut_available(SHORTCUT_NAME),
            saved_x = gui_state.saved_x,
            saved_y = gui_state.saved_y
        }
    end,

    set_display_mode = test_set_display_mode,

    set_display_enabled = test_set_display_enabled,

    migrate_legacy_mode = test_migrate_legacy_mode,

    reinitialize_player = function(player_index)
        Events.on_player_joined_game({player_index = player_index})
    end,

    toggle_shortcut = function(player_index)
        Events.on_lua_shortcut({
            prototype_name = SHORTCUT_NAME,
            player_index = player_index
        })
    end,

    move_floating = function(player_index, x, y)
        GUI.set_position(get_test_player(player_index), x, y)
    end,

    reset_position = function(player_index)
        local player = get_test_player(player_index)
        local frame = player.gui.screen[GUI_FRAME_NAME]
        local label = frame and frame[GUI_LABEL_NAME]
        if not label then
            error("Cannot reset position without a floating clock label")
        end

        -- Exercise the same right-click handler used during normal play.
        Events.on_gui_click({
            element = label,
            button = defines.mouse_button_type.right,
            player_index = player_index
        })
    end,

    simulate_resolution_change = function(player_index)
        local player = get_test_player(player_index)
        local frame = player.gui.screen[GUI_FRAME_NAME]
        if not frame then
            error("Cannot simulate a resolution change without a floating clock")
        end

        -- Preserve the current position as the previous-resolution position,
        -- matching the state consumed by the real resolution-change handler.
        GUI.set_position(player, frame.location.x, frame.location.y)

        local resolution = player.display_resolution
        Events.on_player_display_resolution_changed({
            player_index = player_index,
            old_resolution = {
                width = resolution.width * 2,
                height = resolution.height * 2
            }
        })
    end,

    profile_update_timer = function(player_index, iterations)
        local player = get_test_player(player_index)
        iterations = math.floor(iterations or 1000)
        if iterations < 1 or iterations > 5000 then
            error("Profiler iteration count must be between 1 and 5000")
        end

        local profiler = helpers.create_profiler()
        for _ = 1, iterations do
            GUI.update_timer(player)
        end
        profiler.stop()
        profiler.divide(iterations)

        log({
            "",
            "[Game Time Display performance] update_timer average per call (",
            State.get_display_mode(player),
            ", ",
            iterations,
            " calls): ",
            profiler
        })
    end
})

function TestInterface.register()
    remote.add_interface("game-time-display-test", {
        get_state = function(player_index)
            local player = get_test_player(player_index)
            State.ensure_player(player)
            local gui_state = GUI.get_snapshot(player)
    
            return {
                display_mode = State.get_display_mode(player),
                display_enabled = State.is_display_enabled(player),
                floating_visible = gui_state.floating_visible,
                floating_caption = gui_state.floating_caption,
                floating_drag_target_matches = gui_state.floating_drag_target_matches,
                floating_x = gui_state.floating_x,
                floating_y = gui_state.floating_y,
                docked_visible = gui_state.docked_visible,
                docked_caption = gui_state.docked_caption,
                docked_button_type = gui_state.docked_button_type,
                docked_button_in_mod_gui = gui_state.docked_button_in_mod_gui,
                shortcut_toggled = player.is_shortcut_toggled(SHORTCUT_NAME),
                shortcut_available = player.is_shortcut_available(SHORTCUT_NAME),
                saved_x = gui_state.saved_x,
                saved_y = gui_state.saved_y
            }
        end,
    
        set_display_mode = test_set_display_mode,
    
        set_display_enabled = test_set_display_enabled,
    
        migrate_legacy_mode = test_migrate_legacy_mode,
    
        reinitialize_player = function(player_index)
            Events.on_player_joined_game({player_index = player_index})
        end,
    
        toggle_shortcut = function(player_index)
            Events.on_lua_shortcut({
                prototype_name = SHORTCUT_NAME,
                player_index = player_index
            })
        end,
    
        move_floating = function(player_index, x, y)
            GUI.set_position(get_test_player(player_index), x, y)
        end,
    
        reset_position = function(player_index)
            local player = get_test_player(player_index)
            local frame = player.gui.screen[GUI_FRAME_NAME]
            local label = frame and frame[GUI_LABEL_NAME]
            if not label then
                error("Cannot reset position without a floating clock label")
            end
    
            -- Exercise the same right-click handler used during normal play.
            Events.on_gui_click({
                element = label,
                button = defines.mouse_button_type.right,
                player_index = player_index
            })
        end,
    
        simulate_resolution_change = function(player_index)
            local player = get_test_player(player_index)
            local frame = player.gui.screen[GUI_FRAME_NAME]
            if not frame then
                error("Cannot simulate a resolution change without a floating clock")
            end
    
            -- Preserve the current position as the previous-resolution position,
            -- matching the state consumed by the real resolution-change handler.
            GUI.set_position(player, frame.location.x, frame.location.y)
    
            local resolution = player.display_resolution
            Events.on_player_display_resolution_changed({
                player_index = player_index,
                old_resolution = {
                    width = resolution.width * 2,
                    height = resolution.height * 2
                }
            })
        end,
    
        profile_update_timer = function(player_index, iterations)
            local player = get_test_player(player_index)
            iterations = math.floor(iterations or 1000)
            if iterations < 1 or iterations > 5000 then
                error("Profiler iteration count must be between 1 and 5000")
            end
    
            local profiler = helpers.create_profiler()
            for _ = 1, iterations do
                GUI.update_timer(player)
            end
            profiler.stop()
            profiler.divide(iterations)
    
            log({
                "",
                "[Game Time Display performance] update_timer average per call (",
                State.get_display_mode(player),
                ", ",
                iterations,
                " calls): ",
                profiler
            })
        end
    })
end

return TestInterface
