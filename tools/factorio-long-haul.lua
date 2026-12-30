-- Keep this straight route a single chunk wide, with no factory or surrounding terrain to simulate.
local east = defines.direction.east
local function setup(p)
    p.force = game.create_force("ts-qa")
    local surface = game.create_surface("ts-qa-rail", {
        height=32, width=20480, autoplace_settings={
            entity={treat_missing_as_default=false}, decorative={treat_missing_as_default=false}
        }
    })
    for x = 0, 10080, 32 do surface.request_to_generate_chunks({x, 9}, 0) end
    surface.force_generate_chunk_requests()
    local function add(name, x, y)
        return assert(surface.create_entity{name=name, position={x, y or 9}, direction=east, force=p.force})
    end
    for x = 1, 10079, 2 do add("straight-rail", x) end
    local near, far = add("train-stop", 10007, 11), add("train-stop", 10045, 11)
    assert(near.connected_rail and far.connected_rail)
    near.backer_name, far.backer_name = "Moonrise", "Starlight"
    local loco = add("locomotive", 6)
    assert(loco.insert{name="nuclear-fuel", count=1} > 0)
    storage.train, storage.body = loco.train, p.character
    loco.train.schedule = {current=1, records={{station=near.backer_name}, {station=far.backer_name}}}
    loco.train.manual_mode = false
end

script.on_event(defines.events.on_tick, function()
    storage.step = (storage.step or 0) + 1
    local n, p, train = storage.step, game.connected_players[1], storage.train
    if n == 1 then return setup(p) end
    if n == 5 or n == 10 then
        assert(train.state == defines.train_state.on_the_path)
        remote.call("trainsaver", "start_trainsaver", p.index)
    elseif n == 6 or n == 11 then
        assert(remote.call("trainsaver", "trainsaver_target", p.index) == train.front_stock)
        -- The first path exceeds 10,000 tiles in total, but has exactly 10,000 left.
        local path = assert(train.path)
        local remaining = path.total_distance - path.travelled_distance
        assert(path.total_distance > 10000)
        assert((n == 6 and remaining == 10000) or (n == 11 and remaining > 10000))
        log("TS-QA long-haul remaining " .. remaining)
        if remote.interfaces.ts_watch then
            local awards = remote.call("ts_watch", "read", p.index).awards
            assert((awards["trainsaver-long-haul"] or 0) == (n == 6 and 0 or 1))
        end
        remote.call("trainsaver", "end_trainsaver", p.index)
        assert(p.character == storage.body)
        if n == 6 then
            train.go_to_station(2)
        else
            if remote.interfaces.ts_watch then log("TS-QA PASS long-haul award") end
            log("TS-QA PASS long-haul route")
        end
    end
end)
