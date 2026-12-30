-- A single-player copy enters a private headless server with its player still
-- connected during on_init. Save once on the next tick and benchmark that save
-- against both release packages. The benchmark does not reconnect the player.
local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

local function watching(entity)
    assert(entity.valid and call("trainsaver_target") == entity)
    assert(call("trainsaver_status") == "active")
    assert(storage.player.controller_type == defines.controllers.cutscene)
end

script.on_init(function()
    local p = assert(game.connected_players[1], "Use a single-player save with a character")
    assert(p.controller_type == defines.controllers.character and p.character and not p.vehicle)
    storage.player, storage.body = p, p.character
    p.force = game.create_force("ts-migration")
    local surface = game.create_surface("ts-migration")
    surface.request_to_generate_chunks({0,0}, 1)
    surface.force_generate_chunk_requests()
    assert(p.teleport({0,0}, surface))
    local function add(name, x, y)
        return assert(surface.create_entity{
            name=name, position={x,y}, force=p.force, direction=defines.direction.east
        })
    end
    for y = 9, 17, 8 do
        for x = -13, 13, 2 do add("straight-rail", x, y) end
    end
    local stop = add("train-stop", 11, 11)
    stop.backer_name = "Lily Pad"
    local a, b = add("locomotive", -7, 9), add("locomotive", -7, 17)
    storage.first, storage.second, storage.stop = a, b, stop
    storage.spider = add("spidertron", 15, -9)
    a.train.manual_mode, b.train.manual_mode = false, false
    call("reset_player_history")
    remote.call("ts_migration", "seed", p, a, b, stop)
    assert(a.insert{name="nuclear-fuel", count=1} == 1)
    a.train.schedule = {current=1, records={{station=stop.backer_name}}}
    watching(b)
end)

script.on_configuration_changed(function(event)
    if phase == "reload" then
        assert(not event.mod_changes.trainsaver and event.mod_changes["ts-qa"])
        storage.reconfigured = true
    elseif storage.saved then
        local change = assert(event.mod_changes.trainsaver)
        assert(change.old_version == "0.1.1" and change.new_version == "0.1.2")
        storage.upgraded = true
    end
end)

script.on_event(defines.events.on_tick, function()
    if storage.checked or (phase == "update" and storage.updated) then return end
    if phase == "seed" then
        if storage.saved then return end
        assert(game.is_multiplayer() and script.active_mods.trainsaver == "0.1.1")
        storage.saved = true
        log("TS-QA populated 0.1.1")
        game.server_save("ts-migration")
        return
    end
    local version = script.active_mods.trainsaver
    assert(version == "0.1.1" or (version == "0.1.2" and storage.upgraded))
    local p = storage.player
    if storage.offline then
        assert(not p.connected)
        watching(storage.second)
        storage.offline = storage.offline + 1
        if storage.offline == 600 then
            remote.call("ts_progress", "verify", p, storage.first, storage.second)
            log("TS-QA PASS reloaded seeded timers and both distinct train IDs, 600 offline ticks")
            storage.checked = true
        end
        return
    end
    local settings = p.mod_settings
    local signal = settings["ts-wait-at-signal"].value
    local station = settings["ts-station-minimum"].value
    local driving = settings["ts-driving-minimum"].value
    local zoom = settings["ts-zoom"].value
    log(("TS-QA %s connected=%s signal=%s station=%s driving=%s zoom=%s transition=%s")
        :format(version, tostring(p.connected), signal, station, driving, zoom, settings["ts-transition-speed"].value))
    assert(settings["ts-transition-speed"].value == 92.5 and zoom == 0.55)
    assert(storage.first.train.path_end_stop == storage.stop)
    watching(storage.second)
    if phase == "reload" then
        assert(storage.updated and storage.reconfigured)
        assert(signal == 1.5 and station == 2.25 and driving == 0.05,
               "Fractional minimums changed after reload")
        log("TS-QA PASS reloaded fractional values after unrelated mod upgrade")
        if remote.interfaces.ts_progress then
            -- The uninstrumented pass tests navigation while the first train
            -- is en route. Leave the second view active here to test its clocks.
            assert(not p.connected)
            remote.call("ts_progress", "verify", p, storage.first, storage.second)
            storage.offline = 0
            return
        end
    else
        assert(storage.body.valid)
        if version == "0.1.1" then
            assert(signal == 13 and station == 7 and driving == 3, "Missing saved 0.1.1 overrides")
            log("TS-QA PASS 0.1.1 timing overrides persisted")
        else
            -- Factorio 2.0.77 uses the clean profile's values when these settings change type.
            assert(signal == 30 and station == 5 and driving == 10, "Unexpected clean profile minimums")
            log("TS-QA PASS 0.1.2 timing minimums match the clean profile")
        end
    end
    call("focus_previous_target")
    watching(storage.first)
    call("focus_next_target")
    watching(storage.second)
    if phase == "update" then
        remote.call("ts_progress", "update", p)
        storage.updated = true
        log("TS-QA populated 0.1.2")
        game.server_save("ts-updated")
        return
    end
    storage.checked = true
    -- The next fresh search excludes the current train. Only the ignored one
    -- remains, so the idle spider must win immediately instead of queuing it.
    call("focus_next_target")
    watching(storage.spider)
    call("end_trainsaver")
    assert(call("trainsaver_status") == "inactive" and not call("trainsaver_target"))
    log("TS-QA PASS " .. version .. " resumed active watch, Previous/Next and ignored station")
end)
