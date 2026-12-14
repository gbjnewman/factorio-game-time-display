local constants = require("runtime.constants")
local State = require("runtime.state")
local mod_gui = require("mod-gui")

local GUI = {}

local GUI_FRAME_NAME = constants.GUI_FRAME_NAME
local GUI_LABEL_NAME = constants.GUI_LABEL_NAME
local GUI_MODE_BUTTON_NAME = constants.GUI_MODE_BUTTON_NAME
local SHORTCUT_NAME = constants.SHORTCUT_NAME
local LEGACY_GUI_BUTTON_NAME = constants.LEGACY_GUI_BUTTON_NAME
local LEGACY_GUI_TOGGLE_BUTTON_NAME = constants.LEGACY_GUI_TOGGLE_BUTTON_NAME
local GUI_SNAP_MARGIN = constants.GUI_SNAP_MARGIN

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
    State.ensure_player(player)
    local caption = get_clock_caption()

    if State.get_display_mode(player) == "docked" then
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

    State.save_position(player, frame.location.x, frame.location.y)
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
    local position = State.get_default_position(player)

    set_gui_location(player, position.x, position.y)
    set_gui_location(player, position.x, position.y) -- Override Factorio's location buffering.
end

local function apply_display(player)
    State.ensure_player(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]

    -- The per-player mod setting hides the clock without changing its mode.
    if not State.is_display_enabled(player) then
        if frame then
            save_gui_location(player)
            destroy_gui(player)
        end

        remove_docked_button(player)
        update_shortcut_state(player, State.get_display_mode(player) == "docked")
        return
    end

    local display_mode = State.get_display_mode(player)

    if display_mode == "floating" then
        -- There is deliberately no clock icon in the top-left mod button flow
        -- while the clock is floating.
        remove_docked_button(player)

        if not frame then
            create_gui(player)

            local saved_location = State.get_saved_position(player)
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

    update_shortcut_state(player, State.get_display_mode(player) == "docked")
    update_timer(player)
end

local function calc_width(player)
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

local function reposition_gui(event, player)
    State.ensure_player(player)
    local saved_location = State.get_previous_position(player)
    if State.get_display_mode(player) ~= "floating" or not saved_location then
        return
    end

    local current_width = player.display_resolution.width
    local current_height = player.display_resolution.height
    local previous_width = event.old_resolution.width
    local previous_height = event.old_resolution.height

    if previous_width <= 0 or previous_height <= 0 then
        return
    end

    local x = math.floor(saved_location.x / previous_width * current_width)
    local y = math.floor(saved_location.y / previous_height * current_height)

    set_gui_location(player, x, y)
    set_gui_location(player, x, y)
end

function GUI.apply(player)
    apply_display(player)
end

function GUI.init(player, rebuild)
    State.ensure_player(player)
    remove_legacy_buttons(player)

    if rebuild then
        save_gui_location(player)
        destroy_gui(player)
    end

    apply_display(player)
end

function GUI.update_timer(player)
    update_timer(player)
end

function GUI.reset_position(player)
    reset_gui_location(player)
end

function GUI.snap(player)
    snap_gui(player)
end

function GUI.reposition(event, player)
    reposition_gui(event, player)
end

function GUI.set_position(player, x, y)
    if State.get_display_mode(player) ~= "floating" then
        error("Cannot move the clock while it is not floating")
    end

    set_gui_location(player, x, y)
end

function GUI.get_snapshot(player)
    local frame = player.gui.screen[GUI_FRAME_NAME]
    local label = frame and frame[GUI_LABEL_NAME]
    local button = get_docked_button(player)
    local saved_location = State.get_saved_position(player)

    return {
        floating_visible = frame ~= nil and frame.valid or false,
        floating_caption = label and label.caption or nil,
        floating_drag_target_matches = label ~= nil and label.drag_target == frame,
        floating_x = frame and frame.location.x or nil,
        floating_y = frame and frame.location.y or nil,
        docked_visible = button ~= nil and button.valid or false,
        docked_caption = button and button.caption or nil,
        docked_button_type = button and button.type or nil,
        docked_button_in_mod_gui = button ~= nil and button.parent == get_button_flow(player),
        saved_x = saved_location and saved_location.x or nil,
        saved_y = saved_location and saved_location.y or nil
    }
end

return GUI
