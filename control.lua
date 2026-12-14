local constants = require("runtime.constants")
local State = require("runtime.state")
local GUI = require("runtime.gui")
local GUI_FRAME_NAME = constants.GUI_FRAME_NAME
local GUI_LABEL_NAME = constants.GUI_LABEL_NAME
local SHORTCUT_NAME = constants.SHORTCUT_NAME
local DISPLAY_ENABLED_SETTING = constants.DISPLAY_ENABLED_SETTING
local DISPLAY_MODE_SETTING = constants.DISPLAY_MODE_SETTING
local DISPLAY_X_SETTING = constants.DISPLAY_X_SETTING
local DISPLAY_Y_SETTING = constants.DISPLAY_Y_SETTING

--------------------------------------------------------------------------------
-- Event handlers

local function on_nth_tick_60()
    for _, player in pairs(game.players) do
        if State.has_player(player) then
            GUI.update_timer(player)
        end
    end
end

local function on_nth_tick_hour()
    for _, player in pairs(game.players) do
        if State.has_player(player) and State.get_display_mode(player) == "floating" then
            GUI.snap(player)
        end
    end
end

local function on_lua_shortcut(event)
    if event.prototype_name ~= SHORTCUT_NAME then
        return
    end

    local player = game.players[event.player_index]
    if not player then
        return
    end

    local current_mode = State.get_display_mode(player)
    local next_mode = current_mode == "floating" and "docked" or "floating"

    -- Keep the mod-menu dropdown and shortcut-bar control synchronized.
    State.set_display_mode(player, next_mode)
    GUI.apply(player)
end

local function on_gui_click(event)
    -- The docked time button is display-only. The Display mode setting
    -- and shortcut-bar control are the two ways to switch layouts.
    if event.element.name == GUI_LABEL_NAME
        and event.button == defines.mouse_button_type.right then
        GUI.reset_position(game.players[event.player_index])
    end
end

local function on_gui_location_changed(event)
    if event.element.name == GUI_FRAME_NAME then
        local player = game.players[event.player_index]
        if player then
            State.ensure_player(player)
            if State.get_display_mode(player) == "floating" then
                GUI.snap(player)
            end
        end
    end
end

local function on_player_display_resolution_changed(event)
    GUI.reposition(event, game.players[event.player_index])
end

local function on_runtime_mod_setting_changed(event)
    local player = game.players[event.player_index]
    if not player then
        return
    end

    if event.setting == DISPLAY_ENABLED_SETTING
        or event.setting == DISPLAY_MODE_SETTING then
        GUI.apply(player)
    elseif event.setting == DISPLAY_X_SETTING or event.setting == DISPLAY_Y_SETTING then
        if State.get_display_mode(player) == "floating" and State.is_display_enabled(player) then
            GUI.reset_position(player)
        end
    end
end

local function on_configuration_changed()
    State.ensure_storage()

    for _, player in pairs(game.players) do
        -- Migrate legacy layout state, then rebuild the GUI without discarding saved positions.
        State.migrate_legacy_display_mode(player)
        GUI.init(player, true)
    end
end

local function on_player_created(event)
    GUI.init(game.players[event.player_index])
end

local function on_player_joined_game(event)
    GUI.init(game.players[event.player_index])
end

script.on_init(function()
    State.initialize()

    for _, player in pairs(game.players) do
        GUI.init(player)
    end
end)

script.on_nth_tick(60, on_nth_tick_60)
script.on_nth_tick(60 * 60 * 60, on_nth_tick_hour)
script.on_configuration_changed(on_configuration_changed)
script.on_event(defines.events.on_lua_shortcut, on_lua_shortcut)
script.on_event(defines.events.on_gui_click, on_gui_click)
script.on_event(defines.events.on_gui_location_changed, on_gui_location_changed)
script.on_event(defines.events.on_player_display_resolution_changed, on_player_display_resolution_changed)
script.on_event(defines.events.on_player_created, on_player_created)
script.on_event(defines.events.on_player_joined_game, on_player_joined_game)
script.on_event(defines.events.on_runtime_mod_setting_changed, on_runtime_mod_setting_changed)


-- CI-only test interface. The interface is registered only when the dedicated
-- test harness mod is active; normal gameplay has no test hooks or profiler work.
if script.active_mods["factorio-game-time-display-tests"] then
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
        on_runtime_mod_setting_changed({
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
        on_runtime_mod_setting_changed({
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
        on_configuration_changed()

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
            on_player_joined_game({player_index = player_index})
        end,

        toggle_shortcut = function(player_index)
            on_lua_shortcut({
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
            on_gui_click({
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
            on_player_display_resolution_changed({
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
