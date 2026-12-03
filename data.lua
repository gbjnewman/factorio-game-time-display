data:extend({
    {
        type = "sprite",
        name = "factorio-game-time-display-clock",
        filename = "__factorio-game-time-display__/graphics/gui/clock.png",
        width = 24,
        height = 24
    },
    {
        type = "shortcut",
        name = "game-time-display-toggle",
        order = "z[game-time-display]",
        action = "lua",
        toggleable = true,
        style = "default",
        icon = "__factorio-game-time-display__/graphics/shortcut/clock-56.png",
        icon_size = 56,
        small_icon = "__factorio-game-time-display__/graphics/shortcut/clock-24.png",
        small_icon_size = 24,
        localised_name = {"shortcut-name.game-time-display-toggle"},
        localised_description = {"shortcut-description.game-time-display-toggle"}
    }
})
