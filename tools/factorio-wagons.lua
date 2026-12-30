-- test-factorio.py supplies the scenario and reloads a private player copy for each run.
local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

local function setup()
    local p = assert(game.connected_players[1])
    storage.player, storage.body = p, p.character
    p.force = game.create_force("ts-qa")
    local surface = game.create_surface("ts-qa-rail")
    surface.request_to_generate_chunks({0, 0}, 4)
    surface.force_generate_chunk_requests()
    assert(p.teleport({0, 0}, surface))
    local function add(name, x, direction, y)
        return assert(surface.create_entity{
            name=name, position={x, y or 21}, direction=direction, force=p.force
        }, "Could not place " .. name)
    end
    local east, west = defines.direction.east, defines.direction.west
    for x = -91, 91, 2 do add("straight-rail", x, east) end
    local right = add("train-stop", 85, east, 23)
    local left = add("train-stop", -85, west, 19)
    assert(right.connected_rail and left.connected_rail)
    right.backer_name, left.backer_name = "Right", "Left"
    local a, b = add("locomotive", 4, east), add("locomotive", -3, west)
    local cargo, fluid = add("cargo-wagon", 11, east), add("fluid-wagon", -10, west)
    local train = a.train
    assert(train == b.train and train == cargo.train and train == fluid.train)
    for _, loco in ipairs({a, b}) do assert(loco.insert{name="nuclear-fuel", count=3} > 0) end
    storage.train = train
    -- Whichever end Factorio calls the front, send the opposite wagon out first.
    storage.first_stop = train.front_stock == cargo and 2 or 1
    if scenario == "no_path" then train.schedule = {current=1, records={{station="Missing"}}} end
    train.manual_mode = false
    assert(train.state == (scenario == "no_path" and defines.train_state.no_path or defines.train_state.no_schedule))
    call("start_trainsaver")
end

script.on_event(defines.events.on_tick, function()
    storage.step = (storage.step or 0) + 1
    local step = storage.step
    if step == 1 then return setup() end
    local p, train = storage.player, storage.train
    if scenario == "ghost" then
        if step == 10 then
            assert(call("trainsaver_status") == "inactive" and p.character == storage.body)
            p.set_controller{type=defines.controllers.ghost}
        elseif step == 80 then
            assert(p.controller_type == defines.controllers.ghost, "Queued start replaced the ghost controller")
            assert(call("trainsaver_status") == "inactive" and not call("trainsaver_target"))
            log("TS-QA PASS ghost controller kept after queued start")
        end
    elseif step == 40 then
        assert(call("trainsaver_target") == train.front_stock, "Expected the stationary front wagon")
        train.schedule = {current=storage.first_stop, records={
            {station="Right", wait_conditions={{type="time", ticks=120}}},
            {station="Left", wait_conditions={{type="time", ticks=120}}},
        }}
    elseif step == 115 then
        assert(train.speed < 0 and call("trainsaver_target") == train.back_stock,
               "Camera did not follow the leading wagon after " .. scenario)
    elseif step == 550 then
        assert(train.speed > 0 and call("trainsaver_target") == train.front_stock,
               "Camera did not follow the leading wagon after the station reversal")
        if remote.interfaces.ts_watch then
            local state = remote.call("ts_watch", "read", p.index)
            assert(state.distinct == 1 and state.history == 1 and state.cursor == 1)
            log("TS-QA PASS one train ID and one history entry across reversals")
        end
        call("end_trainsaver")
        assert(p.character == storage.body and call("trainsaver_status") == "inactive")
        log("TS-QA PASS " .. scenario .. " departure and station reversal followed the leading wagon")
    end
end)
