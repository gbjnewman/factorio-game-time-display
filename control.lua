require "constants"

local function get_player_state(player)
    storage.ptplus = storage.ptplus or {}

    local player_state = storage.ptplus[player.name]
    if not player_state then
        player_state = {}
        storage.ptplus[player.name] = player_state
    end

    -- The display is enabled by default, including when upgrading from 0.2.x.
    if player_state.visible == nil then
        player_state.visible = true
    end

    return player_state
end

local function update_shortcut_state(player, visible)
    player.set_shortcut_toggled(SHORTCUT_NAME, visible)
end

local function destroy_legacy_embedded_button(player)
    local top = player.gui.top
    local button_flow = top.mod_gui_button_flow

    if not button_flow then
        local top_frame = top.mod_gui_top_frame
        if top_frame and top_frame.valid then
            button_flow = top_frame.mod_gui_inner_frame
        end
    end

    if button_flow then
        local old_button = button_flow[LEGACY_GUI_BUTTON_NAME]
        if old_button then
            old_button.destroy()
        end
    end
end

local function update_timer(player)
    local player_state = get_player_state(player)
    if not player_state.visible then
        return
    end

    local frame = player.gui.screen[GUI_FRAME_NAME]
    local label = frame and frame[GUI_LABEL_NAME]
    if not label then
        return
    end

    local total_seconds = math.floor(game.tick / 60)
    local seconds = total_seconds % 60
    local minutes = math.floor(total_seconds / 60) % 60
    local hours = math.floor(total_seconds / 3600)

    if hours > 0 then
        label.caption = string.format("%d:%02d:%02d", hours, minutes, seconds)
    else
        label.caption = string.format("%02d:%02d", minutes, seconds)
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

local function apply_visibility(player)
    local player_state = get_player_state(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]

    if player_state.visible then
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

        update_timer(player)
    else
        if frame then
            save_gui_location(player)
            destroy_gui(player)
        end
    end

    update_shortcut_state(player, player_state.visible)
end

local function init_gui(player, rebuild)
    get_player_state(player)
    destroy_legacy_embedded_button(player)

    if rebuild then
        save_gui_location(player)
        destroy_gui(player)
    end

    apply_visibility(player)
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
    if not player_state.visible or not player_state.loc1 then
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
        local player_state = storage.ptplus and storage.ptplus[player.name]
        if player_state and player_state.visible then
            update_timer(player)
        end
    end
end

local function on_nth_tick_hour()
    for _, player in pairs(game.players) do
        local player_state = storage.ptplus and storage.ptplus[player.name]
        if player_state and player_state.visible then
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

    local player_state = get_player_state(player)
    player_state.visible = not player_state.visible
    apply_visibility(player)
end

local function on_gui_click(event)
    if event.element.name == GUI_LABEL_NAME
        and event.button == defines.mouse_button_type.right then
        reset_gui_location(game.players[event.player_index])
    end
end

local function on_gui_location_changed(event)
    if event.element.name == GUI_FRAME_NAME then
        snap_gui(game.players[event.player_index])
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

    if event.setting == "game-time-display-x" or event.setting == "game-time-display-y" then
        local player_state = get_player_state(player)
        if player_state.visible then
            reset_gui_location(player)
        end
    end
end

local function on_configuration_changed()
    storage.ptplus = storage.ptplus or {}

    for _, player in pairs(game.players) do
        -- Rebuild the old floating frame to remove the former Dock button.
        -- Players who previously used embedded mode return to floating mode.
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
