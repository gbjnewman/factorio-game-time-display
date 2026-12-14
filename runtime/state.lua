local constants = require("runtime.constants")

local State = {}

local function get_player_state(player)
    State.ensure_storage()

    local player_state = storage.ptplus[player.name]
    if not player_state then
        player_state = {}
        storage.ptplus[player.name] = player_state
    end

    return player_state
end

local function get_existing_player_state(player)
    return storage.ptplus and storage.ptplus[player.name]
end

local function copy_position(position)
    if not position then
        return nil
    end

    return {x = position.x, y = position.y}
end

function State.initialize()
    storage.ptplus = {}
end

function State.ensure_storage()
    storage.ptplus = storage.ptplus or {}
end

function State.ensure_player(player)
    get_player_state(player)
end

function State.has_player(player)
    return storage.ptplus ~= nil and storage.ptplus[player.name] ~= nil
end

function State.get_display_mode(player)
    local mode = settings.get_player_settings(player)[constants.DISPLAY_MODE_SETTING].value
    if mode == "docked" then
        return "docked"
    end
    return "floating"
end

function State.set_display_mode(player, mode)
    settings.get_player_settings(player)[constants.DISPLAY_MODE_SETTING] = {value = mode}
end

function State.is_display_enabled(player)
    return settings.get_player_settings(player)[constants.DISPLAY_ENABLED_SETTING].value
end

function State.set_display_enabled(player, enabled)
    settings.get_player_settings(player)[constants.DISPLAY_ENABLED_SETTING] = {value = enabled}
end

function State.get_default_position(player)
    local player_settings = settings.get_player_settings(player)
    return {
        x = player_settings[constants.DISPLAY_X_SETTING].value,
        y = player_settings[constants.DISPLAY_Y_SETTING].value
    }
end

function State.get_saved_position(player)
    local player_state = get_existing_player_state(player)
    return copy_position(player_state and player_state.loc2)
end

function State.get_previous_position(player)
    local player_state = get_existing_player_state(player)
    return copy_position(player_state and player_state.loc1)
end

function State.save_position(player, x, y)
    local player_state = get_player_state(player)

    -- Retain the previous location for resolution-change handling.
    player_state.loc1 = player_state.loc2
    player_state.loc2 = {x = x, y = y}
end

function State.migrate_legacy_display_mode(player)
    local player_state = get_existing_player_state(player)
    if player_state and (player_state.mode == "floating" or player_state.mode == "docked") then
        State.set_display_mode(player, player_state.mode)
        player_state.mode = nil
        return true
    end

    return false
end

return State
