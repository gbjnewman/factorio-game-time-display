local constants = require("runtime.constants")
local State = require("runtime.state")
local GUI = require("runtime.gui")

local Events = {}

local GUI_FRAME_NAME = constants.GUI_FRAME_NAME
local GUI_LABEL_NAME = constants.GUI_LABEL_NAME
local SHORTCUT_NAME = constants.SHORTCUT_NAME
local DISPLAY_ENABLED_SETTING = constants.DISPLAY_ENABLED_SETTING
local DISPLAY_MODE_SETTING = constants.DISPLAY_MODE_SETTING
local DISPLAY_X_SETTING = constants.DISPLAY_X_SETTING
local DISPLAY_Y_SETTING = constants.DISPLAY_Y_SETTING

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

function Events.on_lua_shortcut(event)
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

function Events.on_gui_click(event)
    -- The docked time button is display-only. The Display mode setting
    -- and shortcut-bar control are the two ways to switch layouts.
    if event.element.name == GUI_LABEL_NAME
        and event.button == defines.mouse_button_type.right then
        GUI.reset_position(game.players[event.player_index])
    end
end

function Events.on_gui_location_changed(event)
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

function Events.on_player_display_resolution_changed(event)
    GUI.reposition(event, game.players[event.player_index])
end

function Events.on_runtime_mod_setting_changed(event)
    -- This mod only owns per-player runtime settings. Global changes and
    -- unrelated settings must not be treated as player-specific updates.
    if event.setting_type ~= "runtime-per-user" then
        return
    end

    local setting = event.setting
    if setting ~= DISPLAY_ENABLED_SETTING
        and setting ~= DISPLAY_MODE_SETTING
        and setting ~= DISPLAY_X_SETTING
        and setting ~= DISPLAY_Y_SETTING then
        return
    end

    -- player_index is optional (for example, when a setting is changed by
    -- script or console), even for runtime-per-user setting events.
    local player_index = event.player_index
    if not player_index then
        return
    end

    local player = game.players[player_index]
    if not player then
        return
    end

    if setting == DISPLAY_ENABLED_SETTING or setting == DISPLAY_MODE_SETTING then
        GUI.apply(player)
    elseif setting == DISPLAY_X_SETTING or setting == DISPLAY_Y_SETTING then
        if State.get_display_mode(player) == "floating" and State.is_display_enabled(player) then
            GUI.reset_position(player)
        end
    end
end

function Events.on_configuration_changed()
    State.ensure_storage()

    for _, player in pairs(game.players) do
        -- Migrate legacy layout state, then rebuild the GUI without discarding saved positions.
        State.migrate_legacy_display_mode(player)
        GUI.init(player, true)
    end
end

function Events.on_init()
    State.initialize()

    for _, player in pairs(game.players) do
        GUI.init(player)
    end
end

function Events.on_player_created(event)
    GUI.init(game.players[event.player_index])
end

function Events.on_player_joined_game(event)
    GUI.init(game.players[event.player_index])
end

function Events.register()
    script.on_init(Events.on_init)
    script.on_nth_tick(60, on_nth_tick_60)
    script.on_nth_tick(60 * 60 * 60, on_nth_tick_hour)
    script.on_configuration_changed(Events.on_configuration_changed)
    script.on_event(defines.events.on_lua_shortcut, Events.on_lua_shortcut)
    script.on_event(defines.events.on_gui_click, Events.on_gui_click)
    script.on_event(defines.events.on_gui_location_changed, Events.on_gui_location_changed)
    script.on_event(defines.events.on_player_display_resolution_changed, Events.on_player_display_resolution_changed)
    script.on_event(defines.events.on_player_created, Events.on_player_created)
    script.on_event(defines.events.on_player_joined_game, Events.on_player_joined_game)
    script.on_event(defines.events.on_runtime_mod_setting_changed, Events.on_runtime_mod_setting_changed)
end

return Events
