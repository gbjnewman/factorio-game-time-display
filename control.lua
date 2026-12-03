require "constants"

local mod_gui = require("mod-gui")

local function is_floating_mode(player)
    local player_settings = settings.get_player_settings(player)
    local display_setting = player_settings[DISPLAY_MODE_SETTING_NAME]
    return display_setting == nil or display_setting.value
end

local function get_existing_button_flow(player)
    local top = player.gui.top

    -- Support the legacy flow used by older versions of mod-gui.
    if top.mod_gui_button_flow then
        return top.mod_gui_button_flow
    end

    -- Do not call mod_gui.get_button_flow() here: it creates the flow when
    -- missing, which would leave an empty mod GUI frame in floating mode.
    local top_frame = top.mod_gui_top_frame
    if top_frame and top_frame.valid then
        return top_frame.mod_gui_inner_frame
    end

    return nil
end

local function get_embedded_button(player)
    local button_flow = get_existing_button_flow(player)
    return button_flow and button_flow[GUI_BUTTON_NAME]
end

function update_timer(player)
    local base = math.floor(game.tick / 60)
    local seconds = base % 60
    local minutes = math.floor(base / 60) % 60
    local hours = math.floor(base / 3600)

    local caption = string.format("%02d:%02d", minutes, seconds)
    if hours > 0 then
        caption = string.format("%d:%s", hours, caption)
    end

    local display
    if is_floating_mode(player) then
        local frame = player.gui.screen[GUI_FRAME_NAME]
        display = frame and frame[GUI_LABEL_NAME]
    else
        display = get_embedded_button(player)
    end

    if display then
        display.caption = caption
    end
end

function create_gui(player)
    local existing_frame = player.gui.screen[GUI_FRAME_NAME]
    if existing_frame then
        existing_frame.destroy()
    end

    local frame = player.gui.screen.add{
        type = "frame",
        name = GUI_FRAME_NAME
    }

    frame.direction = "horizontal"
    frame.style.padding = {0, 6, 0, 6}

    local label = frame.add{
        type = "label",
        name = GUI_LABEL_NAME,
        tooltip = {"game-time-display.floating-tooltip"}
    }

    -- Keep the clock label dedicated to dragging. Docking has its own button
    -- so a drag cannot accidentally be interpreted as a click-to-dock action.
    label.drag_target = frame

    frame.add{
        type = "button",
        name = GUI_DOCK_BUTTON_NAME,
        caption = {"game-time-display.dock"},
        style = mod_gui.button_style,
        tooltip = {"game-time-display.dock-tooltip"}
    }
end

function create_embedded_gui(player)
    local button_flow = mod_gui.get_button_flow(player)

    local existing_button = button_flow[GUI_BUTTON_NAME]
    if existing_button then
        existing_button.destroy()
    end

    button_flow.add{
        type = "button",
        name = GUI_BUTTON_NAME,
        caption = "00:00",
        style = mod_gui.button_style,
        tooltip = {"game-time-display.embedded-tooltip"}
    }
end

function destroy_gui(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    if frame then
        frame.destroy()
    end
end

function destroy_embedded_gui(player)
    local button = get_embedded_button(player)
    if button then
        button.destroy()
    end
end

function reset_gui_location(player)
    local x = settings.get_player_settings(player)["game-time-display-x"].value
    local y = settings.get_player_settings(player)["game-time-display-y"].value
    set_gui_location(player, x, y)
    set_gui_location(player, x, y) -- Call twice to override location buffering.
end

function save_gui_location(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    if not frame then
        return
    end

    -- Buffer the previous location because on_gui_location_changed() can
    -- fire before on_player_display_resolution_changed().
    local player_state = storage.ptplus[player.name]
    player_state.loc1 = player_state.loc2
    player_state.loc2 = {x = frame.location.x, y = frame.location.y}
end

function reposition_gui(event, player)
    if not (storage.ptplus[player.name] and storage.ptplus[player.name].loc1) then
        return
    end

    local currw = player.display_resolution.width
    local currh = player.display_resolution.height
    local prevw = event.old_resolution.width
    local prevh = event.old_resolution.height

    local saved_location = storage.ptplus[player.name].loc1
    local x = math.floor(saved_location.x / prevw * currw)
    local y = math.floor(saved_location.y / prevh * currh)

    set_gui_location(player, x, y)
    set_gui_location(player, x, y) -- Call twice to override location buffering.
end

function snap_gui(player)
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
    local label = player.gui.screen[GUI_FRAME_NAME][GUI_LABEL_NAME]
    local caption = label.caption
    local width_char = 8
    local width_colon = 2
    local width_margin = 9
    local character_count = #string.gsub(caption, ":", "")
    local colon_count = #caption - character_count

    return character_count * width_char + colon_count * width_colon + 2 * width_margin
end

function set_gui_location(player, x, y)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    if not frame then
        return
    end

    frame.location = {x, y}
    save_gui_location(player)
end

local function apply_display_mode(player, force)
    local player_state = storage.ptplus[player.name] or {}
    storage.ptplus[player.name] = player_state

    local floating = is_floating_mode(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    local embedded_button = get_embedded_button(player)

    -- Avoid rebuilding the GUI when a setting-change event follows a mode
    -- switch that was already applied by one of the display controls.
    if not force then
        if floating and frame and not embedded_button then
            update_timer(player)
            return
        end

        if not floating and embedded_button and not frame then
            update_timer(player)
            return
        end
    end

    -- Save the floating position before removing its frame.
    if frame then
        save_gui_location(player)
    end

    destroy_gui(player)
    destroy_embedded_gui(player)

    if floating then
        create_gui(player)

        local saved_location = player_state.loc2
        if saved_location then
            set_gui_location(player, saved_location.x, saved_location.y)
            set_gui_location(player, saved_location.x, saved_location.y)
        else
            reset_gui_location(player)
        end
    else
        create_embedded_gui(player)
    end

    update_timer(player)
end

local function set_display_mode(player, floating)
    local player_settings = settings.get_player_settings(player)

    if player_settings[DISPLAY_MODE_SETTING_NAME].value ~= floating then
        player_settings[DISPLAY_MODE_SETTING_NAME] = {value = floating}
    end

    apply_display_mode(player)
end

function init_gui(player)
    apply_display_mode(player, true)
end

--------------------------------------------------------------------------------
-- Event handlers

local function on_nth_tick_60()
    for _, player in pairs(game.players) do
        if storage.ptplus[player.name] ~= nil then
            update_timer(player)
        end
    end
end

local function on_nth_tick_hour()
    for _, player in pairs(game.players) do
        if storage.ptplus[player.name] ~= nil and is_floating_mode(player) then
            snap_gui(player)
        end
    end
end

local function on_configuration_changed(event)
    storage.ptplus = storage.ptplus or {}

    for _, player in pairs(game.players) do
        init_gui(player)
    end
end

local function on_player_created(event)
    local player = game.players[event.player_index]
    init_gui(player)
end

local function on_gui_click(event)
    local player = game.players[event.player_index]

    if event.element.name == GUI_LABEL_NAME
        and event.button == defines.mouse_button_type.right then
        reset_gui_location(player)
    elseif event.element.name == GUI_DOCK_BUTTON_NAME
        and event.button == defines.mouse_button_type.left then
        set_display_mode(player, false)
    elseif event.element.name == GUI_BUTTON_NAME
        and event.button == defines.mouse_button_type.left then
        set_display_mode(player, true)
    end
end

local function on_gui_location_changed(event)
    if event.element.name == GUI_FRAME_NAME then
        local player = game.players[event.player_index]
        snap_gui(player)
    end
end

local function on_player_display_resolution_changed(event)
    local player = game.players[event.player_index]
    if is_floating_mode(player) then
        reposition_gui(event, player)
    end
end

local function on_runtime_mod_setting_changed(event)
    local player = game.players[event.player_index]
    if not player then
        return
    end

    if event.setting == DISPLAY_MODE_SETTING_NAME then
        apply_display_mode(player)
    elseif event.setting == "game-time-display-x" or event.setting == "game-time-display-y" then
        if is_floating_mode(player) then
            reset_gui_location(player)
        end
    end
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
script.on_event(defines.events.on_player_created, on_player_created)
script.on_event(defines.events.on_gui_click, on_gui_click)
script.on_event(defines.events.on_gui_location_changed, on_gui_location_changed)
script.on_event(defines.events.on_player_display_resolution_changed, on_player_display_resolution_changed)
script.on_event(defines.events.on_runtime_mod_setting_changed, on_runtime_mod_setting_changed)
