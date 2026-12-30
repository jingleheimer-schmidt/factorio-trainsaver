-- Launch a real rocket. The observed spider run watches all ten minutes,
-- ordering the launch at 9:30. The shorter train cases cover scope on/off.
local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

local function setup(p)
    assert(p.mod_settings["ts-secrets"].value == enabled)
    storage.player, storage.body = p, p.character
    p.force = game.create_force("ts-qa")
    local surface = game.create_surface("ts-qa-launch")
    surface.request_to_generate_chunks({80, 80}, 2)
    surface.force_generate_chunk_requests()
    assert(p.teleport({50, 50}, surface))
    local function add(name, x, y)
        return assert(surface.create_entity{name=name, position={x, y}, force=p.force, direction=defines.direction.east})
    end
    if kind == "spider" then
        storage.original = add("spidertron", 60, 60)
    else
        for x = 51, 91, 2 do add("straight-rail", x, 61) end
        local stop = add("train-stop", 85, 63)
        stop.backer_name = "Observatory"
        storage.original = add("locomotive", 61, 61)
        assert(storage.original.insert{name="nuclear-fuel", count=1} > 0)
        storage.original.train.schedule = {current=1, records={
            {station=stop.backer_name, wait_conditions={{type="time", ticks=6000}}}
        }}
        storage.original.train.manual_mode = false
    end
    storage.silo = add("rocket-silo", 80, 80)
    storage.silo.rocket_parts = 100
    call("start_trainsaver")
    storage.begin = game.tick
end

script.on_event(defines.events.on_rocket_launch_ordered, function(e)
    assert(e.rocket_silo == storage.silo)
    storage.rocket = e.rocket
end)

script.on_event(defines.events.on_rocket_launched, function()
    -- Resume past Freeplay's first-launch win screen in this disposable run.
    if game.finished then game.reset_game_state() end
end)

script.on_event(defines.events.on_tick, function()
    if storage.done then return end
    if not storage.player then setup(game.connected_players[1]) end
    local p, silo = storage.player, storage.silo
    silo.energy = 100000000
    local target = call("trainsaver_target")
    if not storage.start then
        if kind == "spider" and remote.interfaces.ts_watch and game.tick - storage.begin < 34200 then
            assert(target == storage.original)
            return
        end
        if silo.rocket_silo_status ~= defines.rocket_silo_status.rocket_ready then return end
        assert(target == storage.original)
        if kind == "train" then assert(target.train.state == defines.train_state.wait_station) end
        if remote.interfaces.ts_watch then
            local state = remote.call("ts_watch", "read", p.index)
            storage.before = state.streak
            if kind == "spider" then assert(state.streak == 34200) end
        end
        storage.start = game.tick
        assert(silo.launch_rocket())
        return
    end
    local elapsed = game.tick - storage.start
    assert(call("trainsaver_status") == "active")
    if target == silo then
        assert(enabled and not storage.resumed)
        storage.watched = true
    else
        assert(target == storage.original)
        if storage.watched then storage.resumed = true end
    end
    if remote.interfaces.ts_watch then
        local state = remote.call("ts_watch", "read", p.index)
        assert(state.streak == storage.before + elapsed and state.total == state.streak)
        assert((state.awards["trainsaver-a-spectacular-view"] or 0) == (storage.watched and 1 or 0))
        assert((state.awards["trainsaver-continuous-10-minutes"] or 0) == (state.streak >= 36000 and 1 or 0))
    end
    if elapsed == 1810 then
        assert(storage.rocket and not storage.rocket.valid)
        assert(not enabled or (storage.watched and storage.resumed))
        call("end_trainsaver")
        assert(p.character == storage.body)
        storage.done = true
        if remote.interfaces.ts_watch then
            log("TS-QA PASS rocket clock and requests at " .. (storage.before + elapsed) .. " ticks")
        end
        log("TS-QA PASS rocket scope " .. tostring(enabled) .. " " .. kind)
    end
end)
