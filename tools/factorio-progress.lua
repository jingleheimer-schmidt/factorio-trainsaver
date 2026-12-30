-- Use real train IDs and the public navigation calls. Select only one
-- eligible new target at a time so the order is independent of the map seed.
local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

local function setup()
    local p = game.connected_players[1]
    storage.player, storage.body = p, p.character
    p.force = game.create_force("ts-qa")
    local s = game.create_surface("ts-qa-yard")
    s.request_to_generate_chunks({80, 40}, 3)
    s.force_generate_chunk_requests()
    assert(p.teleport({0, 0}, s))
    call("reset_player_history")
    storage.engines = {}
    local function add(name, x, y)
        return assert(s.create_entity{name=name, position={x, y}, direction=defines.direction.east, force=p.force})
    end
    local ids = {}
    for n = 0, 99 do
        local x, y = n % 10 * 16 + 1, math.floor(n / 10) * 6 + 9
        for dx = -6, 6, 2 do add("straight-rail", x + dx, y) end
        local engine = add("locomotive", x, y)
        assert(engine.train.manual_mode and not ids[engine.train.id])
        ids[engine.train.id] = true
        storage.engines[n + 1] = engine
    end
    storage.engines[1].train.manual_mode = false
    call("start_trainsaver")
end

local function read()
    return remote.call("ts_watch", "read", storage.player.index)
end

local function check_progress(n)
    if not remote.interfaces.ts_watch then return end
    local state = read()
    assert(state.distinct == math.min(n, 100) and state.streak == n)
    for _, threshold in ipairs({25, 50, 100}) do
        local count = state.awards["trainsaver-view-" .. threshold .. "-trains"] or 0
        assert(count == (n >= threshold and 1 or 0), "Incorrect award at visit " .. n)
    end
    local length = math.min(n > 49 and n - 49 or n, 999)
    assert(state.history == length and state.cursor == length)
    if n == 1050 then
        assert(state.first == storage.engines[52])
        log("TS-QA PASS distinct IDs, 25/50/100 requests and 999-entry eviction")
    end
end

local function target(n)
    return storage.engines[(n - 1) % 100 + 1]
end

script.on_event(defines.events.on_tick, function()
    storage.visit = (storage.visit or -1) + 1
    local n = storage.visit
    if n == 0 then return setup() end
    if n > 1050 then return end
    local current = target(n)
    assert(call("trainsaver_target") == current, "Wrong train on visit " .. n)
    if n == 24 or n == 99 or n == 1050 then
        call("focus_previous_target")
        assert(call("trainsaver_target") == target(n - 1))
        call("focus_next_target")
        assert(call("trainsaver_target") == current)
    end
    check_progress(n)
    if n == 49 then call("reset_player_history") end
    if n == 1050 then
        call("end_trainsaver")
        assert(storage.player.character == storage.body and call("trainsaver_status") == "inactive")
        log("TS-QA PASS 1050 visits across 100 trains, reset and bidirectional navigation")
        return
    end
    current.train.manual_mode = true
    target(n + 1).train.manual_mode = false
    call("focus_next_target")
end)
