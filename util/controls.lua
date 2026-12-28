
local status_util = require("util.status")
local trainsaver_is_active = status_util.trainsaver_is_active

local message_util = require("util.message")
local chatty_print = message_util.chatty_print
local get_chatty_name = message_util.get_chatty_name
local print_notable_event = message_util.print_notable_event

local cutscene_util = require("util.cutscene")
local create_cutscene_next_tick = cutscene_util.create_cutscene_next_tick
local play_cutscene = cutscene_util.play_cutscene

local target_util = require("util.target")
local current_trainsaver_target = target_util.current_trainsaver_target
local target_is_locomotive = target_util.target_is_locomotive

local waypoint_util = require("util.waypoint")
local create_waypoint = waypoint_util.create_waypoint
local character_return_zoom = waypoint_util.character_return_zoom
local calculate_transition_time = waypoint_util.calculate_transition_time

local gui_util = require("util.gui")
local toggle_gui = gui_util.toggle_gui

local globals_util = require("util.globals")
local update_globals_new_cutscene = globals_util.update_globals_new_cutscene
local reset_player_data = globals_util.reset_player_data

-- end the screensaver
---@param command EventData.CustomInputEvent | EventData.on_console_command | CustomCommandData
---@param ending_transition boolean?
local function end_trainsaver(command, ending_transition)
    local player_index = command.player_index
    if not player_index then return end
    local player = game.get_player(player_index)
    if not player then return end
    if not trainsaver_is_active(player) then return end
    local chatty_name = get_chatty_name(player)
    -- if the cutscene creator mod created the cutscene, don't cancel it
    if remote.interfaces["cc_check"] and remote.interfaces["cc_check"]["cc_status"] then
        if remote.call("cc_check", "cc_status", player_index) == "active" then return end
    end
    -- if we're not doing a transition, then just exit the cutscene immediately
    if not ending_transition then
        chatty_print(chatty_name .. "exit trainsaver (instant) requested")
        player.exit_cutscene()
        return
    end
    -- if we're already in the process of exiting, then just exit immediately
    if (storage.cutscene_ending and (storage.cutscene_ending[player_index] and (storage.cutscene_ending[player_index] == true))) then
        chatty_print(chatty_name .. "trainsaver is currently exiting. immediate exit requested")
        player.exit_cutscene()
        return
    end
    local character = player.cutscene_character or player.character or (storage.player_data[player_index] and storage.player_data[player_index].character)
    -- if player doesn't have a character or cutscene_character to return to, then just exit immediately
    if not (character and character.valid) then
        chatty_print(chatty_name .. "has no character or cutscene_character. immediate exit requested")
        player.exit_cutscene()
        return
    end
    -- create a new cutscene from current position back to cutscene character position so the exit is nice and smooth
    chatty_print(chatty_name .. "exit trainsaver (transition) requested")
    local mod_settings = player.mod_settings
    local waypoint_target = character
    local transition_time = calculate_transition_time(
        player,
        player.position,
        player.surface_index,
        waypoint_target.position,
        waypoint_target.surface_index
    )
    local variable_zoom = mod_settings["ts-variable-zoom"].value --[[@as boolean]]
    local zoom = mod_settings["ts-zoom"].value --[[@as number]]
    local wait_time = 30
    if variable_zoom then
        zoom = (math.random(((zoom - (zoom * .20)) * 1000), (((zoom + (zoom * .20))) * 1000))) / 1000
    end
    local created_waypoints = {
        {
            target = waypoint_target,
            transition_time = transition_time,
            time_to_wait = wait_time,
            zoom = character_return_zoom(player, waypoint_target, zoom)
        },
    }
    local character_name = player.character and player.character.name or "cutscene character"
    chatty_print(chatty_name .. "created ending transition waypoints to " .. character_name)
    if player.physical_surface_index ~= created_waypoints[1].target.surface_index then
        chatty_print(chatty_name .. "ending transition target on different surface than player. immediate exit requested")
        player.exit_cutscene()
        return
    end
    local transfer_alt_mode = player.game_view_settings.show_entity_info
    local player_position = player.position
    local player_data = storage.player_data and storage.player_data[player_index]
    local continuous_duration = storage.current_continuous_duration and storage.current_continuous_duration[player_index]

    player.set_controller(
        {
            type = defines.controllers.cutscene,
            waypoints = created_waypoints,
            start_position = player_position,
            start_zoom = player.zoom, -- temporary until zoom issue is fixed
        }
    )
    if player.controller_type == defines.controllers.cutscene then
        storage.player_data[player_index] = player_data
        storage.current_continuous_duration[player_index] = continuous_duration
        storage.trainsaver_status[player_index] = "active"
        ---@type table<uint, boolean>
        storage.cutscene_ending = storage.cutscene_ending or {}
        storage.cutscene_ending[player_index] = true
    end
    toggle_gui(player, false)
    player.game_view_settings.show_entity_info = transfer_alt_mode
    -- update globals for a cutscene ending
    ---@type table<uint, number|uint>
    storage.wait_signal_until_tick = storage.wait_signal_until_tick or {}
    storage.wait_signal_until_tick[player_index] = nil
    ---@type table<uint, number|uint>
    storage.wait_station_until_tick = storage.wait_station_until_tick or {}
    storage.wait_station_until_tick[player_index] = nil
    ---@type table<uint, number|uint>
    storage.driving_until_tick = storage.driving_until_tick or {}
    storage.driving_until_tick[player_index] = nil

    -- these ones aren't used any more, but we'll keep them around for a while just because
    storage.driving_since_tick = storage.driving_since_tick or {}
    storage.driving_since_tick[player_index] = nil
    storage.wait_station_since_tick = storage.wait_station_since_tick or {}
    storage.wait_station_since_tick[player_index] = nil
    storage.wait_at_signal = storage.wait_at_signal or {}
    storage.wait_at_signal[player_index] = nil
end

-- start the screensaver :D
---@param command { name: string, player_index: uint?, start_achievement?: TrainsaverStartAchievement }
---@param train_to_ignore LuaTrain?
---@param entity_gone_restart boolean?
local function start_trainsaver(command, train_to_ignore, entity_gone_restart)
    local chatty = storage.chatty
    local player_index = command.player_index
    if not player_index then return end
    local player = game.get_player(player_index)
    if not player then return end
    local chatty_name = get_chatty_name(player)
    local name = command.name
    local scope_creep_enabled = player.mod_settings["ts-secrets"].value
    chatty_print(chatty_name .. "starting trainsaver")
    local controller_type = player.controller_type
    local allowed_controller_types = {
        [defines.controllers.character] = true,
        [defines.controllers.god] = true,
        [defines.controllers.remote] = true,
    }
    if not (((name == "trainsaver") or (name == "ts-start")) and (allowed_controller_types[controller_type] or entity_gone_restart)) then return end

    if player.cargo_pod then
        chatty_print(chatty_name .. "player is in cargo pod, cannot start trainsaver")
        end_trainsaver(command)
        return
    end

    -- create a table of all trains
    local train_filter = { force = player.force }
    local all_trains = game.train_manager.get_trains(train_filter)

    -- create a table of all trains that have any "movers" and are not in manual mode and are not the train that just died or was mined
    local eligible_trains_with_movers = {} --[=[@type LuaTrain[]]=]
    if not train_to_ignore then train_to_ignore = { id = -999999 } end
    for _, train in pairs(all_trains) do
        if ((train.locomotives.front_movers[1] or train.locomotives.back_movers[1]) and (not ((train.state == defines.train_state.manual_control) or (train.state == defines.train_state.manual_control_stop) or (train.id == train_to_ignore.id)))) then
            local ignored_station_names = storage.ignored_station_names or {}
            local destination_station_name = train.path_end_stop and train.path_end_stop.backer_name
            if not (destination_station_name and ignored_station_names[destination_station_name]) then
                table.insert(eligible_trains_with_movers, train)
            end
        end
    end
    chatty_print(chatty_name .. "created table of trains [" .. #eligible_trains_with_movers .. " total]")

    -- if there are no eligible trains, find a spidertron or exit trainsaver
    if not eligible_trains_with_movers[1] then
        if not scope_creep_enabled then
            chatty_print(chatty_name .. "no eligible trains found and scope creep is disabled, exiting trainsaver")
            end_trainsaver(command)
            return
        end
        chatty_print(chatty_name .. "no eligible trains found, searching for spidertrons...")
        local spidertron = nil
        for _, surface in pairs(game.surfaces) do
            local spidertrons = surface.find_entities_filtered { type = "spider-vehicle", force = player.force }
            for _, spider in pairs(spidertrons) do
                if spider and spider.valid then
                    spidertron = spider
                end
                if spidertron and spidertron.autopilot_destination then break end
            end
            if spidertron and spidertron.autopilot_destination then break end
        end
        if spidertron and spidertron.valid then
            chatty_print(chatty_name .. "found spidertron, creating cutscene")
            local waypoints = create_waypoint(spidertron, player.index)
            if waypoints[1].zoom then
                waypoints[1].zoom = waypoints[1].zoom * 1.75
            end
            play_cutscene(waypoints, player.index, true, command.start_achievement)
        else
            chatty_print(chatty_name .. "no spidertron found, exiting trainsaver")
            end_trainsaver(command)
        end
        return
    end

    -- if there are any trains, make a table of all the active (on_the_path) ones
    local active_trains = {} --[=[@type LuaTrain[]]=]
    for _, train in pairs(eligible_trains_with_movers) do
        if train.state == defines.train_state.on_the_path then
            table.insert(active_trains, train)
        end
    end
    chatty_print(chatty_name .. "created table of active trains [" .. #active_trains .. " total]")

    -- sort the table of active trains by how much of their path is remaining so we can focus on the one with the longest remaining path
    if active_trains[1] then
        local active_trains_sorted_by_remaining_path_length = util.table.deepcopy(active_trains)
        table.sort(active_trains_sorted_by_remaining_path_length,
            function(a, b) return (a.path.total_distance - a.path.travelled_distance) > (b.path.total_distance - b.path.travelled_distance) end)
        create_cutscene_next_tick(player_index, active_trains_sorted_by_remaining_path_length[1], nil, command.start_achievement)
        chatty_print(chatty_name .. "requested cutscene for " .. player.name .. ", following train with longest remaining path")
        return
    end

    -- if there are no active trains and scope creep is enabled, search for active spidertrons
    if scope_creep_enabled then
        chatty_print(chatty_name .. "no active trains found, searching for active spidertrons...")
        local spidertron = nil
        for _, surface in pairs(game.surfaces) do
            local spidertrons = surface.find_entities_filtered { type = "spider-vehicle", force = player.force }
            for _, spider in pairs(spidertrons) do
                if spider and spider.valid and spider.autopilot_destination then
                    spidertron = spider
                    break
                end
            end
            if spidertron and spidertron.autopilot_destination then break end
        end
        if spidertron and spidertron.valid then
            chatty_print(chatty_name .. "found spidertron, creating cutscene")
            local waypoints = create_waypoint(spidertron, player.index)
            if waypoints[1].zoom then
                waypoints[1].zoom = waypoints[1].zoom * 1.75
            end
            play_cutscene(waypoints, player.index, true, command.start_achievement)
            return
        end
    end

    -- if there are no trains on_the_path then make a table of trains waiting at stations
    chatty_print(chatty_name .. "no active trains or eligible scope-creep targets")
    local trains_at_stations = {} --[=[@type LuaTrain[]]=]
    for _, train in pairs(eligible_trains_with_movers) do
        if train.state == defines.train_state.wait_station then
            table.insert(trains_at_stations, train)
        end
    end
    chatty_print(chatty_name .. "created table of trains waiting at stations [" .. #trains_at_stations .. " total]")

    -- if there are any trains waiting at stations, pick a random one to request a cutscene with
    if trains_at_stations[1] then
        local random_train_index = math.random(table_size(trains_at_stations))
        local waypoint_target = trains_at_stations[random_train_index]
        create_cutscene_next_tick(player_index, waypoint_target, nil, command.start_achievement)
        chatty_print(chatty_name .. "chose a random train waiting at a station")
        return
    end

    -- if there are no trains on_the_path or waiting at stations, then pick a random train from the eligible ones to request a cutscene with
    chatty_print(chatty_name .. "no trains on_the_path or waiting at stations")
    local random_train_index = math.random(table_size(eligible_trains_with_movers))
    local waypoint_target = eligible_trains_with_movers[random_train_index]
    create_cutscene_next_tick(player_index, waypoint_target, nil, command.start_achievement)
    chatty_print(chatty_name .. "chose a random train")
end

---start or end trainsaver depending on player controller type
---@param event EventData.CustomInputEvent | EventData.on_console_command | CustomCommandData
local function start_or_end_trainsaver(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local start_trainsaver_controller_types = {
        [defines.controllers.character] = true,
        [defines.controllers.god] = true,
        [defines.controllers.remote] = true,
    }
    local end_trainsaver_controller_types = {
        [defines.controllers.cutscene] = true,
    }
    local controller_type = player.controller_type
    if start_trainsaver_controller_types[controller_type] then
        local command = { name = "trainsaver", player_index = event.player_index }
        if event.name == "trainsaver" then
            command.start_achievement = "trainsaver-toggled-command"
        elseif event.input_name == "toggle-trainsaver" or event.input_name == "start-trainsaver" then
            command.start_achievement = "trainsaver-toggled-hotkey"
        end
        start_trainsaver(command)
    elseif end_trainsaver_controller_types[controller_type] and event.input_name ~= "start-trainsaver" then
        local command = { player_index = event.player_index }
        end_trainsaver(command, true)
    end
end

-- Only explicit End requests should cancel a pending start. Failed starts also call end_trainsaver.
---@param event EventData.CustomInputEvent | CustomCommandData
local function end_trainsaver_on_command(event)
    local player_index = event.player_index
    if not player_index then return end
    local player = game.get_player(player_index)
    if not player then return end
    if not trainsaver_is_active(player) then
        local pending = storage.create_cutscene_next_tick
        if pending then pending[player_index] = nil end
        return
    end
    end_trainsaver(event, event.input_name == "end-trainsaver")
end

---focus trainsaver on a new target
---@param event EventData.CustomInputEvent | CustomCommandData
local function focus_new_target(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local current_target = current_trainsaver_target(player)
    if not current_target then return end
    if target_is_locomotive(current_target) then
        local chatty_name = get_chatty_name(player)
        chatty_print(chatty_name .. "focusing new target")
        local command = { name = "trainsaver", player_index = event.player_index }
        start_trainsaver(command, current_target.train, true)
    else
        local chatty_name = get_chatty_name(player)
        chatty_print(chatty_name .. "focusing new target")
        local command = { name = "trainsaver", player_index = event.player_index }
        start_trainsaver(command, nil, true)
    end
end

---focus trainsaver on the next target from watch history
---@param event EventData.CustomInputEvent | CustomCommandData
local function focus_next_target(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local current_target = current_trainsaver_target(player)
    if not current_target then return end
    local watch_histories = storage.watch_history
    local watch_history = watch_histories and watch_histories[player.index]
    if not watch_history then
        focus_new_target(event)
    else
        storage.player_history_index = storage.player_history_index or {}
        local player_history_index = storage.player_history_index[player.index] or 1
        local next_index = player_history_index + 1
        if not watch_history[next_index] then
            focus_new_target(event)
        else
            for i = player_history_index + 1, #watch_history do
                local target = watch_history[i]
                if target and target.valid then
                    local chatty_name = get_chatty_name(player)
                    chatty_print(chatty_name .. "focusing next target in watch history [" .. i .. " of " .. #watch_history .. "]")
                    if target_is_locomotive(target) then
                        local train = target.train
                        target = train.speed < 0 and train.back_stock or train.front_stock
                    end
                    local waypoints = create_waypoint(target, player.index)
                    play_cutscene(waypoints, player.index, false)
                    storage.player_history_index[player.index] = i
                    player.create_local_flying_text({ text = "[ " .. i .. " / " .. #watch_history .. " ]", create_at_cursor = true })
                    return
                end
                if i == #watch_history then
                    focus_new_target(event)
                end
            end
        end
    end
end

-- focus trainsaver on the previous target from watch history
---@param event EventData.CustomInputEvent | CustomCommandData
local function focus_previous_target(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local current_target = current_trainsaver_target(player)
    if not current_target then return end
    local watch_histories = storage.watch_history
    local watch_history = watch_histories and watch_histories[player.index]
    if not watch_history then return end
    storage.player_history_index = storage.player_history_index or {}
    -- Older saves may have recorded the cursor before the oldest entry was removed.
    local player_history_index = math.min(storage.player_history_index[player.index] or 1, #watch_history)
    for i = player_history_index - 1, 1, -1 do
        local target = watch_history[i]
        if target and target.valid then
            local chatty_name = get_chatty_name(player)
            chatty_print(chatty_name .. "focusing previous target in watch history [" .. i .. " of " .. #watch_history .. "]")
            if target_is_locomotive(target) then
                local train = target.train
                target = train.speed < 0 and train.back_stock or train.front_stock
            end
            local waypoints = create_waypoint(target, player.index)
            play_cutscene(waypoints, player.index, false)
            storage.player_history_index[player.index] = i
            player.create_local_flying_text({ text = "[ " .. i .. " / " .. #watch_history .. " ]", create_at_cursor = true })
            return
        end
    end
end

-- reset the watch history for a player
---@param event CustomCommandData
local function reset_player_history(event)
    local player_index = event.player_index
    if not player_index then return end
    storage.watch_history = storage.watch_history or {}
    storage.watch_history[player_index] = nil
    storage.player_history_index = storage.player_history_index or {}
    storage.player_history_index[player_index] = nil
end

-- returns the id numbers of two train stations
---@return integer
---@return integer
local function get_example_station_ids()
    local stations = game.train_manager.get_train_stops({})
    local station_1 = stations[math.random(math.max(1, #stations))]
    local station_2 = stations[math.random(math.max(1, #stations))]
    local station_1_id = station_1 and station_1.valid and station_1.unit_number or 0
    local station_2_id = station_2 and station_2.valid and station_2.unit_number or 0
    return station_1_id, station_2_id
end

-- ignore trains headed to stations of the specified name when finding new targets
---@param event CustomCommandData
local function ignore_stations(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local parameter = event.parameter or ""
    local station_ids = {}
    for id in string.gmatch(parameter, "%[train%-stop=(%d+)%]") do
        table.insert(station_ids, tonumber(id))
    end
    ---@type table<string, boolean>
    storage.ignored_station_names = storage.ignored_station_names or {}
    if next(station_ids) then
        local stations = game.train_manager.get_train_stops({})
        local station_names = {}
        for _, station in pairs(stations) do
            for _, id in pairs(station_ids) do
                if station.unit_number == id then
                    local station_name = station.backer_name or ""
                    station_names[station_name] = true
                end
            end
        end
        for station_name, _ in pairs(station_names) do
            if storage.ignored_station_names[station_name] then
                player.print({ "ts-messages.station-already-ignored", station_name })
            else
                storage.ignored_station_names[station_name] = true
                local chatty_name = get_chatty_name(player)
                game.print({ "ts-messages.station-ignored", chatty_name, station_name })
            end
        end
    else
        local station_1_id, station_2_id = get_example_station_ids()
        player.print({ "ts-messages.failed-to-parse-station", parameter })
        player.print({ "ts-messages.ts-ignore_stations-help", station_1_id, station_2_id })
    end
end

--- remove ignored station names from the ignore list
---@param event CustomCommandData
local function unignore_stations(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    if not storage.ignored_station_names then return end
    local parameter = event.parameter or ""
    local station_ids = {}
    for id in string.gmatch(parameter, "%[train%-stop=(%d+)%]") do
        table.insert(station_ids, tonumber(id))
    end
    if next(station_ids) then
        local stations = game.train_manager.get_train_stops({})
        local station_names = {}
        for _, station in pairs(stations) do
            for _, id in pairs(station_ids) do
                if station.unit_number == id then
                    local station_name = station.backer_name or ""
                    station_names[station_name] = true
                end
            end
        end
        for station_name, _ in pairs(station_names) do
            if not storage.ignored_station_names[station_name] then
                player.print({ "ts-messages.station-not-ignored", station_name })
            else
                storage.ignored_station_names[station_name] = nil
                local chatty_name = get_chatty_name(player)
                game.print({ "ts-messages.station-unignored", chatty_name, station_name })
            end
        end
    else
        local station_1_id, station_2_id = get_example_station_ids()
        player.print({ "ts-messages.failed-to-parse-station", parameter })
        player.print({ "ts-messages.ts-unignore_stations-help", station_1_id, station_2_id })
    end
end

--- prints a list of ignored stations to the player
---@param event CustomCommandData
local function list_ignored_stations(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    if not storage.ignored_station_names then
        local station_1_id, station_2_id = get_example_station_ids()
        player.print({ "ts-messages.no-ignored-stations" })
        player.print({ "ts-messages.ts-ignore_stations-help", station_1_id, station_2_id })
        return
    end
    local ignored_stations_list = {}
    for station_name, _ in pairs(storage.ignored_station_names) do
        table.insert(ignored_stations_list, station_name)
    end
    if table_size(ignored_stations_list) == 0 then
        local station_1_id, station_2_id = get_example_station_ids()
        player.print({ "ts-messages.no-ignored-stations" })
        player.print({ "ts-messages.ts-ignore_stations-help", station_1_id, station_2_id })
    else
        player.print({ "ts-messages.ignored-stations-list", table.concat(ignored_stations_list, "\n- ") })
    end
end

return {
    start_trainsaver = start_trainsaver,
    end_trainsaver = end_trainsaver,
    start_or_end_trainsaver = start_or_end_trainsaver,
    end_trainsaver_on_command = end_trainsaver_on_command,
    focus_new_target = focus_new_target,
    focus_next_target = focus_next_target,
    focus_previous_target = focus_previous_target,
    reset_player_history = reset_player_history,
    ignore_stations = ignore_stations,
    unignore_stations = unignore_stations,
    list_ignored_stations = list_ignored_stations,
}
