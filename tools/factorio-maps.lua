-- Installed only during --create. The output saves run without this helper.
-- test-factorio.py supplies the local "fixture" name.
local east, west = defines.direction.east, defines.direction.west
local landscape = require("gardens")
local colors = {
    rose = {r=1,g=0.28,b=0.53}, honey = {r=1,g=0.64,b=0.08}, mint = {r=0.05,g=0.86,b=0.70},
    violet = {r=0.64,g=0.32,b=1}, sky = {r=0.14,g=0.63,b=1},
}

local function build(surface, x, y, radius)
    surface.request_to_generate_chunks({x, y}, radius)
    surface.force_generate_chunk_requests()
    local function add(name, dx, dy, direction)
        return assert(surface.create_entity{
            name=name, force="player", position={x + dx, y + dy}, direction=direction
        }, "Could not place " .. name)
    end
    game.forces.player.chart(surface, {{x - 24, y - 24}, {x + 24, y + 24}})
    return add
end

local function parked(surface, x)
    local add = build(surface, x, 1, 1)
    for dx = -13, 13, 2 do add("straight-rail", dx, 0, east) end
    local loco = add("locomotive", 0, 0, east)
    loco.color = surface.name == "TS Away" and colors.violet or (x > 0 and colors.rose or colors.honey)
    loco.train.manual_mode = false
    assert(loco.train.state == defines.train_state.no_schedule)
end

local function shuttle(y, name, wait, wagons, idle)
    local add = build(game.surfaces.nauvis, 0, y, 3)
    local paint = idle and colors.rose or (y < 0 and colors.mint or colors.honey)
    for dx = -91, 91, 2 do add("straight-rail", dx, 0, east) end
    local function stop(dx, dy, direction, suffix)
        local station = add("train-stop", dx, dy, direction)
        assert(station.connected_rail)
        station.backer_name = name .. " " .. suffix
        station.color = paint
        return {station=station.backer_name, wait_conditions={{type="time", ticks=wait}}}
    end
    local head = add("locomotive", 4, 0, east)
    local tail = add("locomotive", -3, 0, west)
    head.color, tail.color = paint, paint
    assert(head.train == tail.train)
    if wagons then
        local cargo = add("cargo-wagon", 11, 0, east)
        local fluid = add("fluid-wagon", -10, 0, west)
        cargo.color, fluid.color = paint, idle and colors.violet or colors.sky
        assert(cargo.train == head.train and fluid.train == head.train)
        game.forces.player.chart(game.surfaces.nauvis, {{-96, y - 8}, {96, y + 8}})
    end
    for _, loco in ipairs({head, tail}) do
        assert(loco.insert{name="nuclear-fuel", count=3} > 0)
    end
    local records = {stop(85, 2, east, "East"), stop(-85, -2, west, "West")}
    if not idle then head.train.schedule = {current=1, records=records} end
    head.train.manual_mode = false
    assert(head.train.state == (idle and defines.train_state.no_schedule or defines.train_state.on_the_path))
end

script.on_init(function()
    local home = game.surfaces.nauvis
    local away = fixture == "Away" and game.create_surface("TS Away")
    landscape(fixture, home, away)
    if fixture == "Rail" then
        parked(home, -300)
        parked(home, 300)
    elseif fixture == "Spider" then
        build(home, 300, 0, 1)("spidertron", 0, 0).color = colors.mint
    elseif fixture == "Away" then
        parked(away, 300)
    elseif fixture == "Shuttles" then
        shuttle(21, "South", 180)
        shuttle(-21, "North", 420)
    elseif fixture == "Wagons" or fixture == "Idle" then
        shuttle(21, "Wagon", 360, true, fixture == "Idle")
    else
        error("Unknown fixture")
    end
    log("TS-QA CREATED " .. fixture)
end)
