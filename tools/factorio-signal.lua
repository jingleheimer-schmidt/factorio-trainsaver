-- Three rivals depart one tick before, on and one tick after the viewing deadline.
local state = defines.train_state
local deadline = ({signal=90, station=135, driving=180})[scenario]
local waiting = ({signal=state.wait_signal, station=state.wait_station})[scenario]

local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

local function make_line(surface, lane)
    local y = 21 + lane * 10
    local function add(name, x, dy, direction)
        return assert(surface.create_entity{
            name=name, position={x, y + (dy or 0)}, direction=direction or defines.direction.east,
            force=storage.player.force
        }, "Could not place " .. name)
    end
    local function station(x, name)
        local stop = add("train-stop", x, 2)
        assert(stop.connected_rail)
        stop.backer_name = name .. lane
        return {station=stop.backer_name, wait_conditions={{type="time", ticks=3600}}}
    end
    for x = -11, 119, 2 do add("straight-rail", x) end
    local records = {}
    if lane > 0 then
        records[1] = station(21, "Hold ")
    elseif scenario == "signal" then
        -- A parked locomotive keeps the watched train's block closed.
        storage.signal = add("rail-signal", 40.5, 1.5, defines.direction.west)
        add("locomotive", 62)
    end
    table.insert(records, station(111, "Destination "))
    local loco = add("locomotive", 1)
    assert(loco.insert{name="nuclear-fuel", count=3} > 0)
    loco.train.schedule = {current=1, records=records}
    loco.train.manual_mode = false
    return loco
end

local function setup()
    local p = assert(game.connected_players[1])
    assert(p.mod_settings["ts-wait-at-signal"].value == 1.5)
    assert(p.mod_settings["ts-station-minimum"].value == 2.25)
    assert(p.mod_settings["ts-driving-minimum"].value == 0.05)
    storage.player, storage.body = p, assert(p.character)
    p.force = game.create_force("ts-qa")
    local surface = game.create_surface("ts-qa-signal")
    surface.request_to_generate_chunks({0, 0}, 4)
    surface.force_generate_chunk_requests()
    assert(p.teleport({0, 0}, surface))
    storage.watched = make_line(surface, 0)
    if remote.interfaces.ts_verbose then remote.call("ts_verbose", "toggle", p.index, true) end
    call("start_trainsaver")
end

script.on_event(defines.events.on_train_changed_state, function(event)
    if not storage.watched or storage.done then return end
    local train = event.train
    if train == storage.watched.train and train.state == waiting then
        if scenario == "signal" then assert(storage.signal.signal_state == defines.signal_state.closed) end
        assert(call("trainsaver_target") == storage.watched)
        storage.origin = event.tick
    elseif storage.origin and event.old_state == state.wait_station and train.front_stock.force == storage.player.force then
        local i = storage.departures + 1
        assert(train == storage.rivals[i].train and train.state == state.on_the_path)
        assert(event.tick - storage.origin == deadline + i - 2, "Mistimed competitor departure")
        storage.departures = i
    end
end)

script.on_event(defines.events.on_tick, function()
    if storage.done then return end
    if not storage.player then return setup() end
    if storage.ending then
        if game.tick < storage.ending then return end
        assert(call("trainsaver_status") == "inactive" and storage.player.character == storage.body)
        remote.call("ts_verbose", "toggle", storage.player.index, false)
        local seen = remote.call("ts_verbose", "seen")
        assert(seen["ts-general.verbose-enabled"] and seen["ts-general.verbose-disabled"])
        assert(seen["wait_" .. scenario .. "_until_tick"] and seen["arrived at waypoint"])
        storage.done = true
        log("TS-QA PASS silent " .. scenario .. ", waypoint and toggles requested print_sound.never")
        return
    end
    -- Create rivals only once TrainSaver has acquired the train on the first line.
    if not storage.rivals and call("trainsaver_target") == storage.watched then
        if scenario == "driving" then storage.origin = game.tick end
        storage.rivals, storage.departures = {}, 0
        for i = 1, 3 do storage.rivals[i] = make_line(storage.watched.surface, i) end
    end
    if not storage.origin then return end
    local elapsed = game.tick - storage.origin
    local watched = storage.watched.train
    if waiting then
        assert(watched.state == waiting)
    else
        assert(watched.state == state.on_the_path or watched.state == state.arrive_station)
        assert(elapsed == 0 or watched.speed > 0)
    end
    if elapsed <= deadline + 1 then
        -- A departure is offered on its event tick and any switch runs the following tick.
        assert(call("trainsaver_target") == storage.watched, "Switched on or before the " .. scenario .. " deadline")
        local rival = storage.rivals[elapsed - deadline + 2]
        if rival then
            assert(rival.train.state == state.wait_station)
            rival.train.go_to_station(2)
        end
    else
        assert(storage.departures == 3 and call("trainsaver_target") == storage.rivals[3],
               "Expected the first departure after the " .. scenario .. " deadline")
        if remote.interfaces.ts_verbose then
            storage.ending = game.tick + 40
            call("toggle_trainsaver")
            return
        end
        call("end_trainsaver")
        assert(storage.player.character == storage.body and call("trainsaver_status") == "inactive")
        storage.done = true
        log(("TS-QA PASS %s held +%d/+%d, +%d departure selected at +%d"):format(
            scenario, deadline - 1, deadline, deadline + 1, elapsed))
    end
end)
