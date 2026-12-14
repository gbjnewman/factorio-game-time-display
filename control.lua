local Events = require("runtime.events")

Events.register()

-- Load test helpers only when the dedicated CI test mod is active.
if script.active_mods["factorio-game-time-display-tests"] then
    local TestInterface = require("runtime.test_interface")
    TestInterface.register()
end
