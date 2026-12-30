-- Observe verbose calls in an extracted test copy. Headless runs have no audio device.
local toggle_chatty
remote.add_interface("ts_verbose", {
    toggle = function(i, enabled)
        if enabled then
            game.get_player(i).mod_settings["ts-notable-events"] = {value=false}
            if storage.chatty then toggle_chatty() end
        end
        toggle_chatty()
        assert(storage.chatty == enabled)
    end,
    seen = function()
        return storage.qa_messages
    end,
})

local function print_verbose(message, options)
    assert(options and options.sound == defines.print_sound.never, "Verbose print allowed sound")
    storage.qa_messages = storage.qa_messages or {}
    if type(message) == "table" then
        storage.qa_messages[message[3][1]] = true
    else
        for _, fragment in ipairs({"arrived at waypoint", "wait_station_until_tick", "wait_signal_until_tick"}) do
            if message:find(fragment, 1, true) then storage.qa_messages[fragment] = true end
        end
    end
    game.print(message, options)
end

return {
    print = print_verbose,
    bind = function(toggle) toggle_chatty = toggle end,
}
