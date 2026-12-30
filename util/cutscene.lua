
local message_util = require("util.message")
local get_chatty_name = message_util.get_chatty_name
local chatty_print = message_util.chatty_print
local print_notable_event = message_util.print_notable_event

local target_util = require("util.target")
local target_is_spidertron = target_util.target_is_spider

local globals_util = require("util.globals")
local update_globals_new_cutscene = globals_util.update_globals_new_cutscene
local reset_player_data = globals_util.reset_player_data
local update_player_data = globals_util.update_player_data

local gui_util = require("util.gui")
local toggle_gui = gui_util.toggle_gui

local waypoint = require("util.waypoint")
local get_intended_cutscene_surface = waypoint.get_intended_cutscene_surface

local trainsaver_is_active = require("util.status").trainsaver_is_active

---@alias TrainsaverStartAchievement "trainsaver-toggled-command" | "trainsaver-toggled-hotkey" | "trainsaver-afk-auto-start"

-- add data to global so a cutscene is created for a given player the following tick
---@param player_index uint
---@param train LuaTrain
---@param same_train "same train"?
---@param start_achievement TrainsaverStartAchievement?
local function create_cutscene_next_tick(player_index, train, same_train, start_achievement)
    ---@class CreateCutsceneNextTickData
    ---@field [1] LuaTrain
    ---@field [2] uint -- player index
    ---@field [3] "same train"?
    ---@field [4] number -- attempts
    ---@field start_achievement TrainsaverStartAchievement?
    ---@type table<uint, CreateCutsceneNextTickData>
    storage.create_cutscene_next_tick = storage.create_cutscene_next_tick or {}
    storage.create_cutscene_next_tick[player_index] = { train, player_index, same_train, start_achievement = start_achievement }
end

-- Start the waypoints on their intended surface, preserving the original view and viewing streak
-- through any cleanup triggered by replacing a cutscene.
---@param waypoints CutsceneWaypoint[]
---@param player LuaPlayer
---@param driving_deadline number? Keep the existing deadline when correcting the camera.
---@return boolean
local function set_cutscene_controller(waypoints, player, driving_deadline)
    if remote.interfaces["cc_check"] and remote.interfaces["cc_check"]["cc_status"]
        and remote.call("cc_check", "cc_status", player.index) == "active" then return false end

    local transfer_alt_mode = player.game_view_settings.show_entity_info
    local player_index = player.index
    local player_data = update_player_data(player, waypoints)
    local player_position = player.position
    local player_zoom = player.zoom
    -- Keep the chart zoom for the start of the cutscene. Leave Remote to read the
    -- underlying character zoom before switching to spectator.
    if player.controller_type == defines.controllers.remote
        and player.physical_controller_type == defines.controllers.character
        and player_data.character and player_data.character.valid
        and not player_data.character_zoom and not player.hub and not player.cargo_pod then
        player.exit_remote_view()
        if player.controller_type == defines.controllers.character and player.character == player_data.character then
            player_data.character_zoom = player.zoom
        end
    end
    local current_continuous_duration = storage.current_continuous_duration and storage.current_continuous_duration[player_index] or 0
    player.set_controller { type = defines.controllers.spectator } -- Replacing a cutscene triggers cleanup.
    player.teleport(player_position, get_intended_cutscene_surface(waypoints), true)
    storage.player_data[player_index] = player_data
    storage.current_continuous_duration = storage.current_continuous_duration or {}
    storage.current_continuous_duration[player_index] = current_continuous_duration
    player.set_controller {
        type = defines.controllers.cutscene,
        waypoints = waypoints,
        start_zoom = player_zoom,
    }
    player.game_view_settings.show_entity_info = transfer_alt_mode
    toggle_gui(player, false)
    update_globals_new_cutscene(player, waypoints, driving_deadline)
    return true
end

-- play cutscene from given waypoints
---@param created_waypoints CutsceneWaypoint[]
---@param player_index uint
---@param register_history boolean
---@param start_achievement TrainsaverStartAchievement?
local function play_cutscene(created_waypoints, player_index, register_history, start_achievement)
    local player = game.get_player(player_index)
    if not player then return end
    local chatty_name = get_chatty_name(player)

    -- A queued start can become a target switch if a session begins before playback.
    local was_active = trainsaver_is_active(player)
    if not set_cutscene_controller(created_waypoints, player) then return end

    if start_achievement and not was_active and trainsaver_is_active(player) then
        player.unlock_achievement(start_achievement)
    end

    if register_history then
        storage.watch_history = storage.watch_history or {}
        storage.watch_history[player_index] = storage.watch_history[player_index] or {}
        table.insert(storage.watch_history[player_index], created_waypoints[1].target)
        if #storage.watch_history[player_index] > 999 then
            table.remove(storage.watch_history[player_index], 1)
        end
        local history_length = #storage.watch_history[player_index]
        storage.player_history_index = storage.player_history_index or {}
        storage.player_history_index[player_index] = history_length
        chatty_print(chatty_name .. "added [ " .. get_chatty_name(created_waypoints[1].target) .. " ] to watch history [ " .. history_length .. " of " .. history_length .. " ]")
    end

    local waypoint_target = created_waypoints[1].target
    local train = target_util.target_train(waypoint_target)
    if train then
        local passengers = train and train.passengers
        if passengers then
            for _, passenger in pairs(passengers) do
                if passenger.index ~= player.index then
                    print_notable_event { "ts-notable-events.find-a-friend", player.name, passenger.name }
                    player.unlock_achievement("trainsaver-find-a-friend")
                end
            end
        end
        local path = train and train.path
        if path then
            local remaining_path_distance = path.total_distance - path.travelled_distance
            if remaining_path_distance > 10000 then
                player.unlock_achievement("trainsaver-long-haul")
            end
        end
        storage.unique_trains_viewed = storage.unique_trains_viewed or {}
        storage.unique_trains_viewed[player_index] = storage.unique_trains_viewed[player_index] or {}
        local viewed = storage.unique_trains_viewed[player_index]
        if not viewed[train.id] then
            viewed[train.id] = true
            local unique_trains_viewed_count = table_size(viewed)
            if unique_trains_viewed_count == 25 then
                player.unlock_achievement("trainsaver-view-25-trains")
            elseif unique_trains_viewed_count == 50 then
                player.unlock_achievement("trainsaver-view-50-trains")
            elseif unique_trains_viewed_count == 100 then
                player.unlock_achievement("trainsaver-view-100-trains")
            end
        end
    end
    if waypoint_target and target_is_spidertron(waypoint_target) then
        player.unlock_achievement("trainsaver-spidertron-viewed")
    end
end

return {
    create_cutscene_next_tick = create_cutscene_next_tick,
    set_cutscene_controller = set_cutscene_controller,
    play_cutscene = play_cutscene
}
