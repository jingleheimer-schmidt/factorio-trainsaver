-- Optional full-length benchmark. No time seeding. Alternate two train views
-- every half hour to keep each individual waypoint under its natural timeout.
local awards = {
    ["continuous-10-minutes"] = 36000, ["continuous-30-minutes"] = 108000,
    ["continuous-60-minutes"] = 216000, ["1-hours-total"] = 216000,
    ["2-hours-total"] = 432000, ["5-hours-total"] = 1080000,
}

local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

local function setup()
    local p = assert(game.connected_players[1])
    assert(p.mod_settings["ts-time-wait"].value == 60)
    storage.player, storage.body, storage.start = p, p.character, game.tick
    p.force = game.create_force("ts-qa")
    local s = game.create_surface("ts-qa-endurance", {width=64, height=64})
    s.request_to_generate_chunks({0, 0}, 1)
    s.force_generate_chunk_requests()
    assert(p.teleport({0, 0}, s))
    local function add(name, x, y)
        return assert(s.create_entity{name=name, position={x, y}, direction=defines.direction.east, force=p.force})
    end
    storage.engines = {}
    for i, y in ipairs({9, 17}) do
        for x = -9, 9, 2 do add("straight-rail", x, y) end
        storage.engines[i] = add("locomotive", 1, y)
    end
    storage.engines[1].train.manual_mode = false
    call("start_trainsaver")
end

script.on_event(defines.events.on_tick, function()
    if not storage.start then return setup() end
    local elapsed = game.tick - storage.start
    -- All boundaries fall on multiples of 36000. Sample the adjacent ticks too.
    if (elapsed + 1) % 36000 > 2 then return end
    local state = remote.call("ts_watch", "read", storage.player.index)
    assert(state.streak == elapsed and state.total == elapsed, "Clock mismatch at " .. elapsed)
    for name, deadline in pairs(awards) do
        assert((state.awards["trainsaver-" .. name] or 0) == (elapsed >= deadline and 1 or 0), name)
        if elapsed == deadline then log("TS-QA PASS " .. name .. " at tick " .. elapsed) end
    end
    local current = math.floor((elapsed - 1) / 108000) % 2 + 1
    assert(call("trainsaver_target") == storage.engines[current])
    if elapsed == 1080001 then
        assert(state.distinct == 2 and state.history == 11)
        call("end_trainsaver")
        assert(storage.player.character == storage.body)
        log("TS-QA PASS five hours without setting counters")
    elseif elapsed % 108000 == 0 then
        storage.engines[3-current].train.manual_mode = false
        call("focus_next_target")
    end
end)
