local constants = require("runtime.constants")
local GUI_FRAME_NAME = constants.GUI_FRAME_NAME
local GUI_LABEL_NAME = constants.GUI_LABEL_NAME
local GUI_MODE_BUTTON_NAME = constants.GUI_MODE_BUTTON_NAME
local SHORTCUT_NAME = constants.SHORTCUT_NAME
local DISPLAY_ENABLED_SETTING = constants.DISPLAY_ENABLED_SETTING
local DISPLAY_MODE_SETTING = constants.DISPLAY_MODE_SETTING
local LEGACY_GUI_BUTTON_NAME = constants.LEGACY_GUI_BUTTON_NAME
local LEGACY_GUI_TOGGLE_BUTTON_NAME = constants.LEGACY_GUI_TOGGLE_BUTTON_NAME
local GUI_SNAP_MARGIN = constants.GUI_SNAP_MARGIN

local mod_gui = require("mod-gui")

local function get_player_state(player)
    storage.ptplus = storage.ptplus or {}

    local player_state = storage.ptplus[player.name]
    if not player_state then
        player_state = {}
        storage.ptplus[player.name] = player_state
    end

    -- Older versions stored the selected layout in player_state.mode.
    -- Version 0.2.7 migrates that value into the runtime-per-user setting.
    return player_state
end

local function get_display_mode(player)
    local mode = settings.get_player_settings(player)[DISPLAY_MODE_SETTING].value
    if mode == "docked" then
        return "docked"
    end
    return "floating"
end

local function get_clock_caption()
    local total_seconds = math.floor(game.tick / 60)
    local seconds = total_seconds % 60
    local minutes = math.floor(total_seconds / 60) % 60
    local hours = math.floor(total_seconds / 3600)

    if hours > 0 then
        return string.format("%d:%02d:%02d", hours, minutes, seconds)
    end

    return string.format("%02d:%02d", minutes, seconds)
end

local function get_button_flow(player)
    return mod_gui.get_button_flow(player)
end

local function get_docked_button(player)
    return get_button_flow(player)[GUI_MODE_BUTTON_NAME]
end

local function remove_docked_button(player)
    local button = get_docked_button(player)
    if button then
        button.destroy()
    end
end

local function ensure_docked_button(player)
    local button_flow = get_button_flow(player)
    local button = button_flow[GUI_MODE_BUTTON_NAME]

    -- Older versions used a sprite-button here. Docked mode now uses a
    -- text button containing the live time; floating mode has no top-left item.
    if button and button.type ~= "button" then
        button.destroy()
        button = nil
    end

    if not button then
        button = button_flow.add{
            type = "button",
            name = GUI_MODE_BUTTON_NAME,
            caption = get_clock_caption(),
            style = mod_gui.button_style,
            tooltip = {"game-time-display.docked-tooltip"}
        }
    else
        button.caption = get_clock_caption()
        button.tooltip = {"game-time-display.docked-tooltip"}
    end

    return button
end

local function update_shortcut_state(player, docked)
    -- The shortcut's toggle state reflects the selected layout.
    -- Shortcut-bar availability remains controlled by the player's shortcut
    -- configuration; it is not used to hide the clock.
    player.set_shortcut_toggled(SHORTCUT_NAME, docked)
end

local function remove_legacy_buttons(player)
    local button_flow = get_button_flow(player)

    local old_button = button_flow[LEGACY_GUI_BUTTON_NAME]
    if old_button then
        old_button.destroy()
    end

    local previous_toggle_button = button_flow[LEGACY_GUI_TOGGLE_BUTTON_NAME]
    if previous_toggle_button then
        previous_toggle_button.destroy()
    end
end

local function update_timer(player)
    local player_state = get_player_state(player)
    local caption = get_clock_caption()

    if get_display_mode(player) == "docked" then
        local button = get_docked_button(player)
        if button then
            button.caption = caption
        end
    else
        local frame = player.gui.screen[GUI_FRAME_NAME]
        local label = frame and frame[GUI_LABEL_NAME]
        if label then
            label.caption = caption
        end
    end
end

local function create_gui(player)
    local existing_frame = player.gui.screen[GUI_FRAME_NAME]
    if existing_frame then
        existing_frame.destroy()
    end

    local frame = player.gui.screen.add{
        type = "frame",
        name = GUI_FRAME_NAME
    }

    frame.style.padding = {0, 6, 0, 6}

    local label = frame.add{
        type = "label",
        name = GUI_LABEL_NAME,
        tooltip = {"game-time-display.floating-tooltip"}
    }

    label.drag_target = frame
end

local function destroy_gui(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    if frame then
        frame.destroy()
    end
end

local function save_gui_location(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    if not frame then
        return
    end

    local player_state = get_player_state(player)

    -- Keep the previous location as a fallback for resolution-change events.
    player_state.loc1 = player_state.loc2
    player_state.loc2 = {x = frame.location.x, y = frame.location.y}
end

local function set_gui_location(player, x, y)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    if not frame then
        return
    end

    frame.location = {x, y}
    save_gui_location(player)
end

local function reset_gui_location(player)
    local player_settings = settings.get_player_settings(player)
    local x = player_settings["game-time-display-x"].value
    local y = player_settings["game-time-display-y"].value

    set_gui_location(player, x, y)
    set_gui_location(player, x, y) -- Override Factorio's location buffering.
end

local function apply_display(player)
    local player_state = get_player_state(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]

    -- The per-player mod setting hides the clock without changing its mode.
    if not settings.get_player_settings(player)[DISPLAY_ENABLED_SETTING].value then
        if frame then
            save_gui_location(player)
            destroy_gui(player)
        end

        remove_docked_button(player)
        update_shortcut_state(player, get_display_mode(player) == "docked")
        return
    end

    local display_mode = get_display_mode(player)

    if display_mode == "floating" then
        -- There is deliberately no clock icon in the top-left mod button flow
        -- while the clock is floating.
        remove_docked_button(player)

        if not frame then
            create_gui(player)

            local saved_location = player_state.loc2
            if saved_location then
                set_gui_location(player, saved_location.x, saved_location.y)
                set_gui_location(player, saved_location.x, saved_location.y)
            else
                reset_gui_location(player)
            end
        end
    else
        -- Docked mode replaces the floating frame with a live time button.
        if frame then
            save_gui_location(player)
            destroy_gui(player)
        end

        ensure_docked_button(player)
    end

    update_shortcut_state(player, get_display_mode(player) == "docked")
    update_timer(player)
end

local function init_gui(player, rebuild)
    get_player_state(player)
    remove_legacy_buttons(player)

    if rebuild then
        save_gui_location(player)
        destroy_gui(player)
    end

    apply_display(player)
end

local function snap_gui(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    if not frame then
        return
    end

    local margin = GUI_SNAP_MARGIN
    local x = frame.location.x
    local y = frame.location.y

    if x < margin then
        x = 0
    end
    if y < margin then
        y = 0
    end

    local scale = player.display_scale
    local width = calc_width(player) * scale
    local height = 28 * scale

    if x > player.display_resolution.width - margin - width then
        x = player.display_resolution.width - width
    end
    if y > player.display_resolution.height - margin - height then
        y = player.display_resolution.height - height
    end

    set_gui_location(player, x, y)
end

function calc_width(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    local label = frame and frame[GUI_LABEL_NAME]
    if not label then
        return 0
    end

    local caption = label.caption
    local width_char = 8
    local width_colon = 2
    local width_margin = 9
    local character_count = #string.gsub(caption, ":", "")
    local colon_count = #caption - character_count

    return character_count * width_char + colon_count * width_colon + 2 * width_margin
end

local function reposition_gui(event, player)
    local player_state = get_player_state(player)
    if get_display_mode(player) ~= "floating" or not player_state.loc1 then
        return
    end

    local current_width = player.display_resolution.width
    local current_height = player.display_resolution.height
    local previous_width = event.old_resolution.width
    local previous_height = event.old_resolution.height

    if previous_width <= 0 or previous_height <= 0 then
        return
    end

    local saved_location = player_state.loc1
    local x = math.floor(saved_location.x / previous_width * current_width)
    local y = math.floor(saved_location.y / previous_height * current_height)

    set_gui_location(player, x, y)
    set_gui_location(player, x, y)
end

--------------------------------------------------------------------------------
-- Event handlers

local function on_nth_tick_60()
    for _, player in pairs(game.players) do
        if storage.ptplus and storage.ptplus[player.name] then
            update_timer(player)
        end
    end
end

local function on_nth_tick_hour()
    for _, player in pairs(game.players) do
        local player_state = storage.ptplus and storage.ptplus[player.name]
        if player_state and get_display_mode(player) == "floating" then
            snap_gui(player)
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

    local current_mode = get_display_mode(player)
    local next_mode = current_mode == "floating" and "docked" or "floating"

    -- Keep the mod-menu dropdown and shortcut-bar control synchronized.
    settings.get_player_settings(player)[DISPLAY_MODE_SETTING] = {value = next_mode}
    apply_display(player)
end

local function on_gui_click(event)
    -- The docked time button is display-only. The Display mode setting
    -- and shortcut-bar control are the two ways to switch layouts.
    if event.element.name == GUI_LABEL_NAME
        and event.button == defines.mouse_button_type.right then
        reset_gui_location(game.players[event.player_index])
    end
end

local function on_gui_location_changed(event)
    if event.element.name == GUI_FRAME_NAME then
        local player = game.players[event.player_index]
        local player_state = player and get_player_state(player)

        if player_state and get_display_mode(player) == "floating" then
            snap_gui(player)
        end
    end
end

local function on_player_display_resolution_changed(event)
    reposition_gui(event, game.players[event.player_index])
end

local function on_runtime_mod_setting_changed(event)
    local player = game.players[event.player_index]
    if not player then
        return
    end

    if event.setting == DISPLAY_ENABLED_SETTING
        or event.setting == DISPLAY_MODE_SETTING then
        apply_display(player)
    elseif event.setting == "game-time-display-x" or event.setting == "game-time-display-y" then
        if get_display_mode(player) == "floating"
            and settings.get_player_settings(player)[DISPLAY_ENABLED_SETTING].value then
            reset_gui_location(player)
        end
    end
end

local function on_configuration_changed()
    storage.ptplus = storage.ptplus or {}

    for _, player in pairs(game.players) do
        local player_state = storage.ptplus and storage.ptplus[player.name]

        -- Migrate the saved layout from versions before the Display mode setting.
        if player_state and (player_state.mode == "floating" or player_state.mode == "docked") then
            settings.get_player_settings(player)[DISPLAY_MODE_SETTING] = {value = player_state.mode}
            player_state.mode = nil
        end

        -- Retain the floating position and apply the selected setting.
        init_gui(player, true)
    end
end

local function on_player_created(event)
    init_gui(game.players[event.player_index])
end

local function on_player_joined_game(event)
    init_gui(game.players[event.player_index])
end

script.on_init(function()
    storage.ptplus = {}

    for _, player in pairs(game.players) do
        init_gui(player)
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
        settings.get_player_settings(player)[DISPLAY_MODE_SETTING] = {value = mode}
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
        settings.get_player_settings(player)[DISPLAY_ENABLED_SETTING] = {value = enabled}
        on_runtime_mod_setting_changed({
            player_index = player_index,
            setting = DISPLAY_ENABLED_SETTING
        })
    end

    remote.add_interface("game-time-display-test", {
        get_state = function(player_index)
            local player = get_test_player(player_index)
            local player_state = get_player_state(player)
            local player_settings = settings.get_player_settings(player)
            local frame = player.gui.screen[GUI_FRAME_NAME]
            local label = frame and frame[GUI_LABEL_NAME]
            local button = get_docked_button(player)
            local saved_location = player_state.loc2

            return {
                display_mode = get_display_mode(player),
                display_enabled = player_settings[DISPLAY_ENABLED_SETTING].value,
                floating_visible = frame ~= nil and frame.valid or false,
                floating_caption = label and label.caption or nil,
                floating_drag_target_matches = label ~= nil and label.drag_target == frame,
                floating_x = frame and frame.location.x or nil,
                floating_y = frame and frame.location.y or nil,
                docked_visible = button ~= nil and button.valid or false,
                docked_caption = button and button.caption or nil,
                docked_button_type = button and button.type or nil,
                docked_button_in_mod_gui = button ~= nil and button.parent == get_button_flow(player),
                shortcut_toggled = player.is_shortcut_toggled(SHORTCUT_NAME),
                shortcut_available = player.is_shortcut_available(SHORTCUT_NAME),
                saved_x = saved_location and saved_location.x or nil,
                saved_y = saved_location and saved_location.y or nil
            }
        end,

        set_display_mode = test_set_display_mode,

        set_display_enabled = test_set_display_enabled,

        toggle_shortcut = function(player_index)
            on_lua_shortcut({
                prototype_name = SHORTCUT_NAME,
                player_index = player_index
            })
        end,

        move_floating = function(player_index, x, y)
            local player = get_test_player(player_index)
            if get_display_mode(player) ~= "floating" then
                error("Cannot move the clock while it is not floating")
            end
            set_gui_location(player, x, y)
        end,

        reset_position = function(player_index)
            reset_gui_location(get_test_player(player_index))
        end,

        profile_update_timer = function(player_index, iterations)
            local player = get_test_player(player_index)
            iterations = math.floor(iterations or 1000)
            if iterations < 1 or iterations > 5000 then
                error("Profiler iteration count must be between 1 and 5000")
            end

            local profiler = helpers.create_profiler()
            for _ = 1, iterations do
                update_timer(player)
            end
            profiler.stop()
            profiler.divide(iterations)

            log({
                "",
                "[Game Time Display performance] update_timer average per call (",
                get_display_mode(player),
                ", ",
                iterations,
                " calls): ",
                profiler
            })
        end
    })
end
