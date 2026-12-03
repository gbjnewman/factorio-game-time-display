data:extend({
    {
        type = "int-setting",
        name = "game-time-display-x",
        setting_type = "runtime-per-user",
        minimum_value = 0,
        default_value = 0,
        order = "a"
    },
    {
        type = "int-setting",
        name = "game-time-display-y",
        setting_type = "runtime-per-user",
        minimum_value = 0,
        default_value = 0,
        order = "b"
    },
    {
        type = "bool-setting",
        name = "game-time-display-enabled",
        setting_type = "runtime-per-user",
        default_value = true,
        order = "c"
    },
    {
        type = "string-setting",
        name = "game-time-display-mode",
        setting_type = "runtime-per-user",
        default_value = "floating",
        allowed_values = {"floating", "docked"},
        order = "d"
    },
})
