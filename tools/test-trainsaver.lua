-- Run lua tools/test-trainsaver.lua from the mod root with Lua 5.2+.
-- Append any literal part of a test name to filter, e.g. TS-01, "history cursor" or "wagon-leading".
-- The mocks exercise the mod's handlers and record unlock requests. Verify actual awards,
-- camera rendering and event order in Factorio.
local function enum()
    return setmetatable({}, { __index = function(_, key) return key end })
end
defines = { events = enum(), controllers = enum(), train_state = enum(), render_mode = enum(), gui_type = enum() }
defines.print_sound = enum()
local events, commands_by_name, nth = {}, {}, {}
script = {
    on_event = function(name, handler) events[name] = handler end,
    on_nth_tick = function(interval, handler) nth[interval] = handler end,
    on_init = function(handler) handler() end,
    on_load = function() end,
    register_on_object_destroyed = function(entity) return entity.unit_number end,
}
commands = { add_command = function(name, _, handler) commands_by_name[name] = handler end }
remote = { interfaces = {}, add_interface = function(name, methods) remote.interfaces[name] = methods end }
serpent = { line = function() return "destination" end }
function table_size(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end
-- Copy train arrays and named waypoint fields while retaining mock LuaObject handles.
local function copy_fields(source)
    local copy = {}
    for key, value in pairs(source) do copy[key] = value end
    return copy
end
util = { table = { deepcopy = copy_fields } }
package.loaded.util = util
local prototypes = {}
data = { extend = function(_, settings)
    for _, setting in ipairs(settings) do prototypes[setting.name] = setting end
end }
dofile("settings.lua")
dofile("control.lua")
local play = require("util.cutscene").play_cutscene
local waypoints = require("util.waypoint").create_waypoint
local api = remote.interfaces.trainsaver

local surface = { name = "nauvis" }
local function entity(kind, number, x)
    return { object_name = "LuaEntity", valid = true, type = kind, name = kind, unit_number = number,
             surface = surface, surface_index = 1, position = { x = x or 0, y = 0 } }
end
local function locomotive(id, state)
    local loco = entity("locomotive", id, 100)
    loco.train = { valid = true, id = id, state = state or "wait_station", speed = 0, front_stock = loco,
                   locomotives = { front_movers = { loco }, back_movers = {} } }
    return loco
end
local player, settings, unlocks, spider, trains
local command_award = "trainsaver-toggled-command"
local hotkey_award = "trainsaver-toggled-hotkey"
local afk_award = "trainsaver-afk-auto-start"
local function make_player(index)
    local character = entity("character", index)
    local viewer
    viewer = {
        valid = true, name = "tester", index = index, connected = true, mod_settings = settings,
        color = { r = 1, g = 1, b = 1 }, controller_type = "character", character = character,
        game_view_settings = {}, position = character.position, surface_index = 1, physical_surface_index = 1,
        render_mode = "game", afk_time = 0, print = function() end, teleport = function() end,
        create_local_flying_text = function() end,
        unlocks = {}, unlock_counts = {}, starts = {},
        unlock_achievement = function(name)
            viewer.unlocks[name] = game.tick
            viewer.unlock_counts[name] = (viewer.unlock_counts[name] or 0) + 1
            if name == command_award or name == hotkey_award or name == afk_award then
                local active = viewer.controller_type == "cutscene" and api.trainsaver_status(index) == "active"
                table.insert(viewer.starts, { name = name, tick = game.tick, active = active })
            end
        end,
        exit_cutscene = function()
            viewer.controller_type = "spectator"
            events.on_cutscene_cancelled { player_index = index }
        end,
        set_controller = function(spec)
            -- Replacing a cutscene can trigger cleanup before the new controller takes over.
            if viewer.controller_type == "cutscene" then viewer.exit_cutscene() end
            viewer.controller_type = spec.type
            viewer.waypoints = spec.waypoints
            viewer.start_zoom = spec.start_zoom
        end,
    }
    return viewer
end
local function setup()
    storage, settings, trains = {}, {}, {}
    remote.interfaces.cc_check, remote.call = nil, nil
    for name, prototype in pairs(prototypes) do
        local value = prototype.forced_value
        if value == nil then value = prototype.default_value end
        settings[name] = { value = value }
    end
    player = make_player(1)
    unlocks = player.unlocks
    spider = entity("spider-vehicle", 500, 100)
    spider.autopilot_destinations = { { x = 150, y = 0 }, { x = 200, y = 0 } }
    spider.autopilot_destination = spider.autopilot_destinations[1]
    surface.find_entities_filtered = function() return { spider } end
    game = {
        tick = 0, surfaces = { surface }, connected_players = { player },
        get_player = function(index) return game.connected_players[index] end,
        train_manager = { get_trains = function() return trains end },
    }
end
local function tick()
    game.tick = game.tick + 1
    events.on_tick()
end
local function view(target)
    play(waypoints(target, 1), 1, true)
end
local failures, count = 0, 0
local function test(label, run)
    if arg[1] and not label:find(arg[1], 1, true) then return end
    count = count + 1
    setup()
    local ok, err = pcall(run)
    if not ok then failures = failures + 1 end
    print((ok and "PASS " or "FAIL ") .. label .. (ok and "" or " - " .. tostring(err)))
end

test("TS-02 active ticks persist across target changes, pause while disconnected and reset only the streak on exit", function()
    view(locomotive(2))
    tick()
    assert(storage.current_continuous_duration[1] == 1 and storage.total_duration[1] == 1)
    view(spider)
    tick()
    assert(storage.current_continuous_duration[1] == 2 and storage.total_duration[1] == 2)
    player.connected = false
    tick()
    assert(storage.current_continuous_duration[1] == 2 and storage.total_duration[1] == 2)
    player.connected = true
    api.end_trainsaver(1)
    tick()
    assert(api.trainsaver_status(1) == "inactive" and not storage.current_continuous_duration[1])
    assert(storage.total_duration[1] == 2)
    view(locomotive(3))
    tick()
    assert(storage.current_continuous_duration[1] == 1 and storage.total_duration[1] == 3)
end)

test("return waypoint retains the player and streak until the finished event", function()
    view(locomotive(2))
    tick()
    events["toggle-trainsaver"] { input_name = "toggle-trainsaver", player_index = 1 }
    assert(storage.cutscene_ending[1] and not unlocks["trainsaver-toggled-hotkey"])
    events.on_cutscene_waypoint_reached { player_index = 1, waypoint_index = 1 }
    assert(api.trainsaver_status(1) == "active" and storage.player_data[1])
    assert(storage.current_continuous_duration[1] == 1)
    player.controller_type = "spectator"
    events.on_cutscene_finished { player_index = 1 }
    assert(player.controller_type == "character" and not storage.player_data[1])
    assert(api.trainsaver_status(1) == "inactive" and not storage.cutscene_ending[1])
end)

local function expect_once(viewer, key, at)
    assert(viewer.unlocks[key] == at, key .. " expected at tick " .. at .. ", got " .. tostring(viewer.unlocks[key]))
    assert(viewer.unlock_counts[key] == 1, key .. " requested more than once")
end

for _, minutes in ipairs({ 10, 30, 60, 120, 300 }) do
    local threshold = minutes * 3600
    local function timing(counter, suffix)
        test("TS-02 " .. suffix .. " at active tick " .. threshold, function()
            view(locomotive(2))
            storage[counter] = { threshold - 2 }
            local key = "trainsaver-" .. suffix
            tick()
            assert(storage[counter][1] == threshold - 1 and not unlocks[key], "early request or wrong count")
            tick()
            assert(storage[counter][1] == threshold)
            expect_once(player, key, 2)
            tick()
            assert(storage[counter][1] == threshold + 1)
            expect_once(player, key, 2)
        end)
    end
    if minutes <= 60 then timing("current_continuous_duration", "continuous-" .. minutes .. "-minutes") end
    if minutes >= 60 then timing("total_duration", math.floor(minutes / 60) .. "-hours-total") end
end

local snacks = "trainsaver-continuous-10-minutes"
local dinner = "trainsaver-continuous-60-minutes"
local trainspotter = "trainsaver-1-hours-total"

test("TS-02 both one-hour awards are issued before an immediate exit", function()
    view(locomotive(2))
    storage.current_continuous_duration[1] = 215999
    storage.total_duration = { 215999 }
    tick()
    expect_once(player, dinner, 1)
    expect_once(player, trainspotter, 1)
    api.end_trainsaver(1)
    tick()
    assert(not storage.current_continuous_duration[1] and storage.total_duration[1] == 216000)
    view(locomotive(3))
    tick()
    expect_once(player, dinner, 1)
    expect_once(player, trainspotter, 1)
end)

test("TS-02 exit one tick early resets the streak but preserves total credit", function()
    view(locomotive(2))
    storage.current_continuous_duration[1] = 35999
    storage.total_duration = { 215999 }
    api.end_trainsaver(1)
    tick()
    assert(not unlocks[snacks] and not unlocks[trainspotter])
    view(locomotive(3))
    tick()
    assert(storage.current_continuous_duration[1] == 1 and not unlocks[snacks])
    expect_once(player, trainspotter, 2)
end)

test("TS-02 a disconnect pauses both timers and a target switch preserves the next tick", function()
    view(locomotive(2))
    storage.current_continuous_duration[1] = 35999
    storage.total_duration = { 215999 }
    player.connected = false
    tick()
    assert(storage.current_continuous_duration[1] == 35999 and storage.total_duration[1] == 215999)
    assert(not unlocks[snacks] and not unlocks[trainspotter])
    player.connected = true
    view(spider)
    tick()
    tick()
    expect_once(player, snacks, 2)
    expect_once(player, trainspotter, 2)
end)

test("TS-02 players reach streak and total thresholds independently", function()
    view(locomotive(2))
    local second = make_player(2)
    game.connected_players[2] = second
    play(waypoints(locomotive(3), 2), 2, true)
    storage.current_continuous_duration = { 35999, 35998 }
    storage.total_duration = { 215998, 215999 }
    tick()
    expect_once(player, snacks, 1)
    expect_once(second, trainspotter, 1)
    assert(not unlocks[trainspotter] and not second.unlocks[snacks])
    tick()
    expect_once(player, trainspotter, 2)
    expect_once(second, snacks, 2)
end)

local spectacular = "trainsaver-a-spectacular-view"
local function prepare_launch(target, minimum)
    settings["ts-station-minimum"].value = minimum or 0
    spider.speed, spider.autopilot_destination, spider.autopilot_destinations = 0, nil, {}
    view(target or spider)
    tick() -- The idle deadline must be strictly earlier than the launch tick.
    return { rocket_silo = entity("rocket-silo", 30, 140), rocket = entity("rocket-silo-rocket", 31, 140) }
end

local function watch_launch(event)
    events.on_rocket_launch_ordered(event)
    assert(api.trainsaver_status(1) == "active" and api.trainsaver_target(1) == event.rocket_silo)
    assert(storage.entity_destroyed_registration_numbers[1] == event.rocket.unit_number)
    expect_once(player, spectacular, game.tick)
end

test("TS-03 idle spider to silo preserves the streak, camera waypoints and history", function()
    local event = prepare_launch()
    for _ = 2, 890 do tick() end
    watch_launch(event)
    assert(storage.current_continuous_duration[1] == 890 and storage.total_duration[1] == 890)
    local first, second = player.waypoints[1], player.waypoints[2]
    assert(first.target == event.rocket_silo and second.target == event.rocket_silo)
    assert(first.zoom == 0.6 and second.zoom == 0.125)
    assert(#storage.watch_history[1] == 1 and storage.watch_history[1][1] == spider)
    assert(#player.starts == 0)
    tick()
    assert(storage.current_continuous_duration[1] == 891 and storage.total_duration[1] == 891)
end)

test("TS-03 waiting train to silo clears locomotive tracking and preserves the streak", function()
    local event = prepare_launch(locomotive(20))
    assert(storage.followed_loco[1])
    watch_launch(event)
    assert(not storage.followed_loco[1])
    tick()
    assert(storage.current_continuous_duration[1] == 2 and storage.total_duration[1] == 2)
end)

for _, boundary in ipairs({ { 36000, snacks }, { 216000, dinner } }) do
    local threshold, award = boundary[1], boundary[2]
    test("TS-03 launch one tick before " .. award .. " and Trainspotter", function()
        local event = prepare_launch()
        storage.current_continuous_duration[1] = threshold - 1
        storage.total_duration[1] = 215999
        watch_launch(event)
        assert(not unlocks[award] and not unlocks[trainspotter])
        tick()
        assert(storage.current_continuous_duration[1] == threshold and storage.total_duration[1] == 216000)
        tick()
        expect_once(player, award, 2)
        expect_once(player, trainspotter, 2)
    end)
end

for _, reason in ipairs({ "scope off", "idle minimum", "returning", "competing cutscene" }) do
    test("TS-03 launch ignored while " .. reason, function()
        local event = prepare_launch(locomotive(20), reason == "idle minimum" and 5 or 0)
        if reason == "scope off" then settings["ts-secrets"].value = false end
        if reason == "returning" then
            events["toggle-trainsaver"] { input_name = "toggle-trainsaver", player_index = 1 }
            assert(storage.cutscene_ending[1])
        end
        if reason == "competing cutscene" then
            remote.interfaces.cc_check = { cc_status = true }
            remote.call = function() return "active" end
        end
        local target = api.trainsaver_target(1)
        events.on_rocket_launch_ordered(event)
        assert(api.trainsaver_target(1) == target and not unlocks[spectacular])
        assert(storage.current_continuous_duration[1] == 1 and storage.total_duration[1] == 1)
    end)
end

for _, recovery in ipairs({ "spider", "train" }) do
    test("TS-03 rocket destruction resumes " .. recovery .. " without a new start", function()
        local event = prepare_launch()
        watch_launch(event)
        tick()
        local target = spider
        if recovery == "train" then
            target = locomotive(22)
            trains[1] = target.train
        end
        events.on_object_destroyed { registration_number = event.rocket_silo.unit_number }
        assert(api.trainsaver_target(1) == event.rocket_silo)
        events.on_object_destroyed { registration_number = event.rocket.unit_number }
        assert(api.trainsaver_target(1) == (recovery == "train" and event.rocket_silo or spider))
        tick()
        assert(api.trainsaver_target(1) == target and #player.starts == 0)
        assert(storage.current_continuous_duration[1] == 3 and storage.total_duration[1] == 3)
        expect_once(player, spectacular, 1)
    end)
end

for _, reason in ipairs({ "no replacement", "manual exit", "damage" }) do
    test("TS-03 rocket view ends cleanly on " .. reason, function()
        local event = prepare_launch()
        watch_launch(event)
        tick()
        if reason == "no replacement" then
            surface.find_entities_filtered = function() return {} end
        elseif reason == "manual exit" then
            api.end_trainsaver(1)
        else
            events.on_entity_damaged { entity = player.character }
        end
        events.on_object_destroyed { registration_number = event.rocket.unit_number }
        tick()
        assert(api.trainsaver_status(1) == "inactive" and player.controller_type == "character")
        assert(not storage.current_continuous_duration[1] and storage.total_duration[1] == 2)
        assert(not storage.entity_destroyed_registration_numbers[1] and #player.starts == 0)
    end)
end

test("TS-03 only eligible viewers switch, with independent streaks", function()
    local event = prepare_launch(locomotive(20))
    local second = make_player(2)
    game.connected_players[2] = second
    second.mod_settings = copy_fields(settings)
    settings["ts-secrets"] = { value = false }
    play(waypoints(spider, 2), 2, true)
    tick()
    events.on_rocket_launch_ordered(event)
    assert(api.trainsaver_target(1).type == "locomotive" and not unlocks[spectacular])
    assert(api.trainsaver_target(2) == event.rocket_silo)
    expect_once(second, spectacular, 2)
    tick()
    assert(storage.current_continuous_duration[1] == 3 and storage.total_duration[1] == 3)
    assert(storage.current_continuous_duration[2] == 2 and storage.total_duration[2] == 2)
end)

test("R5 unique IDs count once across repeated views, history reset and restarts", function()
    local milestones = { 25, 50, 100 }
    for n = 1, 101 do
        game.tick = n
        view(locomotive(n))
        view(locomotive(n))
        if n == 24 then
            api.reset_player_history(1)
            api.end_trainsaver(1)
        end
        assert(table_size(storage.unique_trains_viewed[1]) == n)
        for _, limit in ipairs(milestones) do
            local key = "trainsaver-view-" .. limit .. "-trains"
            assert((player.unlock_counts[key] or 0) == (n >= limit and 1 or 0), key .. " request count at " .. n)
            assert(unlocks[key] == (n >= limit and limit or nil), key .. " at " .. n)
        end
    end
end)

for _, limit in ipairs({ 25, 50, 100 }) do
    local key = "trainsaver-view-" .. limit .. "-trains"
    local label = "R5 " .. limit .. " unique trains"
    local function reach_milestone()
        for id = 1, limit - 1 do view(locomotive(id)) end
        assert(not player.unlock_counts[key])
        tick()
        local last = locomotive(limit)
        view(last)
        expect_once(player, key, 1)
        return last
    end
    local function check_revisit()
        assert(table_size(storage.unique_trains_viewed[1]) == limit)
        local requests = player.unlock_counts[key] or 0
        assert(requests == 1, key .. " requested " .. requests .. " times")
        assert(unlocks[key] == 1)
    end

    test(label .. " repeated acquisition on the same tick", function()
        local last = reach_milestone()
        view(last)
        check_revisit()
    end)

    test(label .. " repeated acquisition on a later tick", function()
        local last = reach_milestone()
        tick()
        view(last)
        check_revisit()
    end)

    test(label .. " Previous and Next", function()
        local last = reach_milestone()
        tick()
        api.focus_previous_target(1)
        assert(api.trainsaver_target(1).train.id == limit - 1)
        tick()
        api.focus_next_target(1)
        assert(api.trainsaver_target(1) == last)
        check_revisit()
    end)

    test(label .. " reversal to the opposite locomotive", function()
        local front = reach_milestone()
        local train, rear = front.train, locomotive(limit + 1000)
        rear.train = train
        train.locomotives.back_movers = { rear }
        train.back_stock, train.carriages = rear, { front, rear }
        train.state, train.speed = "on_the_path", -1
        events.on_train_changed_state { train = train, old_state = "wait_station" }
        tick()
        assert(api.trainsaver_target(1) == rear)
        check_revisit()
    end)

    test(label .. " exit and revisit after history reset", function()
        local last = reach_milestone()
        api.reset_player_history(1)
        api.end_trainsaver(1)
        assert(api.trainsaver_status(1) == "inactive")
        settings["ts-secrets"].value = false
        trains[1] = last.train
        api.start_trainsaver(1)
        tick()
        assert(api.trainsaver_target(1) == last)
        check_revisit()
    end)

    test(label .. " independent players viewing the same train", function()
        local last = reach_milestone()
        local second = make_player(2)
        game.connected_players[2] = second
        local function view_second(target)
            play(waypoints(target, 2), 2, true)
        end
        view_second(last)
        assert(table_size(storage.unique_trains_viewed[2]) == 1 and not second.unlock_counts[key])
        tick()
        for id = 1, limit - 2 do view_second(locomotive(id)) end
        assert(not second.unlock_counts[key])
        view_second(locomotive(limit - 1))
        expect_once(second, key, 2)
        tick()
        view_second(last)
        assert(table_size(storage.unique_trains_viewed[2]) == limit)
        expect_once(second, key, 2)
        check_revisit()
    end)
end

test("R5 a saved set at a milestone resumes without retrying that award", function()
    local viewed = {}
    for id = 1, 25 do viewed[id] = true end
    storage.unique_trains_viewed = { [1] = viewed }
    view(locomotive(25))
    assert(not player.unlock_counts["trainsaver-view-25-trains"])
    tick()
    for id = 26, 50 do view(locomotive(id)) end
    assert(table_size(viewed) == 50)
    expect_once(player, "trainsaver-view-50-trains", 1)
end)

test("R5 revisiting a train still checks passengers and remaining path", function()
    local loco = locomotive(2)
    loco.train.path = { total_distance = 10100, travelled_distance = 100 }
    view(loco)
    assert(not unlocks["trainsaver-long-haul"] and not unlocks["trainsaver-find-a-friend"])
    tick()
    loco.train.passengers = { make_player(2) }
    loco.train.path.total_distance = 10101
    view(loco)
    expect_once(player, "trainsaver-long-haul", 1)
    expect_once(player, "trainsaver-find-a-friend", 1)
    assert(table_size(storage.unique_trains_viewed[1]) == 1)
end)

for _, enabled in ipairs({ false, true }) do
    for _, waiting in ipairs({ false, true }) do
        test("scope creep=" .. tostring(enabled) .. ", waiting train=" .. tostring(waiting), function()
            settings["ts-secrets"].value = enabled
            local loco = locomotive(2)
            if waiting then trains[1] = loco.train end
            api.start_trainsaver(1)
            tick()
            assert(api.trainsaver_target(1) == (enabled and spider or waiting and loco or nil))
            assert((unlocks["trainsaver-spidertron-viewed"] ~= nil) == enabled)
        end)
    end
end

local snap_back = "trainsaver-character-damaged"
local eyewitness = "trainsaver-damaged-by-followed-train"
local function damage_viewer(cause, expect_eyewitness, notice)
    local received = {}
    player.print = function(message) table.insert(received, message) end
    assert(api.trainsaver_status(1) == "active")
    events.on_entity_damaged { entity = storage.player_data[1].character, cause = cause }
    assert(api.trainsaver_status(1) == "inactive" and player.controller_type == "character")
    if notice then
        assert(#received == 1)
        local message = received[1][3]
        assert(message[1] == "ts-notable-events." .. notice and message[2] == player.name)
        if notice == "hurt-by-cause" then
            assert(message[3] == (cause.localised_name or cause.name))
        end
    else
        assert(#received == 0)
    end
    if expect_eyewitness then
        expect_once(player, eyewitness, game.tick)
    else
        assert(not player.unlock_counts[eyewitness])
    end
    expect_once(player, snap_back, game.tick)
end

test("damage awards from the watched locomotive", function()
    local loco = locomotive(2)
    view(loco)
    damage_viewer(loco, true, "hit-by-followed-train")
end)

test("damage awards from a wagon on the watched train", function()
    local loco, wagon = locomotive(2), entity("cargo-wagon", 3)
    wagon.train = loco.train
    view(loco)
    damage_viewer(wagon, true, "hit-by-followed-train")
end)

test("damage awards from a different train", function()
    view(locomotive(2))
    damage_viewer(locomotive(3), false, "hurt-by-cause")
end)

test("damage awards from a former train after a spider switch", function()
    local loco = locomotive(2)
    view(loco)
    view(spider)
    assert(not storage.followed_loco[1])
    damage_viewer(loco, false, "hurt-by-cause")
end)

test("damage awards on a first spider session without train data", function()
    view(spider)
    storage.followed_loco = nil
    events.on_entity_damaged { entity = entity("character", 9) }
    assert(api.trainsaver_status(1) == "active" and not next(storage.followed_loco or {}))
    assert(not player.unlock_counts[snap_back] and not player.unlock_counts[eyewitness])
    damage_viewer(locomotive(8), false, "hurt-by-cause")
end)

test("damage awards with no cause", function()
    view(locomotive(2))
    damage_viewer(nil, false, "hurt-while-watching")
end)

test("damage awards with a named non-train cause", function()
    local biter = entity("unit", 3)
    biter.localised_name = { "entity-name.small-biter" }
    view(locomotive(2))
    damage_viewer(biter, false, "hurt-by-cause")
end)

test("damage awards ignore a hit on an unrelated character", function()
    local loco = locomotive(2)
    view(loco)
    player.print = function() error("unrelated damage produced a notice") end
    events.on_entity_damaged { entity = entity("character", 9), cause = loco }
    assert(api.trainsaver_status(1) == "active" and api.trainsaver_target(1) == loco)
    assert(not player.unlock_counts[snap_back] and not player.unlock_counts[eyewitness])
end)

test("damage awards and immediate exit during a smooth return", function()
    settings["ts-transition-speed"].value = 360
    view(locomotive(2))
    player.position = { x = 300, y = 0 }
    events["toggle-trainsaver"] { input_name = "toggle-trainsaver", player_index = 1 }
    assert(storage.cutscene_ending[1] and player.waypoints[1].transition_time > 0)
    damage_viewer(nil, false, "hurt-while-watching")
    assert(not storage.cutscene_ending[1])
end)

test("damage awards still fire with notable events disabled", function()
    settings["ts-notable-events"].value = false
    local loco = locomotive(2)
    view(loco)
    damage_viewer(loco, true, nil)
end)

test("damage awards and exit affect only the injured viewer", function()
    local loco, second = locomotive(3), make_player(2)
    game.connected_players[2] = second
    view(loco)
    play(waypoints(loco, 2), 2, true)
    damage_viewer(loco, true, "hit-by-followed-train")
    assert(api.trainsaver_status(2) == "active" and api.trainsaver_target(2) == loco)
    assert(not second.unlock_counts[snap_back] and not second.unlock_counts[eyewitness])
end)

test("only trainsaver awards reach opted-in viewers with the localised message and player name", function()
    local received = {}
    player.print = function(message) table.insert(received, message) end
    game.connected_players[2] = {
        mod_settings = { ["ts-notable-events"] = { value = false } },
        print = function() error("muted viewer received a message") end,
    }
    local function gained(name)
        events.on_achievement_gained { player_index = 1, achievement = { name = name } }
    end
    gained("getting-on-track")
    gained("trainsaver-toggled-command")
    assert(#received == 1 and received[1][2][1] == "ts-general.mod-id")
    local message = received[1][3]
    assert(message[1] == "ts-notable-events.achievement-gained")
    assert(message[2] == player.name and message[3] == "trainsaver-toggled-command")
end)

test("AFK respects zero, subthreshold idle time, remote view and open GUI exclusions", function()
    local function blocked()
        nth[600]()
        assert(api.trainsaver_status(1) == "inactive" and not next(unlocks))
    end
    settings["ts-afk-auto-start"].value = 0
    player.afk_time = 3600
    blocked()
    settings["ts-afk-auto-start"].value = 0.1
    player.afk_time = 359
    blocked()
    player.afk_time = 360
    settings["ts-autostart-while-viewing-map"].value = false
    player.render_mode = "chart"
    blocked()
    player.render_mode, player.opened_gui_type = "game", "entity"
    blocked()
end)

test("speed-based return uses the last spider destination or endpoint-less train position", function()
    settings["ts-transition-speed"].value = 360 -- 100 tiles/s
    local path = waypoints(spider, 1)
    assert(path[1].transition_time == 60 and path[2].transition_time == 120)
    assert(waypoints(locomotive(2), 1)[2].transition_time == 60)
    spider.surface_index = 2
    path = waypoints(spider, 1)
    assert(path[1].transition_time == 0 and not path[2])
end)

test("timing minimums are visible per-player settings without legacy copies", function()
    for _, name in ipairs({ "ts-wait-at-signal", "ts-station-minimum", "ts-driving-minimum" }) do
        local setting = assert(prototypes[name])
        assert(setting.setting_type == "runtime-per-user" and not setting.hidden, name)
        assert(not prototypes[name .. "-legacy"], name)
    end
end)

test("fractional signal/station seconds and driving minutes convert to ticks", function()
    for _, name in ipairs({ "ts-wait-at-signal", "ts-station-minimum", "ts-driving-minimum" }) do
        assert(prototypes[name].type == "double-setting", name)
        settings[name].value = 0.5
    end
    view(locomotive(2, "wait_signal"))
    assert(storage.wait_signal_until_tick[1] == 30)
    view(locomotive(3))
    assert(storage.wait_station_until_tick[1] == 30)
    view(locomotive(4, "on_the_path"))
    assert(storage.driving_until_tick[1] == 1800)
end)

local function command()
    commands_by_name.trainsaver { name = "trainsaver", player_index = 1 }
end
local function toggle(index)
    events["toggle-trainsaver"] { input_name = "toggle-trainsaver", player_index = index or 1 }
end
local function start_key(index)
    events["start-trainsaver"] { input_name = "start-trainsaver", player_index = index or 1 }
end
local function afk()
    player.afk_time = settings["ts-afk-auto-start"].value * 3600
    nth[600]()
end
local function train_only(state)
    settings["ts-secrets"].value = false
    trains[1] = locomotive(20, state).train
    return trains[1]
end
local function stopped_double_ended_train()
    local train = train_only()
    local rear = locomotive(21)
    rear.train = train
    train.locomotives.back_movers[1] = rear
    train.carriages = { train.front_stock, rear }
    return train
end
local function expect_start(award, at, viewer)
    local requests = (viewer or player).starts
    assert(#requests == 1, "expected one start award, got " .. #requests)
    assert(requests[1].active, requests[1].name .. " requested before activation")
    assert(requests[1].name == award and requests[1].tick == at,
        "received " .. requests[1].name .. " at tick " .. requests[1].tick)
end

local function check_start(award, start, label)
    label = label or award or "remote Toggle"
    local function check_result(at)
        if award then
            expect_start(award, at)
        else
            assert(api.trainsaver_status(1) == "active")
            assert(#player.starts == 0, "remote Toggle requested a start achievement")
        end
    end
    test("TS-01 " .. label .. " on immediate spider", function()
        start()
        assert(api.trainsaver_target(1) == spider)
        expect_once(player, "trainsaver-spidertron-viewed", 0)
        check_result(0)
    end)
    test("TS-01 " .. label .. " on next-tick train", function()
        local train = train_only()
        start()
        assert(#player.starts == 0)
        tick()
        assert(api.trainsaver_target(1).train == train)
        check_result(1)
    end)
    test("TS-01 " .. label .. " survives retries on a stopped double-ended train", function()
        local train = stopped_double_ended_train()
        start()
        for _ = 1, 31 do tick() end
        assert(#player.starts == 0 and api.trainsaver_status(1) == "inactive")
        tick()
        assert(api.trainsaver_target(1) == train.front_stock)
        check_result(32)
    end)
    test("TS-01 no " .. label .. " without an eligible target", function()
        settings["ts-secrets"].value = false
        start()
        tick()
        assert(api.trainsaver_status(1) == "inactive" and #player.starts == 0)
    end)
end
check_start(command_award, command)
check_start(hotkey_award, toggle)
check_start(hotkey_award, start_key, "dedicated Start")
check_start(afk_award, afk)
check_start(nil, function() api.toggle_trainsaver(1) end)

test("TS-01 Start key and moving train", function()
    train_only("on_the_path")
    start_key()
    tick()
    expect_start(hotkey_award, 1)
end)

test("TS-01 no award if the cutscene controller was not installed", function()
    local set_controller = player.set_controller
    player.set_controller = function(spec)
        if spec.type ~= "cutscene" then set_controller(spec) end
    end
    command()
    assert(player.controller_type ~= "cutscene" and #player.starts == 0)
end)

test("TS-01 rejected starts do not credit a later successful method", function()
    player.cargo_pod = {}
    command()
    player.cargo_pod = nil
    remote.interfaces.cc_check = { cc_status = true }
    remote.call = function() return "active" end
    toggle()
    train_only("wait_signal")
    command()
    tick()
    assert(#player.starts == 0 and api.trainsaver_status(1) == "inactive")
    remote.interfaces.cc_check = nil
    afk()
    tick()
    expect_start(afk_award, 2)
end)

for _, reason in ipairs({ "disconnected", "missing", "ending" }) do
    test("TS-01 discard a queued start when player is " .. reason, function()
        train_only()
        command()
        if reason == "disconnected" then player.connected = false end
        if reason == "missing" then game.connected_players[1] = nil end
        if reason == "ending" then storage.cutscene_ending = { true } end
        tick()
        assert(not storage.create_cutscene_next_tick[1] and #player.starts == 0)
    end)
end

for _, reason in ipairs({ "ghost", "cargo pod" }) do
    test("TS-01 queued eligibility lost during retries in " .. reason, function()
        stopped_double_ended_train()
        command()
        for _ = 1, 9 do tick() end
        assert(storage.create_cutscene_next_tick[1])
        if reason == "ghost" then
            player.controller_type, player.character = "ghost", nil
        else
            player.cargo_pod = {}
        end
        local controller = player.controller_type
        tick()
        assert(not storage.create_cutscene_next_tick[1], "ineligible start still queued")
        for _ = 1, 23 do tick() end
        assert(player.controller_type == controller and api.trainsaver_status(1) == "inactive")
        assert(not api.trainsaver_target(1) and not next(unlocks))
    end)
end

test("TS-01 queued eligibility rechecked before taking over an unrelated cutscene", function()
    train_only()
    api.start_trainsaver(1) -- No start achievement to identify this request.
    local other = {}
    player.set_controller { type = "cutscene", waypoints = other }
    tick()
    assert(player.waypoints == other and api.trainsaver_status(1) == "inactive")
    assert(not storage.create_cutscene_next_tick[1] and not next(unlocks))
end)

test("TS-01 queued eligibility rechecked before replacing an invalid train with a spider", function()
    local train = train_only()
    toggle()
    train.valid, trains[1], settings["ts-secrets"].value = false, nil, true
    player.controller_type, player.character = "ghost", nil
    tick()
    assert(player.controller_type == "ghost" and api.trainsaver_status(1) == "inactive")
    assert(not storage.create_cutscene_next_tick[1] and not next(unlocks))
end)

test("TS-01 queued eligibility retained when the viewer enters Remote before playback", function()
    local train = train_only()
    command()
    player.controller_type = "remote"
    tick()
    assert(api.trainsaver_target(1).train == train)
    expect_start(command_award, 1)
end)

test("TS-01 invalid train replaced by another train", function()
    local train = train_only()
    afk()
    train.valid = false
    trains[1] = locomotive(22).train
    tick()
    assert(#player.starts == 0)
    tick()
    assert(api.trainsaver_target(1).train == trains[1])
    expect_start(afk_award, 2)
end)

test("TS-01 invalid train replaced by an immediate spider", function()
    local train = train_only()
    toggle()
    train.valid, trains[1], settings["ts-secrets"].value = false, nil, true
    tick()
    assert(api.trainsaver_target(1) == spider)
    expect_start(hotkey_award, 1)
end)

test("TS-01 a new queued request replaces the earlier method", function()
    train_only()
    command()
    toggle()
    tick()
    expect_start(hotkey_award, 1)
end)

test("TS-01 a failed attempt does not take credit for a pending start", function()
    train_only()
    command()
    trains[1] = nil
    toggle()
    tick()
    expect_start(command_award, 1)
end)

test("TS-01 earlier queued train becomes a switch after immediate spider start", function()
    local train = train_only()
    command()
    settings["ts-secrets"].value = true
    toggle()
    assert(api.trainsaver_target(1) == spider)
    tick()
    assert(api.trainsaver_target(1).train == train)
    expect_start(hotkey_award, 0)
end)

test("TS-01 automatic switch, history and exit give no extra start credit", function()
    local train = train_only()
    settings["ts-station-minimum"].value = 0
    command()
    tick()
    tick()
    local other = locomotive(22, "on_the_path")
    events.on_train_changed_state { train = other.train, old_state = "wait_station" }
    tick()
    assert(api.trainsaver_target(1) == other)
    api.focus_previous_target(1)
    assert(api.trainsaver_target(1).train == train)
    api.focus_next_target(1)
    assert(api.trainsaver_target(1) == other)
    toggle()
    expect_start(command_award, 1)
end)

test("TS-01 queued starts credit each player independently", function()
    train_only()
    local second = make_player(2)
    game.connected_players[2] = second
    command()
    toggle(2)
    tick()
    expect_start(command_award, 1, player)
    expect_start(hotkey_award, 1, second)
end)

test("TS-01 old untagged train requests still play without method credit", function()
    local train = train_only()
    storage.create_cutscene_next_tick = { { train, 1 } }
    tick()
    assert(api.trainsaver_target(1).train == train and #player.starts == 0)
end)

test("TS-01 explicit starts remain uncredited", function()
    commands_by_name["ts-start"] { name = "ts-start", player_index = 1 }
    assert(api.trainsaver_target(1) == spider)
    api.end_trainsaver(1)
    api.start_trainsaver(1)
    assert(api.trainsaver_target(1) == spider)
    api.end_trainsaver(1)
    assert(#player.starts == 0)
end)

test("TS-01 remote Toggle stays uncredited when an invalid train is replaced by a spider", function()
    local train = train_only()
    api.toggle_trainsaver(1)
    train.valid, trains[1], settings["ts-secrets"].value = false, nil, true
    tick()
    assert(api.trainsaver_target(1) == spider and #player.starts == 0)
    expect_once(player, "trainsaver-spidertron-viewed", 1)
end)

test("TS-01 remote Toggle replaces a queued command without inheriting its credit", function()
    train_only()
    command()
    local replacement = train_only()
    api.toggle_trainsaver(1)
    tick()
    assert(api.trainsaver_target(1).train == replacement and #player.starts == 0)
end)

test("TS-01 a command from remote view replaces a queued remote Toggle and earns credit", function()
    player.controller_type = "remote"
    local train = train_only()
    api.toggle_trainsaver(1)
    local pending = storage.create_cutscene_next_tick[1]
    assert(pending[1] == train and pending.start_achievement == nil)
    command()
    tick()
    expect_start(command_award, 1)
end)

test("TS-01 remote Toggle and another player's hotkey remain independent", function()
    local train = train_only()
    local second = make_player(2)
    game.connected_players[2] = second
    toggle()
    api.toggle_trainsaver(2)
    tick()
    expect_start(hotkey_award, 1)
    assert(api.trainsaver_target(2).train == train and #second.starts == 0)
end)

test("TS-01 remote Toggle starts a smooth return and can interrupt it without extra credit", function()
    settings["ts-transition-speed"].value = 360
    command()
    player.position = { x = 300, y = 0 }
    api.toggle_trainsaver(1)
    assert(storage.cutscene_ending[1] and api.trainsaver_status(1) == "active")
    assert(player.waypoints[1].target == player.character and player.waypoints[1].transition_time > 0)
    api.toggle_trainsaver(1)
    assert(api.trainsaver_status(1) == "inactive" and player.controller_type == "character")
    expect_start(command_award, 0)
end)

local function end_command(index)
    commands_by_name["ts-end"] { name = "ts-end", player_index = index }
end
local function end_key(index)
    events["end-trainsaver"] { input_name = "end-trainsaver", player_index = index }
end
local function check_explicit_end(label, stop, smooth)
    local prefix = "TS-01 explicit End via " .. label
    test(prefix .. " cancels before the first tick", function()
        stop(1) -- Idle with no queue.
        train_only()
        command()
        assert(storage.create_cutscene_next_tick[1])
        stop(1)
        assert(not storage.create_cutscene_next_tick[1])
        tick()
        assert(api.trainsaver_status(1) == "inactive" and not api.trainsaver_target(1))
        assert(player.controller_type == "character" and #player.starts == 0)
    end)
    test(prefix .. " cancels during retries", function()
        stopped_double_ended_train()
        toggle()
        for _ = 1, 31 do tick() end
        assert(storage.create_cutscene_next_tick[1] and api.trainsaver_status(1) == "inactive")
        stop(1)
        tick() -- Tick 32 would otherwise start the fallback carriage.
        assert(not storage.create_cutscene_next_tick[1] and api.trainsaver_status(1) == "inactive")
        assert(#player.starts == 0 and not storage.player_data)
    end)
    test(prefix .. " retains its active exit behavior", function()
        settings["ts-transition-speed"].value = 360
        command()
        player.position = { x = 300, y = 0 }
        stop(1)
        if smooth then
            assert(api.trainsaver_status(1) == "active" and storage.cutscene_ending[1])
            assert(player.waypoints[1].target == player.character and player.waypoints[1].transition_time > 0)
            stop(1)
        end
        assert(api.trainsaver_status(1) == "inactive" and player.controller_type == "character")
        expect_start(command_award, 0)
    end)
end
check_explicit_end("/ts-end", end_command, false)
check_explicit_end("the End key", end_key, true)
check_explicit_end("remote End", api.end_trainsaver, false)

test("TS-01 explicit End prevents an invalid AFK target from restarting on a spider", function()
    local train = train_only()
    afk()
    assert(storage.create_cutscene_next_tick[1].start_achievement == afk_award)
    train.valid, trains[1], settings["ts-secrets"].value = false, nil, true
    end_command(1)
    tick()
    assert(api.trainsaver_status(1) == "inactive" and not next(unlocks))
end)

test("TS-01 explicit End cancels uncredited starts and legacy requests", function()
    local train = train_only()
    local function cancel_untagged()
        local pending = storage.create_cutscene_next_tick[1]
        assert(pending[1] == train and not pending.start_achievement)
        api.end_trainsaver(1)
        tick()
        assert(api.trainsaver_status(1) == "inactive" and not storage.create_cutscene_next_tick[1])
    end
    commands_by_name["ts-start"] { name = "ts-start", player_index = 1 }
    cancel_untagged()
    api.start_trainsaver(1)
    cancel_untagged()
    api.toggle_trainsaver(1)
    cancel_untagged()
    storage.create_cutscene_next_tick[1] = { train, 1 }
    cancel_untagged()
    assert(#player.starts == 0)
end)

test("TS-01 explicit End affects only the requested player", function()
    train_only()
    local second = make_player(2)
    game.connected_players[2] = second
    command()
    toggle(2)
    end_key(2)
    tick()
    expect_start(command_award, 1)
    assert(api.trainsaver_status(2) == "inactive" and #second.starts == 0)
end)

test("TS-01 explicit End permits a fresh start in the same tick", function()
    train_only()
    command()
    end_command(1)
    assert(not storage.create_cutscene_next_tick[1])
    toggle()
    tick()
    expect_start(hotkey_award, 1)
end)

test("TS-01 explicit End respects the active cutscene guard with a queued switch", function()
    train_only()
    command()
    settings["ts-secrets"].value = true
    toggle()
    local pending = assert(storage.create_cutscene_next_tick[1])
    remote.interfaces.cc_check = { cc_status = true }
    remote.call = function() return "active" end
    end_command(1)
    assert(api.trainsaver_target(1) == spider and storage.create_cutscene_next_tick[1] == pending)
    expect_start(hotkey_award, 0)
end)

-- Simulate camera movement separately from writes to LuaPlayer.zoom by the mod.
local function track_zoom(viewer, initial)
    local camera = { zoom = initial }
    setmetatable(viewer, {
        __index = function(_, key)
            if key == "zoom" then return camera.zoom end
        end,
        __newindex = function(p, key, value)
            if key ~= "zoom" then return rawset(p, key, value) end
            assert(type(value) == "number" and value > 0, "invalid zoom assignment")
            camera.zoom, camera.last_write = value, p.controller_type
        end,
    })
    function camera.arrive(index)
        camera.zoom = viewer.waypoints[index].zoom
        events.on_cutscene_waypoint_reached { player_index = viewer.index, waypoint_index = index }
    end
    function camera.check_arrival(index, expected)
        camera.arrive(index)
        assert(viewer.controller_type == "cutscene" and storage.player_data[viewer.index])
        assert(camera.zoom == expected, "expected arrival zoom " .. expected .. ", got " .. tostring(camera.zoom))
        camera.last_write = nil -- Final cleanup must still restore the controller's zoom.
    end
    function camera.check(expected, controller)
        controller = controller or "character"
        assert(viewer.controller_type == controller and api.trainsaver_status(viewer.index) == "inactive")
        assert(camera.zoom == expected, "expected zoom " .. expected .. ", got " .. tostring(camera.zoom))
        assert(camera.last_write == controller, "zoom not restored on the original controller")
        assert(not storage.player_data[viewer.index])
    end
    return camera
end

local function finish_view()
    player.controller_type = "spectator"
    events.on_cutscene_finished { player_index = player.index }
end

for _, speed in ipairs({ 0, 360 }) do
    test("TS-04 Toggle restores character zoom at " .. speed .. " km/h", function()
        local original = speed == 0 and 1.25 or 0.25
        local camera = track_zoom(player, original)
        settings["ts-transition-speed"].value = speed
        train_only()
        toggle()
        tick()
        camera.arrive(1)
        assert(player.zoom == settings["ts-zoom"].value)
        player.position = { x = 300, y = 0 }
        camera.zoom = 0.71
        toggle()
        assert(player.start_zoom == 0.71 and storage.cutscene_ending[1])
        local goal = player.waypoints[1]
        assert(goal.target == player.character and goal.time_to_wait == 30)
        assert(math.abs(goal.transition_time - (speed == 0 and 0 or 180)) < 0.000001)
        camera.check_arrival(1, original)
        assert(storage.player_data[1].zoom == original)
        finish_view()
        camera.check(original)
    end)
end

test("TS-04 second Toggle during return restores the pre-start zoom", function()
    local camera = track_zoom(player, 1.25)
    settings["ts-transition-speed"].value = 360
    view(locomotive(2))
    camera.arrive(1)
    toggle()
    camera.zoom = 0.71
    toggle()
    camera.check(1.25)
end)

test("TS-04 first natural return uses character zoom before a snapshot exists", function()
    local camera = track_zoom(player, 1.25)
    settings["ts-transition-speed"].value = 360
    local path = waypoints(locomotive(2), 1)
    assert(not storage.player_data and path[1].zoom == settings["ts-zoom"].value)
    assert(path[2].target == player.character and path[2].time_to_wait == 60)
    assert(math.abs(path[2].transition_time - 60) < 0.000001)
    play(path, 1, true)
    camera.arrive(1)
    camera.check_arrival(2, 1.25)
    finish_view()
    camera.check(1.25)
end)

test("TS-04 damage exit and immediate restart use their own zoom snapshots", function()
    local camera = track_zoom(player, 1.25)
    view(spider)
    camera.arrive(1)
    events.on_entity_damaged { entity = player.character }
    camera.check(1.25)
    camera.zoom = 0.5
    view(locomotive(2))
    camera.arrive(1)
    api.end_trainsaver(1)
    camera.check(0.5)
end)

test("TS-04 automatic switch and history preserve the original zoom", function()
    local camera = track_zoom(player, 1.25)
    settings["ts-station-minimum"].value = 0
    local first, other = locomotive(2), locomotive(3, "on_the_path")
    view(first)
    camera.arrive(1)
    player.cutscene_character, player.character = player.character, nil
    tick()
    camera.zoom = 0.65
    events.on_train_changed_state { train = other.train, old_state = "wait_station" }
    tick()
    assert(api.trainsaver_target(1) == other and player.start_zoom == 0.65)
    assert(player.waypoints[2].target == player.cutscene_character and player.waypoints[2].zoom == 1.25)
    camera.arrive(1)
    api.focus_previous_target(1)
    assert(api.trainsaver_target(1) == first and player.waypoints[2].zoom == 1.25)
    api.focus_next_target(1)
    assert(api.trainsaver_target(1) == other and storage.player_data[1].zoom == 1.25)
    camera.arrive(1)
    camera.check_arrival(2, 1.25)
    api.end_trainsaver(1)
    camera.check(1.25)
end)

test("TS-04 rocket starts at live zoom and preserves zoom-out, timing and recovery", function()
    local camera = track_zoom(player, 1.25)
    settings["ts-transition-speed"].value = 360
    local event = prepare_launch()
    camera.arrive(1)
    camera.zoom = 0.71
    watch_launch(event)
    assert(player.start_zoom == 0.71, "rocket entry must use zoom from before controller cleanup")
    local first, second, home = table.unpack(player.waypoints)
    assert(first.time_to_wait == 1 and math.abs(first.transition_time - 84) < 0.000001)
    assert(first.transition_time + second.transition_time == 1171)
    assert(home.target == player.character and home.zoom == 1.25 and home.time_to_wait == 60)
    camera.check_arrival(1, 0.6)
    camera.check_arrival(2, 0.125)
    assert(storage.player_data[1].zoom == 1.25 and storage.current_continuous_duration[1] == 1)
    events.on_object_destroyed { registration_number = event.rocket.unit_number }
    assert(api.trainsaver_target(1) == spider and player.start_zoom == 0.125)
    camera.arrive(1)
    camera.check_arrival(2, 1.25)
    finish_view()
    camera.check(1.25)
end)

for _, route in ipairs({ "long", "cross-surface" }) do
    test("TS-04 " .. route .. " rocket approach stays instantaneous", function()
        local camera = track_zoom(player, 1.25)
        settings["ts-transition-speed"].value = 360
        local event = prepare_launch()
        if route == "long" then
            event.rocket_silo.position.x = 1000
        else
            event.rocket_silo.surface_index, event.rocket_silo.surface = 2, { name = "away" }
        end
        camera.zoom = 0.52
        watch_launch(event)
        assert(player.start_zoom == 0.52)
        assert(player.waypoints[1].transition_time == 0 and player.waypoints[2].transition_time == 1171)
        assert(#player.waypoints == (route == "long" and 3 or 2))
        camera.check_arrival(1, 0.6)
        camera.check_arrival(2, 0.125)
        api.end_trainsaver(1)
        camera.check(1.25)
    end)
end

test("TS-04 cross-surface viewing omits natural return and manual travel stays instant", function()
    local camera = track_zoom(player, 1.25)
    settings["ts-transition-speed"].value = 360
    local away = locomotive(2)
    away.surface_index, away.surface = 2, { name = "away" }
    view(away)
    assert(#player.waypoints == 1 and player.waypoints[1].transition_time == 0)
    camera.check_arrival(1, settings["ts-zoom"].value)
    player.position, player.surface_index = away.position, 2
    toggle()
    assert(player.waypoints[1].target == player.character and player.waypoints[1].transition_time == 0)
    camera.check_arrival(1, 1.25)
    finish_view()
    camera.check(1.25)
end)

test("TS-04 spider magnification applies only to the viewing waypoint", function()
    local camera = track_zoom(player, 1.25)
    toggle()
    camera.check_arrival(1, settings["ts-zoom"].value * 1.75)
    camera.check_arrival(2, 1.25)
    finish_view()
    camera.check(1.25)
end)

-- Remote overlays a separate character camera. Recreating the character
-- controller resets its zoom, which stays hidden until the chart is closed.
local function remote_camera(body_zoom, chart_zoom)
    local camera = track_zoom(player, chart_zoom)
    player.controller_type, player.physical_controller_type = "remote", "character"
    player.physical_position = player.character.position
    player.position, player.surface = { x = 30, y = 60 }, surface
    player.exit_remote_view = function()
        assert(player.controller_type == "remote")
        player.controller_type, player.position = "character", player.physical_position
        camera.zoom = body_zoom
    end
    local set_controller = player.set_controller
    player.set_controller = function(spec)
        set_controller(spec)
        if spec.type == "character" then
            player.character = spec.character
            camera.zoom = 1
        elseif spec.type == "remote" then
            body_zoom, camera.zoom = camera.zoom, 0.5
            player.position, player.surface = spec.position, spec.surface
        end
    end
    return camera
end

for _, route in ipairs({ { "Toggle", toggle, 1.5 }, { "/ts-end", end_command, 1.25 } }) do
    local label, stop, body_zoom = table.unpack(route)
    test("TS-04 displaced Remote preserves both cameras via " .. label, function()
        local camera = remote_camera(body_zoom, 0.45)
        local character = player.character
        settings["ts-zoom"].value, settings["ts-transition-speed"].value = 0.375, 360
        local away = locomotive(2)
        away.surface_index, away.surface = 2, { name = "away" }
        view(away)
        assert(player.start_zoom == 0.45)
        camera.check_arrival(1, 0.375)
        player.surface_index, player.physical_surface_index = 2, 2
        stop(1)
        camera.check(0.45, "remote")
        assert(player.position.x == 30 and player.position.y == 60 and player.surface == surface)
        player.exit_remote_view()
        assert(player.character == character and camera.zoom == body_zoom, "character zoom lost behind Remote")
    end)
end

test("TS-04 failed Remote exit never copies chart zoom to the character", function()
    local camera = remote_camera(1.5, 0.45)
    local close_chart = player.exit_remote_view
    player.exit_remote_view = function() end
    view(locomotive(2))
    end_command(1)
    camera.check(0.45, "remote")
    close_chart()
    assert(camera.zoom == 1)
end)

for _, controller in ipairs({ "remote", "god" }) do
    test("TS-04 " .. controller .. " without a character skips the return waypoint", function()
        local camera = track_zoom(player, 0.8)
        player.controller_type, player.character = controller, nil
        view(locomotive(2))
        assert(#player.waypoints == 1)
        camera.check_arrival(1, settings["ts-zoom"].value)
        toggle()
        camera.check(0.8, controller)
    end)

    test("TS-04 " .. controller .. " zoom stays separate from character waypoints", function()
        local camera = track_zoom(player, 0.8)
        player.controller_type = controller
        view(locomotive(2))
        assert(player.waypoints[2].zoom == settings["ts-zoom"].value)
        camera.zoom = 0.71
        toggle()
        assert(player.start_zoom == 0.71)
        camera.check_arrival(1, settings["ts-zoom"].value)
        finish_view()
        camera.check(0.8, controller)
    end)

    test("TS-04 restore zoom after reselecting " .. controller, function()
        local camera = track_zoom(player, 0.8)
        player.controller_type = controller
        view(locomotive(2))
        camera.arrive(1)
        api.end_trainsaver(1)
        camera.check(0.8, controller)
    end)
end

test("TS-04 ghost fallback does not receive character zoom", function()
    local camera = track_zoom(player, 1.25)
    view(locomotive(2))
    camera.arrive(1)
    player.character.valid = false
    api.end_trainsaver(1)
    assert(player.controller_type == "ghost" and not camera.last_write)
end)

for _, value in ipairs({ "missing", 0, -1 }) do
    test("TS-04 skip " .. value .. " saved zoom", function()
        local camera = track_zoom(player, 1.25)
        view(locomotive(2))
        camera.zoom = 0.71
        storage.player_data[1].zoom = tonumber(value)
        assert(waypoints(locomotive(3), 1)[2].zoom == settings["ts-zoom"].value)
        toggle()
        assert(player.start_zoom == 0.71)
        camera.check_arrival(1, settings["ts-zoom"].value)
        finish_view()
        assert(player.controller_type == "character" and not camera.last_write)
    end)
end

test("TS-04 a missing snapshot during a cutscene never uses the live camera as home zoom", function()
    local camera = track_zoom(player, 1.25)
    view(locomotive(2))
    camera.zoom = 0.71
    storage.player_data[1] = nil
    assert(waypoints(locomotive(3), 1)[2].zoom == settings["ts-zoom"].value)
    toggle()
    assert(player.start_zoom == 0.71)
    camera.arrive(1)
    assert(camera.zoom == settings["ts-zoom"].value and not storage.player_data[1])
end)

test("TS-04 a different character never inherits the saved zoom", function()
    local camera = track_zoom(player, 1.25)
    view(locomotive(2))
    player.cutscene_character = entity("character", 99)
    assert(waypoints(locomotive(3), 1)[2].zoom == settings["ts-zoom"].value)
    toggle()
    assert(player.waypoints[1].target == player.cutscene_character)
    camera.check_arrival(1, settings["ts-zoom"].value)
end)

test("TS-04 each player recovers their own zoom", function()
    local second = make_player(2)
    game.connected_players[2] = second
    local a, b = track_zoom(player, 1.25), track_zoom(second, 0.25)
    view(locomotive(3))
    play(waypoints(spider, 2), 2, true)
    assert(player.waypoints[2].zoom == 1.25 and second.waypoints[2].zoom == 0.25)
    a.arrive(1)
    b.arrive(1)
    api.end_trainsaver(2)
    b.check(0.25)
    assert(not a.last_write and storage.player_data[1].zoom == 1.25)
    api.end_trainsaver(1)
    a.check(1.25)
end)

for _, n in ipairs({ 998, 999, 1000, 1001 }) do
    test("history cursor after " .. n .. " registered targets", function()
        for id = 1, n do view(locomotive(id)) end
        local history, retained = storage.watch_history[1], math.min(n, 999)
        assert(#history == retained and history[1].train.id == n - retained + 1)
        assert(history[retained].train.id == n)
        local cursor = storage.player_history_index[1]
        assert(cursor == retained, "cursor " .. cursor .. " for " .. retained .. " entries")
        local label
        player.create_local_flying_text = function(args) label = args.text end
        api.focus_previous_target(1)
        assert(api.trainsaver_target(1).train.id == n - 1 and storage.player_history_index[1] == retained - 1)
        assert(label == ("[ %d / %d ]"):format(retained - 1, retained))
        api.focus_next_target(1)
        assert(api.trainsaver_target(1).train.id == n and storage.player_history_index[1] == retained)
        assert(#history == retained and label == ("[ %d / %d ]"):format(retained, retained))
    end)
end

test("history cursor verbose output uses the retained length", function()
    for id = 1, 999 do view(locomotive(id)) end
    local added
    storage.chatty = true
    game.print = function(message)
        if message:find("to watch history", 1, true) then added = message end
    end
    view(locomotive(1000))
    assert(added and added:find("[ 999 of 999 ]", 1, true), tostring(added))
end)

-- Older saves can have a cursor one past the end, including lists larger than 999.
local function stale_history(length)
    local history = {}
    for id = 1, length do history[id] = locomotive(id) end
    view(history[length])
    storage.watch_history[1] = history
    storage.player_history_index[1] = length + 1
    return history
end

test("history cursor Previous from saved index 1000 selects entry 998", function()
    local history = stale_history(999)
    api.focus_previous_target(1)
    assert(api.trainsaver_target(1) == history[998] and storage.player_history_index[1] == 998)
    api.focus_next_target(1)
    assert(api.trainsaver_target(1) == history[999] and storage.player_history_index[1] == 999)
end)

for _, length in ipairs({ 999, 1200 }) do
    test("history cursor skips a destroyed predecessor in a saved list of " .. length, function()
        local history = stale_history(length)
        history[length - 1].valid = false
        commands_by_name["ts-previous_target"] { name = "ts-previous_target", player_index = 1 }
        local id = api.trainsaver_target(1).train.id
        assert(id == length - 2, "Previous selected " .. id .. " instead of " .. (length - 2))
        assert(storage.player_history_index[1] == length - 2)
        api.focus_next_target(1)
        assert(api.trainsaver_target(1) == history[length] and storage.player_history_index[1] == length)
        assert(#storage.watch_history[1] == length)
    end)

    test("history cursor Next from a stale end retains " .. length .. " entries", function()
        local history = stale_history(length)
        local oldest, newest = history[2], history[length]
        local train = locomotive(length + 1, "on_the_path").train
        trains[1] = train
        api.focus_next_target(1)
        tick()
        history = storage.watch_history[1]
        assert(#history == length and history[1] == oldest and history[length - 1] == newest)
        assert(history[length].train == train and api.trainsaver_target(1).train == train)
        assert(storage.player_history_index[1] == length)
    end)
end

test("history cursor Previous does not replay the only valid target", function()
    local history = stale_history(999)
    for i = 1, 998 do history[i].valid = false end
    local original = player.waypoints
    api.focus_previous_target(1)
    assert(player.waypoints == original and api.trainsaver_target(1) == history[999])
end)

test("history cursor eviction and reset preserve milestone credit and other players", function()
    local second = make_player(2)
    game.connected_players[2] = second
    play(waypoints(spider, 2), 2, true)
    local targets = {}
    for id = 1, 25 do targets[id] = locomotive(id) end
    for i = 1, 1000 do view(targets[(i - 1) % 25 + 1]) end
    tick()
    events["previous-target-trainsaver"] { input_name = "previous-target-trainsaver", player_index = 1 }
    assert(api.trainsaver_target(1) == targets[24], "Previous replayed the newest entry")
    events["next-target-trainsaver"] { input_name = "next-target-trainsaver", player_index = 1 }
    assert(api.trainsaver_target(1) == targets[25])
    api.reset_player_history(1)
    assert(not storage.watch_history[1] and not storage.player_history_index[1])
    view(targets[1])
    assert(#storage.watch_history[1] == 1 and storage.player_history_index[1] == 1)
    assert(storage.watch_history[2][1] == spider and storage.player_history_index[2] == 1)
    assert(table_size(storage.unique_trains_viewed[1]) == 25)
    expect_once(player, "trainsaver-view-25-trains", 0)
end)

test("history cursor remains at capacity on a same-train reversal", function()
    local train = stopped_double_ended_train()
    for id = 1, 998 do view(locomotive(1000 + id)) end
    view(train.front_stock)
    train.back_stock = train.locomotives.back_movers[1]
    train.state, train.speed = "on_the_path", -1
    events.on_train_changed_state { train = train, old_state = "wait_station" }
    tick()
    assert(api.trainsaver_target(1) == train.back_stock)
    local history = storage.watch_history[1]
    assert(#history == 999 and history[999] == train.front_stock and storage.player_history_index[1] == 999)
end)

local north, south = entity("train-stop", 77), entity("train-stop", 78)
north.backer_name, south.backer_name = "North East", "South"
local function ignore_north(ignored)
    game.print = function() end
    game.train_manager.get_train_stops = function() return { north, south } end
    local name = ignored and "ts-ignore_stations" or "ts-unignore_stations"
    commands_by_name[name] { name = name, player_index = 1, parameter = "[train-stop=77]" }
    assert(storage.ignored_station_names[north.backer_name] == (ignored or nil))
end

local function change_train_state(train, state, speed, destination)
    local old_state = train.state
    train.state, train.speed, train.path_end_stop = state, speed, destination
    events.on_train_changed_state { train = train, old_state = old_state }
end

test("R6 verbose toggles, waypoint, signal and station messages all suppress the print sound", function()
    local seen = {}
    game.print = function(message, options)
        assert(options and options.sound == defines.print_sound.never, "audible verbose message")
        if type(message) == "table" then
            seen[message[3][1]] = true
        else
            for _, text in ipairs({"arrived at waypoint", "wait_signal_until_tick set to [nil]", "wait_station_until_tick set to ["}) do
                if message:find(text, 1, true) then seen[text] = true end
            end
        end
    end
    settings["ts-notable-events"].value = false
    commands_by_name["ts-verbose"]()
    local loco = locomotive(7, "on_the_path")
    loco.train.object_name = "LuaTrain"
    view(loco)
    events.on_cutscene_waypoint_reached { player_index=1, waypoint_index=1 }
    change_train_state(loco.train, "wait_signal", 0, south)
    change_train_state(loco.train, "on_the_path", 1, south)
    change_train_state(loco.train, "wait_station", 0, south)
    commands_by_name["ts-verbose"]()
    assert(seen["ts-general.verbose-enabled"] and seen["ts-general.verbose-disabled"])
    assert(seen["arrived at waypoint"] and seen["wait_signal_until_tick set to [nil]"])
    assert(seen["wait_station_until_tick set to ["])
end)

test("R9 two viewers keep separate settings, timers, damage and awards across reconnect", function()
    local second = make_player(2)
    second.mod_settings = copy_fields(settings)
    second.mod_settings["ts-station-minimum"] = { value = 7 }
    second.mod_settings["ts-notable-events"] = { value = false }
    second.print = function() error("muted player received a message") end
    game.players = {player, second}
    game.get_player = function(index) return game.players[index] end
    game.connected_players[2] = second
    local loco = locomotive(7)
    view(loco)
    play(waypoints(loco, 2), 2, true)
    assert(storage.wait_station_until_tick[1] == 300 and storage.wait_station_until_tick[2] == 420)
    tick()
    storage.current_continuous_duration[1], storage.current_continuous_duration[2] = 35999, 35999
    player.connected, game.connected_players = false, {second}
    tick()
    tick()
    local award = "trainsaver-continuous-10-minutes"
    assert(storage.total_duration[1] == 1 and storage.total_duration[2] == 3)
    assert(not player.unlock_counts[award] and second.unlock_counts[award] == 1)
    player.connected, game.connected_players = true, {player, second}
    tick()
    assert(player.unlocks[award] == 4 and second.unlocks[award] == 2)
    events.on_entity_damaged { entity = player.character, cause = loco }
    tick()
    assert(api.trainsaver_status(1) == "inactive" and api.trainsaver_target(2) == loco)
    assert(player.unlock_counts[eyewitness] == 1 and not second.unlock_counts[eyewitness])
    assert(storage.total_duration[1] == 2 and storage.total_duration[2] == 5)
    assert(storage.current_continuous_duration[2] == 36003)
end)

-- Departure must start a fresh driving minimum whether the previous deadline expired or never existed.
local function watch_departure(initial_state, ignored)
    settings["ts-driving-minimum"].value = 0.05
    if ignored then ignore_north(true) end
    local train = train_only(initial_state)
    train.carriages, train.path_end_stop = { train.front_stock }, south
    if initial_state == "on_the_path" then train.speed = 1 end
    command()
    tick()
    assert(api.trainsaver_target(1) == train.front_stock)
    if initial_state == "on_the_path" then
        game.tick = 200
        change_train_state(train, "wait_station", 0, south)
        assert(storage.driving_until_tick[1] == 181)
    else
        assert(not (storage.driving_until_tick and storage.driving_until_tick[1]))
    end
    game.tick = 400
    change_train_state(train, "on_the_path", 1, north)
    tick()
    return train.front_stock
end

for _, initial in ipairs({ "wait_station", "on_the_path" }) do
    for _, ignored in ipairs({ false, true }) do
        local label = "R1/R8 " .. (ignored and "ignored" or "normal") .. " departure after starting " .. initial
        test(label .. " refreshes driving minimum", function()
            local watched = watch_departure(initial, ignored)
            local deadline = storage.driving_until_tick and storage.driving_until_tick[1]
            assert(deadline == 581, "expected 581, got " .. tostring(deadline))
            assert(api.trainsaver_target(1) == watched)
            assert(#storage.watch_history[1] == 1 and storage.player_history_index[1] == 1)
            assert(table_size(storage.unique_trains_viewed[1]) == 1)
            expect_start(command_award, 1)
        end)

        for _, departure in ipairs({ 580, 581, 582 }) do
            test(label .. " with competitor at " .. departure, function()
                local watched = watch_departure(initial, ignored)
                local other = locomotive(22)
                game.tick = departure
                change_train_state(other.train, "on_the_path", 1, south)
                assert(api.trainsaver_target(1) == watched)
                tick()
                local switch = departure > 581
                assert(api.trainsaver_target(1) == (switch and other or watched),
                    switch and "missed switch after minimum" or "switched before minimum expired")
                assert(#storage.watch_history[1] == (switch and 2 or 1))
                assert(table_size(storage.unique_trains_viewed[1]) == (switch and 2 or 1))
            end)
        end
    end
end

test("R1/R8 ignored reversal changes lead without adding history or repeating a milestone", function()
    ignore_north(true)
    local train = stopped_double_ended_train()
    train.back_stock = train.carriages[2]
    for id = 101, 124 do view(locomotive(id)) end
    view(train.front_stock)
    tick()
    change_train_state(train, "on_the_path", -1, north)
    assert(api.trainsaver_target(1) == train.front_stock)
    tick()
    assert(api.trainsaver_target(1) == train.back_stock, "still watching the old lead")
    assert(player.waypoints[1].transition_time == 30)
    assert(storage.current_continuous_duration[1] == 2)
    local history = storage.watch_history[1]
    assert(#history == 25 and history[25] == train.front_stock and storage.player_history_index[1] == 25)
    assert(table_size(storage.unique_trains_viewed[1]) == 25)
    expect_once(player, "trainsaver-view-25-trains", 0)
end)

test("R1/R8 ignored signal departure refreshes only existing viewers until unignore", function()
    settings["ts-station-minimum"].value = 0
    settings["ts-driving-minimum"].value = 0.05
    local train = locomotive(20, "wait_signal").train
    train.carriages, train.path_end_stop = { train.front_stock }, north
    local other = locomotive(22)
    spider.speed, spider.autopilot_destinations, spider.autopilot_destination = 0, {}, nil
    view(train.front_stock)
    for index, target in ipairs({ other, spider, train.front_stock }) do
        local i = index + 1
        game.connected_players[i] = make_player(i)
        play(waypoints(target, i), i, true)
    end
    ignore_north(true)
    tick()
    change_train_state(train, "on_the_path", 1, north)
    tick()
    assert(api.trainsaver_target(2) == other and api.trainsaver_target(3) == spider)
    assert(#storage.watch_history[2] == 1 and #storage.watch_history[3] == 1)
    local deadlines = storage.driving_until_tick or {}
    local refreshed = deadlines[1] == 182 and deadlines[4] == 182
    assert(not deadlines[2] and not deadlines[3])
    change_train_state(train, "wait_signal", 0, north)
    ignore_north(false)
    tick()
    change_train_state(train, "on_the_path", 1, north)
    tick()
    for i = 1, 4 do
        assert(api.trainsaver_target(i) == train.front_stock and storage.driving_until_tick[i] == 184)
        assert(#storage.watch_history[i] == ((i == 2 or i == 3) and 2 or 1))
    end
    assert(refreshed, "existing viewers missed signal departure")
end)

test("R1/R8 ignored startup candidate stays excluded alone and alongside an eligible train", function()
    ignore_north(true)
    local train = train_only("on_the_path")
    train.path_end_stop, train.speed = north, 1
    command()
    tick()
    assert(api.trainsaver_status(1) == "inactive" and #player.starts == 0)
    local other = locomotive(22)
    trains[2] = other.train
    command()
    tick()
    assert(api.trainsaver_target(1) == other and not storage.unique_trains_viewed[1][train.id])
    expect_start(command_award, 2)
end)

for _, during in ipairs({ false, true }) do
    test("R1/R8 ignored departure " .. (during and "during" or "just before") .. " return cannot interrupt exit", function()
        ignore_north(true)
        settings["ts-transition-speed"].value = 360
        local train = train_only()
        train.carriages = { train.front_stock }
        command()
        tick()
        player.position = { x = 300, y = 0 }
        if during then toggle() end
        change_train_state(train, "on_the_path", 1, north)
        if not during then toggle() end
        local returning = player.waypoints
        tick()
        assert(storage.cutscene_ending[1] and player.waypoints == returning)
        assert(not storage.create_cutscene_next_tick[1])
        finish_view()
        tick()
        assert(player.controller_type == "character" and api.trainsaver_status(1) == "inactive")
        assert(#storage.watch_history[1] == 1 and table_size(storage.unique_trains_viewed[1]) == 1)
        expect_start(command_award, 1)
    end)
end

-- Let A's stop minimum expire so B can queue a switch before A departs.
local function prepare_departures(options)
    options = options or {}
    settings["ts-driving-minimum"].value = options.driving or 0.05
    settings["ts-station-minimum"].value = 2.25
    settings["ts-wait-at-signal"].value = 1.5
    local a = options.parked and train_only() or stopped_double_ended_train()
    a.carriages = a.carriages or { a.front_stock }
    a.back_stock, a.path_end_stop = a.carriages[2], south
    if not options.parked then a.state, a.speed = "on_the_path", 1 end
    command()
    while game.tick < 200 do tick() end
    assert(api.trainsaver_target(1) == a.front_stock)
    if not options.parked then
        change_train_state(a, options.wait or "wait_station", 0, south)
    end
    local b = locomotive(22).train
    b.carriages, trains[2] = { b.front_stock }, b
    while game.tick < 400 do tick() end
    return a, b
end

local function depart(train, stop)
    change_train_state(train, "on_the_path", 0, stop)
end

local function check_refresh(train, lead, deadline)
    local target = api.trainsaver_target(1)
    assert(target == lead, "expected lead " .. lead.unit_number .. ", got " .. target.unit_number)
    assert(not storage.create_cutscene_next_tick[1] and storage.driving_until_tick[1] == deadline)
    assert(player.waypoints[1].transition_time == #train.carriages * 15)
    assert(storage.current_continuous_duration[1] == game.tick and storage.total_duration[1] == game.tick)
    local history = storage.watch_history[1]
    assert(#history == 1 and history[1] == train.front_stock and storage.player_history_index[1] == 1)
    assert(table_size(storage.unique_trains_viewed[1]) == 1 and storage.unique_trains_viewed[1][train.id])
    expect_start(command_award, 1)
end

for _, order in ipairs({ "A then B", "B then A" }) do
    for _, case in ipairs({
        { name = "station reversal" },
        { name = "forward departure", forward = true },
        { name = "signal reversal", wait = "wait_signal" },
        { name = "missing driving deadline", parked = true },
        { name = "unexpired driving deadline", driving = 1 },
        { name = "zero driving minimum", driving = 0 },
        { name = "ignored A", ignore = "A" },
        { name = "ignored B", ignore = "B" },
        { name = "unignored B", ignore = "unignore" },
    }) do
        test("same-tick " .. order .. " preserves A on " .. case.name, function()
            local a, b = prepare_departures(case)
            if case.ignore then ignore_north(true) end
            if case.ignore == "unignore" then ignore_north(false) end
            local b_north = case.ignore == "B" or case.ignore == "unignore"
            local queue = storage.create_cutscene_next_tick
            if order == "B then A" then
                depart(b, b_north and north or south)
                if case.ignore == "B" then
                    assert(not queue[1])
                else
                    assert(queue[1] and queue[1][1] == b and not queue[1][3], "B must qualify first")
                end
            end
            depart(a, b_north and south or north)
            local refresh = assert(queue[1])
            assert(refresh[1] == a and refresh[3] == "same train")
            if order == "A then B" then depart(b, b_north and north or south) end
            local pending = queue[1]
            assert(api.trainsaver_target(1) == a.front_stock)
            local reverse = not (case.parked or case.forward)
            a.speed, b.speed = reverse and -1 or 1, 1
            tick()
            check_refresh(a, reverse and a.back_stock or a.front_stock, 401 + (case.driving or 0.05) * 3600)
            assert(pending == refresh and pending[3] == "same train")
        end)
    end

    test("same-tick " .. order .. " gives each viewer their own departure", function()
        local a, b = prepare_departures()
        b.state, b.speed = "on_the_path", 1
        spider.speed, spider.autopilot_destinations, spider.autopilot_destination = 0, {}, nil
        settings["ts-secrets"].value = true
        for index, target in ipairs({ b.front_stock, locomotive(23), spider }) do
            local i = index + 1
            game.connected_players[i] = make_player(i)
            play(waypoints(target, i), i, true)
        end
        change_train_state(b, "wait_station", 0, south)
        while game.tick < 600 do tick() end
        local first, last = a, b
        if order == "B then A" then first, last = b, a end
        depart(first, north)
        depart(last, south)
        a.speed, b.speed = -1, 1
        tick()
        assert(api.trainsaver_target(1) == a.back_stock, "A's viewer lost the reversal")
        assert(api.trainsaver_target(2) == b.front_stock, "B's viewer switched to A")
        assert(#storage.watch_history[1] == 1 and #storage.watch_history[2] == 1)
        -- For the other locomotive and idle spider both departures are ordinary candidates.
        local last_lead = last == a and a.back_stock or b.front_stock
        for i = 3, 4 do
            assert(api.trainsaver_target(i) == last_lead and #storage.watch_history[i] == 2)
        end
    end)
end

test("same-tick refresh keeps the strict deadline after acquisition", function()
    local a, b = prepare_departures()
    depart(a, north)
    depart(b, south)
    a.speed, b.speed = -1, 1
    tick()
    check_refresh(a, a.back_stock, 581)
    while game.tick < 580 do tick() end
    for at = 580, 582 do
        local other = locomotive(at)
        depart(other.train, south)
        other.train.speed = 1
        assert(api.trainsaver_target(1) == a.back_stock and storage.driving_until_tick[1] == 581)
        tick()
        assert(api.trainsaver_target(1) == (at > 581 and other or a.back_stock))
    end
    assert(storage.driving_until_tick[1] == 763 and #storage.watch_history[1] == 2)
    assert(table_size(storage.unique_trains_viewed[1]) == 2)
end)

for _, attempts in ipairs({ 1, 31 }) do
    test("same-tick refresh survives a competitor after zero-speed attempt " .. attempts, function()
        local a, b = prepare_departures()
        depart(a, north)
        for _ = 1, attempts do tick() end
        local refresh = assert(storage.create_cutscene_next_tick[1])
        assert(refresh[4] == attempts - 1 and storage.driving_until_tick[1] == 181)
        depart(b, south)
        assert(storage.create_cutscene_next_tick[1] == refresh, "competitor replaced a retry")
        b.speed = 1
        if attempts == 1 then a.speed = -1 end
        tick() -- The last retry uses the front carriage if the train is still stopped.
        check_refresh(a, attempts == 1 and a.back_stock or a.front_stock, 401 + attempts + 180)
    end)
end

for _, state in ipairs({ "wait_signal", "wait_station", "manual_control", "no_path" }) do
    test("same-tick refresh no longer blocks a switch after A enters " .. state, function()
        local a, b = prepare_departures()
        settings["ts-wait-at-signal"].value, settings["ts-station-minimum"].value = 0, 0
        depart(a, north)
        tick()
        change_train_state(a, state, 0, north)
        tick()
        assert(storage.create_cutscene_next_tick[1][3] == "same train")
        depart(b, south)
        b.speed = 1
        tick()
        assert(api.trainsaver_target(1) == b.front_stock and #storage.watch_history[1] == 2)
    end)
end

for _, valid in ipairs({ true, false }) do
    test("same-tick stale refresh after locomotive changes trains, old train valid " .. tostring(valid), function()
        local a, b = prepare_departures()
        depart(a, north)
        local replacement = locomotive(24, "on_the_path").train
        a.front_stock.train = replacement
        replacement.front_stock, trains[1] = a.front_stock, replacement
        if not valid then
            a.valid, a.id = false, nil
            setmetatable(a, { __index = function(_, field) error("invalid train access: " .. field) end })
        end
        depart(b, south)
        assert(storage.create_cutscene_next_tick[1][1] == b)
        b.speed = 1
        tick()
        assert(api.trainsaver_target(1) == b.front_stock)
    end)
end

test("same-tick ordinary competitors still replace each other while A is moving", function()
    settings["ts-driving-minimum"].value = 0
    local a, b, c = locomotive(20, "on_the_path"), locomotive(22), locomotive(23)
    a.train.speed = 1
    view(a)
    tick()
    depart(b.train, north)
    assert(storage.create_cutscene_next_tick[1][1] == b.train)
    depart(c.train, south)
    b.train.speed, c.train.speed = 1, 1
    tick()
    assert(api.trainsaver_target(1) == c and #storage.watch_history[1] == 2)
    assert(not storage.unique_trains_viewed[1][b.train.id])
end)

for _, action in ipairs({ "Next", "mining" }) do
    test("same-tick refresh can be replaced by " .. action, function()
        local a, b = prepare_departures()
        depart(a, north)
        if action == "Next" then
            api.focus_next_target(1)
        else
            events.on_robot_mined_entity { entity = a.front_stock }
        end
        local pending = storage.create_cutscene_next_tick[1]
        assert(pending[1] == b and not pending[3])
        tick()
        assert(api.trainsaver_target(1) == b.front_stock and #storage.watch_history[1] == 2)
        expect_start(command_award, 1)
    end)
end

for _, action in ipairs({ "End", "smooth return", "disconnect" }) do
    test("same-tick refresh is discarded on " .. action, function()
        local a = prepare_departures()
        depart(a, north)
        a.speed = -1
        if action == "End" then
            end_command(1)
        elseif action == "smooth return" then
            settings["ts-transition-speed"].value = 360
            player.position = { x = 300, y = 0 }
            toggle()
        else
            player.connected = false
        end
        tick()
        assert(not storage.create_cutscene_next_tick[1])
        if action == "smooth return" then
            assert(storage.cutscene_ending[1] and player.waypoints[1].target == player.character)
            finish_view()
        end
        if player.connected then assert(api.trainsaver_status(1) == "inactive") end
        assert(#storage.watch_history[1] == 1)
        expect_start(command_award, 1)
    end)
end

for _, cancel in ipairs({ false, true }) do
    test("same-tick refresh while another player " .. (cancel and "cancels a start" or "starts"), function()
        local a, b = prepare_departures()
        local second = make_player(2)
        game.connected_players[2] = second
        depart(a, north)
        toggle(2)
        local pending = storage.create_cutscene_next_tick[2]
        assert(pending[1] == a and pending.start_achievement == hotkey_award)
        depart(b, south)
        assert(storage.create_cutscene_next_tick[2] == pending)
        if cancel then end_command(2) end
        a.speed, b.speed = -1, 1
        tick()
        if cancel then
            assert(api.trainsaver_status(2) == "inactive" and #second.starts == 0)
        else
            assert(api.trainsaver_target(2) == a.back_stock and #storage.watch_history[2] == 1)
            expect_start(hotkey_award, 401, second)
        end
        check_refresh(a, a.back_stock, 581)
    end)
end

-- Dedicated Start shares Toggle's startup attribution, but must leave a cutscene alone.
for _, controller in ipairs({ "character", "remote", "god" }) do
    for _, kind in ipairs({ "train", "spider" }) do
        test("dedicated Start keeps the active " .. kind .. " view from " .. controller, function()
            player.controller_type = controller
            if controller == "god" then player.character = nil end
            local camera = track_zoom(player, 1.25)
            local target = kind == "train" and train_only("on_the_path").front_stock or spider
            start_key()
            tick()
            camera.arrive(1)
            local waypoints, snapshot = player.waypoints, storage.player_data[1]
            local deadlines = kind == "train" and storage.driving_until_tick or storage.spider_walking_until_tick
            local deadline, zoom = assert(deadlines[1]), player.zoom
            start_key()
            assert(player.controller_type == "cutscene" and api.trainsaver_status(1) == "active", "Start exited the view")
            assert(not (storage.cutscene_ending and storage.cutscene_ending[1]), "Start began a return")
            assert(player.waypoints == waypoints and api.trainsaver_target(1) == target)
            assert(storage.player_data[1] == snapshot and snapshot.zoom == 1.25 and player.zoom == zoom)
            assert(deadlines[1] == deadline and #storage.watch_history[1] == 1 and storage.player_history_index[1] == 1)
            tick()
            assert(storage.current_continuous_duration[1] == 2 and storage.total_duration[1] == 2)
            expect_start(hotkey_award, kind == "train" and 1 or 0)
            if kind == "spider" then expect_once(player, "trainsaver-spidertron-viewed", 0) end
            api.end_trainsaver(1)
            camera.check(1.25, controller)
        end)
    end
end

test("dedicated Start leaves a smooth return in progress until Toggle cancels it", function()
    local camera = track_zoom(player, 1.25)
    settings["ts-transition-speed"].value = 360
    start_key()
    player.position = { x = 300, y = 0 }
    toggle()
    local returning = player.waypoints
    assert(storage.cutscene_ending[1] and returning[1].transition_time > 0)
    camera.zoom = 0.71
    start_key()
    assert(storage.cutscene_ending[1] and player.waypoints == returning, "Start interrupted the return")
    assert(player.zoom == 0.71 and storage.player_data[1].zoom == 1.25)
    toggle()
    camera.check(1.25)
    expect_start(hotkey_award, 0)
end)

test("dedicated Start leaves the natural return waypoint intact until cleanup", function()
    local camera = track_zoom(player, 1.25)
    train_only()
    start_key()
    tick()
    local path = player.waypoints
    camera.arrive(1)
    camera.check_arrival(2, 1.25)
    start_key()
    assert(player.waypoints == path and path[2].time_to_wait == 60, "Start replaced the natural return")
    assert(not (storage.cutscene_ending and storage.cutscene_ending[1]))
    finish_view()
    camera.check(1.25)
    expect_start(hotkey_award, 1)
end)

test("dedicated Start preserves a pending reversal against a competing departure", function()
    local a, b = prepare_departures()
    depart(a, north)
    local refresh = assert(storage.create_cutscene_next_tick[1])
    start_key()
    depart(b, south)
    assert(storage.create_cutscene_next_tick[1] == refresh, "Start lost the same-train refresh")
    a.speed, b.speed = -1, 1
    tick()
    check_refresh(a, a.back_stock, 581)
end)

test("dedicated Start preserves both players' queued automatic switches", function()
    local second = make_player(2)
    game.connected_players[2] = second
    settings["ts-station-minimum"].value = 0
    train_only()
    command()
    start_key(2)
    tick()
    tick()
    local other = locomotive(22)
    depart(other.train, south)
    local queue = storage.create_cutscene_next_tick
    local first_switch, second_switch = assert(queue[1]), assert(queue[2])
    start_key(2)
    assert(queue[1] == first_switch and queue[2] == second_switch, "Start discarded a queued switch")
    other.train.speed = 1
    tick()
    for i = 1, 2 do
        assert(api.trainsaver_target(i) == other and #storage.watch_history[i] == 2)
        assert(storage.current_continuous_duration[i] == 3)
    end
    expect_start(command_award, 1)
    expect_start(hotkey_award, 1, second)
end)

test("dedicated Start retains its credit through invalid train recovery", function()
    local train = train_only()
    start_key()
    train.valid, trains[1] = false, locomotive(22).train
    tick()
    assert(#player.starts == 0)
    tick()
    assert(api.trainsaver_target(1) == trains[1].front_stock)
    expect_start(hotkey_award, 2)
end)

for _, prior in ipairs({
    { name = "command", start = command, award = command_award },
    { name = "Start key", start = start_key, award = hotkey_award },
    { name = "AFK", start = afk, award = afk_award },
}) do
    test("dedicated Start replaces a pending " .. prior.name .. " request and restarts retries", function()
        stopped_double_ended_train()
        prior.start()
        for _ = 1, 31 do tick() end
        local old = storage.create_cutscene_next_tick[1]
        assert(old[4] == 30 and old.start_achievement == prior.award)
        start_key()
        local replacement = storage.create_cutscene_next_tick[1]
        assert(replacement ~= old and replacement[4] == nil and replacement.start_achievement == hotkey_award)
        for _ = 1, 31 do tick() end
        assert(#player.starts == 0 and api.trainsaver_status(1) == "inactive")
        tick()
        expect_start(hotkey_award, 63)
    end)
end

test("failed dedicated Start leaves a pending command intact", function()
    train_only()
    command()
    local pending = storage.create_cutscene_next_tick[1]
    trains[1] = nil
    start_key()
    assert(storage.create_cutscene_next_tick[1] == pending)
    tick()
    expect_start(command_award, 1)
end)

test("dedicated Start on a spider gets sole credit when a queued train becomes a switch", function()
    local train = train_only()
    command()
    settings["ts-secrets"].value = true
    start_key()
    assert(api.trainsaver_target(1) == spider)
    tick()
    assert(api.trainsaver_target(1) == train.front_stock)
    expect_start(hotkey_award, 0)
end)

for _, reason in ipairs({ "cargo pod", "unrelated cutscene", "blocked cutscene" }) do
    test("dedicated Start leaves player alone with " .. reason, function()
        if reason == "cargo pod" then
            player.cargo_pod = {}
        elseif reason == "unrelated cutscene" then
            player.controller_type = "cutscene"
        else
            remote.interfaces.cc_check = { cc_status = true }
            remote.call = function() return "active" end
        end
        local original = player.controller_type
        start_key()
        tick()
        assert(player.controller_type == original and api.trainsaver_status(1) == "inactive")
        assert(not api.trainsaver_target(1) and #player.starts == 0)
    end)
end

local function slash_start()
    commands_by_name["ts-start"] { name = "ts-start", player_index = 1 }
end
for _, action in ipairs({
    { "/ts-start", slash_start }, { "remote Start", api.start_trainsaver },
}) do
    test("dedicated Start and " .. action[1] .. " leave existing views and returns alone", function()
        train_only()
        start_key()
        action[2](1) -- Replace a pending hotkey request with an uncredited start.
        tick()
        local watching = player.waypoints
        action[2](1)
        start_key()
        assert(player.waypoints == watching and api.trainsaver_target(1), "Start ended an explicit start")
        end_key(1)
        local returning = player.waypoints
        action[2](1)
        start_key()
        assert(storage.cutscene_ending[1] and player.waypoints == returning)
        finish_view()
        assert(api.trainsaver_status(1) == "inactive" and #player.starts == 0)
    end)
end

for _, action in ipairs({
    { "Toggle", toggle }, { "/trainsaver", command }, { "remote Toggle", api.toggle_trainsaver },
    { "End key", end_key }, { "/ts-end", end_command, instant = true }, { "remote End", api.end_trainsaver, instant = true },
}) do
    test(action[1] .. " still exits a dedicated Start session", function()
        settings["ts-transition-speed"].value = 360
        start_key()
        player.position = { x = 300, y = 0 }
        action[2](1)
        if not action.instant then
            assert(storage.cutscene_ending[1] and player.waypoints[1].transition_time > 0)
            action[2](1)
        end
        assert(player.controller_type == "character" and api.trainsaver_status(1) == "inactive")
        expect_start(hotkey_award, 0)
    end)
end

for _, action in ipairs({ { "End key", end_key }, { "/ts-end", end_command }, { "remote End", api.end_trainsaver } }) do
    for _, elapsed in ipairs({ 0, 31 }) do
        test(action[1] .. " cancels dedicated Start after " .. elapsed .. " ticks", function()
            stopped_double_ended_train()
            start_key()
            for _ = 1, elapsed do tick() end
            assert(storage.create_cutscene_next_tick[1])
            action[2](1)
            assert(not storage.create_cutscene_next_tick[1])
            tick()
            assert(api.trainsaver_status(1) == "inactive" and #player.starts == 0)
        end)
    end
end

local function camera_train(wagons)
    local train = stopped_double_ended_train()
    local front, rear = train.carriages[1], train.carriages[2]
    train.object_name, train.back_stock = "LuaTrain", rear
    if wagons then
        train.front_stock, train.back_stock = entity("cargo-wagon", 80, 300), entity("fluid-wagon", 81, 200)
        train.front_stock.train, train.back_stock.train = train, train
        train.carriages = { train.front_stock, front, rear, train.back_stock }
    end
    return train, front, rear
end

local function expect_camera(viewer, stock, loco)
    loco = loco or stock
    local i = viewer.index
    local target = assert(api.trainsaver_target(i))
    assert(target == stock, "expected " .. stock.type .. " " .. stock.unit_number .. ", got " .. target.type .. " " .. target.unit_number)
    assert(viewer.waypoints[1].target == stock and storage.entity_destroyed_registration_numbers[i] == stock.unit_number)
    assert(loco.type == "locomotive" and stock.train.id == loco.train.id)
    local followed = assert(storage.followed_loco[i])
    assert(followed.loco == loco and followed.train_id == loco.train.id and followed.unit_number == loco.unit_number)
end

local function saved_history(entries, cursor)
    view(entries[cursor])
    storage.watch_history[1], storage.player_history_index[1] = entries, cursor
end

for _, wagons in ipairs({ false, true }) do
    local label = "wagon-leading " .. (wagons and "wagon ends" or "locomotive ends")
    for _, speed in ipairs({ 1, -1 }) do
        for _, previous in ipairs({ true, false }) do
            test(label .. (previous and " Previous" or " Next") .. " speed " .. speed, function()
                local train, front, rear = camera_train(wagons)
                settings["ts-driving-minimum"].value = 0.05
                train.state, train.speed = "on_the_path", -speed
                local other = locomotive(33)
                if previous then
                    command()
                else
                    view(other)
                    api.focus_next_target(1)
                end
                tick()
                local original = speed > 0 and train.back_stock or train.front_stock
                expect_camera(player, original, speed > 0 and rear or front)
                if previous then view(other) else api.focus_previous_target(1) end
                expect_camera(player, other)
                train.speed = speed
                tick()
                if previous then api.focus_previous_target(1) else api.focus_next_target(1) end
                expect_camera(player, speed > 0 and train.front_stock or train.back_stock, speed > 0 and front or rear)
                local i = previous and 1 or 2
                assert(storage.player_history_index[1] == i and #storage.watch_history[1] == 2)
                assert(storage.watch_history[1][i] == original and storage.driving_until_tick[1] == game.tick + 180)
                assert(table_size(storage.unique_trains_viewed[1]) == 2 and storage.current_continuous_duration[1] == 2)
                assert(#player.starts == (previous and 1 or 0))
            end)
        end
    end

    test(label .. " stopped fallback waits exactly 32 ticks", function()
        local train, front = camera_train(wagons)
        settings["ts-station-minimum"].value = 2.25
        command()
        for i = 1, 31 do
            tick()
            assert(storage.create_cutscene_next_tick[1][4] == i - 1 and not api.trainsaver_target(1))
            assert(not storage.watch_history and not next(unlocks))
        end
        tick()
        expect_camera(player, train.front_stock, front)
        assert(not storage.create_cutscene_next_tick[1] and storage.wait_station_until_tick[1] == 167)
        assert(#storage.watch_history[1] == 1 and storage.watch_history[1][1] == train.front_stock)
        assert(storage.unique_trains_viewed[1][train.id] and storage.current_continuous_duration[1] == 1)
        expect_start(command_award, 32)
    end)
end

for _, state in ipairs({ "no_schedule", "no_path" }) do
    local label = "wagon-leading resume from " .. state
    for _, speed in ipairs({ -1, 1 }) do
        test(label .. " speed " .. speed, function()
            local train, front, rear = camera_train(true)
            train.state = state
            settings["ts-driving-minimum"].value = 0.05
            command()
            for _ = 1, 32 do tick() end
            expect_camera(player, train.front_stock, front)
            -- Factorio can announce the route before the train starts moving.
            depart(train, south)
            tick()
            train.speed = speed
            tick()
            expect_camera(player, speed < 0 and train.back_stock or train.front_stock, speed < 0 and rear or front)
            assert(storage.driving_until_tick and storage.driving_until_tick[1] == game.tick + 180)
            assert(#storage.watch_history[1] == 1 and storage.watch_history[1][1] == train.front_stock)
            assert(storage.player_history_index[1] == 1 and storage.current_continuous_duration[1] == 3)
            assert(table_size(storage.unique_trains_viewed[1]) == 1)
            expect_start(command_award, 32)
        end)
    end

    test(label .. " does not take focus from an unrelated train", function()
        local train = camera_train(true)
        train.state = state
        local watched = locomotive(33, "no_schedule")
        view(watched)
        change_train_state(train, "on_the_path", -1, south)
        tick()
        expect_camera(player, watched)
        assert(#storage.watch_history[1] == 1)
    end)
end

test("wagon-leading preserve locomotive end even when it is not the first directional mover", function()
    local train, front, rear = camera_train(false)
    train.locomotives.front_movers, train.locomotives.back_movers = { rear }, { front }
    command()
    for _ = 1, 32 do tick() end
    expect_camera(player, train.front_stock, front)
    view(spider)
    train.state, train.speed = "on_the_path", -1
    api.focus_previous_target(1)
    expect_camera(player, train.back_stock, rear)
    api.focus_next_target(1)
    assert(api.trainsaver_target(1) == spider and not storage.followed_loco[1])
    train.speed = 1
    api.focus_previous_target(1)
    expect_camera(player, train.front_stock, front)
end)

for _, kind in ipairs({ "cargo-wagon", "fluid-wagon", "artillery-wagon" }) do
    test("wagon-leading legacy " .. kind .. " resolves current train in both directions", function()
        local train, front, rear = camera_train(true)
        local old = train.front_stock
        old.type = kind
        local entries = { spider, old, locomotive(33) }
        saved_history(entries, 3)
        train.state, train.speed = "on_the_path", -1
        api.focus_previous_target(1)
        expect_camera(player, train.back_stock, rear)
        api.focus_previous_target(1)
        assert(api.trainsaver_target(1) == spider)
        train.speed = 1
        api.focus_next_target(1)
        expect_camera(player, train.front_stock, front)
        assert(entries[2] == old and #entries == 3 and storage.player_history_index[1] == 2)
        assert(table_size(storage.unique_trains_viewed[1]) == 2 and #player.starts == 0)
    end)
end

for _, limit in ipairs({ 25, 50, 100 }) do
    test("wagon-leading stopped fallback earns " .. limit .. " once through reversal and history", function()
        local train, _, rear = camera_train(true)
        local seen, award = {}, "trainsaver-view-" .. limit .. "-trains"
        for id = 101, 99 + limit do seen[id] = true end
        storage.unique_trains_viewed = { seen }
        command()
        for _ = 1, 32 do tick() end
        expect_once(player, award, 32)
        change_train_state(train, "on_the_path", -1, south)
        tick()
        expect_camera(player, train.back_stock, rear)
        assert(#storage.watch_history[1] == 1 and storage.watch_history[1][1] == train.front_stock)
        view(spider)
        api.focus_previous_target(1)
        expect_camera(player, train.back_stock, rear)
        assert(seen[train.id] and table_size(seen) == limit and storage.player_history_index[1] == 1)
        expect_once(player, award, 32)
        expect_start(command_award, 32)
    end)
end

for _, first in ipairs({ true, false }) do
    test("wagon-leading ignored reversal " .. (first and "before" or "after") .. " competitor", function()
        local train, front, rear = camera_train(true)
        settings["ts-driving-minimum"].value = 0.05
        settings["ts-wait-at-signal"].value = 1.5
        saved_history({ front, spider }, 2)
        train.state, train.speed = "on_the_path", 1
        api.focus_previous_target(1)
        change_train_state(train, "wait_signal", 0, south)
        assert(storage.wait_signal_until_tick[1] == 90, "missing signal deadline")
        ignore_north(true)
        game.tick = 200
        local other = locomotive(34).train
        if first then depart(train, north) end
        depart(other, south)
        if not first then
            assert(storage.create_cutscene_next_tick[1][1] == other)
            depart(train, north)
        end
        train.speed, other.speed = -1, 1
        tick()
        expect_camera(player, train.back_stock, rear)
        assert(player.waypoints[1].transition_time == 60 and not storage.wait_signal_until_tick[1])
        assert(storage.driving_until_tick[1] == 381 and storage.player_history_index[1] == 1)
        assert(#storage.watch_history[1] == 2 and table_size(storage.unique_trains_viewed[1]) == 1)
        for at = 380, 382 do
            game.tick = at
            local competitor = locomotive(at)
            change_train_state(competitor.train, "on_the_path", 1, south)
            tick()
            expect_camera(player, at > 381 and competitor or train.back_stock, at > 381 and competitor or rear)
        end
        assert(#storage.watch_history[1] == 3 and table_size(storage.unique_trains_viewed[1]) == 2)
        assert(#player.starts == 0)
    end)
end

test("wagon-leading stopped fallback accepts eligible departures and rejects ignored ones", function()
    local train = camera_train(true)
    settings["ts-station-minimum"].value = 2.25
    command()
    for _ = 1, 32 do tick() end
    ignore_north(true)
    game.tick = 168
    depart(locomotive(30).train, north)
    assert(not storage.create_cutscene_next_tick[1])
    local other = locomotive(31)
    change_train_state(other.train, "on_the_path", 1, south)
    tick()
    expect_camera(player, other)
    assert(storage.unique_trains_viewed[1][train.id] and #storage.watch_history[1] == 2)
end)

test("wagon-leading delayed same-train refresh keeps camera timing and history", function()
    local train, front, rear = camera_train(true)
    view(train.front_stock)
    train.path = { total_distance = 11000, travelled_distance = 100 }
    depart(train, south)
    for _ = 1, 31 do tick() end
    assert(storage.create_cutscene_next_tick[1][4] == 30)
    tick()
    expect_camera(player, train.front_stock, front)
    assert(player.waypoints[1].transition_time == 60 and #storage.watch_history[1] == 1)
    assert(storage.current_continuous_duration[1] == 32 and #player.starts == 0)

    -- Motion can begin without another train state change.
    local deadline = storage.driving_until_tick[1]
    train.speed = -1
    tick()
    expect_camera(player, train.back_stock, rear)
    assert(player.waypoints[1].transition_time == 60 and storage.driving_until_tick[1] == deadline)
    assert(#storage.watch_history[1] == 1 and storage.watch_history[1][1] == train.front_stock)
    assert(storage.player_history_index[1] == 1 and storage.current_continuous_duration[1] == 33)
    expect_once(player, "trainsaver-long-haul", 32)
end)

test("wagon-leading delayed forward motion keeps the original waypoint", function()
    local train = camera_train(true)
    train.state = "on_the_path"
    command()
    for _ = 1, 32 do tick() end
    local fallback = assert(player.waypoints)
    train.speed = 1
    tick()
    assert(player.waypoints == fallback)
end)

test("wagon-leading direction resolved on tick 32 still beats the stopped fallback", function()
    local train, _, rear = camera_train(true)
    command()
    for _ = 1, 31 do tick() end
    change_train_state(train, "on_the_path", -1, south)
    tick()
    expect_camera(player, train.back_stock, rear)
    expect_start(command_award, 32)
    assert(#storage.watch_history[1] == 1 and storage.watch_history[1][1] == train.back_stock)
end)

test("wagon-leading queued mover separated before fallback cannot grant another train credit", function()
    local train, front = camera_train(true)
    command()
    for _ = 1, 31 do tick() end
    front.train = locomotive(77).train
    train.locomotives.back_movers = {}
    tick()
    assert(not storage.create_cutscene_next_tick[1] and api.trainsaver_status(1) == "inactive")
    assert(not next(unlocks) and not storage.unique_trains_viewed and not storage.watch_history)
end)

for _, cause in ipairs({ "locomotive", "wagon", "other" }) do
    test("wagon-leading damage after history replay from " .. cause, function()
        local train, front, rear = camera_train(true)
        local other = locomotive(30)
        saved_history({ front, other }, 2)
        train.state, train.speed = "on_the_path", -1
        api.focus_previous_target(1)
        local hit = cause == "locomotive" and rear or cause == "wagon" and train.front_stock or other
        damage_viewer(hit, cause ~= "other", cause == "other" and "hurt-by-cause" or "hit-by-followed-train")
    end)
end

test("wagon-leading two viewers keep independent tracking, awards and damage exits", function()
    local train, _, rear = camera_train(true)
    local second = make_player(2)
    game.connected_players[2] = second
    command()
    toggle(2)
    for _ = 1, 32 do tick() end
    expect_start(command_award, 32)
    expect_start(hotkey_award, 32, second)
    damage_viewer(train.back_stock, true, "hit-by-followed-train")
    assert(not second.unlock_counts[snap_back] and not second.unlock_counts[eyewitness])
    change_train_state(train, "on_the_path", -1, south)
    tick()
    expect_camera(second, train.back_stock, rear)
    assert(not api.trainsaver_target(1) and not storage.followed_loco[1])
    for i = 1, 2 do
        assert(storage.unique_trains_viewed[i][train.id] and #storage.watch_history[i] == 1)
        assert(storage.watch_history[i][1] == train.front_stock)
    end
end)

local function invalid_handle()
    return setmetatable({ valid = false }, { __index = function(_, key) error("invalid handle access: " .. key) end })
end

test("wagon-leading membership uses valid train IDs across distinct handles", function()
    local train, front, rear = camera_train(true)
    train.state, train.speed = "on_the_path", 1
    front.train = copy_fields(train)
    command()
    tick()
    expect_camera(player, train.front_stock, front)
    view(spider)
    storage.watch_history[1][1] = train.front_stock
    api.focus_previous_target(1)
    expect_camera(player, train.front_stock, front)
    api.focus_next_target(1)
    front.train = invalid_handle()
    api.focus_previous_target(1)
    expect_camera(player, train.front_stock, rear)
    assert(table_size(storage.unique_trains_viewed[1]) == 1)
end)

test("wagon-leading history skips destroyed, detached and unpowered stock both ways", function()
    local train = camera_train(true)
    local detached = entity("artillery-wagon", 82)
    local stale = locomotive(83)
    stale.train = invalid_handle()
    train.locomotives = { front_movers = {}, back_movers = {} }
    train.carriages = { train.front_stock, train.back_stock }
    local entries = { spider, train.front_stock, detached, stale, invalid_handle(), locomotive(30) }
    saved_history(entries, 6)
    api.focus_previous_target(1)
    assert(api.trainsaver_target(1) == spider and storage.player_history_index[1] == 1)
    api.focus_next_target(1)
    expect_camera(player, entries[6])
    assert(storage.player_history_index[1] == 6 and #entries == 6 and not storage.unique_trains_viewed[1][train.id])
end)

test("wagon-leading no usable history leaves Previous alone and Next finds a new train", function()
    local old = entity("fluid-wagon", 44)
    local current = locomotive(45)
    local replacement = train_only()
    saved_history({ old, current, old }, 2)
    local camera = player.waypoints
    api.focus_previous_target(1)
    assert(player.waypoints == camera and storage.player_history_index[1] == 2)
    api.focus_next_target(1)
    tick()
    expect_camera(player, replacement.front_stock)
    assert(storage.player_history_index[1] == 4 and #storage.watch_history[1] == 4)
end)

test("wagon-leading history ignores stale movers and follows only the wagon's current train", function()
    local train, front, rear = camera_train(true)
    local wagon = train.front_stock
    saved_history({ wagon, spider }, 2)
    front.train = locomotive(77).train
    train.locomotives.front_movers = { invalid_handle(), front }
    api.focus_previous_target(1)
    expect_camera(player, wagon, rear)
    assert(not storage.unique_trains_viewed[1][77])
    api.focus_next_target(1)
    local replacement = locomotive(78)
    wagon.train = replacement.train
    replacement.train.front_stock = wagon
    api.focus_previous_target(1)
    expect_camera(player, wagon, replacement)
    assert(storage.unique_trains_viewed[1][78] and storage.watch_history[1][1] == wagon)
end)

for _, active in ipairs({ false, true }) do
    test("wagon-leading loss of all movers during pending " .. (active and "switch" or "start"), function()
        local train = camera_train(true)
        local current = locomotive(45)
        if active then
            view(current)
            api.focus_next_target(1)
        else
            command()
        end
        for _ = 1, 31 do tick() end
        assert(storage.create_cutscene_next_tick[1][4] == 30)
        train.locomotives = { front_movers = {}, back_movers = {} }
        train.carriages = { train.front_stock, train.back_stock }
        tick()
        assert(not storage.create_cutscene_next_tick[1], "exhausted request still pending")
        tick()
        assert(not next(unlocks))
        if active then
            expect_camera(player, current)
            assert(#storage.watch_history[1] == 1 and table_size(storage.unique_trains_viewed[1]) == 1)
        else
            assert(api.trainsaver_status(1) == "inactive" and not storage.watch_history and not storage.unique_trains_viewed)
        end
    end)
end

for _, speed in ipairs({ 0, 1 }) do
    test("wagon-leading one-way train pushing cargo at speed " .. speed, function()
        local train, loco = camera_train(true)
        train.locomotives.back_movers = {}
        train.back_stock, train.carriages = loco, { train.front_stock, loco }
        if speed > 0 then train.state, train.speed = "on_the_path", speed end
        command()
        tick()
        expect_camera(player, train.front_stock, loco)
        expect_start(command_award, 1)
        assert(storage.watch_history[1][1] == train.front_stock)
        damage_viewer(loco, true, "hit-by-followed-train")
    end)
end

test("wagon-leading camera uses stock position, train endpoint and original zoom", function()
    local train, front = camera_train(true)
    settings["ts-transition-speed"].value = 360
    settings["ts-variable-zoom"].value = false
    player.zoom = 1.25
    train.state, train.speed = "on_the_path", 1
    train.path_end_rail = entity("straight-rail", 92, 500)
    train.path = { total_distance = 11000, travelled_distance = 100 }
    command()
    tick()
    expect_camera(player, train.front_stock, front)
    local approach, home = player.waypoints[1], player.waypoints[2]
    assert(math.abs(approach.transition_time - 180) < 0.000001)
    assert(math.abs(home.transition_time - 300) < 0.000001 and home.time_to_wait == 60)
    assert(player.start_zoom == 1.25 and approach.zoom == settings["ts-zoom"].value and home.zoom == 1.25)
    expect_once(player, "trainsaver-long-haul", 1)
    train.path_end_rail = nil
    assert(math.abs(waypoints(train.front_stock, 1)[2].transition_time - 180) < 0.000001)
end)

test("wagon-leading reversal from wagon to locomotive and back keeps history and deadlines", function()
    local train, front, rear = camera_train(true)
    train.back_stock, train.carriages = rear, { train.front_stock, front, rear }
    train.state, train.speed = "on_the_path", 1
    settings["ts-station-minimum"].value = 2.25
    command()
    tick()
    expect_camera(player, train.front_stock, front)
    for _, speed in ipairs({ -1, 1 }) do
        change_train_state(train, "wait_station", 0, south)
        assert(storage.wait_station_until_tick[1] == game.tick + 135)
        change_train_state(train, "on_the_path", speed, north)
        tick()
        expect_camera(player, speed < 0 and rear or train.front_stock, speed < 0 and rear or front)
        assert(player.waypoints[1].transition_time == 45 and #storage.watch_history[1] == 1)
        assert(storage.watch_history[1][1] == train.front_stock and table_size(storage.unique_trains_viewed[1]) == 1)
    end
    expect_start(command_award, 1)
end)

test("wagon-leading Next at newest excludes the viewed train", function()
    local train = camera_train(true)
    train.state, train.speed = "on_the_path", 1
    command()
    tick()
    local other = locomotive(70)
    trains[2] = other.train
    api.focus_next_target(1)
    tick()
    expect_camera(player, other)
    assert(storage.watch_history[1][1] == train.front_stock and #storage.watch_history[1] == 2)
end)

for _, missing in ipairs({ "absent", "stale handle", "invalid", "detached", "foreign" }) do
    test("wagon-leading reverse end " .. missing .. " never selects unrelated stock", function()
        local train, _, rear = camera_train(true)
        local last = train.back_stock
        train.state, train.speed = "on_the_path", -1
        local expected = rear
        if missing == "absent" or missing == "stale handle" then
            train.back_stock = missing == "stale handle" and invalid_handle() or nil
            expected = last -- the last carriage remains usable
        elseif missing == "invalid" then
            train.back_stock, train.carriages[4] = invalid_handle(), invalid_handle()
        elseif missing == "detached" then
            last.train = nil
        else
            last.train = locomotive(71).train
        end
        command()
        tick()
        expect_camera(player, expected, rear)
        assert(storage.unique_trains_viewed[1][train.id] and not storage.unique_trains_viewed[1][71])
    end)
end

for _, lost in ipairs({ "wagon", "locomotive" }) do
    test("wagon-leading recovery on loss of " .. lost, function()
        local train, front = camera_train(true)
        train.state, train.speed = "on_the_path", 1
        command()
        tick()
        expect_camera(player, train.front_stock, front)
        local other = locomotive(72)
        trains[1] = other.train
        if lost == "wagon" then
            train.front_stock.valid = false
            events.on_object_destroyed { registration_number = train.front_stock.unit_number }
        else
            events.on_robot_mined_entity { entity = front }
        end
        tick()
        expect_camera(player, other)
        expect_start(command_award, 1)
    end)
end

test("wagon-leading saved active wagon without locomotive metadata handles station and damage", function()
    local train, front = camera_train(true)
    train.state, train.speed = "on_the_path", 1
    view(train.front_stock)
    storage.followed_loco = nil
    local station_line
    storage.chatty = true
    game.print = function(message)
        if message:find("wait_station_until_tick", 1, true) then station_line = message end
    end
    change_train_state(train, "wait_station", 0, south)
    assert(station_line and station_line:find("train 20: 80", 1, true))
    damage_viewer(front, true, "hit-by-followed-train")
end)

test("wagon-leading spider switch respects the deadline and drops train credit", function()
    local train, front = camera_train(true)
    train.state, train.speed = "on_the_path", 1
    settings["ts-secrets"].value = true
    settings["ts-driving-minimum"].value = 0
    command()
    tick()
    events.on_spider_command_completed { vehicle = spider, tick = game.tick }
    expect_camera(player, train.front_stock, front)
    tick()
    events.on_spider_command_completed { vehicle = spider, tick = game.tick }
    assert(api.trainsaver_target(1) == spider and not storage.followed_loco[1])
    damage_viewer(front, false, "hurt-by-cause")
end)

test("wagon-leading split ignores removal and damage from the former train", function()
    local train, front = camera_train(true)
    train.state, train.speed = "on_the_path", 1
    command()
    tick()
    local wagon = train.front_stock
    wagon.train = locomotive(73).train
    wagon.train.front_stock = wagon
    events.on_robot_mined_entity { entity = front }
    assert(api.trainsaver_target(1) == wagon and not storage.create_cutscene_next_tick[1])
    damage_viewer(front, false, "hurt-by-cause")
end)

local function recouple_wagon(train)
    local wagon = table.remove(train.carriages, 1)
    train.front_stock = train.carriages[1]
    local replacement = locomotive(73)
    wagon.train = replacement.train
    wagon.train.front_stock, wagon.train.back_stock = wagon, replacement
    wagon.train.carriages = { wagon, replacement }
    events.on_train_created { train = wagon.train, old_train_id_1 = train.id }
    return wagon, replacement
end

test("wagon-leading recoupling rebinds the locomotive without replaying the view", function()
    local train, front = camera_train(true)
    train.state, train.speed = "on_the_path", 1
    command()
    tick()
    local camera, deadline = player.waypoints, storage.driving_until_tick[1]
    tick()
    local wagon, replacement = recouple_wagon(train)
    expect_camera(player, wagon, replacement)
    assert(player.waypoints == camera and storage.driving_until_tick[1] == deadline)
    assert(storage.current_continuous_duration[1] == 2 and #storage.watch_history[1] == 1)
    assert(storage.player_history_index[1] == 1 and storage.watch_history[1][1] == wagon)
    assert(table_size(storage.unique_trains_viewed[1]) == 1 and storage.unique_trains_viewed[1][train.id])
    expect_start(command_award, 1)
    events.on_robot_mined_entity { entity = front }
    assert(not storage.create_cutscene_next_tick[1])
    damage_viewer(replacement, true, "hit-by-followed-train")
end)

test("wagon-leading recoupling rebinds when the watched side retains its train ID", function()
    local train, front, rear = camera_train(true)
    local wagon = train.front_stock
    view(wagon)
    local deadline = storage.wait_station_until_tick[1]
    tick()
    table.remove(train.carriages, 2)
    train.locomotives.front_movers = {}
    front.train = { valid = true, id = 75, front_stock = front, speed = 0,
        locomotives = { front_movers = { front }, back_movers = {} } }
    events.on_train_created { train = front.train, old_train_id_1 = train.id }
    expect_camera(player, wagon, rear)
    assert(storage.wait_station_until_tick[1] == deadline)
end)

test("wagon-leading recoupling clears an unpowered split and recovers on replacement engine loss", function()
    local train = camera_train(true)
    local wagon = train.front_stock
    view(wagon)
    local detached = { valid = true, id = 72, speed = 0, front_stock = wagon, carriages = { wagon },
        locomotives = { front_movers = {}, back_movers = {} } }
    wagon.train = detached
    events.on_train_created { train = detached, old_train_id_1 = train.id }
    assert(api.trainsaver_target(1) == wagon and not storage.followed_loco[1])
    local _, replacement = recouple_wagon(detached)
    expect_camera(player, wagon, replacement)
    local other = locomotive(74)
    trains[1], trains[2] = wagon.train, other.train
    events.on_player_mined_entity { entity = replacement }
    tick()
    expect_camera(player, other)
    assert(#storage.watch_history[1] == 2 and #player.starts == 0)
end)

for _, valid in ipairs({ true, false }) do
    test("wagon-leading recoupling cancels a stale same-train refresh, old train valid " .. tostring(valid), function()
        local train = camera_train(true)
        view(train.front_stock)
        depart(train, south)
        tick()
        local pending = assert(storage.create_cutscene_next_tick[1])
        assert(pending[3] == "same train" and pending[4] == 0)
        if not valid then pending[1] = invalid_handle() end
        local wagon, replacement = recouple_wagon(train)
        assert(not storage.create_cutscene_next_tick[1])
        train.speed = 1
        tick()
        expect_camera(player, wagon, replacement)
        assert(#storage.watch_history[1] == 1)
    end)
end

test("wagon-leading recoupling preserves a requested switch and another viewer's refresh", function()
    local train = camera_train(true)
    view(train.front_stock)
    local other = locomotive(74)
    trains[2] = other.train
    api.focus_next_target(1)
    local second = make_player(2)
    game.connected_players[2] = second
    play(waypoints(other, 2), 2, true)
    depart(other.train, south)
    local pending = storage.create_cutscene_next_tick
    local switch, refresh = pending[1], pending[2]
    assert(switch[1] == other.train and not switch[3] and refresh[3] == "same train")
    local wagon, replacement = recouple_wagon(train)
    expect_camera(player, wagon, replacement)
    expect_camera(second, other)
    assert(pending[1] == switch and pending[2] == refresh)
end)

test("wagon-leading recoupling keeps a refresh already queued for the new train", function()
    local train = camera_train(true)
    view(train.front_stock)
    local wagon, replacement = recouple_wagon(train)
    depart(wagon.train, north)
    local refresh = assert(storage.create_cutscene_next_tick[1])
    events.on_train_created { train = wagon.train, old_train_id_1 = train.id }
    assert(storage.create_cutscene_next_tick[1] == refresh and refresh[3] == "same train")
    tick()
    expect_camera(player, wagon, replacement)
    assert(player.waypoints[1].transition_time == 30 and #storage.watch_history[1] == 1)
end)

assert(count > 0, "no matching tests")
print(("%d passed, %d failed"):format(count - failures, failures))
if failures > 0 then os.exit(1) end
