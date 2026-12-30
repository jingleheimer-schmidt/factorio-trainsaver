-- Measure native waypoint events. Use a stationary target exactly 300 tiles from the character.
local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

script.on_event(defines.events.on_tick, function()
    if storage.player then return end
    local p = assert(game.connected_players[1])
    assert(p.mod_settings["ts-time-wait"].value == 1 and p.mod_settings["ts-transition-speed"].value == speed)
    storage.player, storage.body = p, p.character
    p.force = game.create_force("ts-qa")
    local home = game.create_surface("ts-qa-timeout")
    for _, x in ipairs({1, 301}) do home.request_to_generate_chunks({x, 9}, 1) end
    home.force_generate_chunk_requests()
    assert(p.teleport({1, 9}, home))
    local function add(name, x)
        return assert(home.create_entity{name=name, position={x, 9}, force=p.force, direction=defines.direction.east})
    end
    if kind == "train" then
        for x = 293, 309, 2 do add("straight-rail", x) end
        storage.target = add("locomotive", 301)
        storage.target.train.manual_mode = false
    else
        storage.target = add("spidertron", 301)
    end
    storage.start = game.tick
    call("start_trainsaver")
end)

script.on_event(defines.events.on_cutscene_waypoint_reached, function(e)
    assert(e.player_index == storage.player.index and call("trainsaver_target") == storage.target)
    assert(call("trainsaver_status") == "active")
    if e.waypoint_index == 1 then
        storage.first = game.tick
    else
        assert(e.waypoint_index == 2 and storage.first)
        storage.last = game.tick
    end
end)

script.on_event(defines.events.on_cutscene_finished, function(e)
    local p = storage.player
    assert(e.player_index == p.index and storage.last == game.tick)
    -- 2.0.77 sends each event at the end of its wait. The transition and
    -- wait share a tick when travel takes time. Train starts are queued.
    local travel = speed == 0 and 0 or 179
    local queued = kind == "train" and 1 or 0
    assert(storage.first - storage.start == queued + travel + 3600)
    assert(storage.last - storage.first == travel + 60)
    assert(p.controller_type == defines.controllers.character and p.character == storage.body)
    assert(call("trainsaver_status") == "inactive" and not call("trainsaver_target"))
    log("TS-QA PASS timeout " .. kind .. " " .. speed)
end)
