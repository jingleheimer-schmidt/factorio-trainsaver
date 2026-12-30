-- Destroy real rolling stock and spiders without putting the viewer in the line of fire.
local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

local function watching(target)
    assert(target.valid and call("trainsaver_target") == target, "Unexpected target at step " .. storage.step)
    assert(call("trainsaver_status") == "active" and storage.player.controller_type == defines.controllers.cutscene)
end

local function restored()
    local p = storage.player
    assert(call("trainsaver_status") == "inactive" and not call("trainsaver_target"), "Still watching at step " .. storage.step)
    assert(p.controller_type == defines.controllers.character and p.character == storage.body)
    assert(p.surface == storage.home and p.character.health == storage.health)
end

local east, west = defines.direction.east, defines.direction.west
local function add(name, x, y, dir)
    return assert(storage.home.create_entity{
        name=name, position={x, y}, direction=dir or east, force=storage.player.force
    })
end

local function engine(y)
    for x = -17, 17, 2 do add("straight-rail", x, y) end
    local loco = add("locomotive", 1, y)
    loco.train.manual_mode = false
    return loco
end

local function wagon_train(y)
    for x = -17, 17, 2 do add("straight-rail", x, y) end
    local a, b = add("locomotive", 4, y), add("locomotive", -3, y, west)
    local c, d = add("cargo-wagon", 11, y), add("fluid-wagon", -10, y, west)
    local train = a.train
    assert(train == b.train and train == c.train and train == d.train)
    storage.wagon = train.front_stock
    assert(storage.wagon == c or storage.wagon == d)
    storage.mover = assert(train.locomotives.front_movers[1])
    train.manual_mode = false
    call("start_trainsaver")
end

local steps = {
    [1] = function()
        local p = assert(game.connected_players[1])
        storage.player, storage.body, storage.health = p, p.character, p.character.health
        p.force = game.create_force("ts-qa")
        local home = game.create_surface("ts-qa-loss")
        home.request_to_generate_chunks({0, 0}, 2)
        home.force_generate_chunk_requests()
        storage.home = home
        assert(p.teleport({0, 0}, home))
        call("reset_player_history")
        storage.a = engine(9)
        call("start_trainsaver")
    end,
    [5] = function()
        watching(storage.a)
        storage.b = engine(17)
        call("focus_next_target")
    end,
    [10] = function()
        watching(storage.b)
        storage.a.train.manual_mode = true
        storage.c = engine(25)
        call("focus_next_target")
    end,
    [15] = function()
        watching(storage.c)
        assert(storage.b.destroy())
    end,
    [20] = function()
        watching(storage.c)
        call("focus_previous_target")
        watching(storage.a)
        call("focus_next_target")
        watching(storage.c)
        log("TS-QA PASS skip destroyed history in both directions")
        storage.a.train.manual_mode = false
        assert(storage.c.die())
    end,
    [30] = function()
        watching(storage.a)
        log("TS-QA PASS lethal loss selects the sole remaining train")
        assert(storage.a.destroy())
    end,
    [75] = function()
        restored()
        log("TS-QA PASS last train removed without a death event")
        wagon_train(33)
    end,
    [115] = function()
        watching(storage.wagon)
        if alternate then storage.spare = engine(-9) end
        assert(storage.mover.die())
    end,
    [160] = function()
        if alternate then
            watching(storage.spare)
            call("end_trainsaver")
            storage.spare.train.manual_mode = true
        end
        restored()
        log("TS-QA PASS tracked engine killed while viewing a wagon, spare train " .. tostring(alternate))
        wagon_train(41)
    end,
    [200] = function()
        watching(storage.wagon)
        if not alternate then storage.spider = add("spidertron", 0, 50) end
        assert(storage.wagon.die())
    end,
    [245] = function()
        if storage.spider then
            watching(storage.spider)
            assert(storage.spider.die())
            log("TS-QA PASS leading wagon lost, spider fallback, last spider killed")
        else
            restored()
            log("TS-QA PASS leading wagon lost without another target")
        end
    end,
    [290] = function()
        restored()
        storage.fresh = engine(57)
        call("start_trainsaver")
    end,
    [295] = function()
        watching(storage.fresh)
        call("end_trainsaver")
        restored()
        log("TS-QA PASS loss and restart")
    end,
}

script.on_event(defines.events.on_tick, function()
    storage.step = (storage.step or 0) + 1
    local step = steps[storage.step]
    if step then step() end
end)
