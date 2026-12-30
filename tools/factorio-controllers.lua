-- test-factorio.py supplies scenario. Parked opposing locomotives force the full 32-tick retry.
local c = defines.controllers
local function call(method)
    return remote.call("trainsaver", method, storage.player.index)
end

local function idle()
    assert(call("trainsaver_status") == "inactive" and not call("trainsaver_target"),
           "Unexpected takeover at step " .. storage.step)
end

local function setup()
    local p = assert(game.connected_players[1])
    storage.player, storage.body = p, assert(p.character)
    p.force = game.create_force("ts-qa")
    local s = game.create_surface("ts-qa-rail")
    s.request_to_generate_chunks({0, 0}, 1)
    s.force_generate_chunk_requests()
    local function add(name, x, direction)
        return assert(s.create_entity{name=name, position={x, 9}, direction=direction, force=p.force})
    end
    local east, west = defines.direction.east, defines.direction.west
    for x = -13, 13, 2 do add("straight-rail", x, east) end
    local a, b = add("locomotive", 4, east), add("locomotive", -3, west)
    local train = a.train
    assert(train == b.train and train.locomotives.front_movers[1] and train.locomotives.back_movers[1])
    train.manual_mode = false
    assert(train.state == defines.train_state.no_schedule)
    storage.train = train
    if scenario == "platform" then
        local platform = assert(p.force.create_space_platform{
            name="Twinkle", planet="nauvis", starter_pack="space-platform-starter-pack"
        })
        storage.hub = assert(platform.apply_starter_pack())
        assert(p.enter_space_platform(platform) and p.hub == storage.hub)
    end
    p.zoom = 0.77
    storage.zoom, storage.surface = p.zoom, p.surface
    call("start_trainsaver")
end

local function finish_view(p)
    assert(call("trainsaver_status") == "active" and call("trainsaver_target") == storage.train.front_stock)
    assert(p.controller_type == c.cutscene)
    call("end_trainsaver")
    idle()
end

local function interrupt(p)
    if scenario == "editor" then
        p.toggle_map_editor()
        game.tick_paused = false
        assert(p.controller_type == c.editor)
    elseif scenario == "death" then
        assert(p.character.die())
        -- Resume the single-player loss screen so the benchmark reaches respawn.
        if game.finished then game.reset_game_state() end
        assert(p.controller_type == c.ghost and p.ticks_to_respawn)
        p.ticks_to_respawn = 48
    elseif scenario == "god" then
        p.set_controller{type=c.god, position={22, 33}}
        assert(p.controller_type == c.god)
        p.zoom = 0.75
        storage.god_position, storage.god_zoom = p.position, p.zoom
    elseif scenario == "platform" then
        assert(p.land_on_planet() and p.cargo_pod)
    else
        error("Unexpected controller case " .. scenario)
    end
end

local function assert_god_view(p)
    local pos = storage.god_position
    assert(p.controller_type == c.god and not p.character and p.surface == storage.surface)
    assert(p.position.x == pos.x and p.position.y == pos.y and p.zoom == storage.god_zoom)
end

local restart = scenario == "platform" and 1380 or 128
script.on_event(defines.events.on_tick, function()
    storage.step = (storage.step or 0) + 1
    local n, p = storage.step, storage.player
    if n == 1 then return setup() end
    if n == 33 then
        -- Establish the fallback tick and check cross-surface return before interrupting a second request.
        finish_view(p)
        assert(p.character == storage.body and p.hub == storage.hub)
        assert(p.controller_type == (storage.hub and c.remote or c.character))
        assert(p.zoom == storage.zoom and p.surface == storage.surface)
    elseif n == 40 then
        call("start_trainsaver")
    elseif n == 71 then
        idle()
        interrupt(p) -- Last tick before the same train would be selected.
    elseif n == 72 and scenario == "god" then
        finish_view(p) -- God mode remains eligible even when entered during a pending request.
        assert_god_view(p)
    elseif n == restart + 32 then
        finish_view(p)
        if scenario == "god" then
            assert_god_view(p)
        else
            assert(p.controller_type == c.character and p.character == storage.returned)
        end
        log("TS-QA PASS " .. scenario .. " queued controller change and fresh start")
    else
        idle()
        if n < 72 then return end
        if scenario == "god" then
            assert_god_view(p)
        elseif scenario == "editor" and n < 120 then
            assert(p.controller_type == c.editor)
            if n == 119 then p.toggle_map_editor() end
        elseif scenario == "death" and n < 120 then
            assert(p.controller_type == c.ghost and p.ticks_to_respawn)
        elseif scenario == "platform" then
            assert(p.controller_type == c.character and p.character == storage.body)
            if n < 120 then assert(p.cargo_pod) end
        else
            assert(p.controller_type == c.character and p.character)
        end
        -- A fresh request from an unsupported controller must also stay inert.
        if n == 80 and scenario ~= "god" then call("start_trainsaver") end
        if n == restart then
            if scenario == "death" then assert(not storage.body.valid and not p.ticks_to_respawn) end
            if scenario == "platform" then assert(not p.cargo_pod and not p.hub and p.surface.name == "nauvis") end
            storage.returned = p.character
            call("start_trainsaver")
        end
    end
end)
