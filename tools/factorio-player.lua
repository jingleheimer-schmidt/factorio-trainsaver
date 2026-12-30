-- Temporary companion mod. Only the instrumented rerun exposes request counts.
local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

local function watching(entity)
    assert(call("trainsaver_status") == "active")
    assert(storage.player.controller_type == defines.controllers.cutscene)
    assert(call("trainsaver_target") == entity)
end

local function restored()
    local p = storage.player
    assert(call("trainsaver_status") == "inactive" and not call("trainsaver_target"),
           "Expected inactive with no target, got " .. call("trainsaver_status"))
    assert(p.controller_type == defines.controllers.character and p.character == storage.body)
    assert(p.surface == storage.home and p.game_view_settings.show_entity_info == storage.alt)
end

local function setup()
    local p = assert(game.connected_players[1], "Use a single-player save with a character")
    storage.player = p
    assert(#game.connected_players == 1 and p.character and not p.vehicle
           and p.controller_type == defines.controllers.character, "Start on foot")
    assert(p.mod_settings["ts-secrets"].value, "Enable scope creep in the input save")
    assert(p.mod_settings["ts-transition-speed"].value == 0, "Use default transition speed")
    storage.body, storage.alt = p.character, p.game_view_settings.show_entity_info
    -- Isolate selection from the input factory. Only the in-memory benchmark is changed.
    p.force = game.create_force("ts-qa")
    local home = game.create_surface("ts-qa-home")
    storage.home = home
    home.request_to_generate_chunks({0, 0}, 1)
    home.force_generate_chunk_requests()
    assert(p.teleport({0, 0}, home))
    call("reset_player_history")
    call("start_trainsaver")
    restored()
    for x = -13, 13, 2 do
        assert(home.create_entity{name="straight-rail", position={x, 9}, force=p.force, direction=defines.direction.east})
    end
    storage.loco = assert(home.create_entity{name="locomotive", position={1, 9}, force=p.force, direction=defines.direction.east})
    storage.loco.train.manual_mode = false
    call("start_trainsaver")
end

local function hit(cause)
    assert(storage.body.damage(2, "enemy", "impact", nil, cause) > 0, "Damage did not reach character")
    restored()
    if remote.interfaces.ts_watch then
        local awards = remote.call("ts_watch", "read", storage.player.index).awards
        storage.hits = (storage.hits or 0) + 1
        assert(awards["trainsaver-character-damaged"] == storage.hits)
        assert((awards["trainsaver-damaged-by-followed-train"] or 0) == (storage.hits == 1 and 0 or 1))
        if storage.hits == 3 then log("TS-QA PASS nonfatal requests and attribution") end
    end
end

local steps = {
    [1] = setup,
    [4] = function()
        watching(storage.loco)
        hit(nil)
        log("TS-QA PASS train start and unattributed damage")
        call("start_trainsaver")
    end,
    [7] = function()
        watching(storage.loco)
        hit(storage.loco)
        log("TS-QA PASS followed locomotive damage")
        call("start_trainsaver")
    end,
    [10] = function()
        watching(storage.loco)
        storage.spider = assert(game.surfaces.nauvis.create_entity{
            name="spidertron", position={30, 30}, force=storage.player.force
        })
        call("focus_next_target")
        watching(storage.spider)
        assert(storage.player.surface == storage.spider.surface)
        call("focus_previous_target")
        watching(storage.loco)
        call("focus_next_target")
        watching(storage.spider)
        hit(storage.loco)
        log("TS-QA PASS cross-surface history and former train damage")
        storage.loco.train.manual_mode = true
        call("start_trainsaver")
        watching(storage.spider)
        call("toggle_trainsaver")
    end,
    [50] = function()
        restored()
        log("TS-QA PASS spider fallback and cross-surface exit")
        storage.loco.train.manual_mode = false
        call("start_trainsaver")
    end,
    [54] = function()
        watching(storage.loco)
        call("toggle_trainsaver")
    end,
    [60] = function()
        assert(call("trainsaver_status") == "active", "Restored during final waypoint")
        call("toggle_trainsaver")
        restored()
        log("TS-QA PASS interrupt return")
        call("start_trainsaver")
    end,
    [65] = function()
        watching(storage.loco)
        call("toggle_trainsaver")
    end,
    [105] = function()
        restored()
        log("TS-QA PASS finish return and restore original character")
        storage.player.set_controller{type=defines.controllers.remote, position={20, 20}, surface=game.surfaces.nauvis}
        call("start_trainsaver")
    end,
    [110] = function()
        watching(storage.loco)
        call("end_trainsaver")
        local p = storage.player
        assert(p.controller_type == defines.controllers.remote and p.surface == game.surfaces.nauvis)
        assert(p.position.x == 20 and p.position.y == 20)
        p.exit_remote_view()
        restored()
        log("TS-QA PASS remote view and physical character on separate surfaces")
        log("TS-QA COMPLETE")
    end,
}

script.on_event(defines.events.on_tick, function()
    storage.step = (storage.step or 0) + 1
    local step = steps[storage.step]
    if step then step() end
end)
